#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Local Dataset authority lock and durable undo journal, owned by CORE Tcl.

This is not a Dataset registry. Existing INI/payload resources stay authoritative.
The protocol is private, bounded to canonical paths below one Session. Linux uses
kernel advisory locks; a future Windows adapter must supply equivalent LOCAL
process-crash lock release and durable replace/fsync semantics, not remote RPC.
"""
import base64
import fcntl
import json
import hashlib
import os
from pathlib import Path
import shutil
import signal
import stat
import sys
import uuid

from session_portable_transfer_v1 import check_replacement
from session_experiment_files import identity as directory_identity, no_replace


def file_identity(path):
    st = path.lstat()
    return [st.st_dev, st.st_ino]


def undo_stamp(info):
    return (info.st_dev, info.st_ino, info.st_mode, info.st_size,
            info.st_mtime_ns, info.st_ctime_ns)



def publication_mount(path):
    # Different Linux mount points can report the same device (bind mounts).
    # Mount IDs guide the staging location only. Directory identity gates recovery.
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    try:
        with open('/proc/self/fdinfo/%d' % fd, encoding='ascii') as info:
            for line in info:
                key, _, value = line.partition(':')
                if key == 'mnt_id':
                    return int(value.strip())
    finally:
        os.close(fd)
    raise OSError('Cannot identify Dataset publication mount')


def sync_dir(path):
    fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def sync_json_file(path, value):
    with path.open('w', encoding='utf-8') as stream:
        json.dump(value, stream, sort_keys=True)
        stream.flush()
        os.fsync(stream.fileno())


def durable_json(path, value):
    temporary = path.with_suffix('.tmp')
    sync_json_file(temporary, value)
    os.replace(temporary, path)
    sync_dir(path.parent)


class ProjectRecoveryRequired(ValueError):
    pass


class ProjectReadDrainTimeout(TimeoutError):
    """The Project writer could not acquire its original lease in time."""


def _project_exclusive_after_readers(fd):
    # The uncontended path is identical to the existing try-write admission.
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return
    except BlockingIOError:
        pass
    # A shared probe distinguishes an admitted writer from a read-only
    # Catalog capture. A real writer still causes an immediate refusal.
    # This never grants write authority: only the subsequent exclusive lock
    # does. Conversion is not atomic; another writer can win the race.
    fcntl.flock(fd, fcntl.LOCK_SH | fcntl.LOCK_NB)
    # Wait in the kernel for release, not with sleep/repeated publication.
    # Only the standalone Project helper uses this path. Its safety deadline
    # prevents indefinite synchronous GUI blockage if a peer wins the
    # conversion race or a reader becomes stuck. Normal reads do not wait
    # for the deadline, and no scientific work is retried.
    previous = signal.getsignal(signal.SIGALRM)
    if any(signal.getitimer(signal.ITIMER_REAL)):
        raise ValueError('Project reader drain requires an independent lease helper')
    def expired(signum, frame):
        raise ProjectReadDrainTimeout('Dataset readers did not release the authority within 30 seconds')
    signal.signal(signal.SIGALRM, expired)
    try:
        signal.setitimer(signal.ITIMER_REAL, 30.0)
        fcntl.flock(fd, fcntl.LOCK_EX)
    finally:
        signal.setitimer(signal.ITIMER_REAL, 0)
        signal.signal(signal.SIGALRM, previous)


class Authority:
    def __init__(self, session, qualify_read=False, shared_read=False, try_write=False, drain_readers=False):
        if drain_readers and (shared_read or not try_write):
            raise ValueError('Project reader drain is only valid for a try-write lease')
        self.session = Path(session).resolve(strict=True)
        check_replacement(self.session)
        self.root = self.session / 'metadata' / '.dataset_transactions'
        self.shared_read = shared_read
        self.payload_writeback = None
        self.payload_writeback_error = None
        if shared_read:
            # Existing direct lock only. A presentation probe never creates
            # authority state, waits for writers, or performs recovery.
            self.lock = os.open(self.root / 'authority.lock', os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
            try:
                fcntl.flock(self.lock, fcntl.LOCK_SH | fcntl.LOCK_NB)
                check_replacement(self.session)
                self.directory = None
                self.record = None
                self.staging_pending = []
                self.read_identity = self.clean_read_identity()
                self.confirm_clean_read()
            except Exception:
                os.close(self.lock)
                raise
            return
        self.root.mkdir(mode=0o700, parents=True, exist_ok=True)
        if self.root.is_symlink() or self.root.resolve().parent != self.session / 'metadata':
            raise ValueError('Invalid Dataset transaction directory')
        self.lock = os.open(self.root / 'authority.lock', os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
        try:
            if drain_readers:
                _project_exclusive_after_readers(self.lock)
            else:
                fcntl.flock(self.lock, fcntl.LOCK_EX | (fcntl.LOCK_NB if try_write else 0))
            check_replacement(self.session)
            self.clean_read_identity()
        except BaseException:
            os.close(self.lock)
            raise
        if any(self.root.glob('project-gate-*')):
            os.close(self.lock)
            raise ProjectRecoveryRequired('Session organization recovery is required in its original operational profile before Dataset access')
        self.directory = None
        self.record = None
        transactions = sorted(self.root.glob('txn-*'))
        self.read_identity = None
        if qualify_read and not transactions and self.no_read_recovery_entries():
            try:
                self.read_identity = self.clean_read_identity()
            except (OSError, ValueError):
                pass
        for directory in transactions:
            if directory.is_symlink() or not directory.is_dir():
                raise ValueError('Invalid Dataset recovery directory')
            journal = directory / 'journal.json'
            if not journal.exists():
                # No durable journal means no authoritative mutation was authorized.
                shutil.rmtree(directory)
                continue
            record = json.loads(journal.read_text(encoding='utf-8'))
            self.finish(directory, record, record['phase'] == 'committed')
        self.reconcile_staging()

    def no_read_recovery_entries(self):
        try:
            with os.scandir(self.root) as entries:
                return not any(entry.name.startswith(('txn-', 'stage-', 'project-gate-')) for entry in entries)
        except OSError:
            return False

    def clean_read_identity(self):
        # Attest the physical directory and the exact descriptor held by
        # the original exclusive lock owner across the optional reuse.
        parent = self.root.parent.lstat()
        directory = self.root.lstat()
        named = (self.root / 'authority.lock').lstat()
        held = os.fstat(self.lock)
        if (not stat.S_ISDIR(parent.st_mode) or not stat.S_ISDIR(directory.st_mode)
                or not stat.S_ISREG(held.st_mode) or held.st_nlink != 1
                or (named.st_dev, named.st_ino) != (held.st_dev, held.st_ino)):
            raise ValueError('Dataset read journal or held lock is uncertain')
        return tuple((item.st_dev, item.st_ino) for item in (parent, directory, held))

    def confirm_clean_read(self):
        if (self.read_identity is None or self.directory is not None or self.staging_pending
                or self.clean_read_identity() != self.read_identity or not self.no_read_recovery_entries()):
            raise ValueError('Dataset read requires original recovery or import')

    @staticmethod
    def process_identity(pid):
        try:
            text = Path('/proc/%d/stat' % int(pid)).read_text()
            state = text[text.rindex(')') + 2:].split()
            if state[0] == 'Z':
                return None
            return [int(pid), state[19], Path('/proc/sys/kernel/random/boot_id').read_text().strip()]
        except (OSError, ValueError, IndexError):
            return None

    def stage_record(self, path):
        return self.root / ('stage-' + hashlib.sha256(str(path).encode()).hexdigest() + '.json')

    @staticmethod
    def check_parent(path, record):
        if 'parent_identity' in record:
            parent = path.parent
            if not parent.is_dir() or directory_identity(parent) != record['parent_identity']:
                raise ValueError('Dataset publication directory unavailable or replaced: ' + str(parent))

    def staging(self, argument, remove=False):
        path, _, worker = argument.rpartition('\t')
        if not path:
            path, worker = argument, None
        self.staging_path(path, worker, remove)

    def staging_path(self, raw, worker=None, remove=False, parent_identity=None):
        path = self.path(raw)
        if not path.name.startswith('.') or not path.name.endswith('.partial'):
            raise ValueError('Only CORE publication staging is managed here')
        record_path = self.stage_record(path)
        if remove:
            if record_path.exists():
                self.check_parent(path, json.loads(record_path.read_bytes()))
            record_path.unlink(missing_ok=True)
            sync_dir(self.root)
            return
        volume = {} if parent_identity is None else {'parent_identity': parent_identity}
        self.check_parent(path, volume)
        owners = [self.process_identity(os.getppid())]
        if worker:
            owners.append(self.process_identity(worker))
        if record_path.exists():
            previous = json.loads(record_path.read_text())
            self.check_parent(path, previous)
            if 'parent_identity' in previous:
                volume = {'parent_identity': previous['parent_identity']}
            stat = path.stat()
            if [stat.st_dev, stat.st_ino] != previous['identity']:
                raise ValueError('Publication staging identity changed or is unknown')
        else:
            # Reserve and journal the inode BEFORE a cancellable provider opens
            # it. Both existing writers truncate in place. Never adopt a file
            # merely because it occupies our planned staging name.
            if path.exists():
                raise ValueError('Publication staging path already exists')
            durable_json(record_path, {'path': str(path), 'owners': [v for v in owners if v],
                                      'identity': None, **volume})
            fd = os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_NOFOLLOW, 0o600)
            try:
                stat = os.fstat(fd)
                os.fsync(fd)
                self.sync_parents(path.parent)
            finally:
                os.close(fd)
        durable_json(record_path, {'path': str(path), 'owners': [v for v in owners if v],
                                 'identity': [stat.st_dev, stat.st_ino], **volume})

    def reconcile_staging(self):
        self.staging_pending = []
        temporary_records = []
        for record_path in self.root.glob('stage-*'):
            if record_path.suffix != '.json':
                checksum = record_path.stem.removeprefix('stage-')
                if (record_path.suffix == '.tmp' and len(checksum) == 64
                        and all(character in '0123456789abcdef' for character in checksum)):
                    temporary_records.append(record_path)
                continue
            if record_path.is_symlink():
                raise ValueError('Invalid staging owner record')
            record = json.loads(record_path.read_text())
            if any(self.process_identity(identity[0]) == identity for identity in record['owners']):
                continue
            path = self.path(record['path'])
            self.check_parent(path, record)
            if path.exists():
                info = path.stat()
                # A changed/unknown inode is retained for explicit inspection.
                if [info.st_dev, info.st_ino] != record['identity']:
                    self.staging_pending.append(str(path))
                    continue
                path.unlink()
                self.sync_parents(path.parent)
            record_path.unlink()
            sync_dir(self.root)
        # A killed writer can leave the uncommitted temp of durable_json.
        # Keep it when a live or unresolved authoritative stage still exists.
        removed = False
        for path in temporary_records:
            if not path.with_suffix('.json').exists() and stat.S_ISREG(path.lstat().st_mode):
                path.unlink()
                removed = True
        if removed:
            sync_dir(self.root)

    def sync_parents(self, path):
        while path == self.session or self.session in path.parents:
            if path.is_dir():
                sync_dir(path)
            if path == self.session:
                break
            path = path.parent

    def path(self, raw):
        path = Path(raw)
        if not path.is_absolute():
            raise ValueError('Transaction path must be absolute')
        relative = path.relative_to(self.session)
        if '..' in relative.parts or not relative.parts or relative.parts[:2] == ('metadata', '.dataset_transactions'):
            raise ValueError('Transaction path escapes Dataset authority')
        current = self.session
        for part in relative.parts:
            current /= part
            if current.is_symlink():
                raise ValueError('Transaction paths cannot contain symlinks')
        if path.exists() and not path.is_file():
            raise ValueError('Transaction resource must be a regular file')
        return path

    def begin(self):
        if self.directory is None:
            self.directory = self.root / ('txn-' + uuid.uuid4().hex)
            self.directory.mkdir(mode=0o700)
            sync_dir(self.root)
            self.record = {'version': 1, 'phase': 'pending', 'owner_pid': os.getppid(), 'files': []}
            self.payload_writeback_error = None
            self.group_commit_jobs = 1
            self.prepared_publication = None
            self.prepared_directories = {}

    def scratch(self):
        self.begin()
        work = self.directory / ('work-' + uuid.uuid4().hex)
        work.mkdir(mode=0o700)
        return str(work)

    def stage_prepared_copies(self, argument):
        """Populate private work directories without exposing any Dataset."""
        from concurrent.futures import ThreadPoolExecutor

        header, _, body = argument.partition('\n')
        metadata = []
        planned = header.startswith('publication ')
        if planned:
            workers = int(header.split()[1])
            fields, separator, body = body.partition('\n\n')
            if not separator or not fields:
                raise ValueError('Prepared Dataset publication requires metadata paths')
            metadata = [base64.b64decode(value, validate=True).decode('utf-8')
                        for value in fields.splitlines()]
        else:
            workers = int(header)
        records = body.splitlines()
        if workers < 1 or not records:
            raise ValueError('Prepared Dataset copies require jobs and source paths')
        groups = []
        placements = []
        for record in records:
            fields = record.split()
            if len(fields) != (6 if planned else 2):
                raise ValueError('Invalid prepared Dataset copy paths')
            raw, canonical = (Path(base64.b64decode(value, validate=True).decode('utf-8'))
                              for value in fields[:2])
            if not all(path.is_absolute() and path.is_file() for path in (raw, canonical)):
                raise ValueError('Prepared Dataset copies require regular files')
            work = Path(self.scratch())
            groups.append((raw, canonical, work))
            if planned:
                for source, target64, digest in zip(
                        (work / 'source', work / 'canonical.csv'), fields[2:4], fields[4:]):
                    target = self.path(base64.b64decode(target64, validate=True).decode('utf-8'))
                    missing = []
                    parent = target.parent
                    while not parent.exists():
                        missing.append(parent)
                        parent = parent.parent
                    for parent in reversed(missing):
                        parent.mkdir()
                        self.prepared_directories[parent] = directory_identity(parent)
                    # Preserve the staged inode that the recovery journal will
                    # identify even though its bytes are filled in afterward.
                    with source.open('xb'):
                        pass
                    source64 = base64.b64encode(os.fsencode(source)).decode('ascii')
                    placements.append(f'{source64} {target64} {digest}')

        def copy_group(group):
            raw, canonical, work = group
            for source, target in ((raw, work / 'source'), (canonical, work / 'canonical.csv')):
                fd = os.open(source, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
                try:
                    if not stat.S_ISREG(os.fstat(fd).st_mode):
                        raise ValueError('Prepared Dataset source is no longer a regular file')
                    shutil.copy2(f'/proc/self/fd/{fd}', target)
                finally:
                    os.close(fd)

        # The owner thread alone prepares the undo journal. Copy workers
        # only fill the private inodes already reserved above. The prepared
        # journal cannot become active until the copies return and the
        # caller has completed its exact comparison.
        overlap = planned and workers > 1
        copy_jobs = workers - 1 if overlap else workers
        try:
            if planned and not overlap:
                self.publish_new('\n'.join(placements), metadata, prepare_only=True)
            with ThreadPoolExecutor(max_workers=min(copy_jobs, len(groups))) as pool:
                copies = pool.map(copy_group, groups)
                if overlap:
                    self.publish_new('\n'.join(placements), metadata, prepare_only=True)
                for _ in copies:
                    pass
        except BaseException:
            if planned:
                self.prepared_publication = None
            raise
        if planned and self.prepared_publication is not None:
            # Payloads are fully copied. Start flushing while the caller
            # verifies their exact bytes and constructs the Registry entries.
            # The normal commit still synchronizes the published paths.
            payloads = [(work / filename, file_identity(work / filename))
                        for _, _, work in groups for filename in ('source', 'canonical.csv')]
            self.start_payload_writeback(payloads, workers)
        # Individual pathname frames preserve literal newlines in Session paths.
        return '\n'.join(base64.b64encode(os.fsencode(work)).decode('ascii') for _, _, work in groups)

    def publish_new(self, argument, enlist=(), writeback=False,
                    writeback_jobs=1, overlap_writeback=True, prepare_only=False):
        # Decode each pathname separately. A scientific filename may contain
        # whitespace, a tab or a newline.
        if type(writeback_jobs) is not int or writeback_jobs < 1:
            raise ValueError('Dataset writeback jobs must be a positive integer')
        plans = []
        local_stages = []
        try:
            for row in argument.splitlines():
                source64, target64, digest = row.split(' ')
                source = Path(base64.b64decode(source64, validate=True).decode('utf-8'))
                target = self.path(base64.b64decode(target64, validate=True).decode('utf-8'))
                if (self.directory is None or source.parent.parent != self.directory
                        or not source.parent.name.startswith('work-') or source.resolve() != source
                        or not source.is_file() or target.exists()
                        or len(digest) != 64 or any(c not in '0123456789abcdef' for c in digest)):
                    raise ValueError('Invalid or occupied Dataset publication destination')
                parent_identity = directory_identity(target.parent)
                if publication_mount(source) != publication_mount(target.parent):
                    if prepare_only:
                        return
                    # A Session may place RAW or canonical data on a different
                    # volume. Keep the final no-replace rename on that volume.
                    local = target.with_name('.acquisition-' + uuid.uuid4().hex + '.partial')
                    self.staging_path(local, parent_identity=parent_identity)
                    local_stages.append(local)
                    shutil.copy2(source, local)
                    source = local
                plans.append((source, target, digest, parent_identity))
            targets = {target for _, target, _, _ in plans}
            files = self.record['files']
            preimages = [self.path(raw) for raw in enlist]
            if (not plans or len(targets) != len(plans) or targets.intersection(preimages)
                    or any(Path(item['path']) in targets for item in files)):
                raise ValueError('Duplicate Dataset publication destination')

            # Capture preimages and new file identities before exposing any
            # output. Recovery reads the same entries as for separate requests.
            payload_bytes = 0
            payloads = []
            entries = []
            for source, target, digest, parent_identity in plans:
                info = source.lstat()
                identity = [info.st_dev, info.st_ino]
                payload_bytes += info.st_size
                payloads.append((target, identity))
                entries.append({'path': str(target), 'present': False,
                    'created_identity': identity, 'created_sha256': digest,
                    'parent_identity': parent_identity})
            journal = self.directory / 'journal.json'
            prepared_path = self.directory / 'prepared-journal.json'
            if prepare_only:
                if files:
                    return
                originals = [undo_stamp(path.lstat()) if path.exists() else None for path in preimages]
                before = self.enlist_preimages(preimages)
                record = dict(self.record, files=before + entries)
                sync_json_file(prepared_path, record)
                backups = [undo_stamp((self.directory / item['backup']).lstat())
                           if item['present'] else None for item in before]
                self.prepared_publication = (before, entries, record, originals, backups,
                                             undo_stamp(prepared_path.lstat()))
                return
            record = self.checked_publication_record(prepared_path, preimages, entries)
            if record is None:
                record = dict(self.record, files=files + self.enlist_preimages(preimages) + entries)
                durable_json(journal, record)
            else:
                os.replace(prepared_path, journal)
                sync_dir(journal.parent)
            self.record = record
            for source, target, _, parent_identity in plans:
                no_replace(source, target, {'parent_identity': directory_identity(source.parent),
                                            'root_identity': parent_identity})
            if writeback:
                if overlap_writeback and payload_bytes >= 8 * 1024 * 1024:
                    self.start_payload_writeback(payloads, writeback_jobs)
                elif payload_bytes >= 8 * 1024 * 1024 or len(payloads) >= 8:
                    # Small files can each incur a separate synchronization
                    # wait. Share the final commit pool when a group has
                    # enough files to amortize startup.
                    self.group_commit_jobs = max(self.group_commit_jobs, writeback_jobs)
        finally:
            for local in local_stages:
                owner = json.loads(self.stage_record(local).read_bytes())
                self.check_parent(local, owner)
                if local.exists():
                    if local.is_symlink() or file_identity(local) != owner['identity']:
                        continue
                    local.unlink()
                    self.sync_parents(local.parent)
                self.staging_path(local, remove=True)

    def checked_publication_record(self, prepared_path, preimages, entries):
        if self.prepared_publication is None or self.record['files']:
            return None
        before, staged, record, originals, backups, journal_stamp = self.prepared_publication
        if entries != staged or [item['path'] for item in before] != list(map(str, preimages)):
            return None
        try:
            def open_regular(name, flags):
                return os.open(name, flags | os.O_NONBLOCK | os.O_NOFOLLOW)
            for path, item, original_stamp, backup_stamp in zip(preimages, before, originals, backups):
                if not item['present']:
                    if os.path.lexists(path):
                        return None
                    continue
                backup = self.directory / item['backup']
                with open(path, 'rb', opener=open_regular) as current, open(backup, 'rb', opener=open_regular) as saved:
                    if (undo_stamp(os.fstat(current.fileno())) != original_stamp or
                            undo_stamp(os.fstat(saved.fileno())) != backup_stamp):
                        return None
                    for block in iter(lambda: current.read(1024 * 1024), b''):
                        if saved.read(len(block)) != block:
                            return None
                    if (saved.read(1) or undo_stamp(path.lstat()) != original_stamp or
                            undo_stamp(backup.lstat()) != backup_stamp):
                        return None
            if (undo_stamp(prepared_path.lstat()) == journal_stamp and
                    json.loads(prepared_path.read_bytes()) == record and
                    undo_stamp(prepared_path.lstat()) == journal_stamp):
                return record
        except (OSError, ValueError):
            pass
        return None

    def start_payload_writeback(self, payloads, jobs=1):
        # Overlap independent payload flushes with Registry construction.
        # The authority still owns the journal, final fsyncs and commit marker.
        if self.payload_writeback is not None or not hasattr(os, 'fdatasync'):
            return
        from collections import deque
        from threading import Event, Lock, Thread

        pending = deque(payloads)
        stop = Event()
        error_lock = Lock()

        def flush():
            while not stop.is_set():
                try:
                    path, identity = pending.popleft()
                except IndexError:
                    return
                try:
                    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
                except OSError:
                    continue
                try:
                    try:
                        info = os.fstat(fd)
                        if (not stop.is_set() and stat.S_ISREG(info.st_mode)
                                and [info.st_dev, info.st_ino] == identity):
                            os.fdatasync(fd)
                    finally:
                        os.close(fd)
                except OSError as error:
                    # An earlier sync can consume a kernel writeback error
                    # that a subsequently opened descriptor would not see.
                    with error_lock:
                        if self.payload_writeback_error is None:
                            self.payload_writeback_error = str(error)
                    stop.set()
                    return

        workers = []
        for _ in range(min(jobs, len(payloads))):
            if stop.is_set():
                break
            worker = Thread(target=flush, name='dataset-payload-writeback')
            try:
                worker.start()
            except RuntimeError:
                break
            workers.append(worker)
        if workers:
            self.payload_writeback = workers, stop

    def enlist(self, raw):
        self.enlist_many([raw])

    def enlist_many(self, paths):
        # Durably install all undo entries before allowing any grouped writer
        # to place a payload or write a metadata sidecar.
        paths = [self.path(raw) for raw in paths]
        if not paths:
            raise ValueError('Dataset enlistment requires a path')
        self.begin()
        new = self.enlist_preimages(paths)
        if new:
            record = dict(self.record, files=self.record['files'] + new)
            durable_json(self.directory / 'journal.json', record)
            self.record = record

    def enlist_preimages(self, paths):
        files = self.record['files']
        seen = {item['path'] for item in files}
        new = []
        for path in paths:
            name = str(path)
            if name in seen:
                continue
            seen.add(name)
            item = {'path': name, 'present': path.exists(),
                    'backup': f'{len(files) + len(new)}.before'}
            if item['present']:
                backup = self.directory / item['backup']
                shutil.copy2(path, backup)
                with backup.open('rb') as stream:
                    os.fsync(stream.fileno())
            new.append(item)
        return new

    def unstage_moved(self, paths):
        # Only retire records whose partial files have already been placed.
        # If interrupted, the original recovery pass handles remaining records.
        records = []
        for raw in paths:
            path = self.path(raw)
            if not path.name.startswith('.') or not path.name.endswith('.partial') or path.exists():
                raise ValueError('Cannot retire a live or invalid publication stage')
            record = self.stage_record(path)
            if record.exists():
                self.check_parent(path, json.loads(record.read_bytes()))
                records.append(record)
        for record in records:
            record.unlink(missing_ok=True)
        if records and self.directory is None:
            sync_dir(self.root)
        # A pending transaction already syncs this directory at cleanup.
        # Recovery can remove a resurrected record for an absent partial.

    def permissions(self, argument):
        desired, path = argument.split('\n', 1)
        path = self.path(path)
        mode = int(desired, 8)
        info = path.lstat()
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or info.st_uid != os.getuid() or mode & ~0o777:
            raise ValueError('Dataset protection requires a regular, unshared file owned by the Session user')
        self.begin()
        if any(item['path'] == str(path) for item in self.record['files']):
            raise ValueError('Dataset protection requires an independent transaction')
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
        try:
            opened = os.fstat(fd)
            if (opened.st_dev, opened.st_ino) != (info.st_dev, info.st_ino):
                raise ValueError('Dataset file changed while applying permissions')
            self.record['files'].append({'path': str(path), 'mode_before': stat.S_IMODE(info.st_mode),
                                         'file_identity': [info.st_dev, info.st_ino]})
            durable_json(self.directory / 'journal.json', self.record)
            os.fchmod(fd, mode)
            os.fsync(fd)
        finally:
            os.close(fd)

    def check_publication_parents(self, record):
        for item in record['files']:
            if 'parent_identity' in item:
                self.check_parent(self.path(item['path']), item)

    def finish(self, directory, record, committed):
        if not committed:
            self.check_publication_parents(record)
            for item in reversed(record['files']):
                path = self.path(item['path'])
                if 'mode_before' in item:
                    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
                    try:
                        info = os.fstat(fd)
                        if [info.st_dev, info.st_ino] != item['file_identity']:
                            raise ValueError('Cannot restore permissions on a replaced Dataset file')
                        os.fchmod(fd, item['mode_before'])
                        os.fsync(fd)
                    finally:
                        os.close(fd)
                elif item['present']:
                    backup = directory / item['backup']
                    if backup.parent != directory or not backup.is_file() or backup.is_symlink():
                        raise ValueError('Invalid Dataset recovery preimage')
                    path.parent.mkdir(parents=True, exist_ok=True)
                    temporary = path.with_name('.' + path.name + '.recover-' + directory.name)
                    shutil.copy2(backup, temporary)
                    with temporary.open('rb') as stream:
                        os.fsync(stream.fileno())
                    os.replace(temporary, path)
                elif 'created_identity' in item:
                    # A failed create never owns a pre-existing or subsequently
                    # replaced scientific file at the same pathname.
                    if path.exists() and file_identity(path) == item['created_identity']:
                        with path.open('rb') as stream:
                            digest = hashlib.file_digest(stream, 'sha256').hexdigest()
                        if digest == item['created_sha256']:
                            path.unlink()
                else:
                    path.unlink(missing_ok=True)
                self.sync_parents(path.parent)
        shutil.rmtree(directory)
        sync_dir(self.root)

    @staticmethod
    def sync_file(path):
        if path.exists():
            with path.open('rb') as stream:
                os.fsync(stream.fileno())

    def end(self, committed, workers=1):
        if type(workers) is not int or not 1 <= workers <= 8:
            raise ValueError('Dataset commit I/O workers must be within1..8')
        if self.directory is None:
            return
        if self.payload_writeback is not None:
            writeback_workers, stop = self.payload_writeback
            if not committed:
                stop.set()
            for worker in writeback_workers:
                worker.join()
            self.payload_writeback = None
        if committed:
            if self.payload_writeback_error is not None:
                raise OSError('Dataset payload writeback failed: ' + self.payload_writeback_error)
            self.check_publication_parents(self.record)
            directories = set()
            files = []
            for item in self.record['files']:
                path = self.path(item['path'])
                files.append(path)
                parent = path.parent
                while parent == self.session or self.session in parent.parents:
                    directories.add(parent)
                    if parent == self.session:
                        break
                    parent = parent.parent
            workers = max(workers, self.group_commit_jobs)
            if workers == 1 or len(files) < 2:
                for path in files:
                    self.sync_file(path)
            else:
                # Only fsync of quiescent enlisted files is concurrent. The
                # lock, undo journal, path validation and mutations stay on this
                # owner thread. Keep at most workers futures in flight, and the
                # executor joins ALL started calls even if any result fails.
                from concurrent.futures import FIRST_COMPLETED, ThreadPoolExecutor, wait
                paths = iter(files)
                with ThreadPoolExecutor(max_workers=min(workers, len(files)), thread_name_prefix='dataset-fsync') as pool:
                    pending = {pool.submit(self.sync_file, path) for path in (next(paths, None) for _ in range(min(workers, len(files)))) if path is not None}
                    while pending:
                        completed, pending = wait(pending, return_when=FIRST_COMPLETED)
                        for future in completed:
                            future.result()
                        for _ in completed:
                            path = next(paths, None)
                            if path is not None:
                                pending.add(pool.submit(self.sync_file, path))
            # All data and every affected directory remain durable BEFORE the
            # same committed marker. Flush each ancestor once, deepest first;
            # pending journals still roll back a crash/failure at any point here.
            # Recovery/abort and journal-marker durability are unchanged.
            for parent in sorted(directories, key=lambda value: (len(value.parts), str(value)), reverse=True):
                if parent.is_dir():
                    sync_dir(parent)
            committed_record = dict(self.record, phase='committed')
            durable_json(self.directory / 'journal.json', committed_record)
            self.record = committed_record
        durable_commit = self.record['phase'] == 'committed'
        try:
            self.finish(self.directory, self.record, durable_commit)
        except OSError:
            if not durable_commit:
                raise
            # Publication is already durable. A cleanup failure must NEVER
            # turn it into a rollback; the next opener retries owned cleanup.
        if not durable_commit:
            for path, identity in reversed(list(self.prepared_directories.items())):
                try:
                    info = path.lstat()
                    if stat.S_ISDIR(info.st_mode) and [info.st_dev, info.st_ino] == identity:
                        path.rmdir()
                except OSError:
                    # Preserve changed or nonempty directories.
                    pass
        self.directory = None
        self.record = None


def main():
    series = sys.argv[2:] == ['--series']
    shared = sys.argv[2:] == ['--shared-read']
    immediate = sys.argv[2:] == ['--try-write']
    if shared:
        # This optional holder has no recovery or writes. Bound its lease
        # even if its owning GUI is delayed before sending the next frame.
        signal.signal(signal.SIGALRM, signal.SIG_DFL)
        signal.setitimer(signal.ITIMER_REAL, 2.0)
    try:
        authority = None if series else Authority(
            sys.argv[1], sys.argv[2:] == ['--qualify-read'], shared, immediate
        )
    except ProjectRecoveryRequired:
        if immediate:
            print('RECOVERY_REQUIRED', flush=True)
            return
        raise
    except (OSError, ValueError):
        if shared or immediate:
            print('UNAVAILABLE', flush=True)
            return
        raise
    print('OK', flush=True)
    try:
        for line in sys.stdin:
            try:
                command, _, argument = line.rstrip('\n').partition('\t')
                if command == 'QUIT':
                    break
                if series and command == 'BEGIN_LEASE' and not argument and authority is None:
                    # An ordinary fresh lease, including its lock and recovery
                    # checks. Keep only the interpreter resident between items.
                    try:
                        authority = Authority(sys.argv[1], qualify_read=True)
                    except Exception:
                        # Some constructor failures leave cleanup to process
                        # exit, as in the one-shot helper. Never reuse that process.
                        break
                    print('OK', flush=True)
                    continue
                if authority is None:
                    raise ValueError('Dataset authority has no active lease')
                if authority.shared_read and command != 'CONFIRM_READ':
                    raise ValueError('A shared Dataset source fence is read-only')
                reply = 'OK'
                if command == 'SCRATCH':
                    reply += '\t' + base64.b64encode(authority.scratch().encode('utf-8')).decode('ascii')
                elif command == 'SCRATCH_COPIES':
                    packet = base64.b64decode(argument, validate=True).decode('ascii')
                    paths = authority.stage_prepared_copies(packet)
                    reply += '\t' + base64.b64encode(paths.encode('ascii')).decode('ascii')
                elif command == 'VERIFY_COPY_GROUPS':
                    if authority.directory is None:
                        raise ValueError('Acquisition verification requires an active Dataset transaction')
                    from acquisition_worker_envelope import compare_digest_groups

                    workers, records = base64.b64decode(argument, validate=True).split(b'\n', 1)
                    verdict = compare_digest_groups(records.splitlines(), int(workers))
                    reply += '\t' + base64.b64encode(verdict.encode('ascii')).decode('ascii')
                elif command == 'PUBLISH_NEW':
                    authority.publish_new(base64.b64decode(argument, validate=True).decode('utf-8'))
                elif command == 'PUBLISH_NEW_ENLIST':
                    packet = base64.b64decode(argument, validate=True).decode('ascii')
                    fields, separator, placements = packet.partition('\n\n')
                    if not separator or not placements:
                        raise ValueError('Grouped Dataset publication requires placements')
                    options, _, remainder = fields.partition('\n')
                    jobs, overlap = 1, True
                    if options.startswith('group_sync '):
                        _, count, policy = options.split()
                        if policy not in ('0', '1'):
                            raise ValueError('Invalid grouped Dataset writeback policy')
                        jobs, overlap = int(count), policy == '1'
                        fields = remainder
                    paths = [base64.b64decode(field, validate=True).decode('utf-8')
                             for field in fields.splitlines()]
                    authority.publish_new(placements, paths, writeback=True,
                                          writeback_jobs=jobs, overlap_writeback=overlap)
                elif command == 'ENLIST':
                    authority.enlist(base64.b64decode(argument, validate=True).decode('utf-8'))
                elif command in ('ENLIST_MANY', 'UNSTAGE_MOVED'):
                    packet = base64.b64decode(argument, validate=True).decode('ascii')
                    fields = packet.splitlines()
                    if not fields:
                        raise ValueError('Grouped Dataset authority requires paths')
                    paths = [base64.b64decode(field, validate=True).decode('utf-8')
                             for field in fields]
                    if command == 'ENLIST_MANY':
                        authority.enlist_many(paths)
                    else:
                        authority.unstage_moved(paths)
                elif command == 'PERMISSIONS':
                    authority.permissions(base64.b64decode(argument, validate=True).decode('utf-8'))
                elif command == 'CONFIRM_READ':
                    authority.confirm_clean_read()
                elif command == 'RECOVER':
                    if authority.staging_pending:
                        raise ValueError('Publication recovery pending: %d staging identity record(s) unresolved' % len(authority.staging_pending))
                elif command in ('STAGE', 'UNSTAGE'):
                    authority.staging(base64.b64decode(argument, validate=True).decode('utf-8'), command == 'UNSTAGE')
                elif command in ('COMMIT', 'ABORT'):
                    workers = int(base64.b64decode(argument, validate=True).decode('ascii')) if command == 'COMMIT' and argument else 1
                    authority.end(command == 'COMMIT', workers)
                elif series and command == 'END_LEASE' and not argument:
                    try:
                        authority.end(False)
                    finally:
                        os.close(authority.lock)
                        authority = None
                else:
                    raise ValueError('Unknown Dataset authority request')
                print(reply, flush=True)
            except Exception as error:
                print('ERROR\t' + base64.b64encode(str(error).encode()).decode(), flush=True)
    finally:
        if authority is not None:
            try:
                authority.end(False)
            finally:
                os.close(authority.lock)


if __name__ == '__main__':
    main()
