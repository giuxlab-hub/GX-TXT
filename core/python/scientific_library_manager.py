#!/usr/bin/env python3
"""Generic CORE registry and managed lifecycle for scientific libraries."""
# SPDX-License-Identifier: GPL-3.0-or-later
from __future__ import annotations

import base64
import configparser
import contextlib
import datetime as dt
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile
import zipfile

if os.name == "nt":
    import msvcrt
else:
    import fcntl


FRAMEWORK = Path(__file__).resolve().parents[2]
SAFE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]*$")
VERSION = re.compile(r"^[0-9]+(?:\.[0-9]+){1,3}$")
PACKAGE_FILES = {"library.ini", "SHA256SUMS.txt", "payload/library.gxsrl"}
# A protected process owns at most one library grant. No host/global store of
# plaintext credentials, daemon, or import of optional cryptography on old paths.
_CREDENTIAL_CONTEXT = None


def fail(message):
    raise ValueError(message)


def safe_id(value):
    if not SAFE.fullmatch(value) or value in (".", ".."):
        fail(f"invalid scientific library identifier: {value!r}")
    return value


def managed_root():
    configured = os.environ.get("GXTXT_SCIENTIFIC_LIBRARY_ROOT")
    if configured:
        return Path(configured).expanduser().resolve()
    data = os.environ.get("XDG_DATA_HOME") or str(Path.home() / ".local" / "share")
    return Path(data).resolve() / "gxtxt_pipeline" / "scientific_libraries"


def now():
    return dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def load_registry(root):
    return registry_snapshot(root)[0]


def registry_snapshot(root):
    path = root / "registry.json"
    if not path.is_file():
        return {"schema": 1, "libraries": {}}, digest(b'')
    raw=path.read_bytes()
    value = json.loads(raw.decode('utf-8'))
    if value.get("schema") != 1 or not isinstance(value.get("libraries"), dict):
        fail("scientific library registry schema is invalid")
    return value, digest(raw)


def save_registry(root, value):
    root.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=".registry-", suffix=".json", dir=root)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            json.dump(value, stream, ensure_ascii=False, sort_keys=True, indent=2)
            stream.write("\n")
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, root / "registry.json")
    finally:
        Path(temporary).unlink(missing_ok=True)


@contextlib.contextmanager
def locked(root):
    root.mkdir(parents=True, exist_ok=True)
    with (root / ".registry.lock").open("a+b") as stream:
        if os.name == "nt":
            # msvcrt locks a byte range at the current file position. Keep a
            # permanent byte so concurrent installers serialize on Windows.
            stream.seek(0, os.SEEK_END)
            if stream.tell() == 0:
                stream.write(b"\0")
                stream.flush()
            stream.seek(0)
            msvcrt.locking(stream.fileno(), msvcrt.LK_LOCK, 1)
            try:
                yield
            finally:
                stream.seek(0)
                msvcrt.locking(stream.fileno(), msvcrt.LK_UNLCK, 1)
        else:
            fcntl.flock(stream, fcntl.LOCK_EX)
            try:
                yield
            finally:
                fcntl.flock(stream, fcntl.LOCK_UN)


def provider_descriptors():
    # The Tcl host supplies its loaded module catalog, which includes installed
    # provider plugins. An explicit empty catalog means no providers are loaded.
    supplied = os.environ.get("GXTXT_LIBRARY_PROVIDER_DESCRIPTORS")
    if supplied is not None:
        return sorted(Path(item) for item in supplied.split(os.pathsep) if item)
    # Retain direct helper invocation for legacy CLI consumers.
    return sorted((FRAMEWORK / "plugins" / "modules").glob("*/module.ini"))


def providers(descriptors=None):
    found = {}
    for descriptor_path in provider_descriptors() if descriptors is None else descriptors:
        parser = configparser.ConfigParser(interpolation=None, strict=False)
        parser.read(descriptor_path, encoding="utf-8")
        if not parser.has_section("library_type_provider"):
            continue
        module_id = parser.get("meta", "id", fallback="")
        if module_id != descriptor_path.parent.name:
            fail(f"library provider module ID mismatch: {descriptor_path}")
        library_type = safe_id(parser.get("library_type_provider", "library_type"))
        entrypoint = parser.get("library_type_provider", "entrypoint")
        relative = Path(entrypoint)
        if relative.is_absolute() or ".." in relative.parts or relative.suffix != ".py":
            fail(f"unsafe scientific library provider entrypoint: {entrypoint}")
        source = descriptor_path.parent / relative
        if not source.is_file():
            fail(f"scientific library provider entrypoint is missing: {source}")
        if library_type in found:
            fail(f"multiple scientific library providers registered for {library_type}")
        spec = importlib.util.spec_from_file_location(f"gxtxt_library_provider_{len(found)}", source)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        if module.LIBRARY_TYPE != library_type:
            fail(f"provider implementation type mismatch: {module_id}")
        viewer_module = parser.get("library_type_provider", "entry_viewer_module", fallback="").strip()
        viewer_id = parser.get("library_type_provider", "entry_viewer_id", fallback="").strip()
        library_viewer_module = parser.get("library_type_provider", "library_viewer_module", fallback="").strip()
        library_viewer_id = parser.get("library_type_provider", "library_viewer_id", fallback="").strip()
        if bool(viewer_module) != bool(viewer_id):
            fail(f"scientific library provider {module_id} must declare both entry viewer fields")
        if bool(library_viewer_module) != bool(library_viewer_id):
            fail(f"scientific library provider {module_id} must declare both library viewer fields")
        if viewer_module:
            safe_id(viewer_module)
            safe_id(viewer_id)
        if library_viewer_module:
            safe_id(library_viewer_module)
            safe_id(library_viewer_id)
        included_libraries = {}
        if parser.has_section("included_libraries"):
            included_libraries = dict(parser.items("included_libraries"))
            for identity, filename in included_libraries.items():
                safe_id(identity)
                if Path(filename).name != filename or not filename.endswith(".zip"):
                    fail(f"Invalid included Library filename for {identity}")
        found[library_type] = {"library_type": library_type, "provider_id": module_id,
                               "provider_version": parser.get("meta", "version"),
                               "module": module,
                               "registration_schema": getattr(module, "REGISTRATION_SCHEMA", {}),
                               "descriptor": descriptor_path,
                               "included_library_id": parser.get("library_type_provider", "included_library_id", fallback=""),
                               "included_package": parser.get("library_type_provider", "included_package", fallback=""),
                               "included_previous_package": parser.get("library_type_provider", "included_previous_package", fallback=""),
                               "included_libraries": included_libraries,
                               "entry_viewer_module": viewer_module,
                               "entry_viewer_id": viewer_id,
                               "library_viewer_module": library_viewer_module,
                               "library_viewer_id": library_viewer_id}
    return found


def read_package(path, size_limit=None):
    package_path = Path(path).resolve()
    if not package_path.is_file():
        fail(f"scientific library package is missing: {package_path}")
    archive_bytes = None
    source = package_path
    if size_limit is not None:
        # Keep the bounded package snapshot through validation and installation.
        with package_path.open("rb") as stream:
            archive_bytes = stream.read(size_limit + 1)
        if len(archive_bytes) > size_limit:
            fail("scientific library package exceeds the supported size")
        source = io.BytesIO(archive_bytes)
    with zipfile.ZipFile(source) as archive:
        infos = archive.infolist()
        names = [item.filename for item in infos]
        if len(names) != len(PACKAGE_FILES) or set(names) != PACKAGE_FILES:
            fail("scientific library package has missing, extra or unsafe paths")
        for item in infos:
            if item.is_dir() or (item.external_attr >> 16) & 0o170000 == 0o120000:
                fail("scientific library package contains a link or directory")
            if item.file_size > (size_limit or 500_000_000):
                fail("scientific library package payload exceeds the supported limit")
        descriptor = archive.read("library.ini")
        checksums = archive.read("SHA256SUMS.txt").decode("utf-8")
        payload = archive.read("payload/library.gxsrl")
    if checksums.strip() != f"{digest(payload)}  payload/library.gxsrl":
        fail("scientific library package checksum mismatch")
    parser = configparser.ConfigParser(interpolation=None, strict=True)
    parser.read_file(io.StringIO(descriptor.decode("utf-8")))
    if not parser.has_section("library"):
        fail("scientific library package manifest is missing [library]")
    manifest = dict(parser.items("library"))
    required = ("library_id", "library_type", "version", "provider_id", "format_version",
                "display_name", "description", "license", "origin")
    for key in required:
        if not manifest.get(key):
            fail(f"scientific library package manifest is missing {key}")
    for key in ("library_id", "library_type", "provider_id"):
        safe_id(manifest[key])
    if not VERSION.fullmatch(manifest["version"]):
        fail("scientific library package version is invalid")
    manifest["package_sha256"] = digest(archive_bytes if archive_bytes is not None else package_path.read_bytes())
    manifest["payload_sha256"] = digest(payload)
    return manifest, payload, archive_bytes


def storage_path(root, record):
    reference = Path(record["storage_ref"])
    if reference.is_absolute() or ".." in reference.parts:
        fail("scientific library registry storage reference is unsafe")
    path = (root / reference).resolve()
    if not path.is_relative_to(root.resolve()):
        fail("scientific library registry storage escaped managed root")
    return path


def public_info(record):
    info = {key: value for key, value in record.items()
            if key not in ("storage_ref", "package_ref", "entry_ids", "entry_destinations")}
    if record.get("entry_destinations"):
        info["entry_count"] -= len(record["entry_destinations"])
    if record.get("state") == "installed" and record.get("storage_ref"):
        info["managed_storage_location"] = str(storage_path(managed_root(), record))
    # Historic schema-1 records remain valid without a registry migration.
    info.setdefault("mode", "managed")
    info.setdefault("availability", "available" if record.get("state") == "installed" else "unavailable")
    info.setdefault("rights", "")
    info.setdefault("read_only", "1")
    info.setdefault("authentication_required", "0")
    info.setdefault("authentication_status", "not_required")
    info["provider_config"] = json.dumps(record.get("provider_config", {}), sort_keys=True)
    return info


def require_managed(record, operation):
    if record.get("mode", "managed") != "managed":
        fail(f"{operation} is available only for managed libraries")
    return record


CAPABILITY_NAMES = (
    'list_entries', 'entry_info', 'search_entries', 'read_entry', 'add_entry',
    'remove_entry', 'export_entry', 'verify', 'mutable', 'read_only', 'remote',
    'external', 'offline_available', 'authentication_required', 'library_viewer',
    'entry_viewer',
)


def provider_capabilities(provider, record=None):
    """Additive Step-2 declaration, preserving legacy managed-provider hooks.

    Status hooks describe known state; discovery does not probe a remote server
    or infer protocol, authentication, scientific meaning or permission.
    """
    if record is not None:
        _credential_require(record, provider)
    module = provider['module']
    declared = getattr(module, 'LIBRARY_CAPABILITIES', {})
    if not isinstance(declared, dict):
        fail('provider LIBRARY_CAPABILITIES must be a dictionary')
    modes = declared.get('modes', ('managed',))
    if not isinstance(modes, (list, tuple)) or not modes or set(modes)-{'managed', 'external', 'remote'}:
        fail('provider capability modes must be managed/external/remote')
    extras = declared.get('extra_actions', {})
    if not isinstance(extras, dict) or len(extras)>32:
        fail('provider extra_actions must be a dictionary with at most 32 actions')
    unknown = set(declared)-set(CAPABILITY_NAMES)-{'modes', 'extra_actions'}
    if unknown:
        fail('unknown provider capability: '+', '.join(sorted(unknown)))
    out = dict(capability_schema='gxtxt.library_capabilities.v1',
               library_type=provider['library_type'], provider_id=provider['provider_id'],
               provider_version=provider['provider_version'], supported_modes=' '.join(modes),
               script_exposure='intentional_subset; technical capabilities do not grant Script Bridge operations')
    out['declaration_source']='provider_declaration' if declared else 'legacy_managed_contract'
    defaults = dict(list_entries=True, verify=callable(getattr(module, 'validate', None)),
                    read_only=True, offline_available=True,
                    library_viewer=bool(provider['library_viewer_module']),
                    entry_viewer=bool(provider['entry_viewer_module']),
                    external='external' in modes, remote='remote' in modes)
    for name in CAPABILITY_NAMES:
        value=declared.get(name, defaults.get(name, False))
        if type(value) is not bool:
            fail('provider capability '+name+' must be boolean')
        out['capability.'+name]=int(value)
    for action, spec in extras.items():
        safe_id(action)
        if action in {'open', 'entry_open', 'verify', 'install', 'update', 'remove', 'unregister', 'inspect', 'refresh'}:
            fail('provider extra action shadows a CORE library action')
        if not isinstance(spec, dict) or set(spec)-{'label', 'modes', 'requires_available', 'requires_authentication'}:
            fail('invalid provider extra action declaration')
        action_modes=spec.get('modes', modes)
        if not isinstance(action_modes, (list, tuple)) or not action_modes or set(action_modes)-set(modes):
            fail('extra action modes must be a subset of provider modes')
        label=spec.get('label', action)
        if not isinstance(label, str) or not 1<=len(label)<=160 or '\n' in label:
            fail('extra action label must be a bounded single line')
        out['extra.'+action+'.label']=label
        out['extra.'+action+'.modes']=' '.join(action_modes)
        for field in ('requires_available', 'requires_authentication'):
            value=spec.get(field, True)
            if type(value) is not bool:fail('extra action conditions must be boolean')
            out['extra.'+action+'.'+field]=int(value)
    out['extra_actions']=' '.join(extras)
    schema=provider['registration_schema']
    if not isinstance(schema,dict):fail('Provider registration schema must be a dictionary')
    for mode in ('external','remote'):
        specification=schema.get(mode,{})
        if not isinstance(specification,dict):fail('Provider registration mode schema must be a dictionary')
        for kind in ('required','optional'):
            fields=specification.get(kind,())
            if not isinstance(fields,(list,tuple)) or len(fields)>32 or any(not isinstance(name,str) or not SAFE.fullmatch(name) for name in fields):fail('Provider registration field schema is invalid')
            out[f'registration.{mode}.{kind}']=' '.join(fields)
    if record is None:
        return out
    info=public_info(record)
    status={key:info[key] for key in ('availability', 'read_only', 'authentication_required', 'authentication_status', 'entry_count') if key in info}
    if declared.get('authentication_required',False):
        status.update(authentication_required='1', authentication_status='unknown')
    # Step1 external/remote entry_count/auth defaults are registration metadata,
    # not a live provider observation. Report the distinction explicitly.
    out['status_source']='registration_metadata_not_probed'
    if record.get('mode', 'managed')!='managed':
        status['entry_count']='unknown'
        status.update(authentication_required=str(int(declared['authentication_required'])) if 'authentication_required' in declared else 'unknown', authentication_status='unknown')
    status_hook=getattr(module, 'library_status', None)
    if status_hook is not None:
        if not callable(status_hook):fail('library_status must be callable')
        observed=_credential_status_call(provider, record, status_hook)
        if not isinstance(observed, dict) or set(observed)-{'availability', 'read_only', 'authentication_required', 'authentication_status', 'entry_count', 'reason'}:
            fail('library_status returned an invalid normalized status')
        status.update(observed);out['status_source']='provider_status'
    if status['availability'] not in {'available', 'unavailable', 'unknown', 'temporarily_unavailable'}:
        fail('invalid normalized library availability')
    for key in ('read_only', 'authentication_required'):
        if type(status[key]) is bool:status[key]=int(status[key])
        if str(status[key]) not in {'0','1','unknown'}:fail('invalid normalized '+key)
    if str(record.get('read_only','1'))=='1':status['read_only']='1'
    if status.get('entry_count','unknown')!='unknown' and (not str(status['entry_count']).isdigit()):
        fail('invalid normalized entry count')
    for key, value in status.items():out['status.'+key]=str(value)
    mode=info['mode'];supported=mode in modes
    out['mode']=mode;out['registry_state']=record.get('state','unknown')
    available=supported and status['availability']=='available'
    auth_ready=str(status['authentication_required'])=='0' or status['authentication_status'] in {'not_required', 'unlocked', 'authenticated'}
    active=record.get('state')=='installed'
    ready=active and available and auth_ready
    can_library=bool(out['capability.library_viewer']) and bool(provider['library_viewer_module'])
    can_entry=bool(out['capability.entry_viewer']) and bool(provider['entry_viewer_module'])
    actions=dict(inspect=active, refresh=True, update=active and mode=='managed',
                 remove=active and mode=='managed', unregister=active and mode in {'external','remote'},
                 verify=ready and mode=='managed' and bool(out['capability.verify']),
                 list_entries=ready and mode=='managed' and bool(out['capability.list_entries']),
                 open=ready and (can_library or (can_entry and mode=='managed' and int(record.get('entry_count',0))>0)),
                 entry_open=ready and (can_entry or can_library) and mode=='managed')
    reason=('Library was removed' if not active else 'Provider does not support this storage mode' if not supported else
            'Library availability is '+str(status['availability']) if not available else
            'Authentication state is '+str(status['authentication_status']) if not auth_ready else '')
    for action, enabled in actions.items():
        out['action.'+action]=int(enabled)
        out['reason.'+action]='' if enabled else reason or 'Capability or owned hook is unavailable'
    for action, spec in extras.items():
        enabled=active and supported and mode in spec.get('modes', modes) and callable(getattr(module, 'library_action', None))
        if spec.get('requires_available', True):enabled=enabled and available
        if spec.get('requires_authentication', True):enabled=enabled and auth_ready
        out['action.'+action]=int(enabled)
        out['reason.'+action]='' if enabled else reason or 'Provider action is not available in this mode'
    return out


def library_capabilities(library_id):
    registry, fingerprint=registry_snapshot(managed_root())
    record=registry['libraries'].get(safe_id(library_id))
    if not record:fail('unknown scientific library '+library_id)
    if _credential_bound(record) and _CREDENTIAL_CONTEXT is None:
        _credential_error('credentials_locked')
    if _CREDENTIAL_CONTEXT is not None and _CREDENTIAL_CONTEXT.secret:
        _CREDENTIAL_CONTEXT.require_record(record)
    try:
        provider=select_provider(record['library_type'], record['provider_id'])
    except ValueError as exc:
        if _CREDENTIAL_CONTEXT is not None:
            # Discovery/import diagnostics are not a protected result channel.
            _credential_error('provider_unavailable')
        # Inspection of an actual registered resource remains possible when its
        # provider was uninstalled. A retained tombstone is still inactive:
        # provider absence must not revive its inspection/unregistration actions.
        mode=record.get('mode', 'managed')
        active=record.get('state')=='installed'
        unregister=active and mode in {'external','remote'}
        return dict(library_id=library_id, registry_sha256=fingerprint, capability_schema='gxtxt.library_capabilities.v1',
                    provider_id=record['provider_id'], mode=mode, registry_state=record.get('state','unknown'),
                    **{'status.availability':'unavailable', 'status.reason':str(exc),
                    'status_source':'provider_unavailable', 'action.inspect':int(active), 'action.refresh':1,
                    'action.unregister':int(unregister), 'reason.inspect':'' if active else 'Library was removed',
                    'reason.refresh':'', 'reason.unregister':'' if unregister else
                    ('Library was removed' if not active else 'Unregister is available only for external or remote libraries'),
                    'extra_actions':''})
    return dict(provider_capabilities(provider, record), library_id=library_id, registry_sha256=fingerprint)


def library_extra_action(library_id, action, parameters):
    record=require_installed(load_registry(managed_root()), library_id)
    provider=select_provider(record['library_type'], record['provider_id'])
    caps=provider_capabilities(provider, record)
    if action not in caps['extra_actions'].split() or not caps.get('action.'+action):
        fail(caps.get('reason.'+action, 'Unsupported library action'))
    if len(parameters)>32 or any(not SAFE.fullmatch(key) or len(value)>4096 for key,value in parameters.items()):
        fail('Provider action parameters exceed the normalized bounds')
    result=provider['module'].library_action(dict(record), action, parameters, FRAMEWORK)
    if not isinstance(result, dict) or len(result)>128 or any(not isinstance(key,str) or not isinstance(value,(str,int,float,bool)) for key,value in result.items()):
        fail('Provider action must return a bounded scalar information record')
    if len(json.dumps(result))>131072:fail('Provider action information exceeds 128 KiB')
    return dict(result, library_id=library_id, action=action, provider_id=provider['provider_id'])


def library_catalog_page(mode, query, offset, limit, library_type=''):
    if mode not in {'all','managed','external','remote'} or not 0<=offset or not 1<=limit<=200 or len(query)>1024:
        fail('Library catalog requires mode, bounded filter and offset/limit (1-200)')
    if library_type and library_type not in providers():
        fail('Unknown scientific library type '+library_type)
    registry, fingerprint=registry_snapshot(managed_root())
    rows=[];needle=query.casefold().strip()
    for identifier, record in sorted(registry['libraries'].items()):
        if record.get('state')!='installed' or (mode!='all' and record.get('mode','managed')!=mode):continue
        # Filter before slicing: a type selector must not hide matches on later pages.
        if library_type and record.get('library_type')!=library_type:continue
        searchable=' '.join(str(record.get(key,'')) for key in ('library_id','display_name','library_type','origin','provider_id'))
        if needle and needle not in searchable.casefold():continue
        rows.append(record)
    out=dict(schema='gxtxt.library_catalog_page.v1',registry_sha256=fingerprint,
             total=len(rows),offset=offset,limit=limit,mode=mode,query=query,library_type=library_type)
    selected=rows[offset:offset+limit];out['count']=len(selected)
    for index, record in enumerate(selected):
        info=public_info(record)
        if len(json.dumps(info))>131072:fail('Library public record exceeds the 128 KiB catalog inspection bound')
        for key,value in info.items():out[f'row.{index}.{key}']=value
    return out


def register(fields):
    allowed = {"library_id", "library_type", "display_name", "mode", "version",
               "origin", "license", "rights", "read_only", "availability", "description"}
    unknown = set(fields) - allowed - {key for key in fields if key.startswith("config.")}
    if unknown:
        fail(f"unknown library registration fields: {', '.join(sorted(unknown))}")
    library_id = safe_id(fields.get("library_id", ""))
    library_type = safe_id(fields.get("library_type", ""))
    mode = fields.get("mode")
    if mode not in ("external", "remote"):
        fail("registerLibrary requires mode external or remote")
    if not fields.get("display_name"):
        fail("library registration requires display_name")
    provider = select_provider(library_type)
    configuration = {}
    for key, value in fields.items():
        if not key.startswith("config."):
            continue
        name = safe_id(key[7:])
        if re.search(r"secret|password|token|api[_-]?key|credential", name, re.I):
            fail("secrets are not allowed in provider registration configuration")
        configuration[name] = value
    schema = provider["registration_schema"]
    if not isinstance(schema, dict):
        fail("provider registration schema must be a dictionary")
    mode_schema = schema.get(mode, {})
    if not isinstance(mode_schema, dict):
        fail("provider registration mode schema must be a dictionary")
    required = set(mode_schema.get("required", ()))
    optional = set(mode_schema.get("optional", ()))
    if any(not SAFE.fullmatch(key) for key in required | optional):
        fail("provider registration schema contains an invalid field")
    if required - set(configuration):
        fail(f"provider registration requires: {', '.join(sorted(required - set(configuration)))}")
    if mode_schema and set(configuration) - required - optional:
        fail("provider registration contains undeclared configuration fields")
    validate = getattr(provider["module"], "validate_registration", None)
    if validate is not None:
        validate(mode, configuration)
    root = managed_root()
    with locked(root):
        registry = load_registry(root)
        previous = registry["libraries"].get(library_id)
        if previous:
            same_remote_source = (mode == previous.get("mode") == "remote"
                                  and library_type == previous.get("library_type")
                                  and provider["provider_id"] == previous.get("provider_id")
                                  and configuration == previous.get("provider_config"))
            if previous.get("state") != "removed" or not same_remote_source:
                fail(f"scientific library ID {library_id} already has a registry record")
            # Reactivate the same source without redirecting saved references or
            # losing its credential binding. Availability is checked on access.
            record = dict(previous, state="installed", availability="unknown",
                          provider_version=provider["provider_version"], updated_at=now())
            record.pop("removed_at", None)
            registry["libraries"][library_id] = record
            save_registry(root, registry)
            return public_info(record)
        record = {"library_id": library_id, "library_type": library_type,
                  "display_name": fields["display_name"], "mode": mode,
                  "provider_id": provider["provider_id"],
                  "provider_version": provider["provider_version"],
                  "version": fields.get("version", ""), "state": "installed",
                  "availability": fields.get("availability", "unknown"),
                  "origin": fields.get("origin", ""), "license": fields.get("license", ""),
                  "rights": fields.get("rights", ""), "description": fields.get("description", ""),
                  "read_only": fields.get("read_only", "1"),
                  "authentication_required": "0", "authentication_status": "not_required",
                  "provider_config": configuration, "entry_count": 0,
                  "installed_at": now(), "updated_at": now()}
        if record["read_only"] not in ("0", "1"):
            fail("read_only must be 0 or 1")
        registry["libraries"][library_id] = record
        save_registry(root, registry)
    return public_info(record)


def unregister(library_id):
    root = managed_root()
    with locked(root):
        registry = load_registry(root)
        record = require_installed(registry, library_id)
        if record.get("mode", "managed") == "managed":
            fail("managed libraries use removeLibrary")
        tombstone = dict(record, state="removed", availability="unavailable", removed_at=now())
        registry["libraries"][library_id] = tombstone
        save_registry(root, registry)
    return public_info(tombstone)


def require_installed(registry, library_id):
    safe_id(library_id)
    record = registry["libraries"].get(library_id)
    if not record:
        fail(f"scientific library {library_id} is not installed")
    if record["state"] != "installed":
        fail(f"scientific library {library_id} was removed; saved references are stale")
    return record


def select_provider(library_type, provider_id=None):
    provider = providers().get(library_type)
    if not provider:
        fail(f"no Library Type Provider is installed for {library_type}")
    if provider_id and provider["provider_id"] != provider_id:
        fail(f"scientific library requires provider {provider_id}, but {provider['provider_id']} is installed")
    return provider


def install_or_update(command, package_path, expected_id=None, expected_version=None, *,
                      expected_type=None, size_limit=None, bundled_revision=None):
    root = managed_root()
    manifest, payload, archive_bytes = read_package(package_path, size_limit)
    if expected_type is not None and manifest["library_type"] != expected_type:
        fail(f"Choose a package of type {expected_type}")
    provider = select_provider(manifest["library_type"], manifest["provider_id"])
    library_id = manifest["library_id"]
    if expected_id is not None and library_id != safe_id(expected_id):
        fail(f"scientific library update package ID {library_id} does not match {expected_id}")
    with locked(root):
        registry = load_registry(root)
        previous = registry["libraries"].get(library_id)
        if bundled_revision is not None:
            package_sha, payload_sha = bundled_revision
            if (not previous or previous["state"]!="installed" or previous.get("entry_destinations")
                    or previous.get("package_sha256")!=package_sha
                    or digest(storage_path(root,previous).read_bytes())!=payload_sha):
                fail("The installed Library differs from the original bundled release")
        if expected_version is not None and (previous or {}).get('version', '') != expected_version:
            fail('Destination Library version changed; review selection again')
        if previous and previous.get("state") == "archived":
            fail(f"Library {library_id} is an archived reference identity")
        if command == "install" and previous and previous["state"] == "installed":
            fail(f"scientific library {library_id} is already installed")
        if command == "update":
            previous = require_managed(require_installed(registry, library_id), "updateLibrary")
            if previous["library_type"] != manifest["library_type"] or previous["provider_id"] != manifest["provider_id"]:
                fail("scientific library update changes its provider or library type")
            old_version = tuple(int(v) for v in previous["version"].split("."))
            new_version = tuple(int(v) for v in manifest["version"].split("."))
            if new_version <= old_version:
                fail("scientific library update version must increase")
        with tempfile.TemporaryDirectory(prefix=".install-", dir=root) as temporary:
            staged = Path(temporary) / "library.gxsrl"
            staged.write_bytes(payload)
            domain = provider["module"].validate(staged, manifest, FRAMEWORK)
            entry_ids = domain.get("entry_ids")
            if not isinstance(entry_ids, list) or not entry_ids:
                fail("Library Type Provider returned no stable entries")
            if command == "update" and not set(previous["entry_ids"]).issubset(entry_ids):
                fail("scientific library update removes stable entry IDs")
            version_root = root / "payloads" / library_id / manifest["version"]
            if version_root.exists():
                fail("managed scientific library version already exists")
            version_root.mkdir(parents=True)
            target = version_root / "library.gxsrl"
            package_copy = version_root / "package.zip"
            try:
                os.replace(staged, target)
                if archive_bytes is None:
                    shutil.copyfile(package_path, package_copy)
                else:
                    package_copy.write_bytes(archive_bytes)
                record = {
                    "library_id": library_id, "library_type": manifest["library_type"],
                    "version": manifest["version"], "provider_id": provider["provider_id"],
                    "provider_version": provider["provider_version"], "state": "installed",
                    "mode": "managed", "availability": "available", "read_only": "1",
                    "rights": "", "authentication_required": "0",
                    "authentication_status": "not_required", "provider_config": {},
                    "origin": manifest["origin"], "display_name": manifest["display_name"],
                    "description": manifest["description"], "license": manifest["license"],
                    "format_version": manifest["format_version"],
                    "package_sha256": manifest["package_sha256"],
                    "payload_sha256": manifest["payload_sha256"],
                    "installed_at": previous.get("installed_at", now()) if previous else now(),
                    "updated_at": now(), "storage_ref": str(target.relative_to(root)),
                    "package_ref": str(package_copy.relative_to(root)),
                    "entry_count": len(entry_ids), "entry_ids": entry_ids,
                }
                if previous and previous.get("entry_destinations"):
                    record["entry_destinations"] = previous["entry_destinations"]
                old_target = storage_path(root, previous) if previous and previous["state"] == "installed" else None
                provider["module"].activate(target, old_target, library_id)
                registry["libraries"][library_id] = record
                try:
                    save_registry(root, registry)
                except Exception:
                    provider["module"].rollback_activate(old_target, library_id)
                    raise
            except Exception:
                shutil.rmtree(version_root, ignore_errors=True)
                raise
        return public_info(record)


def archive_consolidated_libraries(sources, destination, duplicates):
    """Retire verified registrations together while retaining original packages."""
    root = managed_root()
    with locked(root):
        registry = load_registry(root)
        records = registry["libraries"]
        expected = {**sources, **duplicates, destination["library_id"]: destination}
        if any(records.get(identity) != record for identity, record in expected.items()):
            fail("Library registrations changed during consolidation")
        for identity in sources:
            records[identity] = dict(records[identity], state="archived",
                                     merged_into=destination["library_id"], archived_at=now())
        for identity in duplicates:
            records[identity] = dict(records[identity], state="archived", archived_at=now())
        save_registry(root, registry)


def canonical_library_id(registry, identity, entry_id):
    """Resolve a merged identity only for entries that the source actually owned."""
    visited = set()
    record = registry["libraries"].get(identity, {})
    while True:
        destination = record.get("entry_destinations", {}).get(entry_id)
        if not destination and record.get("state") == "archived":
            destination = record.get("merged_into")
        if not destination:
            return identity
        if entry_id not in record["entry_ids"]:
            return identity
        if identity in visited:
            fail("Archived Library reference contains a cycle")
        visited.add(identity)
        identity = destination
        record = registry["libraries"].get(identity, {})


def relocate_library_entries(source, destination, entry_ids):
    """Keep old pins resolvable after identical records enter a new catalog."""
    root = managed_root()
    with locked(root):
        registry = load_registry(root)
        records = registry["libraries"]
        source_id = source["library_id"]
        destination_id = destination["library_id"]
        if (source_id == destination_id or records.get(source_id) != source
                or records.get(destination_id) != destination):
            fail("Library registrations changed during entry relocation")
        if not set(entry_ids) <= set(source["entry_ids"]) & set(destination["entry_ids"]):
            fail("Relocated entries must exist in both Library packages")
        moves = dict(source.get("entry_destinations", {}))
        for identity in entry_ids:
            if moves.setdefault(identity, destination_id) != destination_id:
                fail("A Library entry already has a different destination")
        records[source_id] = dict(source, entry_destinations=moves)
        save_registry(root, registry)


def install_included_libraries():
    """Make shipped catalogs available on first use through the normal installer."""
    root = managed_root()
    existing = load_registry(root)["libraries"]
    warnings = []
    for library_type, provider in providers().items():
        stock = dict(provider["included_libraries"])
        default_id = provider["included_library_id"]
        default_package = provider["included_package"]
        if default_id or default_package:
            stock[default_id] = default_package
        for identity, filename in stock.items():
            predecessor = provider["included_previous_package"] if identity == default_id else ""
            previous = existing.get(identity)
            if not (identity or filename) or (previous and (not predecessor or previous["state"]!="installed")):
                continue
            try:
                if not identity or not filename or Path(filename).name != filename:
                    fail("Invalid included Library package declaration")
                directory = provider["descriptor"].parent.resolve()
                package = (directory / filename).resolve()
                if package.parent != directory:
                    fail("Included Library package must belong to its provider")
                if previous:
                    if Path(predecessor).name != predecessor or previous.get("entry_destinations"):
                        continue
                    old = (directory / predecessor).resolve()
                    if old.parent != directory:
                        fail("Previous included Library package must belong to its provider")
                    before, _, _ = read_package(old)
                    if (before["library_id"] != identity or before["version"] != previous["version"]
                            or before["package_sha256"] != previous.get("package_sha256")
                            or before["payload_sha256"] != digest(storage_path(root,previous).read_bytes())):
                        continue
                    install_or_update("update", package, identity, expected_version=previous["version"],
                                      expected_type=library_type, bundled_revision=(
                                          before["package_sha256"], before["payload_sha256"]))
                else:
                    install_or_update("install", package, identity, expected_version="", expected_type=library_type)
            except (ValueError, OSError, zipfile.BadZipFile) as error:
                # A concurrent registration or upgrade wins over startup.
                latest = load_registry(root)["libraries"].get(identity)
                if latest == previous:
                    warnings.append(f"{identity}: {error}")
    return warnings


def remove(library_id, *, expected_type=None, expected_version=None):
    root = managed_root()
    with locked(root):
        registry = load_registry(root)
        record = require_managed(require_installed(registry, library_id), "removeLibrary")
        if expected_type is not None and record["library_type"] != expected_type:
            fail(f"Choose an installed library of type {expected_type}")
        if expected_version is not None and record["version"] != expected_version:
            fail("Destination Library version changed; review selection again")
        provider = select_provider(record["library_type"], record["provider_id"])
        target = storage_path(root, record)
        provider["module"].deactivate(target, library_id)
        tombstone = dict(record, state="removed", removed_at=now(), storage_ref="", package_ref="")
        registry["libraries"][library_id] = tombstone
        try:
            save_registry(root, registry)
        except Exception:
            provider["module"].activate(target, None, library_id)
            raise
        directory = root / "payloads" / library_id
        if directory.is_dir() and directory.resolve().is_relative_to((root / "payloads").resolve()):
            shutil.rmtree(directory)
        return public_info(tombstone)


def _verify_managed_record(root, record, provider=None):
    """One integrity owner for legacy verification and internal content reads."""
    payload = storage_path(root, record)
    package = storage_path(root, dict(storage_ref=record["package_ref"]))
    if digest(payload.read_bytes()) != record["payload_sha256"]:
        fail("installed scientific library payload checksum mismatch")
    if digest(package.read_bytes()) != record["package_sha256"]:
        fail("installed scientific library package checksum mismatch")
    if provider is None:
        provider = select_provider(record["library_type"], record["provider_id"])
    checked = provider["module"].validate(payload, record, FRAMEWORK)
    if checked["entry_ids"] != record["entry_ids"]:
        fail("installed scientific library entry index changed")


def verify(library_id):
    root = managed_root()
    record = require_managed(require_installed(load_registry(root), library_id), "verifyLibrary")
    _verify_managed_record(root, record)
    return dict(public_info(record), verified_at=now())


# Step3 normalized content owner. Only the finite public content adapter below
# dispatches here. Ordinary Script Bridge exposure belongs to ordered Step4.
_CONTENT_OPERATIONS = frozenset((
    'list_entries', 'entry_info', 'search_entries', 'read_entry',
    'export_entry', 'add_entry', 'remove_entry',
))
_CONTENT_ERRORS = frozenset((
    'unsupported_operation', 'library_not_found', 'entry_not_found', 'read_only',
    'authentication_required', 'credentials_locked', 'authentication_failed',
    'rate_limited', 'temporarily_unavailable', 'provider_unavailable',
    'invalid_provider_configuration', 'integrity_failure', 'policy_restricted',
    'provider_failure', 'invalid_request', 'invalid_provider_response',
))
_CONTENT_RESPONSE_LIMIT = 16 * 1024 * 1024


class _ContentError(ValueError):
    def __init__(self, code, message, **details):
        super().__init__(message)
        self.code = code
        self.details = details


def _content_error(code, message, **details):
    raise _ContentError(code, message, **details)


def _content_value(value, code, *, limit, depth=0, budget=None):
    """Copy bounded JSON-like data without repr coercion or numeric conversion."""
    if budget is None:
        budget = [100000]
    budget[0] -= 1
    if depth > 32 or budget[0] < 0:
        _content_error(code, 'Library content nesting or item count exceeds bounds.')
    if value is None or type(value) in (bool, int):
        result = value
    elif type(value) is float:
        import math
        if not math.isfinite(value):
            _content_error(code, 'Library content contains a nonfinite number.')
        result = value
    elif isinstance(value, str):
        if len(value) > limit:
            _content_error(code, 'Library content string exceeds bounds.')
        result = value
    elif isinstance(value, (list, tuple)):
        result = [_content_value(item, code, limit=limit, depth=depth + 1, budget=budget) for item in value]
    elif isinstance(value, dict):
        if any(not isinstance(key, str) or len(key) > 4096 for key in value):
            _content_error(code, 'Library content requires bounded string keys.')
        result = {key: _content_value(item, code, limit=limit, depth=depth + 1, budget=budget)
                  for key, item in value.items()}
    else:
        _content_error(code, 'Library content contains an unsupported value type.')
    if depth == 0:
        try:
            size = len(json.dumps(result, ensure_ascii=False, allow_nan=False).encode('utf-8'))
        except (ValueError, UnicodeError, RecursionError):
            _content_error(code, 'Library content cannot be represented safely.')
        if size > limit:
            _content_error(code, 'Library content exceeds the transport bound.')
    return result


def _content_identifier(value, code):
    # Provider entry IDs and continuation tokens are opaque, not paths or CORE
    # library IDs. Preserve punctuation/Unicode and reject only unsafe bounds.
    if not isinstance(value, str) or not value or '\0' in value or len(value) > 4096:
        _content_error(code, 'Library content requires a bounded opaque identifier.')
    return value


def _content_parameters(operation, parameters):
    if not isinstance(operation, str) or operation not in _CONTENT_OPERATIONS:
        _content_error('unsupported_operation', 'Unsupported internal Library content operation.')
    if not isinstance(parameters, dict):
        _content_error('invalid_request', 'Library content parameters must be a dictionary.')
    fields = dict(list_entries={'limit', 'continuation', 'options'},
                  search_entries={'query', 'limit', 'continuation', 'options'},
                  entry_info={'entry_id', 'options'}, read_entry={'entry_id', 'options'},
                  export_entry={'entry_id', 'format', 'options'},
                  add_entry={'entry', 'options'}, remove_entry={'entry_id', 'options'})
    if set(parameters) - fields[operation]:
        _content_error('invalid_request', 'Unknown Library content parameter.')
    out = _content_value(parameters, 'invalid_request', limit=1024 * 1024)
    if 'options' in out and not isinstance(out['options'], dict):
        _content_error('invalid_request', 'Provider options must be a dictionary.')
    if operation in {'list_entries', 'search_entries'}:
        limit = out.setdefault('limit', 100)
        if type(limit) is not int or not 1 <= limit <= 200:
            _content_error('invalid_request', 'Library entry page limit must be 1-200.')
        if 'continuation' in out:
            _content_identifier(out['continuation'], 'invalid_request')
    if operation == 'search_entries' and 'query' not in out:
        _content_error('invalid_request', 'Library entry search requires a provider-owned query.')
    if operation in {'entry_info', 'read_entry', 'export_entry', 'remove_entry'}:
        _content_identifier(out.get('entry_id'), 'invalid_request')
    if operation == 'add_entry' and not isinstance(out.get('entry'), dict):
        _content_error('invalid_request', 'Library entry creation requires a provider-owned record.')
    if operation == 'export_entry':
        _content_identifier(out.get('format'), 'invalid_request')
    return out


def _content_provider_call(function, *args):
    try:
        result = function(*args)
    except Exception:
        # Unknown provider exceptions may contain URLs/tokens. The provisional
        # explicit error result below is the sole provider diagnostic contract.
        _content_error('provider_failure', 'Library provider operation failed.')
    result = _content_value(result, 'invalid_provider_response', limit=_CONTENT_RESPONSE_LIMIT)
    if isinstance(result, dict) and 'error' in result:
        error = result['error']
        if set(result) != {'error'} or not isinstance(error, dict) or set(error) - {
                'code', 'message', 'retry_after_seconds', 'provider_code'}:
            _content_error('invalid_provider_response', 'Invalid normalized provider error.')
        code = error.get('code')
        message = error.get('message')
        if not isinstance(code, str) or code not in _CONTENT_ERRORS or not isinstance(message, str) or not message or len(message) > 4096:
            _content_error('invalid_provider_response', 'Invalid normalized provider error.')
        detail = {}
        protected = _CREDENTIAL_CONTEXT is not None and _CREDENTIAL_CONTEXT.in_scope
        if protected:
            # A trusted auth hook's arbitrary diagnostic is never a secret
            # redactor. Protected errors use CORE's fixed code/message table.
            message = _credential_message(code)
        if 'retry_after_seconds' in error:
            retry = error['retry_after_seconds']
            if type(retry) not in (int, float) or retry < 0:
                _content_error('invalid_provider_response', 'Invalid provider retry interval.')
            detail['retry_after_seconds'] = retry
        if 'provider_code' in error and not protected:
            if not isinstance(error['provider_code'], str) or len(error['provider_code']) > 256:
                _content_error('invalid_provider_response', 'Invalid provider error identifier.')
            detail['provider_code'] = error['provider_code']
        _content_error(code, message, **detail)
    return result


def _content_resolve(root, library_id):
    try:
        safe_id(library_id)
    except (TypeError, ValueError):
        _content_error('invalid_request', 'Invalid Library identity.')
    try:
        registry, fingerprint = registry_snapshot(root)
    except (ValueError, OSError, TypeError, AttributeError):
        _content_error('integrity_failure', 'Library registry cannot be read safely.')
    record = registry['libraries'].get(library_id)
    if record is None:
        _content_error('library_not_found', 'Library is absent or its saved reference was removed.')
    if not isinstance(record, dict) or record.get('library_id') != library_id or any(
            not isinstance(record.get(key), str) for key in ('library_type', 'provider_id', 'state')) or not isinstance(record.get('mode', 'managed'), str) or not isinstance(record.get('provider_config', {}), dict):
        _content_error('integrity_failure', 'Library registration identity/configuration is invalid.')
    try:
        # An empty saved provider ID must not activate select_provider's legacy
        # optional-ID fallback and silently bind a different installed owner.
        safe_id(record['library_type'])
        safe_id(record['provider_id'])
    except ValueError:
        _content_error('integrity_failure', 'Saved Library type/provider identity is invalid.')
    if record['state'] != 'installed':
        _content_error('library_not_found', 'Library is absent or its saved reference was removed.')
    if _credential_bound(record) and _CREDENTIAL_CONTEXT is None:
        # A one-shot content call must not import/use an authenticated provider
        # and trust its reported unlocked flag in lieu of a CORE-owned lease.
        _credential_error('credentials_locked')
    if _CREDENTIAL_CONTEXT is not None and _CREDENTIAL_CONTEXT.secret:
        # A changed/unbound registration cannot downgrade an existing grant to
        # the legacy provider path, including before discovery/import.
        _CREDENTIAL_CONTEXT.require_record(record)
    try:
        provider = select_provider(record['library_type'], record['provider_id'])
    except Exception:
        _content_error('provider_unavailable', 'The registered Library provider is unavailable.')
    return record, provider, fingerprint


def _content_flag(value):
    if type(value) is bool:
        return str(int(value))
    if type(value) is int and value in (0, 1):
        return str(value)
    if isinstance(value, str) and value in ('0', '1', 'unknown'):
        return value
    _content_error('invalid_provider_response', 'Invalid normalized provider status flag.')


def _content_record_copy(record):
    return _content_value(record, 'integrity_failure', limit=_CONTENT_RESPONSE_LIMIT)


def _content_gate(record, provider, operation, parameters):
    _credential_require(record, provider)
    module = provider['module']
    try:
        capabilities = provider_capabilities(provider)
    except Exception:
        _content_error('invalid_provider_configuration', 'Library provider capabilities are invalid.')
    if record.get('mode', 'managed') not in capabilities['supported_modes'].split() or not capabilities['capability.' + operation]:
        _content_error('unsupported_operation', 'Library provider does not support this content operation.')
    hook = getattr(module, operation, None)
    if not callable(hook):
        _content_error('unsupported_operation', 'Library content hook is unavailable.')
    # Obtain raw observed fields once. The existing capability view deliberately
    # merges registration defaults; mutation needs an explicit observed grant.
    status_hook = getattr(module, 'library_status', None)
    observed = _content_provider_call(status_hook, _content_record_copy(record), FRAMEWORK) if callable(status_hook) else {}
    if not isinstance(observed, dict) or set(observed) - {
            'availability', 'read_only', 'authentication_required', 'authentication_status', 'entry_count', 'reason'}:
        _content_error('invalid_provider_response', 'Invalid provider Library status.')
    availability = observed.get('availability', record.get('availability', 'unknown'))
    if not isinstance(availability, str) or availability not in {'available', 'unavailable', 'unknown', 'temporarily_unavailable'}:
        _content_error('invalid_provider_response', 'Invalid provider availability.')
    if availability != 'available':
        _content_error('temporarily_unavailable', 'Library source availability is ' + availability + '.')
    required = observed.get('authentication_required', record.get('authentication_required', 'unknown'))
    # Legacy external/remote registration auth defaults are not observations.
    if record.get('mode', 'managed') != 'managed' and 'authentication_required' not in observed:
        required = capabilities['capability.authentication_required'] if 'authentication_required' in getattr(module, 'LIBRARY_CAPABILITIES', {}) else 'unknown'
    required = _content_flag(required)
    if _credential_bound(record) and required != '1':
        _content_error('invalid_provider_response', 'Credential provider authentication state is invalid.')
    auth = observed.get('authentication_status', record.get('authentication_status', 'unknown'))
    if not isinstance(auth, str):
        _content_error('invalid_provider_response', 'Invalid provider authentication status.')
    if 'read_only' in observed:
        observed['read_only'] = _content_flag(observed['read_only'])
    if required == 'unknown' or (required == '1' and auth not in {'unlocked', 'authenticated'}):
        code = {'locked': 'credentials_locked', 'failed': 'authentication_failed',
                'authentication_failed': 'authentication_failed'}.get(auth, 'authentication_required')
        from scientific_library_sources import uses_inventory_token
        if uses_inventory_token(record):
            _content_error(code, 'Open Warehouse token and save the token issued by Giux Lab Inventory.')
        _content_error(code, 'Library provider authentication is not ready.')
    if operation in {'add_entry', 'remove_entry'}:
        if record.get('mode', 'managed') == 'managed' or str(record.get('read_only', '1')) != '0' or not capabilities['capability.mutable'] or capabilities['capability.read_only'] or observed.get('read_only') != '0':
            _content_error('read_only', 'Library entry mutation is forbidden by an immutable or read-only owner.')
    policy_hook = getattr(module, 'library_content_policy', None)
    if not callable(policy_hook):
        _content_error('policy_restricted', 'Provider has not supplied an explicit content policy.')
    policy = _content_provider_call(policy_hook, _content_record_copy(record), operation,
                                    _content_value(parameters, 'invalid_request', limit=1024 * 1024), FRAMEWORK)
    if not isinstance(policy, dict) or set(policy) - {'allowed', 'reason', 'policy_reference'} or type(policy.get('allowed')) is not bool:
        _content_error('invalid_provider_response', 'Provider content policy requires an explicit boolean decision.')
    for key in ('reason', 'policy_reference'):
        if key in policy and (not isinstance(policy[key], str) or len(policy[key]) > 4096):
            _content_error('invalid_provider_response', 'Provider content policy metadata is invalid.')
    if not policy['allowed']:
        _content_error('policy_restricted', policy.get('reason') or 'Provider policy forbids this content operation.')
    return hook, policy


def _content_result(record, provider, operation, parameters, result, policy):
    code = 'invalid_provider_response'
    if not isinstance(result, dict):
        _content_error(code, 'Library content hook must return a normalized record.')
    common = {'metadata', 'provenance'}
    fields = dict(list_entries={'records', 'continuation', 'total'},
                  search_entries={'records', 'continuation', 'total'},
                  entry_info=common | {'entry_id', 'content_contract'},
                  read_entry=common | {'entry_id', 'payload'},
                  export_entry={'entry_id', 'media_type', 'encoding', 'data', 'provenance'},
                  add_entry={'entry_id', 'action', 'revision', 'transaction_id', 'provenance'},
                  remove_entry={'entry_id', 'action', 'revision', 'transaction_id', 'provenance'})
    if set(result) - fields[operation]:
        _content_error(code, 'Unknown normalized Library content result field.')
    for key in common:
        if key in result and not isinstance(result[key], dict):
            _content_error(code, 'Library content metadata/provenance must be a dictionary.')
    context = dict(library_id=record['library_id'], library_type=record['library_type'],
                   provider_id=provider['provider_id'], provider_version=provider['provider_version'])
    def check_provenance(item):
        provenance = item.get('provenance', {})
        if any(key in provenance and provenance[key] != value for key, value in context.items()):
            _content_error(code, 'Provider provenance conflicts with authoritative Library identity.')
    check_provenance(result)
    for key in ('content_contract', 'revision', 'transaction_id'):
        if key in result and (not isinstance(result[key], str) or len(result[key]) > 4096):
            _content_error(code, 'Library content contract/revision identifier is invalid.')
    if operation in {'list_entries', 'search_entries'}:
        rows = result.get('records')
        if not isinstance(rows, list) or len(rows) > parameters['limit']:
            _content_error(code, 'Provider entry page exceeds the requested bounds.')
        identifiers = set()
        for row in rows:
            if not isinstance(row, dict) or set(row) - common - {'entry_id'}:
                _content_error(code, 'Invalid compact Library entry record.')
            entry_id = _content_identifier(row.get('entry_id'), code)
            if entry_id in identifiers:
                _content_error(code, 'Provider entry page contains duplicate stable identifiers.')
            identifiers.add(entry_id)
            if any(key in row and not isinstance(row[key], dict) for key in common):
                _content_error(code, 'Invalid compact Library entry metadata.')
            check_provenance(row)
        if 'continuation' in result:
            _content_identifier(result['continuation'], code)
        if 'total' in result and (type(result['total']) is not int or result['total'] < len(rows)):
            _content_error(code, 'Invalid provider entry total.')
        result['count'] = len(rows)
        kind = 'entry_page'
    else:
        entry_id = _content_identifier(result.get('entry_id'), code)
        if 'entry_id' in parameters and entry_id != parameters['entry_id']:
            _content_error(code, 'Provider returned a different stable entry identity.')
        kind = {'entry_info': 'entry_info', 'read_entry': 'entry', 'export_entry': 'entry_export',
                'add_entry': 'entry_mutation', 'remove_entry': 'entry_mutation'}[operation]
        if operation == 'read_entry' and 'payload' not in result:
            _content_error(code, 'Provider read result has no scientific payload.')
        if operation == 'export_entry':
            media_type = result.get('media_type')
            if not isinstance(media_type, str) or not media_type or len(media_type) > 256 or '\n' in media_type or '\r' in media_type or not isinstance(result.get('data'), str) or not isinstance(result.get('encoding'), str) or result['encoding'] not in {'utf-8', 'base64'}:
                _content_error(code, 'Provider export requires explicit data-return encoding/media type.')
            if result['encoding'] == 'base64':
                try:
                    base64.b64decode(result['data'], validate=True)
                except (ValueError, UnicodeError):
                    _content_error(code, 'Provider export contains invalid base64 data.')
        if operation in {'add_entry', 'remove_entry'} and result.get('action') != ('added' if operation == 'add_entry' else 'removed'):
            _content_error(code, 'Provider mutation receipt has the wrong action.')
    result.update(schema='gxtxt.library_' + kind + '.v1', library_id=record['library_id'],
                  library_type=record['library_type'], provider_id=provider['provider_id'],
                  provider_version=provider['provider_version'], mode=record.get('mode', 'managed'),
                  retrieved_at=now())
    if 'policy_reference' in policy:
        result['policy_reference'] = policy['policy_reference']
    return _content_value(result, code, limit=_CONTENT_RESPONSE_LIMIT)


def _library_content(library_id, operation, parameters):
    """Provisional internal content dispatch; no public command routes here."""
    parameters = _content_parameters(operation, parameters)
    root = managed_root()
    initial, _, _ = _content_resolve(root, library_id)
    presentation_scope={}
    options=parameters.get('options',{})
    if 'scope' in options:
        import scientific_library_graph as graph
        if options['scope'] is None:fail('Library scope must be a typed dictionary')
        presentation_scope=graph.normalize_scope(options['scope'])
        parameters=dict(parameters,options={key:value for key,value in options.items() if key!='scope'})
        if presentation_scope:
            if initial.get('mode')=='remote':
                if not graph.scope_source_allowed(presentation_scope,initial):fail('Source is outside this declared Browser scope')
            elif operation in {'read_entry','entry_info','export_entry'}:
                graph.read_pinned(dict(library_id=library_id,entry_id=parameters['entry_id']),presentation_scope)
            else:fail('This scoped content operation requires a supported typed record or source')
    # Managed-local content serializes with normal install/update/remove. Remote
    # requests never hold the registry lock across provider/network calls.
    with locked(root) if initial.get('mode', 'managed') == 'managed' else contextlib.nullcontext():
        record, provider, fingerprint = _content_resolve(root, library_id)
        if record.get('mode', 'managed') != initial.get('mode', 'managed'):
            _content_error('temporarily_unavailable', 'Library storage mode changed during the request.')
        completed = False
        try:
            with _credential_scope(record, provider):
                result = _library_content_selected(root, record, provider, fingerprint, operation, parameters)
                completed = True
            if presentation_scope:
                import scientific_library_graph as graph
                if isinstance(result.get('payload'),dict) and result['payload'].get('schema')=='gxtxt.library_source_bundle.v1':result['payload']=graph.scope_bundle(result['payload'],presentation_scope)
                if isinstance(result.get('metadata'),dict) and result['metadata'].get('schema')=='gxtxt.library_source_bundle.v1':result['metadata']=graph.scope_bundle(result['metadata'],presentation_scope)
                result['scope']=presentation_scope
                if operation in {'list_entries','search_entries'}:result['scope_note']='Eligible source identity search; exact typed content is scoped when explicitly previewed'
            return result
        except _ContentError as error:
            if completed and operation in {'add_entry', 'remove_entry'}:
                # Scope exit/revalidation follows a potentially committed call.
                error.details['mutation_outcome'] = 'unknown'
            raise


def _managed_reference_read(operation, library_id, arguments):
    """Finite read-only interop with the existing scientific Reference owner.

    Logical IDs only at the public boundary. No alternate registry, flat-path
    alias, data copy, scientific algorithm or mutation operation is introduced.
    """
    arity={'info':(0,0),'validate':(0,0),'entities':(0,0),'entity':(1,1),
           'spectra':(0,1),'spectrum':(1,1),'spectrum-info':(1,1),'search':(1,1),'bulk-rank':(2,2)}
    if operation not in arity or not arity[operation][0]<=len(arguments)<=arity[operation][1]:
        fail('Unsupported managed Reference operation or arguments.')
    if any(not isinstance(value,str) or len(value)>65536 or '\0' in value for value in arguments):
        fail('Managed Reference arguments exceed their bounds.')
    root=managed_root()
    with locked(root):
        record,provider,fingerprint=_content_resolve(root,library_id)
        if record.get('mode','managed')!='managed' or getattr(provider['module'],'MANAGED_REFERENCE_READ_API',0)!=1:
            fail('This registered provider has not admitted managed Reference read interoperability.')
        with _credential_scope(record,provider):
            content_operation='read_entry' if operation=='spectrum' else 'entry_info' if operation=='spectrum-info' else 'list_entries'
            parameters=dict(entry_id=arguments[0]) if content_operation!='list_entries' else dict(limit=1)
            parameters=_content_parameters(content_operation,parameters)
            _content_gate(record,provider,content_operation,parameters)
            try:_verify_managed_record(root,record,provider)
            except Exception:fail('Managed Reference content failed integrity verification.')
            path=storage_path(root,record)
            if operation=='bulk-rank':
                import tkinter
                from scientific_reference_bulk_match import main as rank
                parts=tkinter.Tcl().splitlist(arguments[1])
                if len(parts)%2 or len(parts)!=2*len(set(parts[::2])):fail('Bulk rank options require unique dictionary keys.')
                options=dict(zip(parts[::2],parts[1::2]))
                fields=('experimental_representation','range_min','range_max','normalization','step','method','fingerprint_min','fingerprint_max','fingerprint_weight','limit')
                if set(options)!=set(fields):fail('Bulk rank options differ from the existing Reference contract.')
                # The public Reference wrapper owns this bounded temporary XY
                # request; the module never receives the managed storage path.
                experimental=Path(arguments[0])
                if experimental.is_symlink() or not experimental.is_file() or experimental.stat().st_size>4*1024*1024:
                    fail('CORE experimental bulk request is absent or exceeds 4 MiB.')
                argv=['--library',str(path),'--experimental',str(experimental)]
                for key in fields:argv.extend(['--'+key.replace('_','-'),options[key]])
                rank(argv)
            else:
                from scientific_reference_library import managed_read
                managed_read(path,record,operation,arguments)
            try:_verify_managed_record(root,record,provider)
            except Exception:fail('Managed Reference content changed while being read.')
            current,current_fingerprint=registry_snapshot(root)
            if current_fingerprint!=fingerprint or current['libraries'].get(library_id)!=record:
                fail('Managed Reference registration changed during consultation.')


def _managed_metadata_snapshot(library_id, expected_record):
    """Fixed read-only Graph input, through the existing normalized content owner.

    Verify the immutable package once on each side of the complete bounded
    traversal, rather than rescanning a large scientific payload per page.
    No scientific arrays, remote requests, mutation or new provider hook.
    """
    root = managed_root()
    with locked(root):
        record, provider, fingerprint = _content_resolve(root, library_id)
        if record != expected_record or record.get('mode', 'managed') != 'managed':
            fail('Managed metadata registration changed or is not local.')
        with _credential_scope(record, provider):
            _verify_managed_record(root, record, provider)
            rows, identifiers, tokens = [], set(), set()
            total, size, continuation = None, 0, ''
            while True:
                parameters = _content_parameters('list_entries', dict(limit=200, **(
                    dict(continuation=continuation) if continuation else {})))
                hook, policy = _content_gate(record, provider, 'list_entries', parameters)
                page = _content_result(record, provider, 'list_entries', parameters,
                    _content_provider_call(hook, _content_record_copy(record), parameters, FRAMEWORK), policy)
                if total is None:
                    total = page.get('total')
                    if type(total) is not int or not 0 <= total <= 100000:
                        fail('Managed metadata snapshot requires a bounded exact total.')
                if page.get('total') != total:
                    fail('Managed metadata total changed during traversal.')
                for row in page['records']:
                    identity = row['entry_id']
                    if identity in identifiers:
                        fail('Managed metadata contains duplicate entry identities.')
                    identifiers.add(identity)
                    size += len(json.dumps(row, ensure_ascii=False, allow_nan=False).encode('utf-8'))
                    if len(identifiers) > total or size > 64 * 1024 * 1024:
                        fail('Managed metadata snapshot exceeds its declared bounds.')
                    rows.append(row)
                continuation = page.get('continuation', '')
                if not continuation:
                    break
                if not page['records'] or continuation in tokens or len(rows) >= total:
                    fail('Managed metadata continuation does not make progress.')
                tokens.add(continuation)
            if len(rows) != total or identifiers != set(record['entry_ids']):
                fail('Managed metadata traversal differs from the verified entry index.')
            _verify_managed_record(root, record, provider)
            current, current_fingerprint = registry_snapshot(root)
            if current_fingerprint != fingerprint or current['libraries'].get(library_id) != record:
                fail('Managed registration changed during metadata traversal.')
            return rows


def _library_content_selected(root, record, provider, fingerprint, operation, parameters):
    # Scope is entered for THIS actual selected module, not the earlier
    # discovery import that _library_content intentionally discards.
    library_id = record['library_id']
    hook, policy = _content_gate(record, provider, operation, parameters)
    managed = record.get('mode', 'managed') == 'managed'
    if managed:
        try:
            _verify_managed_record(root, record, provider)
        except Exception:
            _content_error('integrity_failure', 'Managed Library content failed integrity verification.')
    provider_record = _content_record_copy(record)
    provider_parameters = _content_value(parameters, 'invalid_request', limit=1024 * 1024)
    try:
        result = _content_provider_call(hook, provider_record, provider_parameters, FRAMEWORK)
        normalized = _content_result(record, provider, operation, parameters, result, policy)
        if managed:
            try:
                _verify_managed_record(root, record, provider)
            except Exception:
                _content_error('integrity_failure', 'Managed Library changed while content was read.')
        try:
            current_registry, current_fingerprint = registry_snapshot(root)
        except (ValueError, OSError, TypeError, AttributeError):
            _content_error('integrity_failure', 'Library registry cannot be read after the content operation.')
        current = current_registry['libraries'].get(library_id)
        if current != record or (managed and current_fingerprint != fingerprint):
            _content_error('temporarily_unavailable', 'Library registration changed; a mutation may already have committed.')
        return normalized
    except _ContentError as exc:
        if operation in {'add_entry', 'remove_entry'}:
            # Every failure after dispatch may follow a provider commit,
            # including a later registry read/identity failure. Do not infer
            # rollback even from a typed provider error without such proof.
            exc.details['mutation_outcome'] = 'unknown'
        raise


def _library_content_response(library_id, operation, parameters):
    """Normalized content response shared by synchronous and managed requests."""
    response = dict(schema='gxtxt.library_content_response.v1')
    # Do not echo arbitrary caller objects (cycles, huge strings or unsupported
    # types) into the supposedly bounded/serializable error envelope.
    if isinstance(operation, str) and len(operation) <= 64 and operation in _CONTENT_OPERATIONS:
        response['operation'] = operation
    try:
        response.update(ok=True, result=_library_content(library_id, operation, parameters))
    except _ContentError as exc:
        response.update(ok=False, error=dict(code=exc.code, message=str(exc), **exc.details))
    return response


def _content_arguments_response(arguments):
    """Decode only finite Tcl fields; provider-owned values are explicit JSON."""
    operation = arguments[1] if len(arguments) == 3 else None
    try:
        if len(arguments) != 3:
            _content_error('invalid_request', 'Content request requires library, operation and parameters.')
        import tkinter
        parts = tkinter.Tcl().splitlist(arguments[2])
        if len(parts) % 2 or len(parts) > 16 or len(set(parts[::2])) != len(parts[::2]):
            _content_error('invalid_request', 'Invalid Library content parameter dictionary.')
        supplied = dict(zip(parts[::2], parts[1::2]))
        if set(supplied) - {'entry_id', 'format', 'limit', 'continuation', 'query_json', 'entry_json', 'options_json'}:
            _content_error('invalid_request', 'Unknown Library content wire parameter.')
        parameters = {}
        for key, value in supplied.items():
            if key.endswith('_json'):
                try:
                    parameters[key[:-5]] = json.loads(value)
                except (ValueError, RecursionError):
                    _content_error('invalid_request', 'Provider-owned content input must be valid JSON text.')
            elif key == 'limit':
                if not value.isascii() or not value.isdecimal() or len(value) > 3:
                    _content_error('invalid_request', 'Library entry page limit must be a bounded decimal integer.')
                parameters[key] = int(value)
            else:
                parameters[key] = value
        return _library_content_response(arguments[0], operation, parameters)
    except _ContentError as exc:
        response = dict(schema='gxtxt.library_content_response.v1', ok=False,
                        error=dict(code=exc.code, message=str(exc), **exc.details))
    except Exception:
        response = dict(schema='gxtxt.library_content_response.v1', ok=False,
                        error=dict(code='invalid_request', message='Malformed Library content request.'))
    if isinstance(operation, str) and len(operation) <= 64 and operation in _CONTENT_OPERATIONS:
        response['operation'] = operation
    return response


def _content_wire(response):
    # Existing recursive Tcl serializer, never Python repr or an eval protocol.
    from gxtxt_job_supervisor import tcl_result
    wire_response = dict(response)
    if response['ok']:
        result = dict(response['result'])
        # Tcl values are strings: JSON is authoritative for null, bool, numeric
        # and nested type distinctions, with exact integer text preserved.
        result['result_json'] = json.dumps(response['result'], ensure_ascii=False, allow_nan=False)
        wire_response['result'] = result
    wire = 'C\t' + b64(tcl_result(wire_response))
    # Bound FINAL base64 wire, including the lossless sidecar duplication. The
    # existing managed request cap is32MiB; reserve room for its outer envelope.
    if len(wire.encode('ascii')) > 24 * 1024 * 1024:
        error = dict(code='invalid_provider_response', message='Library content exceeds the final serialized response bound.')
        if response.get('operation') in {'add_entry', 'remove_entry'}:
            error['mutation_outcome'] = 'unknown'
        wire_response = dict(schema='gxtxt.library_content_response.v1', ok=False, error=error)
        if 'operation' in response:
            wire_response['operation'] = response['operation']
        wire = 'C\t' + b64(tcl_result(wire_response))
    return wire, bool(wire_response['ok'])


def b64(value):
    return base64.b64encode(str(value).encode("utf-8")).decode("ascii")


def emit_info(info):
    for key, value in info.items():
        print(f"F\t{b64(key)}\t{b64(value)}")


def emit_list(values):
    for value in values:
        print(f"L\t{b64(value)}")


_CREDENTIAL_RAW_LIMIT = 32768
_CREDENTIAL_MESSAGES = {
    'invalid_request': 'Credential request is invalid.',
    'library_not_found': 'Credential library is unavailable.',
    'unsupported_operation': 'Protected credential support is unavailable.',
    'credentials_locked': 'Credential grant is locked.',
    'authentication_required': 'Credential profile is not configured.',
    'authentication_failed': 'Credential unlock failed.',
    'provider_unavailable': 'Credential provider is unavailable.',
    'temporarily_unavailable': 'Credential operation is busy.',
    'invalid_provider_configuration': 'Credential provider configuration is invalid.',
    'integrity_failure': 'Credential profile is unavailable.',
    'policy_restricted': 'Credential operation is not permitted.',
    'provider_failure': 'Credential provider operation failed.',
    'invalid_provider_response': 'Credential result is invalid.',
    'rate_limited': 'Credential operation is temporarily limited.',
    'read_only': 'Credential library is read-only.',
    'entry_not_found': 'Credential library entry is unavailable.',
}


def _credential_message(code):
    return _CREDENTIAL_MESSAGES.get(code, _CREDENTIAL_MESSAGES['provider_failure'])


def _credential_error(code, *, unknown=False):
    _content_error(code, _credential_message(code), **({'mutation_outcome': 'unknown'} if unknown else {}))


def _credential_bound(record):
    # Old Warehouse registrations can retain a profile association on disk.
    # This specific source now authenticates directly with its local token.
    from scientific_library_sources import uses_inventory_token
    return not uses_inventory_token(record) and (
        record.get('authentication') == 'credential_profile' or bool(record.get('credential_profile_id')))


def _credential_revision(record):
    raw = json.dumps(record, ensure_ascii=False, sort_keys=True, allow_nan=False,
                     separators=(',', ':')).encode('utf-8')
    if len(raw) > 64 * 1024 * 1024:
        _credential_error('integrity_failure')
    return digest(raw)


def _credential_provider_identity(provider):
    source = Path(provider['module'].__file__)
    if source.resolve() != source or not source.is_file() or source.stat().st_size > 8 * 1024 * 1024:
        _credential_error('provider_unavailable')
    descriptors = []
    for path in provider_descriptors():
        parser = configparser.ConfigParser(interpolation=None, strict=False)
        parser.read(path, encoding='utf-8')
        if parser.get('meta', 'id', fallback='') == provider['provider_id']:
            descriptors.append(Path(path))
    if len(descriptors) != 1:
        _credential_error('provider_unavailable')
    descriptor = descriptors[0]
    if descriptor.resolve() != descriptor or descriptor.stat().st_size > 1048576:
        _credential_error('provider_unavailable')
    return (provider['provider_id'], provider['provider_version'], str(source), digest(source.read_bytes()),
            str(descriptor), digest(descriptor.read_bytes()))


def _credential_opt_in(provider):
    declaration = getattr(provider['module'], 'LIBRARY_AUTHENTICATION', None)
    if (type(declaration) is not dict or type(declaration.get('api_version')) is not int or declaration !=
            {'api_version': 1, 'credential_kind': 'opaque_utf8', 'runtime': 'inline'}
            or getattr(provider['module'], 'LIBRARY_CAPABILITIES', {}).get('authentication_required') is not True
            or not callable(getattr(provider['module'], 'library_authentication_scope', None))):
        _credential_error('unsupported_operation')


def _credential_store(configuration_file):
    # Private optional owner is imported only on protected calls; its crypto
    # dependency must also remain lazy. No backend probe on legacy imports.
    try:
        from scientific_library_credentials_v1 import ProfileStore
        return ProfileStore(Path(configuration_file))
    except Exception:
        _credential_error('unsupported_operation')


def _credential_profile_call(function, *args):
    try:
        return function(*args)
    except _ContentError:
        raise
    except Exception as error:
        code = getattr(error, 'code', 'provider_failure')
        code = code if isinstance(code, str) and code in _CREDENTIAL_MESSAGES else 'provider_failure'
        _credential_error(code, unknown=getattr(error, 'mutation_outcome', None) == 'unknown')


def _credential_require(record, provider):
    if _credential_bound(record) or (_CREDENTIAL_CONTEXT is not None and _CREDENTIAL_CONTEXT.secret):
        if _CREDENTIAL_CONTEXT is None:
            _credential_error('credentials_locked')
        _CREDENTIAL_CONTEXT.require(record, provider)


@contextlib.contextmanager
def _credential_scope(record, provider):
    _credential_require(record, provider)
    if not _credential_bound(record):
        yield
        return
    with _CREDENTIAL_CONTEXT.scope(record, provider):
        yield


def _credential_status_call(provider, record, hook):
    if _CREDENTIAL_CONTEXT is not None and _CREDENTIAL_CONTEXT.secret:
        _CREDENTIAL_CONTEXT.require(record, provider)
    if not _credential_bound(record):
        return hook(dict(record), FRAMEWORK)
    if _CREDENTIAL_CONTEXT is None or not _CREDENTIAL_CONTEXT.secret:
        return {'authentication_required': '1', 'authentication_status': 'locked'}
    with _credential_scope(record, provider):
        result = _content_provider_call(hook, _content_record_copy(record), FRAMEWORK)
        if isinstance(result, dict):
            if ('authentication_required' in result and _content_flag(result['authentication_required']) != '1'
                    or 'authentication_status' in result and result['authentication_status'] not in
                    {'unknown', 'locked', 'unlocked', 'authenticated', 'failed', 'authentication_failed'}):
                _credential_error('invalid_provider_response')
            result.pop('reason', None)
        return result


def _credential_inspect_binding(store, library_id):
    # CAS reconciliation reads only canonical registration/profile metadata.
    # An unavailable provider must not prevent inspection or execute import
    # side effects during this read-only administrative operation.
    record = require_installed(load_registry(managed_root()), library_id)
    if not isinstance(record, dict) or record.get('library_id') != library_id:
        _credential_error('integrity_failure')
    try:
        provider_id = safe_id(record['provider_id'])
    except (KeyError, TypeError, ValueError):
        _credential_error('integrity_failure')
    result = dict(library_id=library_id, provider_id=provider_id,
                  authentication=record.get('authentication', 'unknown'),
                  credential_profile_id=record.get('credential_profile_id', ''),
                  library_revision=_credential_revision(record), profile_revision=None,
                  profile_generation=None, profile_state='unconfigured')
    if result['credential_profile_id']:
        try:
            metadata = store.inspect(result['credential_profile_id'])
            result.update(profile_revision=metadata['revision'], profile_generation=metadata['generation'],
                          profile_state='bound' if metadata['provider_id'] == provider_id else 'unavailable')
        except Exception as error:
            result['profile_state'] = 'unconfigured' if getattr(error, 'code', None) == 'authentication_required' else 'unavailable'
    return result


def _credential_bind(store, library_id, profile_id, expected_library, expected_profile):
    # Credential-record and scientific-registry locks are distinct. Binding
    # takes them in that order and never invokes network/status/content hooks.
    initial, provider, _ = _content_resolve(managed_root(), library_id)
    if initial.get('mode') not in {'external', 'remote'}:
        _credential_error('unsupported_operation')
    if _credential_revision(initial) != expected_library:
        _credential_error('integrity_failure')
    _credential_opt_in(provider)
    identity = _credential_provider_identity(provider)
    metadata = _credential_profile_call(store.inspect, profile_id) if profile_id else None
    lock_id = profile_id
    if not lock_id:
        before = require_installed(load_registry(managed_root()), library_id)
        lock_id = before.get('credential_profile_id', '')
        if expected_profile != 'none':
            _credential_error('invalid_request')
    old_metadata = None
    if lock_id and metadata is None:
        try:
            old_metadata = store.inspect(lock_id)
        except Exception as error:
            if getattr(error, 'code', None) != 'authentication_required':
                raise
    hold_metadata = metadata or old_metadata
    hold = store.hold(lock_id, hold_metadata['revision']) if hold_metadata else contextlib.nullcontext()
    with hold:
        with locked(managed_root()):
            registry = load_registry(managed_root())
            record = require_installed(registry, library_id)
            if _credential_revision(record) != expected_library:
                _credential_error('integrity_failure')
            # Only inert file hashes/record data are revalidated here. Provider
            # discovery/import may execute code and MUST remain outside locks.
            if _credential_provider_identity(provider) != identity:
                _credential_error('provider_unavailable')
            if metadata and (metadata['revision'] != expected_profile or metadata['provider_id'] != provider['provider_id']):
                _credential_error('integrity_failure')
            record = dict(record, authentication='credential_profile', credential_profile_id=profile_id,
                          authentication_required='1', authentication_status='locked', updated_at=now())
            registry['libraries'][library_id] = record
            try:
                save_registry(managed_root(), registry)
            except Exception:
                _credential_error('provider_failure', unknown=True)
            return dict(library_id=library_id, credential_profile_id=profile_id,
                        library_revision=_credential_revision(record))


class _CredentialAccess:
    """Private synchronous accessor; never a public record/serializer value."""
    def __init__(self, context):
        self.context = context
        self.active = True
        self.busy = False

    def with_secret(self, callback):
        if not self.active or self.busy or not self.context.in_scope or not callable(callback):
            _credential_error('credentials_locked')
        self.context.check_time()
        self.busy = True
        try:
            return callback(bytes(self.context.secret))
        finally:
            self.busy = False


class _CredentialRuntime:
    """One finite Linux managed worker, scoped to actual parent and library."""
    def __init__(self, specification):
        import time
        self.clock = time.monotonic
        self.specification = specification
        credential_home = specification.get('credential_home')
        # A launcher may keep its encrypted profiles outside shared project
        # directories while retaining the actual configuration identity below.
        store_anchor = Path(credential_home) / 'configuration.ini' if credential_home else specification['configuration_file']
        self.store = _credential_store(store_anchor)
        self.secret = bytearray()
        self.metadata = None
        self.record_revision = None
        self.provider_identity = None
        self.deadline = None
        self.call_deadline = None
        self.in_scope = False
        self.parent_identity = self._process_identity(specification['owner_pid'])
        self.identities = {key: self._identity(Path(specification[key])) for key in
                           ('session', 'library_root', 'configuration_file') if specification[key]}
        if credential_home:
            self.identities['credential_home'] = self._identity(Path(credential_home))

    @staticmethod
    def _process_identity(pid):
        try:
            raw = Path('/proc', str(pid), 'stat').read_text(encoding='ascii')
            return (pid, raw[raw.rfind(')') + 2:].split()[19])
        except Exception:
            _credential_error('credentials_locked')

    @staticmethod
    def _identity(path):
        if not path.is_absolute() or path.resolve() != path:
            _credential_error('integrity_failure')
        try:
            info = path.stat()
            return (info.st_dev, info.st_ino)
        except FileNotFoundError:
            return None

    def check_identity(self):
        if (os.getppid() != self.specification['owner_pid'] or
                self._process_identity(self.specification['owner_pid']) != self.parent_identity):
            self.close()
            _credential_error('credentials_locked')
        if any(self._identity(Path(self.specification[key])) != identity for key, identity in self.identities.items()):
            self.close()
            _credential_error('credentials_locked')

    def check_time(self):
        self.check_identity()
        if not self.secret or (self.deadline is not None and self.clock() >= self.deadline):
            self.close()
            _credential_error('credentials_locked')

    def check_profile(self, *, allow_busy=False):
        if not self.secret or self.metadata is None:
            return
        try:
            current = self.store.inspect(self.metadata['profile_id'])
        except Exception as error:
            if getattr(error, 'code', None) == 'temporarily_unavailable':
                if allow_busy:
                    return
                _credential_error('temporarily_unavailable')
            self.close()
            _credential_error('credentials_locked')
        if current != self.metadata:
            self.close()
            _credential_error('credentials_locked')

    def arm(self, maximum=None):
        import signal
        if signal.getsignal(signal.SIGALRM) != signal.SIG_DFL or signal.getsignal(signal.SIGTERM) != signal.SIG_DFL:
            self.close()
            _credential_error('unsupported_operation')
        current = self.clock()
        if maximum is not None:
            proposed = current + maximum
            self.call_deadline = min(self.call_deadline, proposed) if self.call_deadline is not None else proposed
        deadlines = [value for value in (self.deadline, self.call_deadline) if value is not None]
        remaining = min(deadlines) - current if deadlines else None
        # Idle polling checks distant explicit expiries without giving a very
        # large interval to the OS timer. Active requests keep their own bound.
        interval = max(0.001, remaining) if remaining is not None and remaining <= 86400 else 0
        signal.setitimer(signal.ITIMER_REAL, interval)

    def finish_request(self):
        self.call_deadline = None
        self.arm()

    def close(self):
        # Best effort for this owned buffer only, not a zeroization claim for
        # immutable crypto/Python/provider copies. Existing owner still drains.
        self.secret[:] = b'\0' * len(self.secret)
        self.secret.clear()
        self.deadline = None
        self.metadata = None

    def require(self, record, provider):
        self.require_record(record)
        try:
            same_provider = _credential_provider_identity(provider) == self.provider_identity
        except Exception:
            same_provider = False
        if not same_provider:
            self.close()
            _credential_error('credentials_locked')

    def require_record(self, record):
        self.check_time()
        try:
            valid = (isinstance(record, dict) and record.get('library_id') == self.specification['library_id']
                     and record.get('state') == 'installed' and _credential_bound(record)
                     and record.get('credential_profile_id') == self.metadata['profile_id']
                     and _credential_revision(record) == self.record_revision)
        except Exception:
            valid = False
        if not valid:
            self.close()
            _credential_error('credentials_locked')

    def check_registration(self):
        # Reconcile the current canonical record and installed source bytes
        # without importing/calling a provider or holding a registry lock.
        try:
            registry, _ = registry_snapshot(managed_root())
            self.require_record(registry['libraries'].get(self.specification['library_id']))
            _, _, source, source_hash, descriptor, descriptor_hash = self.provider_identity
            for name, expected, limit in ((source, source_hash, 8 * 1024 * 1024),
                                          (descriptor, descriptor_hash, 1048576)):
                path = Path(name)
                if (path.resolve() != path or not path.is_file() or path.stat().st_size > limit
                        or digest(path.read_bytes()) != expected):
                    self.close()
                    _credential_error('credentials_locked')
        except _ContentError:
            self.close()
            raise
        except Exception:
            self.close()
            _credential_error('credentials_locked')

    def unlock(self, library_id, password, lifetime):
        if self.secret:
            _credential_error('temporarily_unavailable')
        if library_id != self.specification['library_id'] or type(lifetime) is not int or not 0 <= lifetime <= 2**63 - 1:
            _credential_error('invalid_request')
        self.arm(15)
        record, provider, _ = _content_resolve(managed_root(), library_id)
        _credential_opt_in(provider)
        if not _credential_bound(record) or not record.get('credential_profile_id'):
            _credential_error('authentication_required')
        metadata, secret = _credential_profile_call(self.store.unlock, record['credential_profile_id'], password)
        if (metadata['provider_id'] != provider['provider_id'] or type(secret) is not bytearray
                or not 1 <= len(secret) <= 4096):
            _credential_error('integrity_failure')
        self.metadata = metadata
        self.secret = secret
        self.record_revision = _credential_revision(record)
        self.provider_identity = _credential_provider_identity(provider)
        self.deadline = self.clock() + lifetime if lifetime else None
        self.arm()
        return self.status(library_id)

    def status(self, library_id):
        import math
        if library_id != self.specification['library_id']:
            _credential_error('invalid_request')
        self.arm(10)
        record, provider, _ = _content_resolve(managed_root(), library_id)
        if self.secret:
            self.require(record, provider)
        required = getattr(provider['module'], 'LIBRARY_CAPABILITIES', {}).get('authentication_required')
        result = dict(library_id=library_id, configured=False,
                      authentication_required=required if type(required) is bool else None,
                      authentication_status='unknown' if type(required) is not bool else 'not_required' if not required else 'unconfigured',
                      expires_in_seconds=0, cleanup_pending=False)
        from scientific_library_sources import inventory_token, uses_inventory_token
        if uses_inventory_token(record):
            configured = bool(inventory_token())
            return dict(result, configured=configured, authentication_required=True,
                        authentication_status='unlocked' if configured else 'unconfigured')
        profile_id = record.get('credential_profile_id')
        if profile_id:
            try:
                metadata = self.store.inspect(profile_id)
                if metadata['provider_id'] != provider['provider_id']:
                    _credential_error('integrity_failure')
                result.update(configured=True, authentication_required=True, authentication_status='locked')
                if self.secret:
                    self.require(record, provider)
                    if metadata != self.metadata:
                        self.close()
                        _credential_error('credentials_locked')
                    remaining = (min(2**63 - 1, max(1, math.ceil(self.deadline-self.clock())))
                                 if self.deadline is not None else 0)
                    result.update(authentication_status='unlocked', expires_in_seconds=remaining)
            except Exception as error:
                self.close()
                if getattr(error, 'code', None) == 'authentication_required':
                    result.update(configured=False, authentication_required=True, authentication_status='unconfigured')
                elif getattr(error, 'code', None) == 'credentials_locked':
                    result.update(authentication_status='locked')
                else:
                    result.update(configured=None, authentication_required=True, authentication_status='unavailable')
        return result

    @contextlib.contextmanager
    def scope(self, record, provider):
        self.require(record, provider)
        _credential_opt_in(provider)
        if self.in_scope:
            _credential_error('temporarily_unavailable')
        access = _CredentialAccess(self)
        self.arm(10)
        try:
            with self.store.hold(self.metadata['profile_id'], self.metadata['revision']) as metadata:
                if metadata != self.metadata:
                    _credential_error('credentials_locked')
                self.in_scope = True
                with provider['module'].library_authentication_scope(_content_record_copy(record), access, FRAMEWORK):
                    yield
                self.require(record, provider)
        except _ContentError as error:
            if error.code in {'credentials_locked', 'authentication_failed', 'integrity_failure'}:
                self.close()
            raise
        except Exception as error:
            code = getattr(error, 'code', 'provider_failure')
            code = code if isinstance(code, str) and code in _CREDENTIAL_MESSAGES else 'provider_failure'
            if code != 'temporarily_unavailable':
                self.close()
            _credential_error(code, unknown=getattr(error, 'mutation_outcome', None) == 'unknown')
        finally:
            access.active = False
            self.in_scope = False
            self.arm()


_CREDENTIAL_MARKER = 'GXTXT_LIBRARY_RUNTIME_V1'


def _credential_decode_secret(value, maximum=4096, minimum=1):
    try:
        raw = base64.b64decode(value, validate=True)
        if base64.b64encode(raw).decode('ascii') != value or not minimum <= len(raw) <= maximum:
            _credential_error('invalid_request')
        return raw.decode('utf-8')
    except Exception:
        _credential_error('invalid_request')


def _credential_admin(context, arguments):
    if not arguments:
        _credential_error('invalid_request')
    action, *args = arguments
    store = context.store
    if action == 'list' and not args:
        return _credential_profile_call(store.list_profiles)
    if action == 'inspect' and len(args) == 1:
        return _credential_profile_call(store.inspect, args[0])
    if action == 'inspect_binding' and len(args) == 1:
        return _credential_inspect_binding(store, args[0])
    if action in {'create', 'replace'} and len(args) == 5:
        profile_id, expected, provider_id, password, secret = args
        return _credential_profile_call(getattr(store, action), profile_id, expected, provider_id,
                                        _credential_decode_secret(password, 1024, 12), _credential_decode_secret(secret))
    if action == 'delete' and len(args) == 2:
        return _credential_profile_call(store.delete, *args)
    _credential_error('invalid_request')


def _credential_response(result):
    # JSON is authoritative for bool/null/integer distinctions. The recursive
    # Tcl value is convenience metadata, never a second secret serializer.
    if isinstance(result, dict):
        out = dict(result)
    else:
        out = {'records': result}
    out['result_json'] = json.dumps(result, ensure_ascii=False, allow_nan=False, separators=(',', ':'))
    return {'ok': True, 'result': out}


def _credential_runtime_main():
    """Private source implementation only; no standalone/admin CLI adoption.

    The current public Tcl owner must fail secret submission closed until the
    separately reviewed F3 diagnostic boundary and owned drain are available.
    """
    global _CREDENTIAL_CONTEXT
    import signal
    import select
    from gxtxt_job_supervisor import request_process_group, tcl_result
    # Suppress import/discovery/fd diagnostics before any provider is loaded.
    output_fd = os.dup(sys.stdout.fileno())
    os.set_inheritable(output_fd, False)
    with open(os.devnull, 'wb') as sink:
        os.dup2(sink.fileno(), 1)
        os.dup2(sink.fileno(), 2)
    output = os.fdopen(output_fd, 'wb', buffering=0)
    context = None
    initialized = False
    descriptors = None
    failures = []

    def emit(response):
        if response.get('ok') and context is not None and context.secret:
            context.check_registration()
            context.check_profile()
            context.check_time()
        response = dict(response, schema='gxtxt.library_credential_response.v1')
        line = (_CREDENTIAL_MARKER + '\t' + b64(tcl_result(response)) + '\n').encode('ascii')
        if len(line) > 33554432:
            _credential_error('invalid_provider_response')
        output.write(line)

    try:
        if sys.platform != 'linux' or not hasattr(signal, 'setitimer'):
            _credential_error('unsupported_operation')
        import resource
        import ctypes
        import time
        resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
        request_process_group()
        parent = os.getppid()
        libc = ctypes.CDLL(None, use_errno=True)
        if libc.prctl(1, signal.SIGKILL, 0, 0, 0) != 0 or os.getppid() != parent:
            _credential_error('unsupported_operation')
        signal.signal(signal.SIGALRM, signal.SIG_DFL)
        signal.signal(signal.SIGTERM, signal.SIG_DFL)
        signal.pthread_sigmask(signal.SIG_UNBLOCK, {signal.SIGALRM, signal.SIGTERM})
        import tkinter
        interpreter = tkinter.Tcl()
        stream = sys.stdin.buffer
        while True:
            # Keep ownership checks during idle, with an expiry only if requested.
            if context is not None:
                try:
                    context.check_identity()
                    if context.secret:
                        context.check_time()
                        context.check_profile(allow_busy=True)
                        context.arm()
                except _ContentError:
                    # Idle invalidation closes quietly. There is no unsolicited
                    # protocol response to confuse a later operation callback.
                    break
            if not select.select([stream], [], [], 0.1)[0]:
                continue
            raw = stream.readline(65537)
            if not raw:
                break
            mutation = False
            try:
                if len(raw) > 65536 or not raw.endswith(b'\n') or b'\r' in raw or b'\0' in raw:
                    _credential_error('invalid_request')
                marker, encoded = raw[:-1].decode('ascii').split('\t')
                if marker != _CREDENTIAL_MARKER:
                    _credential_error('invalid_request')
                decoded = base64.b64decode(encoded, validate=True)
                if base64.b64encode(decoded).decode('ascii') != encoded:
                    _credential_error('invalid_request')
                parts = interpreter.splitlist(decoded.decode('utf-8'))
                if len(parts) != 6:
                    _credential_error('invalid_request')
                request = dict(zip(parts[::2], parts[1::2]))
                if set(request) != {'operation', 'arguments', 'provider_descriptors'}:
                    _credential_error('invalid_request')
                operation = request['operation']
                args = list(interpreter.splitlist(request['arguments']))
                # Bound all raw serialized application arguments before B64,
                # not merely a chosen query field. Final line bounded above.
                if len(request['arguments'].encode('utf-8')) > _CREDENTIAL_RAW_LIMIT:
                    _credential_error('invalid_request')
                incoming_descriptors = tuple(interpreter.splitlist(request['provider_descriptors']))
                if operation == 'runtime_init' and not initialized and len(args) == 1:
                    spec_parts = interpreter.splitlist(args[0])
                    if len(spec_parts) not in {16, 18}:
                        _credential_error('invalid_request')
                    spec = dict(zip(spec_parts[::2], spec_parts[1::2]))
                    fields = {'protocol_version', 'role', 'owner_id', 'owner_pid', 'session',
                              'library_id', 'configuration_file', 'library_root'}
                    if (len(spec) * 2 != len(spec_parts) or set(spec) not in (fields, fields | {'credential_home'})
                            or spec['protocol_version'] != '1' or spec['role'] not in {'runtime', 'admin'}
                            or not re.fullmatch(r'[0-9a-f]{32}', spec['owner_id'])
                            or not re.fullmatch(r'[1-9][0-9]*', spec['owner_pid'])):
                        _credential_error('invalid_request')
                    spec['owner_pid'] = int(spec['owner_pid'])
                    if spec['owner_pid'] != parent or Path(spec['library_root']) != managed_root():
                        _credential_error('integrity_failure')
                    if 'credential_home' in spec and not Path(spec['credential_home']).is_dir():
                        _credential_error('integrity_failure')
                    if spec['role'] == 'runtime':
                        safe_id(spec['library_id'])
                        if spec['session'] and not Path(spec['session']).is_dir():
                            _credential_error('invalid_request')
                    elif spec['library_id'] or spec['session']:
                        _credential_error('invalid_request')
                    if any(not Path(path).is_absolute() or Path(path).resolve() != Path(path) for path in incoming_descriptors):
                        _credential_error('invalid_request')
                    descriptors = incoming_descriptors
                    os.environ['GXTXT_LIBRARY_PROVIDER_DESCRIPTORS'] = os.pathsep.join(descriptors)
                    context = _CredentialRuntime(spec)
                    _CREDENTIAL_CONTEXT = context
                    initialized = True
                    emit(_credential_response(dict(ready=True, protocol_version=1, protected_input_max_bytes=32768)))
                    continue
                if not initialized or incoming_descriptors != descriptors:
                    _credential_error('invalid_request')
                context.check_identity()
                if operation == 'close' and not args:
                    context.close()
                    emit(_credential_response({'closed': True}))
                    break
                if context.secret:
                    context.arm(10)
                    context.check_registration()
                if context.specification['role'] == 'admin':
                    if len(request['arguments'].encode('utf-8')) > 16384:
                        _credential_error('invalid_request')
                    mutation = operation == 'bind' or operation == 'profile_admin' and bool(args) and args[0] in {'create', 'replace', 'delete'}
                    context.arm(15)
                    if operation == 'profile_admin':
                        result = _credential_admin(context, args)
                    elif operation == 'bind' and len(args) == 4:
                        result = _credential_bind(context.store, *args)
                    else:
                        _credential_error('invalid_request')
                    emit(_credential_response(result))
                elif operation == 'credential_unlock' and len(args) == 3:
                    if len(request['arguments'].encode('utf-8')) > 16384 or not re.fullmatch(r'0|[1-9][0-9]{0,18}', args[2]):
                        _credential_error('invalid_request')
                    failures[:] = [stamp for stamp in failures if time.monotonic()-stamp < 60]
                    if len(failures) >= 5:
                        _credential_error('temporarily_unavailable')
                    try:
                        result = context.unlock(args[0], _credential_decode_secret(args[1], 1024, 12), int(args[2]))
                    except Exception:
                        failures.append(time.monotonic())
                        raise
                    emit(_credential_response(result))
                elif operation == 'credential_status' and len(args) == 1:
                    emit(_credential_response(context.status(args[0])))
                elif operation == 'library_capabilities' and args == [context.specification['library_id']]:
                    context.arm(10)
                    context.check_time()
                    captured = io.StringIO()
                    with contextlib.redirect_stdout(captured):
                        emit_info(library_capabilities(args[0]))
                    emit({'ok': True, 'result': {'wire': captured.getvalue()}})
                elif operation == 'source_import' and len(args)==2 and args[0]==context.specification['library_id']:
                    context.arm(10)
                    context.check_time()
                    mutation=True
                    result=import_source_selection(args[0],json.loads(args[1]))
                    result['result_json']=json.dumps(result,ensure_ascii=False,allow_nan=False)
                    emit({'ok':True,'result':{'wire':'G\t'+b64(tcl_result(result))}})
                elif operation == 'content' and len(args) == 3 and args[0] == context.specification['library_id']:
                    context.arm(10)
                    context.check_time()
                    mutation = args[1] in {'add_entry', 'remove_entry'}
                    response = _content_arguments_response(args)
                    if not response['ok']:
                        detail = response['error']
                        detail['message'] = _credential_message(detail['code'])
                        detail.pop('provider_code', None)
                    wire, _ = _content_wire(response)
                    emit({'ok': True, 'result': {'wire': wire}})
                else:
                    _credential_error('invalid_request')
            except BaseException as error:
                code = getattr(error, 'code', 'provider_failure')
                code = code if isinstance(code, str) and code in _CREDENTIAL_MESSAGES else 'provider_failure'
                response = dict(ok=False, code=code, message=_credential_message(code))
                if mutation or getattr(error, 'details', {}).get('mutation_outcome') == 'unknown':
                    response['mutation_outcome'] = 'unknown'
                emit(response)
            finally:
                # Never leave request/secret frames in a diagnostic map/closure.
                raw = decoded = encoded = request = args = None
                if context is not None:
                    context.finish_request()
    except BaseException:
        try:
            emit(dict(ok=False, code='unsupported_operation', message=_credential_message('unsupported_operation')))
        except BaseException:
            pass
    finally:
        if context is not None:
            context.close()
        _CREDENTIAL_CONTEXT = None
        output.close()


def import_source_selection(library_id, parameters):
    """Explicit Stage A only, with existing protected content owner admission."""
    import scientific_library_graph as graph
    if not isinstance(parameters,dict) or set(parameters)-{'entry_id','selected_ids','destinations','expected_source_sha256','download_assets','selected_alternatives','scope'}:
        fail('Unknown source import selection fields')
    if 'scope' in parameters and parameters['scope'] is None:fail('Library scope must be a typed dictionary')
    scope=graph.normalize_scope(parameters.get('scope',{}))
    source=require_installed(load_registry(managed_root()),library_id)
    if scope and not graph.scope_source_allowed(scope,source):fail('Source is outside this declared Browser scope')
    if source.get('mode')!='remote':fail('Choose a registered remote source Library')
    import scientific_library_sources as sources
    connector=sources.connectors().get(source.get('provider_config',{}).get('connector',''))
    if not connector:fail('Source connector is absent or disabled')
    if not connector['persistent_import_available']:
        fail('This source API channel supports read-through consultation; independent user records and local files remain available through manual Library import')
    options=dict(download_assets=parameters.get('download_assets',False),selected_ids=parameters['selected_ids'])
    if scope:options['scope']=scope
    result=_library_content(library_id,'read_entry',dict(entry_id=parameters['entry_id'],options=options))
    bundle=result['payload']
    # Review is bound to the exact source content seen by the user. Retrieval
    # timestamps can differ, so connectors expose original response SHA.
    expected=parameters.get('expected_source_sha256')
    if not bundle.get('entries'):fail('No typed records from this source preview match the declared Browser scope')
    actual=bundle.get('source_record_sha256',bundle['entries'][0]['entry']['provenance'].get('original_record_sha256'))
    if expected and expected!=actual:fail('Source record changed after preview; review again')
    alternatives=parameters.get('selected_alternatives',[])
    if not isinstance(alternatives,list) or len(alternatives)>10 or len(set(alternatives))!=len(alternatives):
        fail('Review at most 10 distinct source-suggested alternatives')
    suggested={row['sku'] for row in bundle.get('suggestions',[])}
    if set(alternatives)-suggested:fail('An alternative is not asserted by the primary source record')
    for alternative in alternatives:
        result=_library_content(library_id,'read_entry',dict(entry_id=alternative,options=options))
        bundle['entries'].extend(result['payload']['entries'])
    if scope:
        selected=set(parameters['selected_ids'])
        found=set()
        for row in bundle['entries']:
            entry=row['entry']
            if entry['entry_id'] in selected:
                graph.require_scope_entry(scope,parameters['destinations'].get(row['library_type'],''),entry,row['library_type'])
                found.add(entry['entry_id'])
        if selected-found:fail('Selected source records are outside the declared Browser scope or are unavailable')
    return graph.import_bundle(bundle,parameters['selected_ids'],parameters['destinations'])


def main(argv):
    if not argv:
        fail("missing Scientific Library Manager operation")
    action, *args = argv
    root = managed_root()
    if action == 'domain' and len(args)==2:
        import scientific_library_graph as graph
        from gxtxt_job_supervisor import tcl_result
        parameters=json.loads(args[1])
        if not isinstance(parameters,dict):fail('Library domain request requires a typed object')
        result=graph.operation(args[0],parameters)
        result['result_json']=json.dumps(result,ensure_ascii=False,allow_nan=False)
        print('G\t'+b64(tcl_result(result)))
    elif action == 'source_import' and len(args)==2:
        from gxtxt_job_supervisor import tcl_result
        result=import_source_selection(args[0],json.loads(args[1]))
        result['result_json']=json.dumps(result,ensure_ascii=False,allow_nan=False)
        print('G\t'+b64(tcl_result(result)))
    elif action == 'content':
        if not args:
            import tkinter
            text = sys.stdin.read(1048577)
            if len(text) > 1048576:
                response = _content_arguments_response([])
            else:
                try:
                    args = tkinter.Tcl().splitlist(text)
                except Exception:
                    args = []
                response = _content_arguments_response(args)
        else:
            response = _content_arguments_response(args)
        wire, success = _content_wire(response)
        print(wire)
        return success
    elif action == "types" and not args:
        emit_list(providers().keys())
    elif action == "root" and not args:
        print(root)
    elif action == "provider" and len(args) == 1:
        p = select_provider(args[0])
        emit_info({key: value for key, value in p.items() if key not in ("module", "registration_schema")})
    elif action == 'provider_capabilities' and len(args)==1:
        emit_info(provider_capabilities(select_provider(args[0])))
    elif action == 'library_capabilities' and len(args)==1:
        emit_info(library_capabilities(args[0]))
    elif action == 'library_action' and len(args)>=2 and len(args)%2==0:
        emit_info(library_extra_action(args[0],args[1],dict(zip(args[2::2],args[3::2]))))
    elif action == 'catalog_page' and len(args) in {4,5}:
        emit_info(library_catalog_page(args[0],args[1],int(args[2]),int(args[3]),args[4] if len(args)==5 else ''))
    elif action == "list" and not args:
        emit_list(sorted(library_id for library_id, record in load_registry(root)["libraries"].items()
                         if record["state"] == "installed" and record.get("mode", "managed") == "managed"))
    elif action == "registered" and not args:
        emit_list(sorted(library_id for library_id, record in load_registry(root)["libraries"].items()
                         if record["state"] == "installed"))
    elif action == "info" and len(args) == 1:
        record = load_registry(root)["libraries"].get(safe_id(args[0]))
        if not record:
            fail(f"unknown scientific library {args[0]}")
        emit_info(public_info(record))
    elif action == "compatible" and len(args) == 1:
        safe_id(args[0])
        emit_list(sorted(library_id for library_id, record in load_registry(root)["libraries"].items()
                         if record["state"] == "installed" and record["library_type"] == args[0]))
    elif action == "install" and len(args) == 1:
        emit_info(install_or_update(action, args[0]))
    elif action == "register" and len(args) >= 2 and len(args) % 2 == 0:
        emit_info(register(dict(zip(args[::2], args[1::2]))))
    elif action == "unregister" and len(args) == 1:
        emit_info(unregister(args[0]))
    elif action == "update" and len(args) == 2:
        emit_info(install_or_update(action, args[1], args[0]))
    elif action == "remove" and len(args) == 1:
        emit_info(remove(args[0]))
    elif action == "verify" and len(args) == 1:
        emit_info(verify(args[0]))
    elif action == "open" and len(args) == 1:
        record = require_installed(load_registry(root), args[0])
        emit_info({"library_id": record["library_id"], "library_type": record["library_type"],
                   "version": record["version"], "provider_id": record["provider_id"]})
    elif action == "entries" and len(args) == 1:
        record = require_managed(require_installed(load_registry(root), args[0]), "listLibraryEntries")
        emit_list(record["entry_ids"])
    elif action == "reference_read" and len(args) >= 2:
        _managed_reference_read(args[0],args[1],args[2:])
    elif action == "spectrum" and len(args) == 2:
        # Preserve the legacy scientific wire while reusing the same managed
        # lock, content policy, credential lifetime and integrity owner as the
        # normalized content and managed Reference readers. No raw provider
        # read is an independent grant to protected Library payloads.
        with locked(root):
            record, provider, fingerprint = _content_resolve(root, args[0])
            require_managed(record, "readLibrarySpectrum")
            if args[1] not in record["entry_ids"]:
                fail(f"scientific library {args[0]} has no entry {args[1]}")
            parameters = _content_parameters("read_entry", dict(entry_id=args[1]))
            with _credential_scope(record, provider):
                _content_gate(record, provider, "read_entry", parameters)
                _verify_managed_record(root, record, provider)
                spectrum = provider["module"].read_spectrum(storage_path(root, record), args[1])
                _verify_managed_record(root, record, provider)
                current, after = registry_snapshot(root)
                if after != fingerprint or current["libraries"].get(record["library_id"]) != record:
                    fail("Managed Library registration changed while its spectrum was being read.")
        fields = {key: value for key, value in spectrum.items() if key not in ("x", "y", "metadata", "provenance")}
        emit_info(fields)
        for key, value in spectrum.get("metadata", {}).items():
            print(f"M\t{b64(key)}\t{b64(value)}")
        for key, value in spectrum.get("provenance", {}).items():
            print(f"P\t{b64(key)}\t{b64(value)}")
        for x, y in zip(spectrum["x"], spectrum["y"]):
            print(f"D\t{x:.17g}\t{y:.17g}")
    else:
        fail(f"unknown or invalid Scientific Library Manager operation: {action}")


if __name__ == "__main__":
    if sys.argv[1:] == ['--runtime']:
        _credential_runtime_main()
        raise SystemExit(0)
    try:
        if sys.argv[1:] in (['--request'], ['--request-sync']):
            # Same existing finite manager request for sync and managed async.
            # No caller-controlled argument is placed in Tcl exec's argv, where
            # Tcl would parse redirection/pipeline words independently of lists.
            import tkinter
            from gxtxt_job_supervisor import tcl_result, request_process_group
            # Sync callers keep their existing managed/Job/wrapper group so its
            # cancel/drain authority includes this helper and provider work.
            # Only the established async ScriptJob request owns a new group.
            if sys.argv[1:] == ['--request']:
                request_process_group()
            try:
                text=sys.stdin.read(1048577)
                if len(text.encode('utf-8'))>1048576:fail('Library request exceeds the 1 MiB input bound')
                interpreter=tkinter.Tcl();parts=interpreter.splitlist(text)
                if len(parts)!=6:fail('Library request requires operation, arguments and current provider descriptors')
                request=dict(zip(parts[::2],parts[1::2]))
                if set(request)!={'operation','arguments','provider_descriptors'}:fail('Invalid Library request fields')
                allowed={'domain','source_import','catalog_page','library_capabilities','provider_capabilities','library_action','info','entries','verify','install','update','remove','register','unregister','provider','types','open','content','root','list','registered','compatible','spectrum','reference_read'}
                if request['operation'] not in allowed:fail('Unsupported Library request operation')
                os.environ['GXTXT_LIBRARY_PROVIDER_DESCRIPTORS']=os.pathsep.join(interpreter.splitlist(request['provider_descriptors']))
                captured=io.StringIO()
                # Content's normalized C error is an ordinary inner wire result;
                # preserve it for the existing Tcl error decoder (no retyping).
                with contextlib.redirect_stdout(captured):main([request['operation'],*interpreter.splitlist(request['arguments'])])
                print(tcl_result(dict(ok=1,result=dict(wire=captured.getvalue()))))
            except Exception as exc:
                print(tcl_result(dict(ok=0,error=str(exc),category='scientific_library_manager')))
                raise SystemExit(1)
        else:
            if main(sys.argv[1:]) is False:
                raise SystemExit(1)
    except (ValueError, OSError, KeyError, zipfile.BadZipFile) as exc:
        print(f"GX-TXT Scientific Library Manager: {exc}", file=sys.stderr)
        raise SystemExit(1)
