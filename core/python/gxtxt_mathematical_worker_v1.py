#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Fixed CORE structural component worker; no mathematical admission or writes.

The original host supplies a held Document Resource observation. Catalog,
implementation, native codec and runtime profile come only from this trusted
framework root. A source object cannot choose or install any of them.
"""
from pathlib import Path
import base64
import hashlib
import json
import os
import resource
import signal
import stat
import sys

FRAMEWORK = Path(__file__).resolve().parents[2]
ARTIFACTS = FRAMEWORK / "core/mathematics/runtime"
MAX_CONTROL = 65536
MAX_INPUT = 16777216 + 64


class Refusal(Exception):
    def __init__(self, category, message):
        self.category = category
        super().__init__(message)


def refuse(category, message):
    raise Refusal(category, message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def identity(status):
    # Reads may update atime; it is not content/ownership identity.
    return (status.st_dev, status.st_ino, status.st_mode, status.st_nlink,
            status.st_uid, status.st_gid, status.st_size,
            status.st_mtime_ns, status.st_ctime_ns)


def read_regular(path, maximum, expected=None):
    return _read_regular(path, maximum, expected)


def verify_regular(path, maximum, expected, checkpoint):
    """Authenticate a large file without retaining its bytes."""
    _read_regular(path, maximum, expected, checkpoint)


def _read_regular(path, maximum, expected, checkpoint=None):
    path_before = None
    if checkpoint is not None:
        checkpoint()
        path_before = identity(os.stat(path, follow_symlinks=False))
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    try:
        before = os.fstat(fd)
        if not stat.S_ISREG(before.st_mode) or before.st_size > maximum:
            refuse("Unavailable", "Trusted runtime artifact is not a bounded regular file")
        version = identity(before)
        if path_before is not None and path_before != version:
            refuse("Unavailable", "Trusted runtime artifact changed while reading")
        if checkpoint is None:
            with os.fdopen(fd, "rb", closefd=False) as stream:
                data = stream.read(maximum + 1)
            size = len(data)
        else:
            digest = hashlib.sha256()
            buffer = memoryview(bytearray(min(maximum + 1, 256 * 1024)))
            size = 0
            with os.fdopen(fd, "rb", buffering=0, closefd=False) as stream:
                while size <= maximum:
                    checkpoint()
                    chunk = buffer[:min(len(buffer), maximum - size + 1)]
                    count = stream.readinto(chunk)
                    if not count:
                        break
                    digest.update(chunk[:count])
                    size += count

        after = os.fstat(fd)
        if size > maximum or identity(after) != version or identity(os.stat(path, follow_symlinks=False)) != version:
            refuse("Unavailable", "Trusted runtime artifact changed while reading")
        if expected is not None:
            actual = sha(data) if checkpoint is None else digest.hexdigest()
            if actual != expected:
                refuse("Unavailable", "Trusted runtime artifact differs from its admitted pin")
        return data if checkpoint is None else None
    finally:
        os.close(fd)


def framework_file(relative):
    if type(relative) is not str:
        refuse("Unavailable", "Invalid installed artifact identity")
    parts = Path(relative).parts
    if not parts or Path(relative).is_absolute() or any(part in (".", "..") for part in parts):
        refuse("Unavailable", "Installed artifact is outside the trusted framework")
    path = FRAMEWORK
    for part in parts:
        path = path / part
        if path.is_symlink():
            refuse("Unavailable", "Installed mathematical artifacts cannot be symlinks")
    return path



PORTABLE_RUNTIME = 'configured-external-runtime.v1'


def portable_backend(backend):
    """Stable scientific declaration, independent of the installation host."""
    value = dict(backend)
    value['runtime_policy'] = PORTABLE_RUNTIME
    value['runtime_files'] = []
    value['environment'] = dict.fromkeys(backend['environment'])
    if 'numeric_selected_command' in value:
        value['numeric_selected_command'] = 'configured:octave'
        value['observer_python'] = 'configured:python'
        value['runtime_executables'] = []
        value['resolved_functions'] = {
            name: ('external:octave:' + name if Path(path).is_absolute() else path)
            for name, path in backend['resolved_functions'].items()}
    return value


def external_file_stamp(path):
    """An observation of this invocation, not an installed hash requirement."""
    path = Path(path)
    if not path.is_absolute() or path.resolve(strict=True) != path:
        refuse('RuntimeUnavailable', 'External runtime source must resolve to a canonical file')
    info = path.stat(follow_symlinks=False)
    if not stat.S_ISREG(info.st_mode):
        refuse('RuntimeUnavailable', 'External runtime source is not an ordinary file')
    return identity(info)


def external_loaded_source(record):
    path = Path(record['path'])
    if path.is_relative_to(FRAMEWORK):
        refuse('LoadedSourceChanged', 'Framework code requires its exact installed source pin')
    if not record['cached_owner_current'] or external_file_stamp(path) != record['physical_version']:
        refuse('LoadedSourceChanged', 'Loaded external source changed during this invocation')
    return record['sha256']


def configured_octave(host):
    """Use the original trusted Host runtime configuration, never Dataset fields."""
    command = str(host.call('::GX::runtimeToolRequired', 'octave'))
    import shutil
    path = shutil.which(command)
    if path is None:
        refuse('RuntimeUnavailable', 'Configured Octave executable is unavailable')
    executable = Path(path).resolve(strict=True)
    external_file_stamp(executable)
    if not os.access(executable, os.X_OK):
        refuse('RuntimeUnavailable', 'Configured Octave is not executable')
    return executable

def source_version(status):
    return [status.st_dev, status.st_ino, status.st_size, int(status.st_mtime), int(status.st_ctime)]


def source_read(packet):
    size = int(packet["source_size"])
    if not 1 <= size <= MAX_INPUT:
        refuse("InputLimit", "Mathematical input exceeds the payload/header byte contract")
    expected = [int(value) for value in TCL.splitlist(packet["source_version"])]
    if len(expected) != 5:
        refuse("SourceChanged", "Source observation is incomplete")
    path = Path(packet["source_path"])
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    try:
        before = os.fstat(fd)
        if not stat.S_ISREG(before.st_mode) or source_version(before) != expected or before.st_size != size:
            refuse("SourceChanged", "Held mathematical Resource identity changed")
        with os.fdopen(fd, "rb", closefd=False) as stream:
            data = stream.read(size + 1)
        if len(data) != size or sha(data) != packet["source_sha256"]:
            refuse("SourceChanged", "Held mathematical Resource bytes changed")
        if identity(os.fstat(fd)) != identity(before) or identity(os.stat(path, follow_symlinks=False)) != identity(before):
            refuse("SourceChanged", "Held mathematical Resource changed during reading")
        return data
    finally:
        os.close(fd)


def dictionary(text):
    parts = TCL.splitlist(text)
    if len(parts) % 2 or len(set(parts[::2])) != len(parts) // 2:
        refuse("Control", "Malformed worker control record")
    return dict(zip(parts[::2], parts[1::2]))


def provider_version(status):
    return [status.st_dev, status.st_ino, status.st_mode & 0o7777,
            status.st_uid, status.st_gid, status.st_nlink, status.st_size,
            status.st_mtime_ns, status.st_ctime_ns]


def provider_read(packet):
    """Read only the companion selected by the original installed registry.

    The private host packet is not a Dataset or a callback. Both processes
    recheck the descriptor and exact file observations; this is a content CAS,
    not a promise to lock an installation against an external updater.
    """
    relative = Path(packet["descriptor_path"])
    if (relative.parts[:2] != ("plugins", "models") or len(relative.parts) != 4 or
            relative.name != "model.ini"):
        refuse("Ownership", "Provider descriptor is outside original model discovery")
    descriptor = framework_file(str(relative))
    raw_descriptor = read_regular(descriptor, 65536, packet["descriptor_sha256"])
    if provider_version(descriptor.stat()) != [int(v) for v in TCL.splitlist(packet["descriptor_version"])]:
        refuse("SourceChanged", "Installed provider descriptor observation changed")
    # Reuse the original INI line owner against immutable captured text. A
    # payload never selects parser code, script files or Tcl command names.
    TCL.eval("namespace eval ::GX {}")
    TCL.call("source", str(framework_file("app/configuration_manifest.tcl")))
    TCL.eval('''proc ::GX::_mathematicalProviderIniText {text} {
        set section {}; set d [dict create]
        foreach line [split [string map [list \\r\\n \\n \\r \\n] $text] \\n] {
            ::GX::_parseIniLine $line section d
        }
        return $d
    }''')
    try:
        values = dictionary(TCL.call("format", "%s", TCL.call(
            "::GX::_mathematicalProviderIniText", raw_descriptor.decode("utf-8"))))
    except UnicodeError:
        refuse("ProviderDescriptor", "Installed provider descriptor is not valid UTF-8 INI")
    basename = packet["manifest_basename"]
    import re
    if (len(basename) > 128 or re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*\.json", basename) is None or
            values.get("meta.api_version") != "1" or
            values.get("meta.id", "").strip() != packet["provider_id"] or
            values.get("meta.version") != packet["provider_version"] or
            values.get("mathematical_provider.api_version") != "1" or
            values.get("mathematical_provider.manifest") != basename):
        refuse("ProviderDescriptor", "Installed descriptor differs from the selected provider declaration")
    manifest = framework_file(str(relative.parent / basename))
    raw_manifest = read_regular(manifest, 1048576, packet["manifest_sha256"])
    if (len(raw_manifest) != int(packet["manifest_size"]) or
            provider_version(manifest.stat()) != [int(v) for v in TCL.splitlist(packet["manifest_version"]) ]):
        refuse("SourceChanged", "Installed companion observation changed")
    return raw_manifest


def execute(packet):
    keys = {"schema", "parent_pid", "source_path", "source_size", "source_sha256", "source_version", "bundle_sha256", "runtime_sha256", "catalog_sha256"}
    provider_keys = {"schema", "parent_pid", "provider_id", "provider_version", "descriptor_path",
                     "descriptor_sha256", "descriptor_version", "manifest_basename", "manifest_size",
                     "manifest_sha256", "manifest_version", "bundle_sha256", "runtime_sha256", "catalog_sha256"}
    read_contract_request = packet.get("schema") == "gxtxt.mathematical.function-read-contract-request.v1"
    model_request = packet.get("schema") == "gxtxt.mathematical.provider-model-arguments-request.v1"
    resource_arguments_request = read_contract_request or model_request or packet.get("schema") == "gxtxt.mathematical.provider-resource-arguments-request.v1"
    arguments_request = resource_arguments_request or packet.get("schema") == "gxtxt.mathematical.provider-arguments-request.v1"
    provider_request = arguments_request or packet.get("schema") == "gxtxt.mathematical.provider-request.v1"
    if resource_arguments_request:
        provider_keys |= {"operation_id", "arguments_sha256", "source_path", "source_size", "source_sha256", "source_version"}
    elif arguments_request:
        provider_keys |= {"operation_id", "arguments_base64", "arguments_size", "arguments_sha256"}
    if read_contract_request:
        provider_keys.add('read_contract_manifest_sha256')
    if (set(packet) != (provider_keys if provider_request else keys) or
            (not provider_request and packet.get("schema") != "gxtxt.mathematical.structural-request.v1")):
        refuse("Control", "Unsupported worker control contract")
    if int(packet["parent_pid"]) != os.getppid():
        refuse("Ownership", "Worker parent differs from its original request owner")
    bundle_bytes = read_regular(ARTIFACTS / "implementation.json", 1048576, packet["bundle_sha256"])
    runtime_bytes = read_regular(ARTIFACTS / "runtime.json", 1048576, packet["runtime_sha256"])
    catalog_bytes = read_regular(ARTIFACTS / "catalog.json", 2097152, packet["catalog_sha256"])
    bundle = json.loads(bundle_bytes)
    runtime = json.loads(runtime_bytes)
    catalog = json.loads(catalog_bytes)
    if bundle["schema"] != "gxtxt.mathematical.worker-code.v1" or runtime["schema"] != "gxtxt.mathematical.local-runtime.v1" or catalog["schema"] != "gxtxt.mathematical.structural-catalog.v1":
        refuse("Unavailable", "Unsupported installed worker profile")
    # Capture the worker's actual installed code, independent of the release
    # inventory hashes. The same bytes must remain current for this request.
    installed_code = {}
    for row in bundle["files"]:
        path = framework_file(row["path"])
        before = identity(path.stat(follow_symlinks=False))
        size = before[6]
        if not 0 <= size <= 64 * 1024 * 1024:
            refuse("Unavailable", "Installed worker member exceeds its bound")
        raw = read_regular(path, size)
        if identity(path.stat(follow_symlinks=False)) != before or len(raw) != size:
            refuse("Unavailable", "Installed worker member changed during capture")
        installed_code[str(path)] = (before, size, sha(raw))
    portable = runtime.get("status") == PORTABLE_RUNTIME
    if portable:
        if runtime["executable"] != "configured:python" or runtime["files"] or runtime["executable_sha256"] is not None:
            refuse("Unavailable", "Invalid portable runtime declaration")
        if sys.version_info < (3, 10):
            refuse("Unavailable", "Python 3.10 or later is required")
        # No package version or binary hash is taken from the developer host.
        # The actual interpreter has to load the dependencies and execute the
        # existing schema/semantic contracts successfully.
        executable = Path(sys.executable).resolve(strict=True)
        executable_stamp = external_file_stamp(executable)
    else:
        if str(Path(sys.executable).resolve()) != runtime["executable"]:
            refuse("Unavailable", "Configured Python differs from the admitted local runtime")
        read_regular(Path(runtime["executable"]), 67108864, runtime["executable_sha256"])
    allowed_imports = set()
    for row in runtime["files"]:
        path = Path(row["path"])
        read_regular(path, row["size"], row["sha256"])
        allowed_imports.add(str(path))
    # Only fixed, code-pinned host modules are imported from the framework.
    sys.path.insert(0, str(FRAMEWORK / "core/python"))
    from gxtxt_python_source_observation_v1 import install as observe_original_sources, observations as original_source_observations
    observe_original_sources()
    sys.path.insert(0, str(FRAMEWORK / "core/mathematics"))
    from schema_dispatch_v1 import NativeJsonCodec, SchemaCatalog, SchemaDocument, OperatorBinding, StructuralError
    from scalar_semantics_v1 import check_scalar, ScalarSemanticError
    from definition_graph_v1 import DefinitionGraph, GraphSemanticError
    from provider_manifest_v1 import ProviderManifest, ProviderManifestError
    for module in tuple(sys.modules.values()):
        name = getattr(module, "__file__", None)
        if not portable and name and ("/dist-packages/" in name or "/site-packages/" in name) and str(Path(name)) not in allowed_imports:
            refuse("Unavailable", "The active runtime import footprint is not admitted")
    library = framework_file("core/workspace/libgxtxt_workspace.so")
    codec = NativeJsonCodec(library)
    documents = []
    for row in catalog["schemas"]:
        data = read_regular(framework_file(row["path"]), 1048576, row["sha256"])
        documents.append(SchemaDocument(row["schema_id"], row["sha256"], data))
    bindings = tuple(OperatorBinding(row["operator_id"], row["schema_id"], row["schema_sha256"]) for row in catalog["operators"])
    selected = SchemaCatalog(codec, tuple(documents), bindings)
    raw = provider_read(packet) if provider_request else source_read(packet)
    try:
        if provider_request:
            registration = catalog["provider_schema"]
            declaration = ProviderManifest(codec, selected, raw, registration["schema_id"],
                registration["sha256"], packet["provider_id"], packet["provider_version"])
            result = declaration.receipt()
            result.update({"descriptor_sha256": packet["descriptor_sha256"],
                           "bundle_sha256": sha(bundle_bytes), "runtime_sha256": sha(runtime_bytes),
                           "catalog_sha256": sha(catalog_bytes), "worker_pid": os.getpid(),
                           "process_group": os.getpgrp()})
            if arguments_request:
                if resource_arguments_request:
                    if not 1 <= int(packet["source_size"]) <= 16777216:
                        refuse("ArgumentInput", "Owned named argument bytes exceed16MiB")
                    if packet["arguments_sha256"] != packet["source_sha256"]:
                        refuse("ArgumentEncoding", "Argument and held Resource identities differ")
                    arguments = source_read(packet)
                else:
                    try:
                        size = int(packet["arguments_size"])
                        encoded = packet["arguments_base64"]
                        if not 1 <= size <= 32768 or len(encoded) > 43692:
                            refuse("ArgumentInput", "Named argument text exceeds the small control profile")
                        arguments = base64.b64decode(encoded, validate=True)
                    except (ValueError, TypeError):
                        refuse("ArgumentEncoding", "Named argument control has invalid encoding")
                    if (len(arguments) != size or sha(arguments) != packet["arguments_sha256"] or
                            base64.b64encode(arguments).decode("ascii") != encoded):
                        refuse("ArgumentEncoding", "Named argument bytes differ from the original request")
                prepared = declaration.prepare_arguments(packet["operation_id"], arguments)
                result = {"schema": "gxtxt.math.provider-arguments-result.v1",
                          "declaration": result, "arguments": prepared.receipt()}
                if read_contract_request:
                    # Current provider/argument proof is retained verbatim.
                    # Historical data is independently selected here, never
                    # borrowed from a Host assertion or substituted for code.
                    from gxtxt_function_read_contract_v1 import select as select_read_contract, ReadContractError
                    expected_operation = {'function.scalar_real_ast_v1': 'construct_function',
                                          'function.finite_sum_v1': 'construct_function',
                                          'function.functional_series_v1': 'construct_function',
                                          'function.piecewise_real_v1': 'construct_function',
                                          'function.physical_surface_v1': 'construct_function',
                                          'function.koren_static_6bx7_v1': 'construct_function',
                                          'function.fourier_partial_sum_v1': 'construct_function',
                                          'function.laplace_rectangular_pulse_v1': 'construct_function',
                                          'function.variational_quadratic_v1': 'construct_function',
                                          'function.accepted_polynomial_v1': 'construct_function',
                                          'function.accepted_pchip_v1': 'construct_function',
                                          'function.accepted_exponential_v1': 'construct_function',
                                          'function.accepted_callback_descriptor_v1': 'construct_function',
                                          'function.quantity_real_ast_v1': 'construct_function',
                                          'function.quantity_nested_polynomial_v1': 'construct_function',
                                          'function.quantity_pointwise_sum_v1': 'construct_function',
                                          'thyratron.ge_2d21_formal_v1': 'construct_function',
                                          'polynomial.scaled_binary64_v1': 'evaluate'}.get(packet['provider_id'])
                    if expected_operation is None or packet['operation_id'] != expected_operation:
                        refuse('ReadContractUnavailable', 'Historical read has no fixed scientific adapter')
                    collection = 'function_profiles' if expected_operation == 'construct_function' else 'retained_profiles'
                    if packet['provider_id'] == 'function.physical_surface_v1':
                        collection = 'physical_surface_profiles'
                    elif packet['provider_id'] == 'function.koren_static_6bx7_v1':
                        collection = 'koren_static_profiles'
                    elif packet['provider_id'] == 'function.fourier_partial_sum_v1':
                        collection = 'fourier_profiles'
                    elif packet['provider_id'] == 'function.laplace_rectangular_pulse_v1':
                        collection = 'laplace_pulse_profiles'
                    profiles = [row for row in catalog[collection] if row['provider_id'] == packet['provider_id']]
                    if len(profiles) != 1:
                        refuse('ReadContractUnavailable', 'Historical read has no unique current profile')
                    row = profiles[0]
                    current_profile_bytes = read_regular(framework_file(row['path']), 65536, row['sha256'])
                    current_profile = codec.decode(current_profile_bytes)
                    backend = current_profile['backend_manifest']
                    current_backend_bytes = read_regular(framework_file(backend['path']), 1048576, backend['sha256'])
                    def read_contract_file(relative, maximum, expected):
                        return read_regular(framework_file(relative), maximum, expected)
                    try:
                        contract = select_read_contract(catalog, packet['provider_id'],
                            packet['read_contract_manifest_sha256'], declaration.declaration(),
                            current_profile, codec.decode(current_backend_bytes), read_contract_file)
                        historical = ProviderManifest(codec, selected, contract['provider_bytes'],
                            registration['schema_id'], registration['sha256'], packet['provider_id'],
                            contract['provider']['provider_version'])
                        historical_prepared = historical.prepare_arguments(expected_operation, arguments)
                        if historical_prepared.named() != prepared.named():
                            refuse('ReadContractUnavailable', 'Current and historical argument structures differ')
                        model = {}
                        if expected_operation == 'evaluate':
                            from installed_retained_profile_v1 import check_installed_retained_model, InstalledProfileError
                            from retained_state_transport_v1 import RetainedTransportError
                            from scaled_polynomial_semantics_v1 import PolynomialStateError
                            from ordered_scalar_v1 import OrderedScalarError
                            try:
                                _, model = check_installed_retained_model(codec, selected, catalog['schemas'],
                                    historical, historical_prepared, contract['profile_bytes'])
                            except (InstalledProfileError, RetainedTransportError, PolynomialStateError, OrderedScalarError) as error:
                                refuse(error.code, str(error))
                        result = dict(schema='gxtxt.math.function-read-contract-result.v1', current=result,
                            read_contract=contract['reference'], historical_arguments=historical_prepared.receipt(),
                            historical_model=model)
                        # Recapture all package and scientific sources after
                        # the actual validation, retaining current profile pins.
                        select_read_contract(catalog, packet['provider_id'],
                            packet['read_contract_manifest_sha256'], declaration.declaration(),
                            current_profile, codec.decode(current_backend_bytes), read_contract_file)
                        read_regular(framework_file(row['path']), 65536, row['sha256'])
                        read_regular(framework_file(backend['path']), 1048576, backend['sha256'])
                    except ReadContractError as error:
                        refuse(error.code, str(error))
                if model_request:
                    # An original discovered provider plus a trusted catalog
                    # registration selects fixed code; data selects no path.
                    profiles = [row for row in catalog.get("retained_profiles", [])
                                if row["provider_id"] == packet["provider_id"]]
                    if len(profiles) != 1:
                        refuse("ProfileUnavailable", "No unique installed retained profile for this provider")
                    registered_profile = profiles[0]
                    profile_path = framework_file(registered_profile["path"])
                    profile_bytes = read_regular(profile_path, 65536, registered_profile["sha256"])
                    required_code = {"core/mathematics/installed_retained_profile_v1.py",
                                     "core/mathematics/retained_state_transport_v1.py",
                                     "core/mathematics/scaled_polynomial_semantics_v1.py",
                                     "core/mathematics/ordered_scalar_v1.py"}
                    if not required_code <= {row["path"] for row in bundle["files"]}:
                        refuse("ProfileUnavailable", "Retained rule dependencies lack original worker code pins")
                    from installed_retained_profile_v1 import check_installed_retained_model, InstalledProfileError
                    from retained_state_transport_v1 import RetainedTransportError
                    from scaled_polynomial_semantics_v1 import PolynomialStateError
                    from ordered_scalar_v1 import OrderedScalarError
                    try:
                        profile = codec.decode(profile_bytes)
                        rule = next(row for row in bundle["files"] if row["path"] == "core/mathematics/scaled_polynomial_semantics_v1.py")
                        if profile["rule_source_sha256"] != rule["sha256"]:
                            refuse("ProfileUnavailable", "Installed rule differs from the admitted code owner")
                        _, model_receipt = check_installed_retained_model(codec, selected, catalog["schemas"],
                                                                         declaration, prepared, profile_bytes)
                    except (InstalledProfileError, RetainedTransportError, PolynomialStateError, OrderedScalarError) as error:
                        refuse(error.code, str(error))
                    result.update(schema="gxtxt.math.provider-model-result.v1", model=model_receipt)
                    read_regular(profile_path, 65536, registered_profile["sha256"])
        else:
            result = structural_result(packet, codec, selected, raw, bundle_bytes, runtime_bytes, catalog_bytes)
    except ProviderManifestError as error:
        refuse(error.code, "Installed provider manifest declarations are inconsistent")
    except StructuralError as error:
        refuse(error.code, "Mathematical source fails its bounded installed structural contract")
    except ScalarSemanticError as error:
        refuse(error.code, "A scientific scalar encoding is invalid or unavailable")
    except GraphSemanticError as error:
        refuse(error.code, "Mathematical source graph is invalid")
    # Recheck bytes/pins after execution, not only before parsing.
    if provider_request:
        provider_read(packet)
        if resource_arguments_request:
            source_read(packet)
    else:
        source_read(packet)
    for name, expected in (("implementation.json", packet["bundle_sha256"]), ("runtime.json", packet["runtime_sha256"]), ("catalog.json", packet["catalog_sha256"])):
        read_regular(ARTIFACTS / name, 2097152 if name == "catalog.json" else 1048576, expected)
    for name, (stamp, size, digest) in installed_code.items():
        path = Path(name)
        read_regular(path, size, digest)
        if identity(path.stat(follow_symlinks=False)) != stamp:
            refuse("Unavailable", "Installed worker member changed during validation")
    for row in runtime["files"]:
        read_regular(Path(row["path"]), row["size"], row["sha256"])
    expected_python={name: row[2] for name,row in installed_code.items()}
    expected_python.update({row['path']:row['sha256'] for row in runtime['files']})
    for observed in original_source_observations().values():
        path=Path(observed['path'])
        expected = expected_python.get(str(path))
        if portable and expected is None and not path.is_relative_to(FRAMEWORK):
            expected = external_loaded_source(observed)
        if (not observed['cached_owner_current'] or
                expected!=observed['sha256'] or
                identity(path.stat(follow_symlinks=False))!=observed['physical_version']):
            refuse('LoadedSourceChanged','Loaded validation code differs from the same expected runtime/code profile')
    for module in tuple(sys.modules.values()):
        name = getattr(module, "__file__", None)
        if not portable and name and ("/dist-packages/" in name or "/site-packages/" in name) and str(Path(name)) not in allowed_imports:
            refuse("Unavailable", "Validation loaded an unadmitted runtime dependency")
    if portable and external_file_stamp(executable) != executable_stamp:
        refuse("LoadedSourceChanged", "Configured Python changed during validation")
    return result


def structural_result(packet, codec, selected, raw, bundle_bytes, runtime_bytes, catalog_bytes):
    """Original structural request behavior, with the same result contract."""
    from scalar_semantics_v1 import check_scalar
    from definition_graph_v1 import DefinitionGraph
    # Keep source decoding, complete node dispatch and graph/scalar checks as
    # the original branch. Provider requests never masquerade as Documents.
    encoding = "utf8_json"
    body = raw
    if raw.startswith(b"GXMF\r\n\x1a\n"):
        encoding = "mathematical_binary_v1"
        try:
            body = codec._tcl.call("::GX::workspaceNative", "mathematical_carrier_decode", raw).encode("utf-8")
        except (Refusal, MemoryError):
            raise
        except Exception:
            refuse("Carrier", "Mathematical binary header/hash/canonical body is invalid")
    value = codec.decode(body)
    provider = value.get('provider')
    pulse_provider = (type(provider) is dict
                      and provider.get('provider_id') == 'function.laplace_rectangular_pulse_v1')
    pulse_source = value.get('schema') == 'gxtxt.mathematical.function.laplace-pulse.v1'
    if pulse_source != pulse_provider:
        refuse('Definition', 'The formal pulse source must name its fixed installed provider')
    if pulse_source:
        object_schema = 'urn:gxtxt:mathematics:laplace-pulse-function:v1'
        rows = [row for row in json.loads(catalog_bytes)['schemas'] if row['schema_id'] == object_schema]
        if len(rows) != 1:
            refuse('Unavailable', 'The formal pulse has no unique installed source schema')
        selected.validate_document(body, object_schema, rows[0]['sha256'])
        policy = value['evaluation_policy']
        status = value['scientific_status']
        if (value['definition']['kind'] != 'expression_ast' or policy['operations'] != []
                or policy['default_action'] != 'notation_only' or policy['precision_intent'] != 'unavailable'
                or status['mathematical_class'] != 'formal_object'
                or status['evaluation_snapshot']['state'] != 'formal_only'):
            refuse('Definition', 'The pulse source requires the formal notation-only policy')
    definition = value.get("definition")
    if type(definition) is not dict or "nodes" not in definition or "root_node_id" not in definition:
        refuse("Definition", "A source definition and exact root/nodes are required")
    nodes = definition["nodes"]
    structural = selected.validate_nodes(json.dumps({"nodes": nodes}, ensure_ascii=False, separators=(",", ":")).encode())
    graph = DefinitionGraph(nodes, definition["root_node_id"]).receipt()
    literals = 0
    for node in nodes:
        if node["operator_id"] == "gxtxt.math.literal.scalar.v1":
            # No installed typed-REAL constant provider exists in this
            # initial structural profile; never accept payload declarations.
            check_scalar(node["attributes"]["value"])
            literals += 1
    result = {"schema": "gxtxt.mathematical.structural-result.v1", "raw_source_sha256": sha(raw),
              "canonical_source_sha256": codec.digest_value(value), "schema_snapshot_sha256": structural["schema_snapshot_sha256"],
              "node_count": graph["node_count"], "edge_count": graph["edge_count"], "maximum_path_nodes": graph["maximum_path_nodes"],
              "scalar_literals_checked": literals, "source_encoding": encoding, "bundle_sha256": sha(bundle_bytes), "runtime_sha256": sha(runtime_bytes),
              "catalog_sha256": sha(catalog_bytes), "worker_pid": os.getpid(), "process_group": os.getpgrp(),
              "structural_definition_valid": True, "mathematical_admission": False}
    if pulse_source:
        result['classification'] = 'formal'
    return result


def main():
    # Reuse the original group owner before importing validator dependencies.
    sys.path.insert(0, str(FRAMEWORK / "core/python"))
    from gxtxt_job_supervisor import request_process_group, tcl_result
    request_process_group()
    # This internal read-only service inherits the operating system's memory limits.
    resource.setrlimit(resource.RLIMIT_CPU, (10, 11))
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    def cpu_limit(*_):
        refuse("CpuLimit", "Mathematical structural request reached its CPU limit")
    signal.signal(signal.SIGXCPU, cpu_limit)
    global TCL
    import tkinter
    TCL = tkinter.Tcl()
    try:
        if len(sys.argv) != 1:
            refuse("Control", "The fixed structural worker has no caller command arguments")
        raw = sys.stdin.buffer.read(MAX_CONTROL + 1)
        if len(raw) > MAX_CONTROL:
            refuse("Control", "Worker control exceeds64KiB")
        response = {"ok": True, "result": execute(dictionary(raw.decode("utf-8")))}
    except Refusal as error:
        response = {"ok": False, "error_type": error.category, "error": str(error)[:2048]}
    except SystemExit:
        response = {"ok": False, "error_type": "cancelled", "error": "Mathematical structural request cancelled"}
    except (ImportError, FileNotFoundError):
        response = {"ok": False, "error_type": "Unavailable", "error": "Required local worker artifact is unavailable"}
    except MemoryError:
        response = {"ok": False, "error_type": "MemoryLimit", "error": "Insufficient available memory to validate the mathematical structure"}
    except Exception:
        response = {"ok": False, "error_type": "WorkerFailure", "error": "Mathematical structural request could not complete"}
    text = tcl_result(response)
    if len(text.encode("utf-8")) > 65536:
        text = tcl_result({"ok": False, "error_type": "OutputLimit", "error": "Worker response exceeds64KiB"})
    print(text, flush=True)


if __name__ == "__main__":
    # The fixed executable keeps its own request interpreter. The import guard
    # is separately loaded from held bytes after observation starts; aliasing
    # this already-running entry point would skip that genuine import boundary.
    main()
