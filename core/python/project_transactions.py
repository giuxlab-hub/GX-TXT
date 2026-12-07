# SPDX-License-Identifier: GPL-3.0-or-later
"""Host Project/Session organization transaction recovery, never scientific serialization."""
import sys,os,json,hashlib,base64,stat,uuid,fcntl
import tempfile
from contextlib import contextmanager
from pathlib import Path
from session_portable_transfer_v1 import TOKEN, check_replacement, lifecycle_lock, lifecycle_path, replacement_owner

def syncdir(p):
 if os.name!='nt':
  f=os.open(p,os.O_RDONLY)
  try:os.fsync(f)
  finally:os.close(f)
def atomic(path,data,mode=None):
 path.parent.mkdir(parents=True,exist_ok=True);tmp=path.with_name(path.name+'.txn-'+str(os.getpid()))
 with tmp.open('wb') as f:
  if mode is not None:os.fchmod(f.fileno(),mode)
  f.write(data);f.flush();os.fsync(f.fileno())
 os.replace(tmp,path);syncdir(path.parent)
def envelope(d):
 raw=json.dumps(d,sort_keys=True).encode();return json.dumps(dict(data=d,sha256=hashlib.sha256(raw).hexdigest()),sort_keys=True).encode()
def load(path):
 e=json.loads(path.read_text());d=e['data']
 if e['sha256']!=hashlib.sha256(json.dumps(d,sort_keys=True).encode()).hexdigest():raise ValueError('Project journal integrity mismatch')
 return d
def alive(pid):
 try:os.kill(pid,0);return True
 except ProcessLookupError:return False
 except PermissionError:return True

def directory_identity(path):
 st=path.lstat()
 if not stat.S_ISDIR(st.st_mode) or path.is_symlink():raise RuntimeError('Organization directory identity is unavailable: '+str(path))
 return [st.st_dev,st.st_ino]
def gate_location(gate,record):
 original=Path(gate['session']);candidates=[original]
 for source,target in record.get('moves',[]):
  try:relative=original.relative_to(Path(source))
  except ValueError:continue
  candidates.append(Path(target)/relative)
 for session in candidates:
  try:
   if directory_identity(session)!=gate['session_identity']:continue
   root=session/'metadata'/'.dataset_transactions'
   if directory_identity(root)!=gate['root_identity']:continue
   return root/gate['name']
  except OSError:continue
 raise RuntimeError('Organization participant Session is unavailable or replaced; restore its original volume before recovery')
def gate_bytes(gate):
 return json.dumps({key:gate[key] for key in ('schema','session','journal','owner','token')},sort_keys=True).encode()
def gate_create(gate,record):
 path=gate_location(gate,record)
 fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,'wb') as stream:stream.write(gate_bytes(gate));stream.flush();os.fsync(stream.fileno())
 syncdir(path.parent)
def gates_check(record,required):
 for gate in record.get('dataset_gates',[]):
  path=gate_location(gate,record)
  if not path.exists():
   if required:raise RuntimeError('Organization participant gate is missing; recovery cannot overwrite a newer Session')
   continue
  st=path.lstat()
  if not stat.S_ISREG(st.st_mode) or st.st_nlink!=1 or st.st_size>8192 or path.read_bytes()!=gate_bytes(gate):
   raise RuntimeError('Organization participant gate changed; explicit recovery is required')
def phase(path,record,value):
 updated=dict(record,phase=value);atomic(path,envelope(updated));return updated
def cleanup(path,record):
 gates_check(record,False)
 for gate in record.get('dataset_gates',[]):
  marker=gate_location(gate,record)
  marker.unlink(missing_ok=True);syncdir(marker.parent)
 path.unlink(missing_ok=True);syncdir(path.parent)
def process_start(owner):
    try:
        fields = Path(f"/proc/{owner}/stat").read_text().rsplit(")", 1)[1].split()
        boot = Path("/proc/sys/kernel/random/boot_id").read_text().strip()
        return boot + ":" + fields[19]
    except (OSError, IndexError):
        return None


def update_directory_identity(path):
    try:
        return directory_identity(path)
    except FileNotFoundError:
        return None


def move_directory(source, target):
    os.replace(source, target)
    syncdir(source.parent)
    if target.parent != source.parent:
        syncdir(target.parent)


def begin_update(journal, owner, destination, staging, recovery):
    destination, staging, recovery = map(Path, (destination, staging, recovery))
    if (not all(path.is_absolute() and path.resolve() == path
                for path in (destination, staging, recovery))
            or staging.parent != destination.parent
            or not staging.name.startswith(".gxtxt-update-stage-")
            or recovery.parent != destination.parent / ".gxtxt-updated-sessions"):
        raise ValueError("Session update requires private sibling staging and recovery paths")
    old_id = update_directory_identity(destination)
    new_id = update_directory_identity(staging)
    if (old_id is None or new_id is None or old_id[0] != new_id[0]
            or old_id == new_id or update_directory_identity(recovery) is not None):
        raise ValueError("Session update directories do not have distinct exact identities")
    if update_directory_identity(recovery.parent)[0] != old_id[0]:
        raise ValueError("Session update recovery must share the destination filesystem")
    birth = process_start(owner)
    if birth is None:
        raise ValueError("Project Session update requires a verified local process owner")
    record = dict(kind="session_update_v1", phase="staged", token=uuid.uuid4().hex,
                  owner=owner, owner_start=birth, destination=str(destination),
                  staging=str(staging), recovery=str(recovery), old_id=old_id, new_id=new_id)
    fd, temporary = tempfile.mkstemp(prefix=".gxtxt-project-journal-", dir=journal.parent)
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(envelope(record))
            stream.flush()
            os.fsync(stream.fileno())
        # O_EXCL equivalence without publishing a short/empty journal on crash.
        os.link(temporary, journal)
        syncdir(journal.parent)
    finally:
        Path(temporary).unlink(missing_ok=True)


def reserve_replacement(destination, record):
    marker = lifecycle_path(destination, ".replacement")
    fd, temporary = tempfile.mkstemp(prefix=".gxtxt-replacement-", dir=marker.parent)
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(record["token"].encode("ascii"))
            stream.flush()
            os.fsync(stream.fileno())
        os.link(temporary, marker)
        syncdir(marker.parent)
    finally:
        Path(temporary).unlink(missing_ok=True)


def finish_update(journal, destination, token):
    marker = lifecycle_path(destination, ".replacement")
    if check_replacement(destination, token):
        marker.unlink()
        syncdir(marker.parent)
    journal.unlink()
    syncdir(journal.parent)


def restore_update(journal, record, owner_finished=False):
    destination, staging, recovery = (Path(record[key]) for key in ("destination", "staging", "recovery"))
    original, replacement = record["old_id"], record["new_id"]
    token = record.get("token")
    if token is not None and (not isinstance(token, str) or not TOKEN.fullmatch(token)
                              or record.get("phase") not in ("staged", "moving", "committed", "rolled_back")):
        raise ValueError("Unknown Session update reservation or phase. Preserve the Project journal.")
    if token and record.get("phase") in ("staged", "committed", "rolled_back"):
        # This transaction either made no moves or recorded its durable outcome.
        # A foreign marker can belong to a later update after ours released it.
        if replacement_owner(destination) == token:
            with lifecycle_lock(destination, exclusive=True, recovery_token=token):
                finish_update(journal, destination, token)
        else:
            journal.unlink()
            syncdir(journal.parent)
        return
    if not token and tuple(map(update_directory_identity, (destination, staging, recovery))) == (original, replacement, None):
        # The legacy operation did not exchange its directory identities.
        journal.unlink()
        syncdir(journal.parent)
        return
    if not token:
        raise RuntimeError("An interrupted historical Session update has no peer-write reservation. Preserve both versions and the original Project journal for manual recovery.")
    with lifecycle_lock(destination, exclusive=True, recovery_token=token):
        if not check_replacement(destination, token):
            raise RuntimeError("Session replacement witness is missing. Preserve the journal and both Session versions for recovery.")
        live_id, stage_id, backup_id = map(update_directory_identity, (destination, staging, recovery))
        if (live_id, stage_id, backup_id) == (replacement, None, original):
            move_directory(destination, staging)
            live_id, stage_id = None, replacement
        if (live_id, stage_id, backup_id) == (None, replacement, original):
            move_directory(recovery, destination)
        elif (live_id, stage_id, backup_id) != (original, replacement, None):
            raise RuntimeError("Session update paths require manual recovery; preserving the journal")
        phase(journal, record, "rolled_back")
        finish_update(journal, destination, token)


def swap_update(journal, owner, destination, prepare):
    with project_action_lock(journal):
        return _swap_update_locked(journal, owner, destination, prepare)


def _swap_update_locked(journal, owner, destination, prepare):
    record = load(journal)
    if (record.get("kind") != "session_update_v1" or record["owner"] != owner
            or record["owner_start"] != process_start(owner) or Path(record["destination"]) != destination):
        raise ValueError("Session update owner and preimage do not match the Project journal")
    if record.get("phase") != "staged" or not TOKEN.fullmatch(record.get("token", "")):
        raise ValueError("Session update has no current staging reservation. Recover the original Project transaction.")
    staging, recovery = (Path(record[key]) for key in ("staging", "recovery"))
    if (update_directory_identity(destination) != record["old_id"] or update_directory_identity(staging) != record["new_id"]
            or update_directory_identity(recovery) is not None):
        raise ValueError("Session update paths changed before commit")
    prepare(staging)
    if (update_directory_identity(destination) != record["old_id"] or update_directory_identity(staging) != record["new_id"]
            or update_directory_identity(recovery) is not None):
        raise ValueError("Session update paths changed while verifying the staged Session")
    reserve_replacement(destination, record)
    record = phase(journal, record, "moving")
    move_directory(destination, recovery)
    move_directory(staging, destination)
    phase(journal, record, "committed")
    try:
        finish_update(journal, destination, record["token"])
    except OSError as exc:
        return recovery, "Session update committed. Project cleanup is pending: " + str(exc)
    return recovery, None



def legacy_checkpoint(path,record):
 # Old journals carry undo bytes but no shared participant gate or saved file
 # identity. They cannot distinguish an interrupted write from a later peer
 # Save. Retire one only when its complete preimage is still present; never
 # apply historical undo speculatively to a changed Session.
 if 'dataset_gates' in record:return False
 files=record.get('files',{})
 holders=[]
 def refuse(reason):
  raise RuntimeError('Legacy Project recovery refused; no participant data or journal was changed. '+reason+
   '\nJournal: '+str(path)+
   '\nPreserve this journal and the current Session. Review the listed participants against a verified pre-transaction backup in the original operational profile. '+
   'Arrange explicit recovery review before restoring any file; do not remove the journal or retry an older automatic undo against a newer saved Session.')
 try:
  info=path.lstat()
  if (not stat.S_ISREG(info.st_mode) or info.st_nlink!=1 or info.st_uid!=os.getuid()
      or stat.S_IMODE(info.st_mode)&0o077 or load(path)!=record):
   refuse('The original private transaction journal ownership or integrity is not verified.')
  if (set(record)!={'owner','files','moves'} or type(record['owner']) is not int
      or record['owner']<=0 or not isinstance(files,dict) or record['moves']):
   refuse('The legacy transaction has no provable stationary preimage; its shape or recorded moves require explicit recovery review.')
  sessions=sorted({str(Path(name).parent.parent) for name in files
                   if Path(name).name=='manifest.ini' and Path(name).parent.name=='metadata'})
  # Shared-read construction never creates state or runs Dataset recovery.
  # It refuses pending journals and active writers instead of changing them.
  from dataset_authority import Authority
  try:
   for session in sessions:holders.append(Authority(session,shared_read=True))
  except (OSError,ValueError) as error:
   refuse('The existing Session read fence is unavailable: '+str(error))
  changed=[]
  for name,content in files.items():
   participant=Path(name)
   if not participant.is_absolute() or str(participant.resolve())!=name:
    changed.append(name+' (path continuity unavailable)');continue
   if content is None:
    if participant.exists() or participant.is_symlink():changed.append(name+' (originally absent)')
    continue
   try:
    original=base64.b64decode(content,validate=True)
    fd=os.open(participant,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)
    with os.fdopen(fd,'rb') as stream:
     first=os.fstat(stream.fileno())
     if (not stat.S_ISREG(first.st_mode) or first.st_nlink!=1 or first.st_uid!=os.getuid()
         or first.st_size!=len(original)):
      changed.append(name+' (preimage or ownership differs)');continue
     same=stream.read()==original
     final=os.fstat(stream.fileno());named=participant.lstat()
    identity=lambda value:(value.st_dev,value.st_ino,value.st_size,value.st_mtime_ns,value.st_ctime_ns)
    if not same or identity(first)!=identity(final) or identity(final)!=identity(named):
     changed.append(name+' (changed after original transaction)')
   except (OSError,ValueError,TypeError):changed.append(name+' (preimage or file unavailable)')
  if changed:refuse('Unverified participants: '+', '.join(changed[:8])+(' ...' if len(changed)>8 else ''))
  try:
   for holder in holders:holder.confirm_clean_read()
  except (OSError,ValueError) as error:refuse('The Session read fence changed during verification: '+str(error))
  if load(path)!=record:refuse('The original journal changed while its preimages were checked.')
  cleanup(path,record)
  return True
 finally:
  for holder in reversed(holders):os.close(holder.lock)

def restore(path,d,owner_finished=False):
 if d.get('kind')=='session_update_v1':
  restore_update(path,d,owner_finished);return
 if legacy_checkpoint(path,d):return
 if d.get('phase') in ('committed','rolled_back','preparing'):
  cleanup(path,d);return
 gates_check(d,True)
 for source,target in reversed(d['moves']):
  a,b=Path(source),Path(target)
  if b.exists():
   if a.exists():raise RuntimeError('Both original and recovery Session paths exist; inspect transaction '+str(path))
   os.replace(b,a);syncdir(a.parent)
 for p,content in d['files'].items():
  p=Path(p)
  if content is None:
   if p.exists():p.unlink();syncdir(p.parent)
  else:
   before=base64.b64decode(content)
   mode=d.get('file_modes',{}).get(str(p))
   if p.is_file() and p.read_bytes()==before and (mode is None or stat.S_IMODE(p.stat().st_mode)==mode):continue
   atomic(p,before,mode)
 # A later opener must never repeat the old undo after the shared gates drop.
 d=phase(path,d,'rolled_back')
 cleanup(path,d)
def _main(action,p,owner,args):
 p.parent.mkdir(parents=True,exist_ok=True)
 if action=='recover':
  if not p.exists():return 'healthy'
  d=load(p)
  if d.get('phase') in ('committed','rolled_back'):
   restore(p,d);return 'finished organization transaction cleanup'
  if alive(d['owner']) and ('owner_start' not in d or d['owner_start']==process_start(d['owner'])):return 'active transaction; read-only startup'
  restore(p,d);return 'recovered interrupted organization transaction'
 if action=='begin-update':
  begin_update(p,owner,*args);return 'started Session update'
 if action=='begin':
  files=[];moves=[];sessions=[];i=0
  while i<len(args):
   if args[i]=='--dataset-gate':sessions.append(args[i+1]);i+=2
   elif args[i]=='--move':
    pairs=args[i+1:];assert len(pairs)%2==0
    moves=[(str(Path(a).resolve()),str(Path(b).resolve())) for a,b in zip(pairs[::2],pairs[1::2])];break
   else:files.append(args[i]);i+=1
  # Exclusive journal creation is the organization writer lock.
  f=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600)
  try:
   gates=[]
   for value in sorted(set(sessions)):
    session=Path(value).resolve(strict=True);root=session/'metadata'/'.dataset_transactions';token=uuid.uuid4().hex
    gates.append(dict(schema='gxtxt.project_dataset_gate.v1',session=str(session),journal=str(p.resolve()),owner=owner,
     token=token,name='project-gate-'+token+'.json',session_identity=directory_identity(session),root_identity=directory_identity(root)))
   preimages={};modes={}
   for name in files:
    target=Path(name).resolve()
    try:
     with target.open('rb') as stream:
      modes[str(target)]=stat.S_IMODE(os.fstat(stream.fileno()).st_mode)
      preimages[str(target)]=base64.b64encode(stream.read()).decode()
    except FileNotFoundError:preimages[str(target)]=None
   d=dict(owner=owner,files=preimages,file_modes=modes,moves=moves,phase='preparing',dataset_gates=gates)
   with os.fdopen(f,'wb') as stream:stream.write(envelope(d));stream.flush();os.fsync(stream.fileno())
   syncdir(p.parent)
   for gate in gates:gate_create(gate,d)
   d=phase(p,d,'pending')
  except BaseException:
   # No Tcl mutation is authorized until begin returns. Retain uncertain gates.
   if p.exists():
    try:
     d=load(p);d=phase(p,d,'rolled_back');cleanup(p,d)
    except Exception:pass
   raise
  return 'started'
 d=load(p)
 if d['owner']!=owner or ('owner_start' in d and d['owner_start']!=process_start(owner)):raise RuntimeError('Project transaction belongs to another process')
 if action=='outcome':return d.get('phase','pending')
 if action=='rollback':
  committed=d.get('phase')=='committed'
  restore(p,d,True);return 'committed' if committed else 'rolled back'
 if action=='commit' and d.get('kind')!='session_update_v1':
  if d.get('phase')=='rolled_back':raise RuntimeError('Organization transaction has already rolled back')
  gates_check(d,True)
  d=phase(p,d,'committed')
  try:cleanup(p,d)
  except Exception as error:return 'committed; recovery cleanup pending: '+str(error)
  return 'committed'
 raise RuntimeError('Unknown organization transaction operation')
@contextmanager
def project_action_lock(journal):
 # The fixed journal is the whole-transaction reservation. A separate stable
 # inode serializes each helper action, including dead-owner recovery and
 # terminal cleanup, so an old finalizer cannot unlink a replacement journal.
 journal.parent.mkdir(parents=True,exist_ok=True)
 lock_path=journal.with_name(journal.name+'.lock')
 fd=os.open(lock_path,os.O_CREAT|os.O_RDWR|os.O_NOFOLLOW,0o600)
 try:
  fcntl.flock(fd,fcntl.LOCK_EX)
  held=os.fstat(fd);named=lock_path.lstat()
  if not stat.S_ISREG(held.st_mode) or held.st_nlink!=1 or (held.st_dev,held.st_ino)!=(named.st_dev,named.st_ino):
   raise RuntimeError('Organization action lock identity changed; retry after restoring the original profile')
  yield
 finally:os.close(fd)

def main():
 action, journal, owner = sys.argv[1:4]
 path = Path(journal)
 with project_action_lock(path):
  return _main(action, path, int(owner), sys.argv[4:])


def manifest_replacement_file(path):
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or info.st_uid != os.getuid():
        raise ValueError('The existing Session Manifest or Project registry is not an owned regular file')
    return (info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns,
            stat.S_IMODE(info.st_mode))


def manifest_lease_reply(status, value):
    print(status + '\t' + base64.b64encode(value.encode()).decode('ascii'), flush=True)


def manifest_replace_commands(holder, journal, owner):
    from dataset_authority import publication_mount

    manifest = holder.session / 'metadata' / 'manifest.ini'
    registry = journal.with_name('projects.ini')
    try:
        # The Session lease is already held by this helper. The original
        # Profile action lock protects the Tcl association check and the
        # single-file replacement from a concurrent Project transaction.
        with project_action_lock(journal):
            try:
                before = [manifest_replacement_file(path) for path in (manifest, registry)]
                if publication_mount(holder.root) != publication_mount(manifest.parent):
                    before = None
            except (OSError, ValueError):
                before = None
            if before is None or os.path.lexists(journal):
                manifest_lease_reply('OK', 'fallback')
            else:
                scope = directory_identity(holder.session), holder.clean_read_identity()
                manifest_lease_reply('OK', 'ready')
                action = sys.stdin.readline(32).rstrip('\n')
                if action in ('QUIT', ''):
                    print('OK', flush=True)
                    return
                if action != 'replace' or os.getppid() != owner:
                    raise ValueError('Invalid Session Manifest replacement action or owner')
                line = sys.stdin.readline()
                if not line.endswith('\n'):
                    raise ValueError('The proposed Session Manifest was incomplete')
                data = base64.b64decode(line[:-1], validate=True)
                # The existing Dataset opener discards private txn directories
                # without a journal when their exclusive writer has exited.
                with tempfile.TemporaryDirectory(prefix='txn-', dir=holder.root) as scratch:
                    temporary = Path(scratch) / 'manifest.ini'
                    with temporary.open('xb') as stream:
                        os.fchmod(stream.fileno(), before[0][-1])
                        stream.write(data)
                        stream.flush()
                        os.fsync(stream.fileno())
                    check_replacement(holder.session)
                    if (os.path.lexists(journal) or
                            (directory_identity(holder.session), holder.clean_read_identity()) != scope or
                            [manifest_replacement_file(path) for path in (manifest, registry)] != before):
                        raise ValueError('The Session Manifest or Project association changed during acquisition')
                    os.replace(temporary, manifest)
                    syncdir(manifest.parent)
                manifest_lease_reply('OK', 'committed')
    except Exception as error:
        manifest_lease_reply('ERROR', str(error))
    if sys.stdin.readline(32).rstrip('\n') == 'QUIT':
        print('OK', flush=True)


def manifest_transaction_commands(holder, journal):
    # The parent Tcl interpreter remains the Project journal owner.
    owner = os.getppid()
    manifest = holder.session / 'metadata' / 'manifest.ini'
    registry = journal.with_name('projects.ini')
    command = sys.stdin.readline(32).rstrip('\n')
    if command == 'prepare-replace':
        manifest_replace_commands(holder, journal, owner)
        return
    for action, args in (
        ('begin', [str(manifest), str(registry), '--dataset-gate', str(holder.session)]),
        ('commit', []),
    ):
        if command in ('QUIT', ''):
            print('OK', flush=True)
            return
        try:
            if command != action or os.getppid() != owner:
                raise ValueError('Invalid Session Manifest transaction action or owner')
            with project_action_lock(journal):
                result = _main(action, journal, owner, args)
        except Exception as error:
            manifest_lease_reply('ERROR', str(error))
            break
        manifest_lease_reply('OK', result)
        if action == 'begin':
            command = sys.stdin.readline(32).rstrip('\n')
    # The original caller can use its existing outcome/rollback actions if
    # the commit fails. Keep the Dataset lease held until the caller closes.
    if sys.stdin.readline(32).rstrip('\n') == 'QUIT':
        print('OK', flush=True)


def dataset_lease(sessions,drain_readers=False,manifest_journal=None):
 # One original authority process holds all participants. No Registry load or
 # process-per-Session fanout is introduced in ordinary Project navigation.
 from dataset_authority import Authority,ProjectRecoveryRequired,ProjectReadDrainTimeout
 if drain_readers and len(set(sessions))!=1:
  raise ValueError('Project reader drain requires exactly one Session')
 holders=[]
 try:
  try:
   for session in sorted(set(sessions)):
    holder=Authority(session,try_write=True,drain_readers=drain_readers);holders.append(holder)
    if holder.staging_pending:raise ValueError('Dataset publication recovery is pending')
  except ProjectRecoveryRequired:
   print('RECOVERY_REQUIRED',flush=True);return
  except ProjectReadDrainTimeout:
   print('READ_DRAIN_TIMEOUT',flush=True);return
  except BlockingIOError:
   print('UNAVAILABLE',flush=True);return
  except Exception as error:
   print('ERROR\t'+base64.b64encode(str(error).encode()).decode(),flush=True);return
  print('OK',flush=True)
  if manifest_journal is not None:
   manifest_transaction_commands(holders[0], manifest_journal)
   return
  for line in sys.stdin:
   if line.strip()!='QUIT':raise ValueError('Organization lease accepts only QUIT')
   print('OK',flush=True);break
 finally:
  for holder in reversed(holders):
   try:holder.end(False)
   finally:os.close(holder.lock)

if __name__=='__main__':
 try:
  if sys.argv[1:2]==['--dataset-lease']:
   args=sys.argv[2:];drain=args[:1]==['--drain-readers']
   dataset_lease(args[1:] if drain else args,drain_readers=drain)
  elif sys.argv[1:2]==['--project-manifest-lease'] and len(sys.argv)==4:
   dataset_lease([sys.argv[3]],drain_readers=True,manifest_journal=Path(sys.argv[2]))
  else:print(main())
 except Exception as e:print('Project transaction error: '+str(e),file=sys.stderr);sys.exit(1)
