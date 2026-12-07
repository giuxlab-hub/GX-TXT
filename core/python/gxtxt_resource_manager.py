"""CORE framework resource accounting; never a scientific-data authority.

SPDX-License-Identifier: GPL-3.0-or-later
Only allocations created by this authority can be deleted. Observed legacy,
publication, document and renderer resources are inspection-only. A dead process
does not authorize deletion of another authority's recovery material.
"""
from __future__ import annotations

import argparse
import contextlib
import errno
import hashlib
import json
import math
import os
from pathlib import Path
import re
import sqlite3
import stat
import sys
import time
import uuid

STATES = {"active", "cache_reusable", "temporary", "retained_diagnostic",
          "protected_authoritative", "verified_orphan", "unknown_legacy"}
MAX_SCAN_ENTRIES = 100000


def process_identity(pid):
    """Linux PID reuse/reboot-safe lease; unknown backends stay protected.

    FUTURE WINDOWS PORTING REQUIREMENT: use the same LOCAL resource authority
    with native process creation identity. A missing /proc adapter must never
    classify live Windows resources as orphans. No remote supervisor is involved.
    """
    try:
        value = Path(f"/proc/{int(pid)}/stat").read_text()
        fields = value[value.rfind(")") + 2:].split()
        if fields[0] == "Z":
            return "dead"
        boot = Path("/proc/sys/kernel/random/boot_id").read_text().strip()
        return f"{boot}:{fields[19]}"
    except (FileNotFoundError, ProcessLookupError):
        return "dead" if sys.platform.startswith("linux") else "unknown"
    except (OSError, ValueError, IndexError):
        return "unknown"


def _safe_directory(path, create=False):
    """Open each component without following links; reject writable owner root."""
    path = Path(os.path.abspath(os.fspath(path)))
    fd = os.open("/", os.O_RDONLY | os.O_DIRECTORY)
    try:
        for part in path.parts[1:]:
            if create:
                try:
                    os.mkdir(part, 0o700, dir_fd=fd)
                except FileExistsError:
                    pass
            child = os.open(part, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd)
            os.close(fd)
            fd = child
        st = os.fstat(fd)
        if st.st_uid != os.getuid() or st.st_mode & 0o022:
            raise ValueError("Resource authority directory must be owned and not group/world writable")
        return fd
    except BaseException:
        os.close(fd)
        raise


def _identity(st):
    return [st.st_dev, st.st_ino]


def _scan_fd(fd, device, budget):
    size = count = 0
    for name in os.listdir(fd):
        budget[0] += 1
        if budget[0] > MAX_SCAN_ENTRIES:
            raise ValueError("Inventory limit reached; resource remains protected")
        st = os.stat(name, dir_fd=fd, follow_symlinks=False)
        if st.st_dev != device or stat.S_ISLNK(st.st_mode):
            raise ValueError("Linked or cross-filesystem resource is protected")
        if stat.S_ISREG(st.st_mode):
            if st.st_nlink != 1:
                raise ValueError("Hard-linked resource is protected")
            size += st.st_size
            count += 1
        elif stat.S_ISDIR(st.st_mode):
            child = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd)
            try:
                if _identity(os.fstat(child)) != _identity(st):
                    raise ValueError("Resource changed during inspection")
                a, b = _scan_fd(child, device, budget)
                size += a
                count += b
            finally:
                os.close(child)
        else:
            raise ValueError("Special filesystem object is protected")
    return size, count


def _remove_contents(fd, device):
    # The owner has released its lease before this code runs. All paths remain
    # relative to open directory descriptors; replacement symlinks are refused.
    for name in os.listdir(fd):
        st = os.stat(name, dir_fd=fd, follow_symlinks=False)
        if st.st_dev != device or stat.S_ISLNK(st.st_mode):
            raise ValueError("Resource changed to a link or mount")
        if stat.S_ISDIR(st.st_mode):
            child = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd)
            try:
                if _identity(os.fstat(child)) != _identity(st):
                    raise ValueError("Resource directory identity changed")
                _remove_contents(child, device)
            finally:
                os.close(child)
            if _identity(os.stat(name, dir_fd=fd, follow_symlinks=False)) != _identity(st):
                raise ValueError("Resource changed before removal")
            os.rmdir(name, dir_fd=fd)
        elif stat.S_ISREG(st.st_mode) and st.st_nlink == 1:
            if _identity(os.stat(name, dir_fd=fd, follow_symlinks=False)) != _identity(st):
                raise ValueError("Resource changed before unlink")
            os.unlink(name, dir_fd=fd)
        else:
            raise ValueError("Special or shared resource is protected")


class _JobTemporaryDisposition(ValueError):
    """Private original-owner no-action result; never grants retention override."""
    def __init__(self, disposition):
        self.disposition = disposition
        super().__init__('Original Job temporary resource is ' + disposition)


class _UnverifiableDescendantLease(ValueError):
    """Typed uncertainty only; a positive live lease is a different outcome."""


class ResourceManager:
    def __init__(self, root=None, storage_root=None, caller_pid=None):
        default = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "gxtxt_pipeline/resources"
        self.root = Path(os.path.abspath(root or os.environ.get("GXTXT_RESOURCE_ROOT", default)))
        self.caller_pid = int(caller_pid or os.getpid())
        self._lease_cache = None
        self._lease_witnesses = {}
        fd = _safe_directory(self.root, True)
        os.close(fd)
        db = self.root / "registry.sqlite3"
        if db.is_symlink():
            raise ValueError("Resource registry cannot be a symlink")
        self.db = sqlite3.connect(db, timeout=10, isolation_level=None)
        # A redundant chmod still changes ctime and invalidates identity-based
        # readers of the registry even when this invocation only inspects it.
        if stat.S_IMODE(db.stat().st_mode) != 0o600:
            os.chmod(db, 0o600)
        self.db.execute("PRAGMA journal_mode=WAL")
        self.db.execute("PRAGMA synchronous=FULL")
        self.db.execute("CREATE TABLE IF NOT EXISTS resources (id TEXT PRIMARY KEY, record TEXT NOT NULL)")
        self.db.execute("CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)")
        self.db.execute("CREATE TABLE IF NOT EXISTS audit (time REAL, resource_id TEXT, category TEXT, path TEXT, bytes INTEGER, result TEXT)")
        requested = storage_root or os.environ.get("GXTXT_RESOURCE_STORAGE")
        with self._transaction():
            # Acquisitions revisit an exact external resource path and budget only
            # active volatile reservations. Historical rows remain available to
            # Inventory but do not participate in these hot-path searches.
            self.db.execute("CREATE INDEX IF NOT EXISTS observed_resource_path ON resources("
                            "json_extract(record,'$.path'), json_extract(record,'$.subsystem'))"
                            " WHERE json_extract(record,'$.managed')=0")
            self.db.execute("CREATE INDEX IF NOT EXISTS live_memory_allocation ON resources(id)"
                            " WHERE json_extract(record,'$.allocation_medium')='memory'"
                            " AND json_extract(record,'$.removed')=0")
            saved = self.db.execute("SELECT value FROM settings WHERE key='storage_root'").fetchone()
            # Existing allocations retain the original root if preferences change.
            self.storage = Path(saved[0] if saved else os.path.abspath(requested or self.root / "objects"))
            fd = _safe_directory(self.storage, True)
            os.close(fd)
            self.db.execute("INSERT OR IGNORE INTO settings VALUES ('storage_root',?)", (str(self.storage),))
            self.db.execute("INSERT OR IGNORE INTO settings VALUES ('max_bytes','0')")
            self.db.execute("INSERT OR IGNORE INTO settings VALUES ('retention_seconds','604800')")

    @classmethod
    def _open_existing(cls, root, storage_root, scope):
        """Private original Supervisor recovery; never initialize authority."""
        if type(scope) is not dict or set(scope)!={"root","registry","storage"}:
            raise ValueError("Original existing Resource scope unavailable")
        for value in scope.values():
            if type(value) is not dict or set(value)!={"path","dev","ino","uid"} or any(type(value[k]) is not int or value[k]<0 for k in ("dev","ino","uid")):
                raise ValueError("Invalid original Resource generation")
        self=cls.__new__(cls);self.root=Path(os.path.abspath(root));self.storage=Path(os.path.abspath(storage_root))
        self.caller_pid=os.getpid();self._lease_cache=None;self._lease_witnesses={};self._scope_fds={};self._existing_scope=json.loads(json.dumps(scope));self.db=None
        if str(self.root)!=scope["root"]["path"] or str(self.storage)!=scope["storage"]["path"] or str(self.root/"registry.sqlite3")!=scope["registry"]["path"]:
            raise ValueError("Original Resource scope paths differ")
        try:
            self._scope_fds["root"]=_safe_directory(self.root,False)
            self._scope_fds["storage"]=_safe_directory(self.storage,False)
            self._scope_fds["registry"]=os.open(self.root/"registry.sqlite3",os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)
            self._check_existing_scope()
            self.db=sqlite3.connect((self.root/"registry.sqlite3").as_uri()+"?mode=rw",uri=True,timeout=10,isolation_level=None)
            self._check_existing_scope()
            return self
        except BaseException:
            self.close();raise

    def _check_existing_scope(self):
        scope=getattr(self,"_existing_scope",None)
        if scope is None:return
        for key in ("root","storage"):
            fd=_safe_directory(scope[key]["path"],False)
            try:current=os.fstat(fd)
            finally:os.close(fd)
            held=os.fstat(self._scope_fds[key]);expected=scope[key]
            if _identity(current)!=[expected["dev"],expected["ino"]] or _identity(held)!=_identity(current) or current.st_uid!=expected["uid"]:
                raise ValueError("Original Resource directory generation changed")
        expected=scope["registry"];current=os.lstat(expected["path"]);held=os.fstat(self._scope_fds["registry"])
        if not stat.S_ISREG(current.st_mode) or not stat.S_ISREG(held.st_mode) or current.st_nlink!=1 or held.st_nlink!=1 or current.st_uid!=os.getuid() or current.st_uid!=expected["uid"] or current.st_mode&0o022 or _identity(current)!=[expected["dev"],expected["ino"]] or _identity(held)!=_identity(current):
            raise ValueError("Original Resource registry generation changed")
        if self.db is not None:
            saved=self.db.execute("SELECT value FROM settings WHERE key='storage_root'").fetchone()
            if saved is None or saved[0]!=str(self.storage):raise ValueError("Original stored Resource association changed")

    def close(self):
        try:
            if self.db is not None:self.db.close()
        finally:
            for fd in getattr(self,"_scope_fds",{}).values():os.close(fd)
            if hasattr(self,"_scope_fds"):self._scope_fds={}

    @contextlib.contextmanager
    def _transaction(self):
        self._check_existing_scope()
        self.db.execute("BEGIN IMMEDIATE")
        try:
            self._check_existing_scope()
            yield
            self._check_existing_scope()
            self.db.execute("COMMIT")
        except BaseException:
            self.db.execute("ROLLBACK")
            raise

    def _put(self, record):
        self.db.execute("INSERT OR REPLACE INTO resources VALUES (?,?)", (record["id"], json.dumps(record, sort_keys=True)))

    def _get(self, resource_id):
        self._check_existing_scope()
        row = self.db.execute("SELECT record FROM resources WHERE id=?", (resource_id,)).fetchone()
        if row is None:
            raise ValueError("Unknown resource ID")
        return json.loads(row[0])

    def inspect(self, resource_id):
        """Read one existing owner/lease record, without a global rescan/write."""
        if not isinstance(resource_id, str) or len(resource_id) > 128:
            raise ValueError("Invalid resource identity")
        record = self._get(resource_id)
        self._refresh(record, False)
        return record

    def policy(self, **changes):
        with self._transaction():
            for key, value in changes.items():
                if key not in {"max_bytes", "retention_seconds"} or int(value) < 0:
                    raise ValueError("Invalid resource policy")
                self.db.execute("UPDATE settings SET value=? WHERE key=?", (str(int(value)), key))
            return {key: int(value) for key, value in self.db.execute("SELECT key,value FROM settings") if key != "storage_root"}

    def _base(self, subsystem, category, job_id, session, dataset_id, lifetime, retention_seconds, owner_pid):
        if not subsystem or category not in STATES:
            raise ValueError("Resource subsystem and valid category are required")
        pid = int(owner_pid or self.caller_pid)
        if pid < 1 or int(retention_seconds) < 0:
            raise ValueError("Invalid resource owner/retention")
        now = time.time()
        return dict(id="resource-" + uuid.uuid4().hex, subsystem=str(subsystem), category=category,
                    state=category, job_id=str(job_id), session=str(session), dataset_id=str(dataset_id),
                    lifetime=str(lifetime), retention_seconds=int(retention_seconds), producer=str(subsystem),
                    owner_pid=pid, owner_identity=process_identity(pid), created=now, last_access=now,
                    last_verified=now, released=False, recovery_required=False, bytes=0, count=0,
                    eligible=False, reason="Owner has not released the resource", removed=False)

    def _memory_allocation_storage(self, expected_bytes):
        # Descendant-free volatile allocations use a private directory on the
        # shared-memory mount. Unavailable or pressured memory uses normal storage.
        root = Path("/dev/shm")
        try:
            if not any(row.partition(" - ")[0].split()[4:5] == [str(root)]
                       and row.partition(" - ")[2].split()[:1] == ["tmpfs"]
                       for row in Path("/proc/self/mountinfo").read_text().splitlines()):
                return None
            from gxtxt_job_supervisor import operating_memory
            _, headroom = operating_memory()
            disk = os.statvfs(root)
            reserved = sum(
                max(row.get("expected_bytes", 0), row.get("bytes", 0))
                for (encoded,) in self.db.execute(
                    "SELECT record FROM resources WHERE json_extract(record,'$.allocation_medium')='memory'"
                    " AND json_extract(record,'$.removed')=0"
                )
                if process_identity((row := json.loads(encoded))["owner_pid"]) == row.get("owner_identity")
            )
            if expected_bytes + reserved > min(headroom // 2, disk.f_bavail * disk.f_frsize):
                return None
            storage = root / f"gxtxt-acquisition-{os.getuid()}"
            with_fd = _safe_directory(storage, True)
            try:
                if stat.S_IMODE(os.fstat(with_fd).st_mode) != 0o700:
                    return None
            finally:
                os.close(with_fd)
            return storage
        except (OSError, ValueError, ImportError):
            return None

    def allocate(self, subsystem, category="temporary", kind="directory", job_id="", session="",
                 dataset_id="", lifetime="job", retention_seconds=None, owner_pid=None, suffix="", expected_bytes=0,
                 descendant_lease=False, storage_preference="", *, _expected_owner_identity=None):
        if kind not in {"directory", "file"} or any(c not in ".-_abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789" for c in suffix):
            raise ValueError("Invalid allocation kind or suffix")
        if storage_preference not in {"", "memory_preferred"}:
            raise ValueError("Invalid Resource storage preference")
        if storage_preference and (subsystem != "acquisition_publication" or category != "temporary"
                                   or kind != "directory" or expected_bytes <= 0):
            raise ValueError("Volatile storage requires a sized temporary Acquisition workspace")
        if category in {"protected_authoritative", "unknown_legacy"}:
            raise ValueError("Authoritative/legacy resources must use observe")
        if retention_seconds is None:
            retention_seconds = self.policy()["retention_seconds"] if category == "retained_diagnostic" else 0
        # Capture a conservative boot-clock lower bound before minting the
        # unpredictable lease token. Processes already born before that bound
        # cannot inherit this allocation, even if they postdate the GUI owner.
        lease_start = None
        if descendant_lease:
            try:
                lease_start = max(0, int(time.clock_gettime(time.CLOCK_BOOTTIME) * os.sysconf('SC_CLK_TCK')) - 1)
            except (AttributeError, OSError, ValueError):
                pass  # Unsupported timing keeps the original stricter scan.
        record = self._base(subsystem, category, job_id, session, dataset_id, lifetime, retention_seconds, owner_pid)
        if _expected_owner_identity is not None:
            if (not re.fullmatch(r'[a-f0-9-]{36}:[0-9]+', _expected_owner_identity)
                    or record["owner_identity"] != _expected_owner_identity):
                raise ValueError("Original resource owner generation changed before allocation")
        if lease_start is not None:
            record['lease_start_ticks'] = lease_start
        with self._transaction():
            limit = int(self.db.execute("SELECT value FROM settings WHERE key='max_bytes'").fetchone()[0])
            if expected_bytes < 0:
                raise ValueError("Expected temporary allocation size must be nonnegative")
            if limit:
                records = (json.loads(raw) for (raw,) in self.db.execute("SELECT record FROM resources"))
                known = sum(max(r.get("bytes", 0), r.get("expected_bytes", 0))
                            for r in records if r["managed"] and not r.get("removed"))
                if known + int(expected_bytes) > limit:
                    raise ValueError("Temporary resource budget exhausted; release or inspect eligible resources")
            memory = self._memory_allocation_storage(expected_bytes) if storage_preference else None
            storage = memory if memory is not None else self.storage
            parent = _safe_directory(storage)
            try:
                if memory is not None:
                    record.update(allocation_medium="memory", storage_parent_identity=_identity(os.fstat(parent)))
                # The Job guardian may expire while the registry/storage lock
                # is pending. Reject before any filesystem birth; once born,
                # the record retains the exact observed process generation.
                if (_expected_owner_identity is not None and
                        process_identity(record["owner_pid"]) != _expected_owner_identity):
                    raise ValueError("Original resource owner generation changed before allocation")
                os.mkdir(record["id"], 0o700, dir_fd=parent)
                st = os.stat(record["id"], dir_fd=parent, follow_symlinks=False)
            finally:
                os.close(parent)
            envelope = storage / record["id"]
            path = envelope if kind == "directory" else envelope / ("data" + suffix)
            if kind == "file":
                fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
                os.close(fd)
            record.update(path=str(path), envelope=str(envelope), identity=_identity(st), managed=True,
                          kind=kind, expected_bytes=int(expected_bytes), descendant_lease=bool(descendant_lease))
            self._put(record)
        if (subsystem == 'dataset_scientific_read' and kind == 'directory' and lifetime == 'operation'
                and category == 'temporary' and record['owner_pid'] == self.caller_pid
                and record['descendant_lease'] is True
                and type(job_id) is str
                and re.fullmatch(r'scientific-read-' + str(record['owner_pid']) + r'-[0-9]+', job_id)):
            # Host-only continuation binding, returned from the actual allocation.
            # It is not a new registry field or a deletion/ownership capability.
            return dict(record, operation_binding_sha256=self._scientific_read_binding_digest(record))
        return record

    def observe(self, path, subsystem, category="protected_authoritative", job_id="", session="",
                dataset_id="", owner_pid=None, recovery_required=True, lifetime="owner", retention_seconds=0):
        """Inventory an existing owner resource without acquiring deletion rights."""
        path = os.path.abspath(os.fspath(path))
        record = self._base(subsystem, category, job_id, session, dataset_id, lifetime, retention_seconds, owner_pid)
        record.update(path=path, envelope="", identity=[], managed=False, kind="external",
                      recovery_required=bool(recovery_required), reason="External owner must release/collect this resource")
        with self._transaction():
            row = self.db.execute(
                "SELECT record FROM resources WHERE json_extract(record,'$.managed')=0"
                " AND json_extract(record,'$.path')=? AND json_extract(record,'$.subsystem')=?"
                " ORDER BY rowid LIMIT 1", (path, subsystem)).fetchone()
            if row:
                old = json.loads(row[0])
                record["id"] = old["id"]
                record["created"] = old["created"]
            self._refresh(record, True)
            self._put(record)
        return record

    def release(self, resource_id, state="verified_orphan", retention_seconds=None, *, _expected_job=None):
        try:
            return self._release_with_observation(resource_id, state, retention_seconds, _expected_job=_expected_job)
        finally:
            self._lease_witnesses = {}

    @staticmethod
    def _scientific_read_binding_digest(record):
        fields = {'id', 'subsystem', 'category', 'job_id', 'session', 'dataset_id', 'owner_pid', 'owner_identity',
                  'path', 'envelope', 'identity', 'kind', 'managed', 'descendant_lease', 'created', 'lifetime'}
        if 'lease_start_ticks' in record:
            fields.add('lease_start_ticks')
        binding = {key: record[key] for key in fields}
        if (any(type(binding[key]) is not str for key in fields - {
                'owner_pid', 'identity', 'managed', 'descendant_lease', 'created', 'lease_start_ticks'})
                or type(binding['owner_pid']) is not int or binding['owner_pid'] < 1
                or type(binding['identity']) is not list or len(binding['identity']) != 2
                or any(type(value) is not int or value < 1 for value in binding['identity'])
                or any(type(binding[key]) is not bool for key in ('managed', 'descendant_lease'))
                or type(binding['created']) is not float or not math.isfinite(binding['created'])
                or ('lease_start_ticks' in binding and (type(binding['lease_start_ticks']) is not int or binding['lease_start_ticks'] < 0))):
            raise ValueError('Invalid scientific read reservation binding types')
        return hashlib.sha256(b'gxtxt.scientific-read-operation.v1\0' + json.dumps(
            binding, sort_keys=True, separators=(',', ':'), allow_nan=False).encode()).hexdigest()

    def _scientific_read_owner_agent(self, record):
        """The bounded helper must be the original live GUI owner's real child."""
        parent = os.getppid()
        if (self.caller_pid != os.getpid() or not hasattr(self, '_existing_scope')
                or parent != record.get('owner_pid') or parent <= 1
                or process_identity(parent) in {'dead', 'unknown'}
                or process_identity(parent) != record.get('owner_identity')
                or os.stat('/proc/' + str(parent)).st_uid != os.getuid()):
            raise ValueError('Original scientific read owner-agent relationship changed')
        return True

    def _scientific_read_binding(self, resource_id, record, expected):
        """Check the original operation under the same writer transaction."""
        if (type(expected) is not str or re.fullmatch('[a-f0-9]{64}', expected) is None
                or record.get('id') != resource_id or record.get('subsystem') != 'dataset_scientific_read'
                or record.get('category') != 'temporary' or record.get('kind') != 'directory'
                or record.get('lifetime') != 'operation'
                or record.get('descendant_lease') is not True
                or re.fullmatch(r'scientific-read-' + str(record.get('owner_pid')) + r'-[0-9]+', record.get('job_id', '')) is None
                or self._scientific_read_binding_digest(record) != expected):
            raise ValueError('Original scientific read reservation binding changed')
        self._scientific_read_owner_agent(record)
        if record.get('managed') is not True or record.get('recovery_required') is not False:
            raise ValueError('Scientific read reservation remains protected')
        if record.get('removed') is True:
            if record.get('released') is not True:
                raise ValueError('Scientific read removal has no original Release')
            try:
                os.lstat(record['envelope'])
            except FileNotFoundError:
                pass
            else:
                raise ValueError('Removed scientific read reservation has a replaced envelope')
            return 'already_removed'
        if (record.get('managed') is not True or type(record.get('released')) is not bool
                or record.get('removed') is not False or record.get('recovery_required') is not False):
            raise ValueError('Scientific read reservation remains protected')
        directory = _safe_directory(record['envelope'], False)
        try:
            if _identity(os.fstat(directory)) != record['identity']:
                raise ValueError('Scientific read reservation physical identity changed')
        finally:
            os.close(directory)
        if record['released']:
            if record.get('state') in {'cache_reusable', 'retained_diagnostic'}:
                return 'owner_retained'
            if record.get('state') == 'verified_orphan':
                return 'already_released'
            raise ValueError('Released scientific read reservation has an unknown state')
        return 'release_required'

    def release_scientific_read_operation(self, resource_id, binding_sha256):
        """Private bounded-host operation; public Release semantics stay intact."""
        try:
            return self._release_with_observation(resource_id, 'verified_orphan', None,
                _expected_scientific_read=binding_sha256)
        finally:
            self._lease_cache = None
            self._lease_witnesses = {}

    def _job_temporary_binding(self, resource_id, record, expected):
        """The existing conditional recovery fence, shared with protected hold."""
        fields = {"id", "subsystem", "category", "job_id", "session", "owner_pid", "owner_identity",
                  "path", "envelope", "identity", "kind", "managed", "descendant_lease", "created", "lifetime"}
        if 'lease_start_ticks' in record:
            fields.add('lease_start_ticks')
        if (type(expected) is not dict or set(expected)!=fields or
            expected.get("id")!=resource_id or expected.get("subsystem")!="script_jobs" or
            expected.get("category")!="temporary" or expected.get("kind")!="directory" or expected.get("lifetime")!="job" or
            type(expected.get("owner_pid")) is not int or expected["owner_pid"]<1 or
            type(expected.get("identity")) is not list or len(expected["identity"])!=2 or any(type(v) is not int or v<0 for v in expected["identity"]) or
            any(type(record.get(k)) is not type(v) or record.get(k)!=v for k,v in expected.items()) or
            type(record.get("identity")) is not list or any(type(v) is not int for v in record["identity"])):
            raise ValueError("Original Job temporary resource binding changed")
        if record.get("removed") is True:
            raise _JobTemporaryDisposition('already_removed')
        if record.get("released") is True:
            raise _JobTemporaryDisposition('already_released')
        if record.get("state") in {"retained_diagnostic", "cache_reusable"}:
            raise _JobTemporaryDisposition('owner_retained')
        if record.get("managed") is not True or record.get("released") is not False or record.get("removed") is not False or record.get("recovery_required") is not False:
            raise ValueError("Original Job temporary resource remains protected")
        if type(record.get("retention_seconds")) is not int or record["retention_seconds"]<0:
            raise ValueError("Original Job temporary retention is unknown")
        directory=_safe_directory(record["envelope"],False)
        try:
            if _identity(os.fstat(directory))!=record["identity"]:
                raise ValueError("Original Job temporary physical generation changed")
        finally:os.close(directory)

    @staticmethod
    def _custody_scope_digest(scope):
        return hashlib.sha256(b'gxtxt.job-temporary-custody.scope.v1\0' +
            json.dumps(scope,sort_keys=True,separators=(',',':'),allow_nan=False).encode()).hexdigest()

    @classmethod
    def _protected_job_custody_matches(cls, record, scope, state, finished):
        """Validate a stored owner decision, never create a lifetime grant."""
        receipt=record.get('protected_job_custody')
        fields={'schema','scope_sha256','job_id','job_state','finished','reason',
                'custodian_pid','custodian_identity','custodian_source_sha256','created'}
        return (type(receipt) is dict and set(receipt)==fields and
            receipt['schema']=='gxtxt.job-temporary-protected-custody.v1' and
            receipt['scope_sha256']==cls._custody_scope_digest(scope) and
            receipt['job_id']==record['job_id']==scope['binding']['job_id'] and
            receipt['job_state']==state and state in {'COMPLETED','FAILED','CANCELLED','INTERRUPTED'} and
            type(finished) in (int,float) and math.isfinite(finished) and finished>0 and
            type(receipt['finished']) is type(finished) and receipt['finished']==finished and
            receipt['reason']=='unverifiable_lease' and
            type(receipt['custodian_pid']) is int and receipt['custodian_pid']>0 and
            type(receipt['custodian_identity']) is str and
            re.fullmatch('[0-9a-f-]{36}:[0-9]+',receipt['custodian_identity']) is not None and
            type(receipt['custodian_source_sha256']) is str and
            re.fullmatch('[0-9a-f]{64}',receipt['custodian_source_sha256']) is not None and
            type(receipt['created']) in (int,float) and math.isfinite(receipt['created']) and receipt['created']>0)

    @staticmethod
    def _completed_algebra_read(connection, root, scope, job):
        """Requalify an exact completed operand or sample admitted by the original GUI."""
        from gxtxt_job_supervisor import (_admission_binding, _admission_dict, _admission_owner,
                                          _admission_owner_session, _admission_scope_input)
        from gxtxt_script_inspection import inspect_run, _unique_algebra_fields
        from gxtxt_algebra_samples_v1 import checked_result

        tracked = job.get('_tracked_admission')
        parameters = job.get('parameters')
        if (type(tracked) is not dict or type(parameters) is not dict or set(parameters) != {'request'} or
                type(parameters['request']) is not str or not 1 <= len(parameters['request'].encode('utf-8')) <= 65536 or
                job.get('environment', {}).get('GXTXT_NATIVE_WORKSPACE_ACCESS') != 'read_only' or
                job.get('output') != {} or job.get('published_datasets') != [] or job.get('exit_code') != 0):
            raise ValueError('Algebra scratch requires its original completed read-only Job')

        request = json.loads(parameters['request'], object_pairs_hook=_unique_algebra_fields)
        if (type(request) is not dict or request.get('action') not in ('operand', 'samples') or
                any(type(value) is not str for value in request.values())):
            raise ValueError('Only a canonical operand or sample request can retain Algebra scratch')
        operand = request['action'] == 'operand'
        if operand and (set(request) != {'schema', 'action', 'request_id', 'dataset_id'} or not request['dataset_id']):
            raise ValueError('Algebra operand scratch requires its exact original Dataset request')

        binding, text, digest = _admission_binding(tracked['binding'], Path(root['root']))
        owner, owner_text, key = _admission_owner(binding['_admission_owner_scope'])
        marker = _admission_dict(binding['_admission_algebra_owner'])
        admission = connection.execute(
            "SELECT a.binding,a.binding_sha256,a.scope,a.owner_key,a.epoch,s.owner_scope,s.scope "
            "FROM job_admissions a JOIN job_admission_scopes s ON s.owner_key=a.owner_key "
            "WHERE a.submission_id=? AND a.job_id=? AND a.state='ACCEPTED'",
            (tracked['submission_id'], job['run_id'])).fetchone()
        if (admission is None or tuple(admission[:2]) != (text, digest) or
                json.loads(admission[2]) != root or admission[3] != key or
                admission[4] != tracked['authority_epoch'] or admission[5] != owner_text or
                json.loads(admission[6]) != root or _admission_scope_input(tracked['scope']) != root or
                owner['session'] != scope['session']['path'] or
                (owner['session_dev'],owner['session_ino'],owner['uid']) !=
                (scope['session']['dev'],scope['session']['ino'],scope['session']['uid']) or
                (not operand and owner['unit_context_sha256'] != request['unit_context_sha256']) or
                marker['source_sha256'] != job['source_sha256'] or
                marker['script_version'] != job.get('script_version') or
                marker['script_revision'] != str(job.get('script_revision')) or
                _admission_dict(binding['parameters']) != parameters):
            raise ValueError('Algebra read differs from its original GUI admission')
        _admission_owner_session(owner)

        inspection = inspect_run(job['session'], job['run_id'], dict(job, state='COMPLETED'))
        if inspection.get('algebra_validation') != 'verified' or inspection.get('published_datasets') != []:
            raise ValueError('Original Algebra read receipt could not be verified')
        receipt = inspection['algebra_result']
        if operand:
            # The operand intent has no Unit field. Its checked result must
            # match the Unit context captured by the original GUI owner.
            if (receipt['action'] != 'operand' or receipt['request_id'] != request['request_id'] or
                    receipt['dataset_id'] != request['dataset_id'] or
                    receipt['unit_context_sha256'] != owner['unit_context_sha256']):
                raise ValueError('Algebra operand receipt differs from its original GUI admission')
        else:
            checked_result(request, receipt, job['run_id'])

    def _original_read_retention_job(self, scope, resource_id):
        """Read the actual original journal as its live Supervisor only.

        A scope argument is a comparison value, never authorization. The
        live original root owner and its real fixed-service row must agree.
        No GUI, Script Bridge or Resource CLI endpoint calls this operation.
        """
        if (self.caller_pid!=os.getpid() or not hasattr(self,'_existing_scope') or
            type(scope) is not dict or set(scope)!={'schema','job_root','session','resource_root','registry','storage','allocation','binding','source_sha256'} or
            scope['schema']!='gxtxt.job_temporary_scope.v1' or
            self._existing_scope!={'root':scope['resource_root'],'registry':scope['registry'],'storage':scope['storage']}):
            raise ValueError('Original protected temporary authority differs')
        root=scope['job_root']
        if (type(root) is not dict or set(root)!={'root','root_dev','root_ino','database_dev','database_ino','uid'} or
            type(root['root']) is not str or os.path.abspath(root['root'])!=root['root'] or
            any(type(root[k]) is not int or root[k]<0 for k in ('root_dev','root_ino','database_dev','database_ino','uid')) or
            root['uid']!=os.getuid()):
            raise ValueError('Original protected temporary Job root differs')
        fd=_safe_directory(root['root'],False)
        try:
            current=os.fstat(fd)
            if _identity(current)!=[root['root_dev'],root['root_ino']]:
                raise ValueError('Original protected temporary Job root changed')
            def check_database_path():
                # Directory descriptors do not disturb SQLite's database locks.
                # Reopen the declared path without following links so a renamed
                # pinned directory cannot authorize a replacement at that path.
                path_fd=_safe_directory(root['root'],False)
                try:live=os.fstat(path_fd)
                finally:os.close(path_fd)
                held=os.fstat(fd)
                if (_identity(live)!=[root['root_dev'],root['root_ino']] or
                    _identity(held)!=_identity(live) or live.st_uid!=root['uid']):
                    raise ValueError('Original protected temporary Job root changed')
                # A separate database open/close drops this process's POSIX locks,
                # including the live Supervisor connection's locks. Use stat only.
                current=os.stat('jobs.sqlite',dir_fd=fd,follow_symlinks=False)
                if (not stat.S_ISREG(current.st_mode) or current.st_nlink!=1 or current.st_uid!=os.getuid() or
                    current.st_mode&0o022 or _identity(current)!=[root['database_dev'],root['database_ino']]):
                    raise ValueError('Original protected temporary Job database changed')
            check_database_path()
            owner=os.open('supervisor.json',os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK,dir_fd=fd)
            try:
                info=os.fstat(owner)
                if not stat.S_ISREG(info.st_mode) or info.st_nlink!=1 or info.st_uid!=os.getuid() or info.st_mode&0o022 or info.st_size>8192:
                    raise ValueError('Original protected temporary Supervisor record differs')
                actor=json.loads(os.read(owner,8193))
            finally:os.close(owner)
            if (type(actor) is not dict or set(actor)!={'pid','pid_start','started'} or
                type(actor['pid']) is not int or actor['pid']!=os.getpid() or
                actor['pid_start']!=process_identity(os.getpid()) or actor['pid_start'] in {'dead','unknown'}):
                raise ValueError('Only the actual original Supervisor can retain temporary custody')
            connection=sqlite3.connect((Path(root['root'])/'jobs.sqlite').as_uri()+'?mode=ro',uri=True,timeout=10)
            try:
                connection.execute('PRAGMA query_only=ON')
                row=connection.execute('SELECT state,finished,record FROM jobs WHERE id=?',(scope['binding']['job_id'],)).fetchone()
                if row is None or row[0] not in {'COMPLETED','FAILED','CANCELLED','INTERRUPTED'} or type(row[1]) not in (int,float) or not math.isfinite(row[1]) or row[1]<=0:
                    raise ValueError('Protected temporary custody requires an actual terminal Job')
                job=json.loads(row[2])
                service=job.get('service_id')
                if service=='mathematical-algebra':
                    if row[0]!='COMPLETED':
                        raise ValueError('Algebra scratch requires a completed read-only Job')
                    driver=Path(__file__).with_name('gxtxt_core_mathematical_algebra_service.py')
                elif service=='mathematical-function-read':
                    driver=Path(__file__).with_name('gxtxt_core_mathematical_function_read_service.py')
                elif service=='mathematical-function-inspect':
                    driver=Path(__file__).with_name('gxtxt_core_mathematical_function_inspect_service.py')
                else:
                    raise ValueError('Protected temporary custody requires its original read-only Job')
                if (job.get('origin')!='core_service' or job.get('reference')!='core-service:'+service or
                    job.get('source_sha256')!=hashlib.sha256(driver.read_bytes()).hexdigest() or
                    job.get('source_sha256')!=scope['source_sha256'] or job.get('temporary_resource_scope')!=scope or
                    job.get('temporary_resource')!=resource_id or job.get('run_id')!=scope['binding']['job_id'] or
                    job.get('job_root')!=root['root'] or job.get('publication_recovery')!='PASS' or
                    job.get('recovery_pending') or job.get('temporary_cleanup_pending') is not True or
                    job.get('session')!=scope['session']['path'] or job.get('session')!=scope['binding']['session'] or
                    job.get('temp_dir')!=scope['allocation']['path'] or job.get('temp_dir')!=scope['binding']['path'] or
                    scope['binding']['path']!=scope['binding']['envelope'] or scope['binding']['path']!=str(self.storage/resource_id) or
                    scope['binding']['identity']!=[scope['allocation']['dev'],scope['allocation']['ino']] or
                    job.get('worker_pid')!=scope['binding']['owner_pid'] or job.get('pid_start')!=scope['binding']['owner_identity']):
                    raise ValueError('Protected temporary custody requires its original read-only Job')
                if service=='mathematical-algebra':
                    self._completed_algebra_read(connection,root,scope,job)
            finally:connection.close()
            terminal=dict(state=row[0],finished=row[1],actor_pid=actor['pid'],actor_identity=actor['pid_start'])
            check_database_path()
            self._check_existing_scope()
            return terminal
        finally:os.close(fd)

    def _retain_job_temporary(self, resource_id, scope):
        """Preserve uncertain scratch under original owner custody, not release.

        Only original terminal maintenance calls this after its own tree drain.
        Every physical/accounting/lease field remains unchanged. A positive
        matching lease is never converted into an uncertainty decision.
        """
        before=self._original_read_retention_job(scope,resource_id)
        observed=self._get(resource_id)
        self._lease_cache=None;self._lease_witnesses={}
        try:
            self._descendant_alive(observed,observe=True)
            with self._transaction():
                record=self._get(resource_id)
                self._job_temporary_binding(resource_id,record,scope['binding'])
                owner=process_identity(record['owner_pid'])
                if owner=='unknown' or owner==record['owner_identity']:
                    raise ValueError('Original temporary owner incarnation is not proven gone')
                if record!=observed:self._lease_witnesses={}
                self._lease_cache=None
                if self._descendant_alive(record) is not None:
                    raise ValueError('Protected temporary custody requires current unverifiable lease uncertainty')
                if self._original_read_retention_job(scope,resource_id)!=before:
                    raise ValueError('Original terminal Job changed before protected custody')
                if 'protected_job_custody' in record:
                    if not self._protected_job_custody_matches(record,scope,before['state'],before['finished']):
                        raise ValueError('Original protected temporary custody record changed')
                    return record['protected_job_custody']
                receipt=dict(schema='gxtxt.job-temporary-protected-custody.v1',
                    scope_sha256=self._custody_scope_digest(scope),job_id=record['job_id'],
                    job_state=before['state'],finished=before['finished'],reason='unverifiable_lease',
                    custodian_pid=os.getpid(),custodian_identity=before['actor_identity'],
                    custodian_source_sha256=hashlib.sha256(Path(__file__).with_name('gxtxt_job_supervisor.py').read_bytes()).hexdigest(),
                    created=time.time())
                record['protected_job_custody']=receipt
                record['eligible']=False
                record['reason']='Original Job owner retains protected temporary custody; lease absence is unproven'
                self._put(record)
                if self._original_read_retention_job(scope,resource_id)!=before:
                    raise ValueError('Original terminal Job changed during protected custody')
                return receipt
        finally:self._lease_cache=None;self._lease_witnesses={}

    def _release_with_observation(self, resource_id, state, retention_seconds, *, _expected_job=None,
                                  _expected_scientific_read=None):
        if state not in {"verified_orphan", "cache_reusable", "retained_diagnostic"}:
            raise ValueError("Invalid released resource state")
        # Never call a Supervisor while holding this registry's writer lock:
        # its normal Job finalization uses the same original Resource authority.
        observed_record = self._get(resource_id)
        self._lease_cache = None
        self._lease_witnesses = {}
        if observed_record.get('descendant_lease') and not (
                _expected_scientific_read is not None and observed_record.get('released') is True):
            self._descendant_alive(observed_record, observe=True)
        with self._transaction():
            record = self._get(resource_id)
            if _expected_scientific_read is not None:
                if _expected_job is not None:
                    raise ValueError('Resource cleanup cannot combine unrelated owner scopes')
                disposition = self._scientific_read_binding(resource_id, record, _expected_scientific_read)
                if disposition != 'release_required':
                    # A lost reply must not retag an already released resource,
                    # replace an owner's retention decision or change its clock.
                    return dict(disposition=disposition, operation_binding_sha256=_expected_scientific_read,
                                resource=record)
            if record != observed_record:
                self._lease_witnesses = {}
            # Supervisor-only conditional recovery. Validate under the SAME
            # transaction before any state/retention mutation; a concurrent
            # explicit owner Release must never be retagged or cleaned up.
            if _expected_job is not None:
                self._job_temporary_binding(resource_id, record, _expected_job)
            # Rescan after observation and under this transaction. A new opaque
            # process has no witness and still prevents release.
            self._lease_cache = None
            if record.get("descendant_lease"):
                descendant = self._descendant_alive(record)
                if descendant is None:
                    raise _UnverifiableDescendantLease("Live or unverifiable child still holds this resource lease")
                if descendant is not False:
                    raise ValueError("Live or unverifiable child still holds this resource lease")
            live = process_identity(record["owner_pid"])
            owner_agent = (_expected_scientific_read is not None and self._scientific_read_owner_agent(record))
            if not owner_agent and record["owner_pid"] != self.caller_pid and (live == "unknown" or live == record["owner_identity"] and live != "dead"):
                raise ValueError("Only the live owning process can release a resource")
            if not record["managed"] or record["recovery_required"]:
                raise ValueError("External or recovery resources require their owning authority")
            record.update(released=True, state=state, last_access=time.time(), expected_bytes=0)
            if retention_seconds is not None:
                if int(retention_seconds) < 0:
                    raise ValueError("Retention cannot be negative")
                record["retention_seconds"] = int(retention_seconds)
            self._refresh(record, True)
            self._put(record)
        self._lease_witnesses = {}
        if _expected_scientific_read is not None:
            return dict(disposition='released', operation_binding_sha256=_expected_scientific_read, resource=record)
        return record

    def _observe_opaque_leases(self, record, boot, processes):
        """Only positive live original-Supervisor observations narrow unknowns.

        Old records without a host-bound observer retain the original strict
        behavior. No directory search, new daemon or command endpoint is used.
        """
        if self.db.in_transaction:
            return
        from gxtxt_job_events import resource_lease_observe
        root_fd = _safe_directory(self.root, False)
        try:
            st = os.fstat(root_fd)
            root = dict(path=str(self.root), dev=st.st_dev, ino=st.st_ino, uid=st.st_uid)
        finally:
            os.close(root_fd)
        locators = []
        # Select witnesses tied to these actual opaque generations first. Old
        # removed resources must not bury the current Supervisor in a FIFO cap.
        identities = [f'{boot}:{start}' for _, start in processes[:128]]
        marks = ','.join('?' for _ in identities)
        rows = self.db.execute("SELECT record FROM resources WHERE json_type(record,'$.lease_observer')='object' AND "
                               f"(json_extract(record,'$.lease_observer.supervisor_start') IN ({marks}) OR json_extract(record,'$.owner_identity') IN ({marks})) "
                               "ORDER BY json_extract(record,'$.created') DESC LIMIT 256", identities + identities)
        for (raw,) in rows:
            other = json.loads(raw)
            locator = other.get('lease_observer')
            if (other.get('subsystem') == 'script_jobs' and other.get('managed') is True and
                    other.get('descendant_lease') is True and other.get('job_id') and
                    type(locator) is dict and type(locator.get('supervisor_pid')) is int and
                    process_identity(locator['supervisor_pid']) == locator.get('supervisor_start') and locator not in locators):
                locators.append(locator)
        deadline = time.monotonic() + 2
        for locator in locators[:8]:
            unresolved = [dict(pid=pid, start=f'{boot}:{start}') for pid, start in processes
                          if (record['id'], pid, start) not in self._lease_witnesses]
            for offset in range(0, min(len(unresolved), 128), 8):
                if time.monotonic() >= deadline:
                    return
                batch = unresolved[offset:offset + 8]
                try:
                    rows = resource_lease_observe(locator, root, record['id'], batch)
                    if type(rows) is not list or len(rows) != len(batch):
                        continue
                    # The exact ordered response must describe these requests;
                    # a replay/partial/unrelated response grants no exclusion.
                    if any(type(row) is not dict or set(row) != {'pid', 'start', 'status'} or
                           row['pid'] != wanted['pid'] or row['start'] != wanted['start'] or
                           row['status'] not in {'matching', 'not_matching', 'unknown'}
                           for row, wanted in zip(rows, batch)):
                        continue
                    at = time.monotonic()
                    for row in rows:
                        if row['status'] != 'unknown':
                            start = int(row['start'].rsplit(':', 1)[1])
                            self._lease_witnesses[(record['id'], row['pid'], start)] = (row['status'], at)
                except (OSError, ValueError, TypeError, KeyError):
                    continue

    def _descendant_alive(self, record, observe=False):
        """Check explicitly inherited job scratch leases only after owner loss.

        The guardian sets GXTXT_RESOURCE_LEASE before spawning its runtime. This
        is an ownership capability inside the protected local job context, not a
        process-name or age heuristic. A single inventory shares one /proc scan.
        Permission uncertainty protects resources rather than declaring orphans.
        """
        if not record.get("descendant_lease"):
            return False
        try:
            boot, started = record["owner_identity"].rsplit(":", 1)
            started = int(started)
            if Path("/proc/sys/kernel/random/boot_id").read_text().strip() != boot:
                return False
            if 'lease_start_ticks' in record:
                lower = record['lease_start_ticks']
                if type(lower) is not int or lower < 0:
                    return None
                started = max(started, lower)
        except (OSError, ValueError):
            return None
        # A lease token cannot have been inherited before its original
        # lower birth bound. Older processes need no environment read. A
        # later inventory row with an earlier bound widens the snapshot.
        if self._lease_cache is None or started < self._lease_cache_start_ticks:
            entries = []
            uid = os.getuid()
            try:
                with os.scandir("/proc") as processes:
                    for process in processes:
                        if not process.name.isdigit():
                            continue
                        pid = int(process.name)
                        try:
                            if process.stat().st_uid != uid:
                                continue
                            with open(process.path + "/stat", "rb") as stream:
                                fields = stream.read().rsplit(b")", 1)[1].split(None, 20)
                            if fields[0] == b"Z":
                                continue
                            child_start = int(fields[19])
                            if child_start < started:
                                continue
                            try:
                                with open(process.path + "/environ", "rb") as stream:
                                    env = stream.read().split(b"\0")
                                entries.append((child_start, env, False, pid))
                            except PermissionError:
                                entries.append((child_start, [], True, pid))
                        except (FileNotFoundError, ProcessLookupError):
                            pass
                        except (PermissionError, ValueError, IndexError):
                            entries.append((None, [], True, pid))
            except OSError:
                return None
            self._lease_cache = entries
            self._lease_cache_start_ticks = started
        token = ("GXTXT_RESOURCE_LEASE=" + record["id"]).encode()
        root = ("GXTXT_RESOURCE_ROOT=" + str(self.root)).encode()
        if observe:
            opaque = [(entry[3], entry[0]) for entry in self._lease_cache
                      if len(entry) == 4 and entry[2] and entry[0] is not None and entry[0] >= started]
            if opaque:
                self._observe_opaque_leases(record, boot, opaque)
        uncertain = False
        for child_start, env, unknown, *identity in self._lease_cache:
            if child_start is not None and child_start < started:
                continue
            if token in env and root in env:
                return True
            if unknown and child_start is not None and identity:
                witness = self._lease_witnesses.get((record['id'], identity[0], child_start))
                if (witness and time.monotonic() - witness[1] <= 1.5 and
                        process_identity(identity[0]) == f'{boot}:{child_start}'):
                    if witness[0] == 'matching':
                        return True
                    if witness[0] == 'not_matching':
                        continue
            uncertain |= unknown
        return None if uncertain else False

    def _refresh(self, record, rescan=False):
        record["eligible"] = False
        if record["removed"]:
            return
        now = time.time()
        live = process_identity(record["owner_pid"])
        record["owner_alive"] = live == record["owner_identity"] and live not in {"dead", "unknown"}
        descendant = False
        if not record["owner_alive"] and record.get("descendant_lease"):
            descendant = self._descendant_alive(record)
            if descendant is True:
                record["owner_alive"] = True
        record["last_verified"] = now
        if not record["released"] and record["managed"]:
            if record["owner_alive"]:
                record["state"] = "active"
            elif live == "unknown" or record["owner_identity"] == "unknown" or descendant is None:
                record["state"] = "unknown_legacy"
            elif not record["recovery_required"]:
                if record["category"] in {"retained_diagnostic", "cache_reusable"}:
                    record.update(state=record["category"], released=True, last_access=now)
                else:
                    record["state"] = "verified_orphan"
        elif not record["managed"] and record["state"] == "active" and not record["owner_alive"]:
            record["state"] = "unknown_legacy"
        record["reason"] = "External resource: cleanup remains with its owner"
        if record["managed"]:
            record["reason"] = "Active owner lease or retained resource"
            if record["state"] == "verified_orphan":
                record["eligible"] = not record["recovery_required"] and (record["released"] or not record["owner_alive"])
            elif record["released"] and record["state"] in {"cache_reusable", "retained_diagnostic"}:
                # Cache retention of zero means keep indefinitely, never an
                # invitation to erase the renderer's warm cache.
                retention = record["retention_seconds"]
                record["eligible"] = retention > 0 and now >= record["last_access"] + retention
            if record["eligible"]:
                record["reason"] = "Verified released allocation; selected cleanup is permitted"
        # A durable original-owner hold is not a release or an orphan grant.
        # Preserve byte/quota rescanning below, but only a real strict Release
        # can supersede this protection. Unknown receipt versions also protect.
        if 'protected_job_custody' in record and not record['released'] and not record['removed']:
            record['eligible']=False
            record['reason']='Original Job owner retains protected temporary custody; lease absence is unproven'
        if rescan:
            try:
                target = record["envelope"] if record["managed"] else record["path"]
                st = os.lstat(target)
                if record["managed"] and _identity(st) != record["identity"]:
                    raise ValueError("Allocation directory identity changed")
                if stat.S_ISLNK(st.st_mode):
                    raise ValueError("Linked resource is protected")
                if stat.S_ISDIR(st.st_mode):
                    fd = _safe_directory(target)
                    try:
                        record["bytes"], record["count"] = _scan_fd(fd, st.st_dev, [0])
                    finally:
                        os.close(fd)
                elif stat.S_ISREG(st.st_mode):
                    record["bytes"], record["count"] = st.st_size, 1
                else:
                    raise ValueError("Special filesystem resource")
                record["scan_error"] = ""
            except FileNotFoundError:
                record.update(bytes=0, count=0, scan_error="Resource is absent", eligible=False)
            except (OSError, ValueError) as exc:
                record.update(scan_error=str(exc), eligible=False)
            record["last_scan"] = now
        if record.get("scan_error"):
            record["eligible"] = False
            record["reason"] = record["scan_error"]

    def inventory(self, rescan=False):
        self._lease_cache = None
        with self._transaction():
            records = [json.loads(row[0]) for row in self.db.execute("SELECT record FROM resources")]
            summary = dict(bytes=0, count=0, resources=0, reclaimable_bytes=0, categories={}, subsystems={})
            for record in records:
                self._refresh(record, rescan)
                self._put(record)
            # Owner observations can overlap (for example protected publication
            # directory and its active writer). Count the actual storage union;
            # descendants subtract from their nearest recorded ancestor only.
            active = [r for r in records if not r["removed"]]
            unique = {}
            for record in sorted(active, key=lambda r: (not r["managed"], r["created"])):
                path = os.path.normpath(record["path"])
                record["accounted_bytes"] = record["bytes"] if path not in unique else 0
                record["accounted_count"] = record["count"] if path not in unique else 0
                if path not in unique:
                    unique[path] = record
            for path, record in unique.items():
                ancestors = [p for p in unique if path.startswith(p + os.sep)]
                if ancestors:
                    parent = unique[max(ancestors, key=len)]
                    parent["accounted_bytes"] = max(0, parent["accounted_bytes"] - record["bytes"])
                    parent["accounted_count"] = max(0, parent["accounted_count"] - record["count"])
            for record in records:
                if record["removed"]:
                    continue
                summary["bytes"] += record["accounted_bytes"]
                summary["count"] += record["accounted_count"]
                summary["resources"] += 1
                if record["eligible"]:
                    summary["reclaimable_bytes"] += record["accounted_bytes"]
                for key, name in (("categories", record["state"]), ("subsystems", record["subsystem"])):
                    item = summary[key].setdefault(name, dict(resources=0, bytes=0))
                    item["resources"] += 1
                    item["bytes"] += record["accounted_bytes"]
            return dict(resources=[r for r in records if not r["removed"]], summary=summary,
                        root=str(self.root), storage_root=str(self.storage), scanned=bool(rescan))

    def reconcile(self):
        return self.inventory(rescan=True)

    def _cleanup_one(self, resource_id, record, *, orphan_only=False):
        """Caller holds the Resource transaction and has selected this allocation."""
        self._lease_cache = None
        self._refresh(record, True)
        if orphan_only and (record["state"] != "verified_orphan" or record["owner_alive"]):
            return dict(id=resource_id, result="refused", reason=record["reason"])
        result = "already_removed" if record["removed"] else "refused"
        size = record["bytes"]
        if record["eligible"]:
            try:
                storage = self.storage
                if record.get("allocation_medium") == "memory":
                    storage = Path("/dev/shm") / f"gxtxt-acquisition-{os.getuid()}"
                    if record["envelope"] != str(storage / resource_id):
                        raise ValueError("Volatile Resource allocation location changed")
                parent = _safe_directory(storage)
                try:
                    if record.get("allocation_medium") == "memory" and _identity(os.fstat(parent)) != record.get("storage_parent_identity"):
                        raise ValueError("Volatile Resource allocation parent changed")
                    fd = os.open(resource_id, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=parent)
                    try:
                        st = os.fstat(fd)
                        if _identity(st) != record["identity"]:
                            raise ValueError("Allocation changed before cleanup")
                        _scan_fd(fd, st.st_dev, [0])
                        _remove_contents(fd, st.st_dev)
                    finally:
                        os.close(fd)
                    if _identity(os.stat(resource_id, dir_fd=parent, follow_symlinks=False)) != record["identity"]:
                        raise ValueError("Allocation changed before directory cleanup")
                    os.rmdir(resource_id, dir_fd=parent)
                finally:
                    os.close(parent)
                record.update(removed=True, bytes=0, count=0, eligible=False)
                result = "removed"
            except (OSError, ValueError) as exc:
                record["reason"] = str(exc)
                result = "refused: " + str(exc)
        self._put(record)
        self.db.execute("INSERT INTO audit VALUES (?,?,?,?,?,?)", (time.time(), resource_id, record["state"], record["path"], size, result))
        return dict(id=resource_id, path=record["path"], bytes=size, result=result, reason=record["reason"])

    def cleanup(self, ids):
        with self._transaction():
            return [self._cleanup_one(resource_id, self._get(resource_id)) for resource_id in ids]

    def retire_acquisition(self, resource_id):
        record = self._get(resource_id)
        if (record.get("subsystem") not in {"acquisition_publication", "acquisition_request"}
                or record.get("category") != "temporary" or not record.get("managed")):
            raise ValueError("Expected a managed Acquisition workspace")
        # Keep the original durable Release before any cleanup. The same
        # invocation can then use the existing inode and owner checks.
        if not record.get("released") and not record.get("removed"):
            self.release(resource_id)
        return self.cleanup([resource_id])[0]

    def _collect_preview_bridge_buffers(self, job_id, identities):
        """Collect only proven orphaned buffers from one drained native Preview Job."""
        if not hasattr(self, "_existing_scope") or not job_id:
            raise ValueError("Original Preview Resource authority is required")
        predicate = "json_extract(record,'$.subsystem')='script_bridge' AND json_extract(record,'$.removed')=0"
        results = []
        with self._transaction():
            self.db.execute("CREATE INDEX IF NOT EXISTS preview_bridge_by_job ON resources("
                            "json_extract(record,'$.job_id')) WHERE " + predicate)
            rows = self.db.execute("SELECT id,record FROM resources WHERE " + predicate
                                   + " AND json_extract(record,'$.job_id')=? ORDER BY id", (job_id,)).fetchall()
            for resource_id, encoded in rows:
                record = json.loads(encoded)
                owner = record.get("owner_identity")
                envelope = str(self.storage / resource_id)
                if (not re.fullmatch(r"resource-[0-9a-f]{32}", resource_id)
                        or record.get("id") != resource_id or record.get("job_id") != job_id
                        or record.get("producer") != "script_bridge"
                        or record.get("kind") != "directory" or record.get("lifetime") != "job"
                        or record.get("category") != "temporary" or record.get("managed") is not True
                        or record.get("recovery_required") is not False or record.get("descendant_lease") is not False
                        or record.get("released") is not False or "protected_job_custody" in record
                        or record.get("session") != "" or record.get("dataset_id") != ""
                        or record.get("path") != envelope or record.get("envelope") != envelope
                        or type(record.get("owner_pid")) is not int or not isinstance(owner, str)
                        or not re.fullmatch(r"[0-9a-f-]{36}:[0-9]+", owner)
                        or identities.get(str(record["owner_pid"])) != owner):
                    results.append(dict(id=resource_id, result="protected", reason="Original SDK allocation ownership or disposition differs"))
                    continue
                results.append(self._cleanup_one(resource_id, record, orphan_only=True))
        return results


def _tcl_word(value):
    text = str(value)
    if not text:
        return "{}"
    return "".join({" ": "\\ ", "\t": "\\t", "\n": "\\n", "\r": "\\r", "\\": "\\\\"}.get(c, "\\" + c if c in "{}[]$;\"" else c) for c in text)


def tcl_value(value):
    if isinstance(value, dict):
        return " ".join(_tcl_word(k) + " " + _tcl_word(tcl_value(v)) for k, v in value.items())
    if isinstance(value, (tuple, list)):
        return " ".join(_tcl_word(tcl_value(v)) for v in value)
    if isinstance(value, bool):
        return "1" if value else "0"
    return "" if value is None else str(value)


def _graphics_cache_entry(name, fd):
    """Admit only ordinary owned Native3D cache files in an opened owner directory."""
    if not re.fullmatch(r"[0-9a-f]{64}\.gx3d[ms]", name):
        return None
    try:
        record = os.stat(name, dir_fd=fd, follow_symlinks=False)
        if (not stat.S_ISREG(record.st_mode) or record.st_uid != os.getuid()
                or stat.S_IMODE(record.st_mode) != 0o600 or record.st_nlink != 1):
            return None
        layout = (136, 32, b"GX3DMCH1") if name.endswith(".gx3dm") else (88, 16, b"GX3DSCH1")
        header_size, size_offset, magic = layout
        flags = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_NOATIME
        with os.fdopen(os.open(name, flags, dir_fd=fd), "rb", buffering=0) as stream:
            if os.fstat(stream.fileno()) != record:
                return None
            header = stream.read(header_size)
        if (len(header) != header_size or header[:8] != magic
                or header[8:16] != b"\x01\0\0\0\x01\0\0\0"
                or int.from_bytes(header[size_offset:size_offset+8], "little") != record.st_size-header_size):
            return None
        return record
    except OSError as error:
        if error.errno in {errno.ENOENT, errno.ELOOP, errno.EACCES}:
            return None
        raise


def graphics_cache_maintain(cache_root, action="inspect", max_bytes=0, retention_seconds=2592000):
    """Manage quiet-time expiry and quota for the Native3D derived cache owner."""
    import fcntl

    path = Path(cache_root)
    if (action not in {"inspect", "prune", "clear"} or not path.is_absolute()
            or ".." in path.parts or min(max_bytes, retention_seconds) < 0):
        raise ValueError("Invalid graphics cache maintenance request")
    result = dict(entries=0, bytes=0, removed_entries=0, removed_bytes=0, busy=0)
    if not hasattr(os, "O_NOATIME"):
        return result
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
    with contextlib.ExitStack() as opened:
        directory = os.open("/", flags)
        opened.callback(os.close, directory)
        for part in (*path.parts[1:], "gx3de_viewer", "derived"):
            try:
                directory = os.open(part, flags, dir_fd=directory)
            except FileNotFoundError:
                return result
            opened.callback(os.close, directory)
        locations = [directory]
        try:
            repeats = os.open("repeats", flags, dir_fd=directory)
        except OSError as error:
            if error.errno not in {errno.ENOENT, errno.ELOOP, errno.ENOTDIR}:
                raise
        else:
            opened.callback(os.close, repeats)
            locations.append(repeats)
        entries = []
        for fd in locations:
            custody = os.fstat(fd)
            if custody.st_uid != os.getuid() or custody.st_mode & 0o002:
                continue
            with os.scandir(fd) as listing:
                for item in listing:
                    metadata = _graphics_cache_entry(item.name, fd)
                    if metadata is not None:
                        last_used = max(metadata.st_atime_ns, metadata.st_mtime_ns)
                        entries.append((last_used, fd, item.name, metadata))
                        result["bytes"] += metadata.st_size
        result["entries"] = len(entries)
        if action == "inspect":
            return result
        cutoff = time.time_ns()-retention_seconds*1_000_000_000
        for last_used, fd, name, metadata in sorted(entries):
            expired = retention_seconds and last_used <= cutoff
            if action != "clear" and not expired and not (max_bytes and result["bytes"] > max_bytes):
                break
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                result["busy"] += 1
                continue
            try:
                # A reader or writer may have used or replaced the entry
                # during the scan. Verify the same exact object under lease.
                live = os.stat(name, dir_fd=fd, follow_symlinks=False)
                if (live != metadata or live.st_atime_ns != metadata.st_atime_ns
                        or live.st_mtime_ns != metadata.st_mtime_ns or live.st_ctime_ns != metadata.st_ctime_ns):
                    result["busy"] += 1
                    continue
                os.unlink(name, dir_fd=fd)
            except FileNotFoundError:
                pass
            else:
                result["removed_entries"] += 1
                result["removed_bytes"] += metadata.st_size
            finally:
                fcntl.flock(fd, fcntl.LOCK_UN)
            result["entries"] -= 1
            result["bytes"] -= metadata.st_size
        return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root")
    parser.add_argument("--storage-root")
    parser.add_argument("--caller-pid", type=int)
    parser.add_argument("--tcl", action="store_true")
    parser.add_argument("operation", choices=["allocate", "observe", "release", "inspect", "inventory", "reconcile", "cleanup", "retire_acquisition", "policy", "graphics_cache"])
    parser.add_argument("arguments", nargs="*")
    args = parser.parse_args()
    if args.operation != "cleanup" and any(key.startswith("_") for key in args.arguments[::2]):
        raise ValueError("Private Resource arguments are unavailable on this interface")
    values = {}
    if args.operation != "cleanup":
        if len(args.arguments) % 2:
            raise ValueError("Arguments must be key/value pairs")
        values = dict(zip(args.arguments[::2], args.arguments[1::2]))
    if args.operation == "graphics_cache":
        if set(values) != {"cache_root", "action", "max_bytes", "retention_seconds"}:
            raise ValueError("Invalid graphics cache parameters")
        result = graphics_cache_maintain(values["cache_root"], values["action"],
                                        int(values["max_bytes"]), int(values["retention_seconds"]))
        print(tcl_value(result) if args.tcl else json.dumps(result, sort_keys=True))
        return
    manager = ResourceManager(args.root, args.storage_root, args.caller_pid)
    try:
        # Dataset accounting often immediately precedes the first acquisition.
        # Let both reuse the WAL rather than checkpointing, unlinking and
        # recreating it between the two FULL commits.
        subsystem = values.get("subsystem")
        protected_dataset_observation = (args.operation == "observe" and subsystem == "dataset_publication"
                                         and values.get("category") == "protected_authoritative")
        if (args.operation == "retire_acquisition" or protected_dataset_observation
                or args.operation == "allocate" and subsystem in {"acquisition_publication", "acquisition_request"}):
            with contextlib.suppress(AttributeError, sqlite3.Error):
                manager.db.setconfig(sqlite3.SQLITE_DBCONFIG_NO_CKPT_ON_CLOSE, True)
        if args.operation == "cleanup":
            result = manager.cleanup(args.arguments)
        else:
            for key in {"owner_pid", "retention_seconds", "expected_bytes", "max_bytes"} & values.keys():
                values[key] = int(values[key])
            for key in {"rescan", "recovery_required", "descendant_lease"} & values.keys():
                values[key] = values[key].lower() in {"1", "true", "yes"}
            result = getattr(manager, args.operation)(**values)
        print(tcl_value(result) if args.tcl else json.dumps(result, sort_keys=True))
    finally:
        manager.close()


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, sqlite3.Error) as exc:
        print(str(exc), file=sys.stderr)
        sys.exit(1)
