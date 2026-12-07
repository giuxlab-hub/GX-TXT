#!/usr/bin/env python3
"""CORE transport shared by the Octave and Python script clients.

Bindings are loaded from API-owned files. This transport has no API-specific
dispatch and never accepts a Tcl command name from an Octave caller.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from __future__ import annotations

import base64
import configparser
import contextlib
import copy
import importlib.util
import json
import math
import hashlib
import stat
import os
import select
import signal
from pathlib import Path
import struct
import sys
import tempfile
import tkinter
import _tkinter
import time
import traceback
from gxtxt_string_wire_v1 import pack as _pack_string, unpack as _unpack_string
import uuid

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "core" / "python"))
from gxtxt_python_source_observation_v1 import install as _observe_original_python_sources
_observe_original_python_sources()

try:
    import numpy as np
except ImportError:
    np = None


sys.modules.setdefault("gxtxt_script_bridge_server", sys.modules[__name__])


class CallbackArgument:
    """One consumer-owned constant inside a live callback evaluation sequence."""
    def __init__(self, reference, value):
        self.owner = reference.identifier
        self.value = value
        self.identifier = uuid.uuid4().hex
        self.sent = False
        self.active = True


def _callback_resource_ids(value):
    if isinstance(value, NumericArray) and value.origin_resource_id is not None:
        return {value.origin_resource_id}
    if isinstance(value, dict):
        return set().union(*(_callback_resource_ids(v) for v in value.values()))
    if isinstance(value, (list, tuple)):
        return set().union(*(_callback_resource_ids(v) for v in value))
    return set()


class BridgeError(Exception):
    def __init__(self, identifier: str, message: str):
        super().__init__(message)
        self.identifier = identifier


class NumericArray:
    # Only buffers validated in this Bridge execution supply a managed origin.
    origin_resource_id = None

    def __init__(self, values, shape=None, dtype=None):
        # Legacy list adapters describe double vectors. Typed source buffers
        # carry their own dtype; scientific casts belong to the math owner.
        if np is not None:
            if dtype is None and not isinstance(values, np.ndarray): dtype = '<f8'
            if dtype == 'bool' and not isinstance(values, np.ndarray):
                # NumPy considers every nonempty string true, including "0".
                tokens = [str(v).lower() for v in values]
                if any(v not in ('0', '1', 'false', 'true') for v in tokens):
                    raise ValueError('invalid canonical boolean token')
                values = [v in ('1', 'true') for v in tokens]
            self.values = np.asarray(values, dtype=dtype).reshape(-1)
            self.dtype = self.values.dtype.name
        else:
            if dtype not in (None, 'float64', '<f8'):
                raise BridgeError('GXTXT:ScriptBridge:Dependency', 'typed arrays require NumPy')
            self.values = [float(v) for v in values]; self.dtype = 'float64'
        self.shape = list(shape if shape is not None else [len(self.values), 1])
        if math.prod(self.shape) != len(self.values):
            raise ValueError("numeric array shape does not match its values")


def numeric_column_tokens(values, dtype):
    """Adapt canonical text cells without conflating missing cells with NaN.

    Float placeholders are NaN and the optional exact missing mask accompanies
    the array. Integer and boolean columns require nonmissing representable
    values; there is no fabricated integer sentinel.
    """
    missing = [str(v).strip() == '' for v in values]
    mask = None
    if any(missing):
        if dtype not in ('float32', 'float64'):
            raise BridgeError('GXTXT:ScriptBridge:Transport', 'Missing integer/boolean cells need a nullable storage contract')
        values = ['nan' if absent else value for value, absent in zip(values, missing)]
        mask = NumericArray(missing, dtype='bool')
    return NumericArray(values, dtype=dtype), mask


class CallbackRef:
    def __init__(self, identifier):
        self.identifier = identifier


class ResourceNumericArray(NumericArray):
    """CORE-owned lazy buffer; a response can forward it without materializing."""
    def __init__(self, host, resource):
        resource = host.as_dict(resource)
        descriptor = {k:resource[k] for k in ('dtype','endian','order','resource_id')}
        descriptor.update({k:int(resource[k]) for k in ('version','count','byte_count')})
        descriptor['shape'] = [int(x) for x in str(resource['shape']).split(';')]
        self._initialize(resource['resource_root'], descriptor)

    @classmethod
    def from_descriptor(cls, root, descriptor):
        value = cls.__new__(cls)
        value._initialize(root, descriptor)
        return value

    def _initialize(self, root, descriptor):
        scope = os.environ.get('GXTXT_BRIDGE_WORKSPACE')
        if not scope or Path(root).resolve() != Path(scope).resolve():
            raise BridgeError('GXTXT:ScriptBridge:Transport', 'Dataset buffer is outside the execution scope')
        from gxtxt_scientific_binary_v1 import validate_buffer
        validate_buffer(root, descriptor)
        self.root = Path(scope)
        self.shape = list(descriptor['shape'])
        self.dtype = descriptor['dtype']
        self.descriptor = dict(descriptor, shape=self.shape)
        self.origin_resource_id = descriptor['resource_id']
        self._values = None

    @property
    def values(self):
        if self._values is None:
            from gxtxt_scientific_binary_v1 import read_buffer
            self._values = read_buffer(self.root, self.descriptor).ravel(order='F')
        return self._values


def decode_value(value):
    if not isinstance(value, dict) or "kind" not in value:
        raise BridgeError("GXTXT:ScriptBridge:Transport", "missing typed bridge value")
    kind = value["kind"]
    if kind == "null":
        if set(value) != {"kind"}:
            raise BridgeError("GXTXT:ScriptBridge:Transport", "invalid null bridge value")
        return None
    if kind == "callback":
        return CallbackRef(str(value["id"]))
    if kind == "string":
        try:
            return _unpack_string(value)
        except ValueError as error:
            raise BridgeError('GXTXT:ScriptBridge:Transport', str(error)) from error
    if kind == "logical":
        return bool(value["value"])
    if kind == "integer_scalar":
        return int(value["value"])
    if kind == "numeric_scalar":
        return float(value["value"])
    if kind == "numeric_array":
        shape = [int(x) for x in value["shape"]]
        if "binary" in value:
            from gxtxt_scientific_binary_v1 import envelope_buffer_shape, wire_descriptor
            descriptor = wire_descriptor(value['binary'])
            root = os.environ.get("GXTXT_BRIDGE_WORKSPACE")
            if not root or descriptor.get("shape") != envelope_buffer_shape(value["shape"], descriptor.get("version")):
                raise BridgeError("GXTXT:ScriptBridge:Transport", "binary argument scope or shape mismatch")
            resource = ResourceNumericArray.from_descriptor(root, descriptor)
            if not shape:
                # The v2 buffer holds one element. Keep the public NumPy rank and dtype.
                result = NumericArray(resource.values, shape)
                result.origin_resource_id = resource.origin_resource_id
                return result
            return resource
        if "binary_path" in value:
            path = Path(value["binary_path"])
            if path.is_symlink() or not path.is_file() or (hasattr(os, 'getuid') and path.stat().st_uid != os.getuid()):
                raise BridgeError("GXTXT:ScriptBridge:Transport", "legacy numeric resource owner/type mismatch")
            scope = os.environ.get("GXTXT_BRIDGE_WORKSPACE")
            if scope and path.parent.resolve() != Path(scope).resolve():
                raise BridgeError("GXTXT:ScriptBridge:Transport", "numeric resource escapes owned workspace")
            if path.stat().st_size != 8 * math.prod(shape):
                raise BridgeError("GXTXT:ScriptBridge:Transport", "binary numeric payload length mismatch")
            raw = path.read_bytes()
            values = np.frombuffer(raw, dtype="<f8") if np is not None else struct.unpack("<" + "d" * math.prod(shape), raw)
        else:
            values = [float(v) for v in value["values"]]
        return NumericArray(values, shape)
    if kind == "cell":
        from gxtxt_cell_v1 import CellArray, cell_shape
        if 'shape' in value:
            try:
                shape = cell_shape(value['shape'], len(value['items']))
            except ValueError as error:
                raise BridgeError('GXTXT:ScriptBridge:Transport', str(error)) from error
            return CellArray([decode_value(v) for v in value['items']], shape)
        return [decode_value(v) for v in value["items"]]
    if kind == "struct":
        return {k: decode_value(v) for k, v in value["fields"].items()}
    if kind == "struct_array":
        return [decode_value(v) for v in value["items"]]
    raise BridgeError("GXTXT:ScriptBridge:Transport", f"unsupported bridge value kind {kind}")


def encode_value(value, arrays=None):
    if arrays is None: arrays = {}
    if value is None:
        return {"kind": "null"}
    if isinstance(value, NumericArray):
        key = id(value)
        if key in arrays:
            return {'kind': 'numeric_array_ref', 'array_id': arrays[key]}
        array_id = str(len(arrays)); arrays[key] = array_id
        result = {"kind": "numeric_array", "shape": value.shape, 'array_id': array_id}
        if isinstance(value, ResourceNumericArray) and os.environ.get('GXTXT_BRIDGE_TYPED_DESCRIPTORS') == '1':
            result['binary'] = value.descriptor
            return result
        if len(value.values) > 64 or value.dtype != 'float64':
            scope = os.environ.get("GXTXT_BRIDGE_WORKSPACE")
            if scope and np is not None and os.environ.get("GXTXT_BRIDGE_TYPED_DESCRIPTORS") == "1":
                from gxtxt_scientific_binary_v1 import write_buffer
                result["binary"] = write_buffer(scope, value.values.reshape(value.shape, order="F"))
                return result
            if value.dtype != 'float64':
                raise BridgeError('GXTXT:ScriptBridge:Transport', 'typed result requires descriptor-capable client')
            fd, path = tempfile.mkstemp(prefix="gxtxt-script-result-", suffix=".bin", dir=scope)
            with os.fdopen(fd, "wb") as stream:
                stream.write(value.values.tobytes() if np is not None else struct.pack("<" + "d" * len(value.values), *value.values))
            result["binary_path"] = path
        else:
            result["values"] = [format(v, ".17g") for v in value.values]
        return result
    if isinstance(value, bool):
        return {"kind": "logical", "value": value}
    if isinstance(value, int):
        return {"kind": "integer_scalar", "value": str(value)}
    if isinstance(value, float):
        return {"kind": "numeric_scalar", "value": format(value, ".17g")}
    if isinstance(value, str):
        try:
            return _pack_string(value)
        except ValueError as error:
            raise BridgeError('GXTXT:ScriptBridge:Transport', str(error)) from error
    if isinstance(value, dict):
        return {"kind": "struct", "fields": {str(k): encode_value(v, arrays) for k, v in value.items()}}
    if isinstance(value, (tuple, list)):
        from gxtxt_cell_v1 import CellArray
        result = {"kind": "cell", "items": [encode_value(v, arrays) for v in value]}
        if isinstance(value, CellArray):
            result['shape'] = list(value.validated_shape())
        return result
    raise BridgeError("GXTXT:ScriptBridge:Transport", f"unsupported provider result type {type(value).__name__}")


FUNCTION_SERVICE_OPERATIONS = {
    'mathematical-function-read': frozenset({'read_dataset_function'}),
    'mathematical-function-inspect': frozenset({'inspect_dataset_function'}),
    'mathematical-algebra': frozenset({'read_dataset_function', 'list_algebra_operations', 'apply_algebra_operation',
                                       'evaluate_dataset_function', 'evaluate_dataset_function_tangent', 'evaluate_dataset_function_derivative'}),
    'algebra-publication': frozenset({'publish_function'}),
}


def discover_registrations(core_service="", session="", *, capture_source=None):
    """Installed registration metadata only; shared with actual execution.

    Imports provider declaration modules and validates their original ownership
    contracts. Never constructs Host or invokes a registered operation.
    """
    bindings = {}; modules = {}
    files = list(sorted((ROOT / "core" / "script_bindings").glob("*.py")))
    # Plugin Installer staging and rollback directories are hidden siblings
    # of installed modules. They are NOT active module owners and must not
    # register Script Bridge APIs (or block unrelated CORE service preflights).
    module_root = ROOT / "plugins" / "modules"
    for pattern in ("*/api/script_bridge_binding.py",
                    "*/api/script_bridge_binding_v[0-9]*.py"):
        files.extend(path for path in sorted(module_root.glob(pattern))
                     if not path.parent.parent.name.startswith("."))
    if core_service:
        # Same registration and invocation as real Jobs, without Session
        # creation, callback registration or a numerical worker.
        files = [ROOT / "core" / "script_bindings" / "statistical_result_semantics.py"]
        if core_service == "scientific_presentation":
            files.append(ROOT / "core" / "script_bindings" / "dataset_metadata.py")
        elif core_service in FUNCTION_SERVICE_OPERATIONS:
            files = [ROOT/'core/script_bindings/mathematical_model_provider.py',
                     ROOT/'plugins/modules/math.numeric/api/script_bridge_binding.py']
    for index, path in enumerate(files):
        name = f"gxtxt_script_binding_{index}"
        spec = importlib.util.spec_from_file_location(name, path)
        module = importlib.util.module_from_spec(spec)
        if capture_source is None:
            spec.loader.exec_module(module)
        else:
            # The execution host supplies its original native capture owner.
            # Compile the HELD bytes, not a second pathname read or a pyc cache.
            # Source data and RPC arguments cannot supply this trusted callback.
            raw, identity = capture_source(path)
            exec(compile(raw, str(path), "exec", dont_inherit=True), module.__dict__)
            module.__gxtxt_registration_capture__ = identity
        registrations = getattr(module, "REGISTRATIONS", None)
        if registrations is None:
            registrations = [module.REGISTRATION]
        for registration in registrations:
            descriptor = dict(registration)
            api_id = descriptor["api_id"]
            if core_service in FUNCTION_SERVICE_OPERATIONS and api_id == 'MATHEMATICAL_MODEL_PROVIDER_API_v1':
                descriptor['operations']={key:value for key,value in descriptor['operations'].items() if key in FUNCTION_SERVICE_OPERATIONS[core_service]}
            if core_service == "scientific_presentation" and api_id == "STATISTICAL_RESULT_SEMANTICS_API_v1":
                descriptor["operations"] = {key: value for key, value in descriptor["operations"].items() if key != "store_columns"}
            if core_service == "scientific_presentation" and api_id == "DATASET_METADATA_API_v1":
                allowed = {"coordinate_snapshot_values", "coordinate_snapshot_view_range", "coordinate_snapshot_affine_plan"}
                if session:
                    allowed.update({"coordinate_read", "coordinate_inspect", "coordinate_validate"})
                descriptor["operations"] = {key: value for key, value in descriptor["operations"].items() if key in allowed}
            if api_id in bindings:
                raise BridgeError("GXTXT:ScriptBridge:Transport", f"duplicate script binding {api_id}")
            for key in ("api_version", "provider_kind", "provider_id", "documentation_ref", "operations"):
                if key not in descriptor:
                    raise BridgeError("GXTXT:ScriptBridge:Transport", f"incomplete script binding {api_id}: {key}")
            if descriptor["provider_kind"] == "module":
                provider = descriptor["provider_id"]
                module_dir = ROOT / "plugins" / "modules" / provider
                if path.parent.parent != module_dir:
                    raise BridgeError("GXTXT:ScriptBridge:Transport", f"binding ownership mismatch for {api_id}")
                declared = configparser.ConfigParser(interpolation=None)
                declared.read(module_dir / "module.ini", encoding="utf-8")
                section = f"public_api.{api_id}"
                ids = declared.get("public_apis", "ids", fallback="").split(";")
                if api_id not in ids or not declared.has_section(section):
                    raise BridgeError("GXTXT:ScriptBridge:Transport", f"{provider} does not declare {api_id}")
                actual_version = declared.getint(section, "api_version", fallback=-1)
                if actual_version != descriptor["api_version"]:
                    raise BridgeError("GXTXT:ScriptBridge:Transport", f"API version mismatch for {api_id}")
                descriptor["capabilities"] = [item for item in declared.get(section, "capabilities", fallback="").split(";") if item]
            descriptor.setdefault("capabilities", [])
            descriptor["script_available"] = True
            for op_id, op in descriptor["operations"].items():
                if (not isinstance(op, dict) or op.get("name") != op_id or
                    "arguments" not in op or "result_contract" not in op or "summary" not in op):
                    raise BridgeError("GXTXT:ScriptBridge:Transport", f"invalid operation descriptor {api_id}/{op_id}")
            bindings[api_id] = descriptor
            modules[api_id] = module

    return bindings, modules


def require_bindings(bindings, requirements):
    if not isinstance(requirements, list):
        raise BridgeError("GXTXT:ScriptBridge:InvalidArguments", "requirements must be a cell/list")
    for item in requirements:
        if isinstance(item, str):
            item = {"api_id": item}
        if not isinstance(item, dict) or not item.get("api_id"):
            raise BridgeError("GXTXT:ScriptBridge:InvalidArguments", "each API requirement needs api_id")
        api_id = item["api_id"]
        descriptor = bindings.get(api_id)
        if descriptor is None:
            raise BridgeError("GXTXT:ScriptBridge:UnknownAPI", f"required script-callable API is unavailable: {api_id}")
        for key in ("api_version", "provider_kind", "provider_id"):
            if key in item and (float(item[key]) != float(descriptor[key]) if key == "api_version" else str(item[key]) != str(descriptor[key])):
                requested = int(item[key]) if key == "api_version" else item[key]
                raise BridgeError("GXTXT:ScriptBridge:InvalidArguments", f"required {api_id} {key}={requested} is unavailable (found {descriptor[key]})")
        requested = item.get("capabilities", [])
        if isinstance(requested, str):
            requested = [requested]
        for capability in requested:
            if capability not in descriptor["capabilities"]:
                raise BridgeError("GXTXT:ScriptBridge:InvalidArguments", f"required {api_id} capability is unavailable: {capability}")
    return True

class Host:
    def __init__(self, runtime_path: Path, *, preview_api_preflight=False):
        self._catalog_retired = False
        try:
            self._initialize(runtime_path, preview_api_preflight=preview_api_preflight)
        except BaseException as primary:
            # Discovery and Session validation can consult the Catalog before
            # the request loop owns this interpreter. Preserve startup errors.
            if hasattr(self, "tcl"):
                try:
                    self._close_catalog(None)
                except Exception as cleanup_error:
                    primary.add_note(f"Bridge startup Catalog cleanup failed: {cleanup_error}")
            raise

    def _initialize(self, runtime_path, *, preview_api_preflight):
        if not runtime_path.is_file():
            raise BridgeError("GXTXT:ScriptBridge:InvalidArguments", "runtime configuration does not exist")
        self.runtime_path = runtime_path.resolve()
        self.config = configparser.ConfigParser(interpolation=None, strict=False)
        self.config.optionxform = str
        with self.runtime_path.open(encoding="utf-8") as stream:
            self.config.read_file(stream)
        self.core_service = self.config.get("runtime", "core_service", fallback="")
        if self.core_service not in ("", "statistical_result_semantics", "scientific_presentation", *FUNCTION_SERVICE_OPERATIONS):
            raise BridgeError("GXTXT:ScriptBridge:InvalidArguments", "unknown stateless CORE service")
        self.session = self.config.get("runtime", "session", fallback="")
        if (self.session and not Path(self.session).is_dir()) or (not self.core_service and not self.session):
            raise BridgeError("GXTXT:ScriptBridge:InvalidArguments", "runtime Session is unavailable")
        self.module_id = self.config.get("runtime", "module_id", fallback="")
        self.run_id = self.config.get("runtime", "run_id", fallback="") or uuid.uuid4().hex
        self.operation = self.config.get("runtime", "operation", fallback="run")
        if self.core_service in FUNCTION_SERVICE_OPERATIONS:
            from gxtxt_script_inspection import result_origin, run_directory
            runtime={section:dict(self.config[section]) for section in self.config.sections()}
            if not self.session or os.environ.get('GXTXT_NATIVE_WORKSPACE_ACCESS')!='read_only':
                raise BridgeError('GXTXT:ScriptBridge:Ownership','Function read requires its original Session-bound read-only execution')
            with run_directory(self.session,self.run_id) as (directory,_):
                origin=result_origin(directory,runtime.get('config',{}),runtime)
            expected_origin = 'dataset_publication' if self.core_service == 'algebra-publication' else 'core_service'
            if origin != expected_origin:
                raise BridgeError('GXTXT:ScriptBridge:Ownership','The fixed function-read source or runtime identity changed')
        preview_preparation = (
            self.config.get("job_origin", "classification", fallback="") == "core_service" and
            self.config.get("job_origin", "service_id", fallback="") == "dataset-preview" and
            self.config.get("config", "source_mode", fallback="") == "core_service" and
            self.config.get("config", "registered_script", fallback="") == "core-service:dataset-preview")
        fixed_preview_requirement = (
            preview_preparation and not self.core_service and self.config.has_section("preview_activation") and
            self.config.get("config", "required_apis", fallback="") == "DATASET_PREVIEW_API_v1")
        if preview_api_preflight:
            if not fixed_preview_requirement or not self.config.has_option("module_state", "enabled"):
                raise BridgeError("GXTXT:ScriptBridge:Ownership", "No fixed Preview API preflight with an explicit Module selection")
            # Only this original current service and its exact copied script
            # may use a registration-only Host. This object issues no calls.
            self._require_preview_origin()
        self.tcl = tkinter.Tcl()
        with contextlib.redirect_stdout(sys.stderr):
            self.tcl.call("set", "argv0", "__not_main__")
            self.tcl.call("source", str(ROOT / "gxtxt_pipeline.tcl"))
            if preview_preparation:
                # This process prepares an existing Preview Job; Session load
                # notifications must not recursively request more Preview Jobs.
                # The full frozen-origin check below still precedes activation.
                self.tcl.call("set", "::GX::PreviewCache::worker", 1)
            self.tcl.call("::GX::defaults")
            self.tcl.call("::GX::loadModuleCatalog")
            self.tcl.call("set", "::GX::currentSession", self.session)
            # Requirements for this one CORE binding do not depend on
            # Manifest or Registry values. Its execution Host still loads
            # both from the current Session before it permits any action.
            if not preview_api_preflight and (not self.core_service or
                    (self.core_service in ("scientific_presentation", *FUNCTION_SERVICE_OPERATIONS) and self.session)):
                manifest = Path(self.session) / "metadata" / "manifest.ini"
                if manifest.is_file():
                    self.tcl.call("::GX::loadManifest", str(manifest))
                self.tcl.call("::GX::loadDatasetRegistry", self.session)
            self.tcl.call("set", "::GX::currentSession", self.session)
            if self.config.has_section("module_state") and self.config.has_option("module_state", "enabled"):
                # The existing Job preparer captures the submitting host's
                # actual Module selection for Python, Octave and C++ alike.
                # Restore via the same Module authority in this worker only;
                # an older saved Session Manifest must not replace live grants.
                selection = self.tcl.call("::GX::iniUnescape", self.config.get("module_state", "enabled"))
                if preview_api_preflight:
                    selected = self.tcl.splitlist(self.tcl.call("::GX::splitList", selection))
                    known = set(self.tcl.splitlist(self.tcl.call("set", "::GX::moduleOrder")))
                    if ((not selected and selection != "") or len(selected) != len(set(selected)) or
                            not set(selected).issubset(known)):
                        raise BridgeError("GXTXT:ScriptBridge:Ownership", "Preview preflight Module selection requires the full owner")
                self.tcl.call("::GX::applyModuleSelection", selection)
            if self.config.has_section("preview_activation"):
                # Private runtime transport written only by the installed CORE
                # Preview request preparer. Public cache arguments grant none.
                if (self.config.get("job_origin", "classification", fallback="") != "core_service" or
                        self.config.get("job_origin", "service_id", fallback="") != "dataset-preview" or
                        self.config.get("config", "source_mode", fallback="") != "core_service" or
                        self.config.get("config", "registered_script", fallback="") != "core-service:dataset-preview"):
                    raise BridgeError("GXTXT:ScriptBridge:Ownership", "Preview activation requires the private CORE Preview runtime")
                self._require_preview_origin()
                snapshot = self.tcl.call("::GX::iniUnescape", self.config.get("preview_activation", "snapshot"))
                self.tcl.call("::GX::_datasetPreviewActivationApply", snapshot)
            # Tcl writes to the process descriptor directly; Python's
            # redirect_stdout cannot protect the JSON response channel.
            self.tcl.eval('''
                rename ::puts ::GX::BridgeOriginalPuts
                proc ::puts {args} {
                    set channelIndex 0
                    if {[lindex $args 0] eq "-nonewline"} {set channelIndex 1}
                    if {[llength $args] == $channelIndex + 1} {
                        set args [linsert $args $channelIndex stderr]
                    } elseif {[lindex $args $channelIndex] eq "stdout"} {
                        lset args $channelIndex stderr
                    }
                    tailcall ::GX::BridgeOriginalPuts {*}$args
                }
            ''')
        self.bindings = {}
        self.modules = {}
        self.handles = {}
        self._bridge_resource = None
        scope = os.environ.get("GXTXT_BRIDGE_WORKSPACE")
        if scope and os.environ.get("GXTXT_BRIDGE_CLIENT_OWNS_RESOURCE") != "1":
            try:
                from gxtxt_resource_manager import ResourceManager
                self._bridge_resource_manager = ResourceManager()
                # The client owns this scope; observation never authorizes deletion.
                self._bridge_resource = self._bridge_resource_manager.observe(scope, "script_bridge", category="temporary", job_id=self.run_id, session=self.session)
            except ImportError:
                pass
        self.callbacks = set()
        self.callback_resources = set()
        self._discover()
        if fixed_preview_requirement:
            # Do not adopt registration evidence from the other process.
            # The real Host must still check the actual fresh binding.
            self.require([{"api_id": "DATASET_PREVIEW_API_v1"}])
        if preview_api_preflight:
            self.require([{"api_id": "DATASET_PREVIEW_API_v1", "api_version": 1,
                           "provider_kind": "core", "provider_id": "dataset_preview"}])
            if not self._registration_capture_available:
                raise BridgeError("GXTXT:ScriptBridge:RegistrationSource", "Preview preflight requires native source capture")
        self.release_read_only_workspace()

    def _require_preview_origin(self):
        from gxtxt_script_inspection import result_origin, run_directory
        runtime = {section: dict(self.config[section]) for section in self.config.sections()}
        with run_directory(self.session, self.run_id) as (directory, _):
            origin = result_origin(directory, runtime.get("config", {}), runtime)
        if origin != "core_service":
            raise BridgeError("GXTXT:ScriptBridge:Ownership", "Preview activation source identity changed")

    def admit_direct(self, execution):
        """Admit a protected host-issued context without inventing Script identity.

        The optional adapter owns client authentication/grants. This connection
        retains the original dispatcher, provider checks, Session and codec.
        """
        context = dict(self.config.items("direct_invocation")) if self.config.has_section("direct_invocation") else {}
        if (context.get("schema") != "gxtxt.direct_bridge_context.v1" or
                not context.get("client_id") or not context.get("context_id") or
                set(execution) != {"invocation_profile", "client_id", "context_id"} or
                execution.get("client_id") != context["client_id"] or
                execution.get("context_id") != context["context_id"] or self.core_service):
            raise BridgeError("GXTXT:ScriptBridge:Ownership", "Direct invocation requires its exact admitted host context")
        identity = self.runtime_path.stat()
        parent = self.runtime_path.parent.stat()
        if (not stat.S_ISREG(identity.st_mode) or stat.S_IMODE(identity.st_mode) != 0o600 or
                stat.S_IMODE(parent.st_mode) != 0o700 or
                hasattr(os, "getuid") and (identity.st_uid != os.getuid() or parent.st_uid != os.getuid())):
            raise BridgeError("GXTXT:ScriptBridge:Ownership", "Direct invocation context must be private to the local owner")
        if (not self.session or not Path(self.session, "metadata", "manifest.ini").is_file() or
                self.module_id or self.config.has_section("registered_callable") or
                self.config.get("config", "registered_script", fallback="") or
                self.config.get("config", "script_sha256", fallback="")):
            raise BridgeError("GXTXT:ScriptBridge:Ownership", "Direct invocation has a Session context and no registered Script source")
        self.direct_invocation = context
        return True

    def refresh_direct_grants(self):
        """Read only the same protected host context's current grants.

        The transport may revoke privileges or approve an exact source while
        an existing managed article build is still active in this host.
        Neither Session nor provider/source identity can change by this route.
        """
        with self.runtime_path.open(encoding="utf-8") as stream:
            fresh = configparser.ConfigParser(interpolation=None, strict=False)
            fresh.optionxform = str
            fresh.read_file(stream)
            identity = os.fstat(stream.fileno())
        if (stat.S_IMODE(identity.st_mode) != 0o600 or not stat.S_ISREG(identity.st_mode) or
                hasattr(os, "getuid") and identity.st_uid != os.getuid() or
                stat.S_IMODE(self.runtime_path.parent.stat().st_mode) != 0o700 or
                fresh.get("runtime", "session", fallback="") != self.session or
                not fresh.has_section("direct_invocation")):
            raise BridgeError("GXTXT:ScriptBridge:Ownership", "Direct context authority changed")
        context = dict(fresh.items("direct_invocation"))
        if any(context.get(key) != self.direct_invocation[key] for key in ("schema", "client_id", "context_id")):
            raise BridgeError("GXTXT:ScriptBridge:Ownership", "Direct context principal or lifetime changed")
        self.config["direct_invocation"] = context
        self.direct_invocation = context

    def release_read_only_workspace(self):
        """End this request's committed snapshot before lengthy computation.

        Default interactive/writable hosts retain their existing lifetime.
        Read-only computational hosts reopen the same owner for the next API
        request; they never retain a WAL reader throughout a Numeric calculation.
        """
        if os.environ.get("GXTXT_NATIVE_WORKSPACE_ACCESS") == "read_only":
            self.tcl.call("::GX::nativeWorkspaceCloseSession")

    def _discover(self):
        # Preserve the original non-document Bridge profile when the optional
        # native source capability is unavailable. Such a host cannot certify
        # a registration source; ordinary original invocation stays unchanged.
        try:
            self.call("::GX::documentNativeEnsure")
            self._registration_capture_available = bool(self.tcl.call("info", "commands", "::GX::NativeDocument::sourceCapture"))
        except Exception:
            self._registration_capture_available = False
        self.bindings, self.modules = discover_registrations(
            self.core_service, self.session,
            capture_source=self._capture_registration_source if self._registration_capture_available else None)
        self._loaded_registration_sources = {
            api: copy.deepcopy(getattr(module, "__gxtxt_registration_capture__", None))
            for api,module in self.modules.items()}
        for descriptor in self.bindings.values():
            # Registration and effective provider activation are different
            # facts. Keep every original export; its owner still admits calls.
            descriptor["callability"] = "original_owner_context_and_argument_admission"
            if descriptor["provider_kind"] == "module":
                provider = descriptor["provider_id"]
                descriptor["provider_version"] = str(self.call("::GX::moduleField", provider, "version", ""))
                descriptor["provider_enabled"] = bool(self.tcl.getboolean(self.call("::GX::moduleIsEnabled", provider)))
                descriptor["availability"] = "registered_provider_enabled" if descriptor["provider_enabled"] else "registered_provider_disabled"
            else:
                descriptor["availability"] = "registered_core_owner"

    def _capture_registration_source(self, path):
        """Capture installed entry bytes via the original safe native owner.

        No Session, Document, Resource or arbitrary consumer pathname grants
        authority. The discovery owner selects paths under the fixed framework.
        Returned bytes are compiled directly; identity is kept host-private.
        """
        path = Path(path)
        try:
            relative = path.relative_to(ROOT)
        except ValueError:
            raise BridgeError("GXTXT:ScriptBridge:RegistrationSource", "Registration entry is outside the installed framework") from None
        if path.is_absolute() is False or ".." in relative.parts:
            raise BridgeError("GXTXT:ScriptBridge:RegistrationSource", "Registration entry requires its fixed installed identity")
        try:
            self.call("::GX::documentNativeEnsure")
            captured = self.call("::GX::NativeDocument::sourceCapture", str(path))
        except Exception as error:
            raise BridgeError("GXTXT:ScriptBridge:RegistrationSource", "Original native owner could not capture the installed registration entry") from error
        raw = self.tcl.call("dict", "get", captured, "bytes")
        if type(raw) is not bytes or not 1 <= len(raw) <= 4194304:
            raise BridgeError("GXTXT:ScriptBridge:RegistrationSource", "Native registration capture did not preserve byte-array identity")
        physical = self.tcl.call("dict", "get", captured, "identity")
        fields = ("device", "inode", "mode", "uid", "gid", "links", "size", "mtime_ns", "ctime_ns")
        identity = {
            "relative_path": relative.as_posix(),
            "raw_sha256": str(self.tcl.call("::GX::NativeDocument::snapshotCache", "digest", raw)),
            "physical_version": tuple(str(self.tcl.call("dict", "get", physical, field)) for field in fields),
        }
        return raw, identity

    def registered_operation_snapshot(self, api_id, operation):
        """Read actual loaded executable registration, never reference rows.

        This is an internal authority observation for trusted CORE adapters.
        It does not admit arguments, invoke an operation, certify mathematics
        or replace the actual provider's original context/permission checks.
        """
        if (type(api_id) is not str or type(operation) is not str
                or not 1 <= len(api_id) <= 128 or not 1 <= len(operation) <= 128):
            raise BridgeError("GXTXT:ScriptBridge:InvalidArguments", "Registration identity requires exact text IDs")
        if api_id not in self.bindings:
            raise BridgeError("GXTXT:ScriptBridge:UnknownAPI", "Requested executable API is not registered")
        descriptor = self.bindings[api_id]
        if operation not in descriptor["operations"]:
            raise BridgeError("GXTXT:ScriptBridge:UnknownOperation", "Requested executable operation is not registered")
        held = self._loaded_registration_sources.get(api_id)
        if held is None:
            raise BridgeError("GXTXT:ScriptBridge:RegistrationSource", "Loaded registration lacks captured entry-source identity")
        _, current = self._capture_registration_source(ROOT / held["relative_path"])
        if current != held:
            raise BridgeError("GXTXT:ScriptBridge:RegistrationChanged", "Loaded operation entry source changed; recreate the original execution context")
        provider_enabled = True
        if descriptor["provider_kind"] == "module":
            provider_enabled = bool(self.tcl.getboolean(self.call("::GX::moduleIsEnabled", descriptor["provider_id"])))
        return {
            "schema": "gxtxt.script.registered-operation-snapshot.v1",
            "api_id": api_id, "api_version": descriptor["api_version"],
            "provider_kind": descriptor["provider_kind"], "provider_id": descriptor["provider_id"],
            "provider_enabled": provider_enabled, "operation_id": operation,
            "operation_contract": copy.deepcopy(descriptor["operations"][operation]),
            "entry_source": copy.deepcopy(held),
            "source_authority": "actual_original_executable_registration",
            "implementation_digest_scope": "captured_registered_entry_source_not_transitive_backend_closure",
            "argument_and_context_admission_required": True,
            "operation_invoked": False, "execution_authorized": False,
            "mathematical_admission": False,
        }

    def require(self, requirements):
        return require_bindings(self.bindings, requirements)

    def _hold_sampled_slopes(self, evaluation):
        """Permit the installed Algebra service to differentiate its verified fit samples once."""
        raw = self.config.get("script_parameter.request", "value", fallback="")
        if not raw:
            return
        intent = json.loads(str(self.call('::GX::iniUnescape', raw)))
        if not isinstance(intent, dict) or intent.get('sample_operation') != 'sampled_slopes':
            return
        from gxtxt_algebra_samples_v1 import binary_digest, check_request
        coordinates = check_request(intent)
        dataset = evaluation['dataset']
        receipt = evaluation['evaluation']['receipt']
        result = evaluation['evaluation']['result']
        if (dataset['mathematical_dataset_admission'] is not True
                or dataset['id'] != intent['dataset_id']
                or dataset['provider_id'] != 'function.accepted_polynomial_v1'
                or dataset['definition_sha256'] != intent['source_definition_sha256']
                or any(dataset[key] != intent[key] for key in ('carrier_sha256', 'unit_context_sha256'))
                or hashlib.sha256(dataset['revision'].encode()).hexdigest() != intent['portable_revision_sha256']
                or receipt['registered_execution_performed'] is not True
                or receipt['numeric_operation'] != 'model_query'
                or receipt['unit_context_sha256'] != intent['unit_context_sha256']
                or receipt['profile_sha256'] != dataset['source_profile_sha256']
                or receipt['query_values_sha256'] != binary_digest(coordinates)
                or result['schema'] != 'gxtxt.accepted-polynomial.binary64-result.v1'):
            raise BridgeError('GXTXT:ScriptBridge:Ownership',
                              'Sampled slopes require the exact authenticated fitted Dataset samples')
        self._sampled_slopes = (dataset['id'], dataset['revision'], len(coordinates),
                               receipt['query_values_sha256'], receipt['result_values_sha256'])

    def _check_sampled_slopes_source(self, proof):
        dataset_id, revision = proof[:2]
        current = self.tcl.call('format', '%s',
                                self.call('::GX::datasetRevisionPortableToken', dataset_id, self.session))
        if current != revision:
            raise BridgeError('GXTXT:ScriptBridge:Ownership',
                              'The fitted Dataset revision changed during sampled slope computation')

    def _check_sampled_slopes_arguments(self, args, proof):
        _, _, count, query_digest, result_digest = proof
        if (len(args) != 3 or type(args[2]) is not dict or args[2]
                or any(not isinstance(vector, NumericArray) or vector.dtype != 'float64'
                       or vector.shape != [count, 1]
                       or hashlib.sha256(vector.values.astype('<f8', copy=False).tobytes()).hexdigest() != digest
                       for vector, digest in zip(args[:2], (query_digest, result_digest), strict=True))):
            raise BridgeError('GXTXT:ScriptBridge:Ownership',
                              'Sampled slopes require the exact authenticated fitted sample vectors')

    def invoke_registered(self, api_id, operation, args, *, decode_arguments=False):
        """Use the original executable registry and request/context guards.

        Trusted CORE delegates share the same invocation owner as an RPC call;
        they acquire no raw Tcl command, module activation or callback bypass.
        """
        previous = getattr(self, '_registered_call', None)
        slopes = None
        if self.core_service == 'mathematical-algebra' and previous is None and decode_arguments:
            held = getattr(self, '_sampled_slopes', None)
            self._sampled_slopes = None
            if (api_id, operation) == ('NUMERIC_API_v1', 'differentiate'):
                slopes = held
        sample_delegate = (self.core_service == 'mathematical-algebra' and not decode_arguments and
                           previous == ('MATHEMATICAL_MODEL_PROVIDER_API_v1', 'evaluate_dataset_function') and
                           api_id == 'NUMERIC_API_v1' and (operation == 'polynomial_evaluate'
                           or (operation == 'model_query' and getattr(self,'_accepted_polynomial_query',None) is args)
                           or (operation == 'curve_model_evaluate' and len(args) == 2
                               and isinstance(args[0], dict) and args[0].get('model') == 'fourier')
                           or (operation == 'callOperation' and len(args) == 2 and args[0] in ('finite_polynomial_evaluate','geometric_prefix_evaluate'))
                           or (operation == 'callOperation' and len(args) == 3 and args[0] == 'expression_evaluate'
                               and self.tcl.getboolean(self.call('::GX::NumericAPIv1::_piecewiseExpressionGuardActive')))))
        tangent_delegate = (self.core_service == 'mathematical-algebra' and not decode_arguments and
                            previous == ('MATHEMATICAL_MODEL_PROVIDER_API_v1', 'evaluate_dataset_function_tangent') and
                            (api_id, operation) == ('NUMERIC_API_v1', 'model_query') and
                            getattr(self, '_accepted_polynomial_query', None) is args)
        derivative_delegate = (self.core_service == 'mathematical-algebra' and not decode_arguments and
                               previous == ('MATHEMATICAL_MODEL_PROVIDER_API_v1', 'evaluate_dataset_function_derivative') and
                               (api_id, operation) == ('NUMERIC_API_v1', 'polynomial_evaluate') and
                               getattr(self, '_ordinary_derivative_query', None) is args)
        surface_read_delegate = (self.core_service in ('mathematical-function-read','mathematical-algebra')
                                 and not decode_arguments and previous == ('MATHEMATICAL_MODEL_PROVIDER_API_v1','read_dataset_function')
                                 and api_id == 'NUMERIC_API_v1' and operation == 'surface_model_compose')
        if self.core_service in FUNCTION_SERVICE_OPERATIONS and not (sample_delegate or tangent_delegate or derivative_delegate or surface_read_delegate or slopes is not None) and (
                api_id != 'MATHEMATICAL_MODEL_PROVIDER_API_v1' or operation not in FUNCTION_SERVICE_OPERATIONS[self.core_service]):
            raise BridgeError('GXTXT:ScriptBridge:Ownership','This mathematical service does not provide the requested operation')
        if api_id not in self.bindings:
            raise BridgeError("GXTXT:ScriptBridge:UnknownAPI", f"unknown script-callable API {api_id}")
        if operation not in self.bindings[api_id]["operations"]:
            raise BridgeError("GXTXT:ScriptBridge:UnknownOperation", f"{api_id}/{operation} is not registered")
        self.validate_inputs()
        self.release_read_only_workspace()
        if decode_arguments:
            args = [decode_value(arg) for arg in args]
        if slopes is not None:
            self._check_sampled_slopes_arguments(args, slopes)
            self._check_sampled_slopes_source(slopes)
        self._registered_call = (api_id, operation)
        try:
            with contextlib.redirect_stdout(sys.stderr):
                module = self.modules[api_id]
                if hasattr(module, "invoke_api"):
                    result = module.invoke_api(self, api_id, operation, args)
                else:
                    result = module.invoke(self, operation, args)
                if slopes is not None:
                    self._check_sampled_slopes_source(slopes)
                return result
        except BridgeError:
            raise
        except Exception as exc:
            raise BridgeError("GXTXT:ScriptBridge:RemoteError", f"{api_id}/{operation}: {exc}") from exc
        finally:
            self._registered_call = previous
            self.release_read_only_workspace()

    def tcl_arg(self, value):
        if value is None:
            raise BridgeError("GXTXT:ScriptBridge:InvalidArguments", "null has no generic Tcl argument representation")
        if np is not None and isinstance(value, np.ndarray):
            # Legacy provider adapters may pass the NumericArray buffer onward.
            # Preserve its full shape instead of NumPy's abbreviated text display.
            value = NumericArray(value.ravel(order="F"), list(value.shape))
        if isinstance(value, _tkinter.Tcl_Obj):
            return value
        if isinstance(value, NumericArray):
            flat = value.values
            text_number = (lambda x: str(int(x))) if value.dtype.startswith(('int', 'uint')) or value.dtype == 'bool' else (lambda x: '-0.0' if value.dtype.startswith('float') and x == 0 and math.copysign(1.0, float(x)) < 0 else format(x, '.17g'))
            if len(value.shape) == 2 and value.shape[0] > 1 and value.shape[1] > 1:
                rows, columns = value.shape
                return tuple(tuple(text_number(flat[r + rows * c]) for c in range(columns)) for r in range(rows))
            return tuple(text_number(v) for v in flat)
        if isinstance(value, dict):
            fields = []
            for key, item in value.items():
                fields.extend((str(key), self.tcl_arg(item)))
            return tuple(fields)
        if isinstance(value, (list, tuple)):
            return tuple(self.tcl_arg(item) for item in value)
        if isinstance(value, bool):
            return "1" if value else "0"
        if isinstance(value, float) and value == 0 and math.copysign(1.0, value) < 0:
            return "-0.0"
        if isinstance(value, float) and math.isfinite(value) and value.is_integer():
            return str(int(value))
        return str(value)

    def dataset_private_context(self):
        """Bind metadata writes to the CORE runtime identity, never RPC arguments."""
        if not hasattr(self, "_dataset_private_owner"):
            if not self.module_id:
                raise BridgeError("GXTXT:ScriptBridge:Ownership", "private metadata writes require a runtime module identity")
            self._dataset_private_owner = self.as_dict(
                self.call("::GX::_datasetPrivateModuleContext", self.module_id))
        return self._dataset_private_owner

    def call(self, command, *args):
        return self.tcl.call(command, *(self.tcl_arg(arg) for arg in args))

    def as_list(self, value):
        return list(self.tcl.splitlist(value))

    def as_dict(self, value):
        parts = self.as_list(value)
        if len(parts) % 2:
            raise BridgeError("GXTXT:ScriptBridge:RemoteError", "public API returned an invalid dictionary")
        return {self.tcl.call("format", "%s", parts[i]): self.tcl.call("format", "%s", parts[i + 1])
                if isinstance(parts[i + 1], _tkinter.Tcl_Obj) else parts[i + 1]
                for i in range(0, len(parts), 2)}

    def normalize(self, value):
        """Preserve nested Tcl dict/list types across the script transport."""
        if isinstance(value, _tkinter.Tcl_Obj):
            if value.typename == "dict":
                keys = self.tcl.call("dict", "keys", value)
                return {str(self.tcl.call("format", "%s", key)): self.normalize(self.tcl.call("dict", "get", value, key))
                        for key in self.tcl.splitlist(keys)}
            if value.typename == "list":
                return [self.normalize(item) for item in self.tcl.splitlist(value)]
            return str(value)
        if isinstance(value, (tuple, list)):
            return [self.normalize(item) for item in value]
        if isinstance(value, dict):
            return {str(key): self.normalize(item) for key, item in value.items()}
        return value

    def persist_manifest(self, action):
        manifest = Path(self.session) / "metadata" / "manifest.ini"
        # Graph creation has already assigned a Variant. Complete the original
        # write after short competing Dataset reads without creating it again.
        # Only the off-GUI Script host waits; each attempt re-enters CORE's
        # normal revision, membership, ownership and transaction checks.
        def version():
            try:
                st = manifest.stat()
            except OSError:
                return None
            return (st.st_dev, st.st_ino, st.st_ctime_ns, st.st_mtime_ns, st.st_size)

        original = version()
        deadline = time.monotonic() + 2.0
        while True:
            try:
                self.call("::GX::writeManifest", str(manifest))
                break
            except tkinter.TclError:
                error_code = tuple(self.tcl.splitlist(self.tcl.getvar("errorCode")))
                if error_code != ("GX", "DATASET", "BUSY") or original is None or time.monotonic() >= deadline:
                    raise
                time.sleep(0.05)
                if version() != original:
                    raise BridgeError("GXTXT:ScriptBridge:RemoteError",
                                      "The Session manifest changed while waiting to save the Graph. Reopen it before retrying.")
        (manifest.parent / ".script_bridge_graph_update").write_text(action + "\n", encoding="ascii")

    def context(self, execution):
        if hasattr(self, "direct_invocation"):
            return {"invocation_profile": "authorized_direct", "session": self.session,
                    "client_id": self.direct_invocation["client_id"],
                    "context_id": self.direct_invocation["context_id"],
                    "source_identity": None, "registered_script": None}
        inputs = {}
        parameters = {}
        parameter_schema = {}
        for section in self.config.sections():
            if section.startswith("script_parameter.") and section.count(".") == 1:
                name = section.split(".", 1)[1]
                kind = self.config.get(section, "type", fallback="string")
                value = self.config.get(section, "value", fallback="")
                if self.core_service in FUNCTION_SERVICE_OPERATIONS and name=='request':
                    value=str(self.call('::GX::iniUnescape',value))
                if kind == "integer" and value != "":
                    value = int(value)
                elif kind in ("number", "double") and value != "":
                    value = float(value)
                elif kind == "boolean":
                    value = value.lower() in ("1", "true", "yes", "on")
                parameters[name] = value
                parameter_schema[name] = {'type':kind, 'origin':self.config.get(section,'origin',fallback='registry'), 'declaration':self.config.get(section,'declaration',fallback='')}
                continue
            if not section.startswith("analysis_source.") or section.count(".") != 1:
                continue
            alias = section.split(".", 1)[1]
            inputs[alias] = {"alias": alias,
                             "source_id": self.config.get(section, "source_id", fallback=alias),
                             "dataset_id": self.config.get(section, "dataset_id", fallback=""),
                             "contract": self.config.get(section, "kind", fallback="")}
            if self.config.has_option(section, "revision_base64"):
                inputs[alias]["revision"] = base64.b64decode(
                    self.config.get(section, "revision_base64"), validate=True).decode("utf-8")
        for section in self.config.sections():
            if not section.startswith("repeatable_config.") or section.count(".") != 1:
                continue
            name = section.split(".", 1)[1]
            rows = [row for row in self.config.get(section, "rows", fallback="").split(";") if row]
            columns = [column for column in self.config.get(section, "columns", fallback="").split(";") if column]
            parameters[name] = [
                {"row_id": row, **{column: self.config.get(f"{section}.{row}", column, fallback="")
                                   for column in columns}}
                for row in rows
            ]
        for section in self.config.sections():
            if section.startswith("job_input."):
                alias = section[len("job_input."):]
                inputs[alias] = {"alias": alias, **dict(self.config.items(section))}
                if "revision_base64" in inputs[alias]:
                    inputs[alias]["revision"] = base64.b64decode(inputs[alias].pop("revision_base64"), validate=True).decode("utf-8")
        output = dict(self.config.items("job_output")) if self.config.has_section("job_output") else {}
        parameter_dataset = dict(self.config.items("job_parameter_dataset")) if self.config.has_section("job_parameter_dataset") else {}
        if "revision_base64" in parameter_dataset:
            parameter_dataset["revision"] = base64.b64decode(parameter_dataset.pop("revision_base64"), validate=True).decode("utf-8")
        if "variable_ids" in parameter_dataset:
            parameter_dataset["variable_ids"] = list(self.tcl.splitlist(parameter_dataset["variable_ids"]))
        if "replace_owned" in output:
            output["replace_owned"] = output["replace_owned"].lower() in ("1", "true", "yes", "on")
        return {"output": output, "bridge_api_id": "OCTAVE_SCRIPT_BRIDGE_API_v1", "bridge_api_version": 1,
                "module_id": self.module_id, "run_id": self.run_id, "operation": self.operation,
                "script_language": self.config.get("config", "script_language", fallback="Octave"),
                "output_dir": self.config.get("runtime", "output_dir", fallback=""),
                "bundle_dir": self.config.get("config", "bundle_dir", fallback=""),
                "public_operation": self.config.get("config", "public_operation", fallback=""),
                "script_name": execution["script_name"],
                "script_sha256": execution["script_sha256"],
                "arguments_raw": execution["arguments_raw"], "parameters": parameters, "parameter_schema":parameter_schema,
                "script_project":dict(self.config.items('script_project')) if self.config.has_section('script_project') else {},
                "inputs": inputs, "parameter_dataset": parameter_dataset}

    def record_publications(self, receipt):
        """Provider bindings report committed receipts, never requested outputs."""
        ids = []
        if isinstance(receipt, dict):
            if receipt.get("dataset_id"): ids.append(str(receipt["dataset_id"]))
            ids.extend(str(x) for x in receipt.get("dataset_ids", []))
        if not ids: return receipt
        output = Path(self.config.get("runtime", "output_dir", fallback=str(self.runtime_path.parent)))
        path = output / "published_datasets.json"
        existing = json.loads(path.read_text(encoding="utf-8")) if path.exists() else []
        merged = list(dict.fromkeys(existing + ids))
        temporary = path.with_name(path.name + "." + uuid.uuid4().hex + ".tmp")
        with temporary.open("x", encoding="utf-8") as stream:
            json.dump(merged, stream)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
        return receipt

    def validate_inputs(self):
        # Input aliases are immutable submission snapshots. Revision authority
        # remains CORE Dataset Publication/Registry, never a Bridge sidecar.
        checks = []
        if self.config.has_section("job_parameter_dataset"):
            preset = self.config["job_parameter_dataset"]
            expected = base64.b64decode(preset["revision_base64"], validate=True).decode("utf-8")
            checks.append((preset["dataset_id"], expected, "Parameter Dataset changed after submission", None))
        for section in self.config.sections():
            if (section.startswith("analysis_source.") and section.count(".") == 1
                    and self.config.has_option(section, "revision_base64")):
                dataset_id = self.config.get(section, "dataset_id")
                expected = base64.b64decode(
                    self.config.get(section, "revision_base64"), validate=True).decode("utf-8")
                checks.append((dataset_id, expected,
                               f"Dataset input {section.split('.', 1)[1]} changed after preparation", None))
            if section.startswith("job_input."):
                dataset_id = self.config.get(section, "dataset_id")
                expected = self.config.get(section, "revision")
                if self.config.has_option(section, "revision_base64"):
                    expected = base64.b64decode(
                        self.config.get(section, "revision_base64"), validate=True).decode("utf-8")
                checks.append((dataset_id, expected, f"Dataset input {section[10:]} changed after submission", section))
        if not checks:
            return
        ids = tuple(dict.fromkeys(check[0] for check in checks))
        captured = self.call("::GX::_datasetBridgeRevisionTokens", self.session, ids)
        # A revision token is an opaque Tcl string. Converting a nested list
        # through tkinter's collection adapters would change its representation.
        revisions = {}
        for dataset_id in ids:
            token = self.tcl.call("dict", "get", captured, dataset_id)
            revisions[dataset_id] = str(self.tcl.call("format", "%s", token))
        for dataset_id, expected, reason, section in checks:
            if revisions[dataset_id] != expected:
                raise BridgeError("GXTXT:ScriptBridge:StaleInput", reason)
            if section is not None:
                namespace = self.config.get(section, "namespace", fallback=None)
                if namespace is not None and str(self.call("::GX::datasetNamespaceGet", self.session, dataset_id)) != namespace:
                    raise BridgeError("GXTXT:ScriptBridge:StaleInput", f"Dataset input {section[10:]} moved from namespace {namespace}")

    def cleanup(self):
        self.callbacks.clear()
        # Observed Octave client buffers remain client-owned; normal client
        # shutdown removes them. The manager reconciles observation/liveness.
        self._bridge_resource = None
        catalog = self.modules.get("API_CATALOG_SERVICE_API_v1")
        try:
            worker = self.handles.pop("scientific_binary_worker", None)
            if worker is not None:
                worker.close()
            for module in self.modules.values():
                if module is not catalog and hasattr(module, "cleanup"):
                    module.cleanup(self)
        except Exception as original_error:
            try:
                self._close_catalog(catalog)
            except Exception as catalog_error:
                raise original_error from catalog_error
            raise
        self._close_catalog(catalog)

    def _close_catalog(self, catalog):
        if self._catalog_retired:
            return
        if catalog is not None:
            catalog.cleanup(self)
        else:
            # A restricted binding can read the installed API Catalog internally.
            # Inspect only this interpreter, without initializing a new Catalog.
            owned = self.tcl.eval(
                "expr {[info exists ::GX::ApiCatalog::snapshots] && "
                "([dict size $::GX::ApiCatalog::snapshots] || "
                "$::GX::ApiCatalog::request ne {} || $::GX::ApiCatalog::pending ne {})}"
            )
            if not self.tcl.getboolean(owned):
                return
            self.call("::GX::apiCatalogClose")
        self._catalog_retired = True

    def _callback_event(self, event):
        sys.__stdout__.write(json.dumps(event, ensure_ascii=False, separators=(",", ":")) + "\n")
        sys.__stdout__.flush()

    def _callback_cleanup_event(self, event):
        """Keep an active consumer exception if teardown also loses transport."""
        primary = sys.exc_info()[1]
        try:
            self._callback_event(event)
        except Exception as cleanup_error:
            if primary is None:
                raise
            detail = ("GXTXT:ScriptCallback:CleanupFailure: "
                      f"{type(cleanup_error).__name__}: {cleanup_error}")
            try:
                primary.add_note(detail)
            except Exception:
                pass
            try:
                print(detail, file=sys.stderr)
            except Exception:
                pass

    @contextlib.contextmanager
    def callback_argument(self, reference, value):
        if not isinstance(reference, CallbackRef) or reference.identifier not in self.callbacks:
            raise BridgeError('GXTXT:ScriptCallback:UnknownCallback', 'Cannot retain an argument for an expired callback')
        if not isinstance(value, NumericArray):
            raise BridgeError('GXTXT:ScriptCallback:InvalidArguments', 'Constant callback arguments must be typed numeric arrays')
        argument = CallbackArgument(reference, value)
        try:
            yield argument
        finally:
            argument.active = False
            if argument.sent:
                self._callback_cleanup_event({'event': 'callback_arguments_release', 'ids': [argument.identifier]})

    def release_callback_values(self, value):
        # Only the originating client deletes files it allocated for callback
        # outputs. Borrowed arguments and unrelated scientific resources remain.
        ids = _callback_resource_ids(value) & self.callback_resources
        if ids:
            self._callback_cleanup_event({'event': 'callback_buffers_release', 'ids': sorted(ids)})
            self.callback_resources.difference_update(ids)

    def invoke_callback(self, reference, *args):
        if not isinstance(reference, CallbackRef) or reference.identifier not in self.callbacks:
            raise BridgeError("GXTXT:ScriptCallback:UnknownCallback", "callback is unknown, released, or belongs to another execution")
        encoded = []
        for arg in args:
            if isinstance(arg, CallbackArgument):
                if not arg.active or arg.owner != reference.identifier:
                    raise BridgeError('GXTXT:ScriptCallback:InvalidArguments', 'Constant argument belongs to another callback')
                wire = {'kind': 'callback_array', 'id': arg.identifier}
                if not arg.sent:
                    wire['value'] = encode_value(arg.value)
                    arg.sent = True
                encoded.append(wire)
            else:
                encoded.append(encode_value(arg))
        self._callback_event({"event": "callback_invoke", "id": reference.identifier, "args": encoded})
        if not select.select([sys.stdin], [], [], 120)[0]:
            self.callbacks.discard(reference.identifier)
            raise BridgeError("GXTXT:ScriptCallback:Timeout", "callback evaluation timed out")
        line = sys.stdin.readline()
        if not line:
            self.callbacks.discard(reference.identifier)
            raise BridgeError("GXTXT:ScriptCallback:Transport", "script runtime closed during callback")
        try:
            response = json.loads(line)
            if response.get("action") != "callback_result" or response.get("id") != reference.identifier:
                raise ValueError("callback response identity mismatch")
            if not response.get("ok"):
                raise BridgeError(response.get("identifier", "GXTXT:ScriptCallback:Error"),
                                  response.get("message", "callback failed"))
            result = decode_value(response["value"])
            self.callback_resources.update(_callback_resource_ids(result))
            return result
        except (ValueError, KeyError) as exc:
            raise BridgeError("GXTXT:ScriptCallback:Transport", str(exc)) from exc


def main(termination=None):
    if sys.argv[1:] == ["--metadata-tcl"]:
        from gxtxt_job_supervisor import tcl_result
        try:
            bindings, _ = discover_registrations()
            print(tcl_result({"ok": True, "registrations": bindings, "execution_context": "inactive_metadata_only", "supported_languages": ["Python", "Octave"]}))
        except Exception as error:
            print(tcl_result({"ok": False, "error": str(error), "execution_context": "inactive_metadata_only"}))
            raise SystemExit(1)
        return
    if len(sys.argv) != 2:
        raise SystemExit("usage: gxtxt_script_bridge_server.py <runtime-config>")
    host = Host(Path(sys.argv[1]))
    try:
        with termination.serving() if termination is not None else contextlib.nullcontext():
            _serve(host, termination)
    except BaseException as primary:
        try:
            host.cleanup()
        except Exception as cleanup_error:
            primary.add_note(f"Bridge terminal cleanup failed: {cleanup_error}")
        raise
    else:
        try:
            host.cleanup()
        except Exception as cleanup_error:
            if termination is None or not termination.requested:
                raise
            cancelled = _TerminationRequested()
            cancelled.add_note(f"Bridge terminal cleanup failed: {cleanup_error}")
            raise cancelled from cleanup_error


def _serve(host, termination=None):
    active = False
    execution = None
    for line in sys.stdin:
        # A new top-level request follows the client's cleanup of all previous
        # callback output files. Keep no stale lease identifiers between calls.
        host.callback_resources.clear()
        request = {}
        try:
            request = json.loads(line)
            action = request.get("action", "")
            if active and hasattr(host, "direct_invocation"):
                host.refresh_direct_grants()
            service_actions={"start","stop","info","list","require","has","describe","has_operation","call"}
            if host.core_service in FUNCTION_SERVICE_OPERATIONS:service_actions.add('context')
            if host.core_service and action not in service_actions:
                raise BridgeError("GXTXT:ScriptBridge:InvalidArguments", "stateless CORE service does not expose execution or callback actions")
            if action == "start":
                if active:
                    raise BridgeError("GXTXT:ScriptBridge:InvalidArguments", "bridge is already active")
                execution = request.get("execution")
                if isinstance(execution, dict) and execution.get("invocation_profile") == "authorized_direct":
                    host.admit_direct(execution)
                elif not isinstance(execution, dict) or any(k not in execution for k in ("script_name", "script_sha256", "arguments_raw")):
                    raise BridgeError("GXTXT:ScriptBridge:InvalidArguments", "execution metadata is incomplete")
                active = True
                value = True
            elif not active:
                raise BridgeError("GXTXT:ScriptBridge:NotActive", "Script Bridge is not active")
            elif action == "stop":
                if termination is not None:
                    termination.interruptible = False
                host.cleanup()
                active = False
                value = True
            elif action == "callback_register":
                identifier = uuid.uuid4().hex
                host.callbacks.add(identifier)
                value = identifier
            elif action == "callback_release":
                identifier = str(request.get("id", ""))
                if identifier not in host.callbacks:
                    raise BridgeError("GXTXT:ScriptCallback:UnknownCallback", "callback is unknown, released, or belongs to another execution")
                host.callbacks.remove(identifier)
                value = True
            elif action == "info":
                value = {"api_id": "OCTAVE_SCRIPT_BRIDGE_API_v1", "api_version": 1,
                         "transport_version": 2, "binary_descriptor_versions": [1, 2], "active": True,
                         "callback_api_id": "SCRIPT_CALLBACK_API_v1", "callback_api_version": 1,
                         "supported_languages": ["Octave", "Python"],
                         "registered_api_count": len(host.bindings)}
                value["execution_profile"] = "stateless_core_service" if host.core_service else "module_execution"
                if host.core_service in ('mathematical-function-read','mathematical-function-inspect'):
                    value['execution_profile']='session_bound_function_read_service'
                elif host.core_service=='mathematical-algebra':
                    value['execution_profile']='session_bound_algebra_service'
                elif host.core_service=='algebra-publication':
                    value['execution_profile']='session_bound_algebra_publication'
                if hasattr(host, "direct_invocation"):
                    value["execution_profile"] = "authorized_direct"
                value["callbacks_supported"] = not bool(host.core_service)
                value['callback_constant_arguments'] = not bool(host.core_service)
                value['callback_output_release'] = not bool(host.core_service)
                value['registered_operation_snapshots'] = host._registration_capture_available
                if host.core_service:
                    value["session_bound"] = bool(host.session)
                    value["core_service"] = host.core_service
                    value.pop("callback_api_id")
                    value.pop("callback_api_version")
            elif action == "context":
                value = host.context(execution)
            elif action == "list":
                if hasattr(host, "direct_invocation"):
                    host._discover()
                value = [{k: v for k, v in descriptor.items() if k != "operations"}
                         for descriptor in host.bindings.values()]
            elif action == "require":
                value = host.require([decode_value(item) for item in request.get("requirements", [])])
            elif action in ("has", "describe", "has_operation", "call", "registration"):
                if hasattr(host, "direct_invocation"):
                    host._discover()
                    if action == "call":
                        payload = {key: request.get(key, [] if key == "args" else "") for key in ("api_id", "operation", "args")}
                        host.direct_request_sha256 = hashlib.sha256(json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")).hexdigest()
                api_id = request.get("api_id", "")
                if action == "registration":
                    value = host.registered_operation_snapshot(api_id, request.get("operation", ""))
                    # Physical identity is a host-private CAS fence. Public
                    # consumers get reproducible installed-relative identity.
                    value["entry_source"].pop("physical_version")
                elif action == "has":
                    value = api_id in host.bindings
                elif api_id not in host.bindings:
                    raise BridgeError("GXTXT:ScriptBridge:UnknownAPI", f"unknown script-callable API {api_id}")
                elif action == "describe":
                    value = host.bindings[api_id]
                else:
                    operation = request.get("operation", "")
                    descriptor = host.bindings[api_id]
                    if action == "has_operation":
                        value = operation in descriptor["operations"]
                    elif operation not in descriptor["operations"]:
                        raise BridgeError("GXTXT:ScriptBridge:UnknownOperation", f"{api_id}/{operation} is not registered")
                    else:
                        value = host.invoke_registered(api_id, operation, request.get("args", []), decode_arguments=True)
            else:
                raise BridgeError("GXTXT:ScriptBridge:InvalidArguments", f"unknown bridge action {action}")
            try:
                encoded = encode_value(value)
                if action == 'call':
                    validator = getattr(host.modules[request['api_id']], 'validate_encoded_result', None)
                    if validator is not None:
                        validator(host, request['operation'], value, encoded)
            finally:
                # Trusted result owners retain scopes through wire validation.
                # Encoding itself can fail before that validator is reached.
                if action == 'call':
                    finish = getattr(host.modules[request['api_id']], 'finish_encoded_result', None)
                    if finish is not None:
                        primary = sys.exc_info()[1]
                        try:
                            finish(host, request['operation'], value)
                        except Exception as cleanup_error:
                            if primary is None:
                                raise
                            primary.add_note('Result owner cleanup failed: '+str(cleanup_error))
            if (host.core_service == 'mathematical-algebra' and action == 'call'
                    and request['api_id'] == 'MATHEMATICAL_MODEL_PROVIDER_API_v1'
                    and request['operation'] == 'evaluate_dataset_function'):
                host._hold_sampled_slopes(value)
            response = {"ok": True, "value": encoded}
        except BridgeError as exc:
            response = {"ok": False, "identifier": exc.identifier, "message": str(exc)}
            if (request.get('action') == 'call' and request.get('api_id') == 'PLOT_DATASET_API_v4'
                    and request.get('operation') == 'create_plot'):
                # Only the allocating Plot owner can identify a partially created variant.
                ref = getattr(exc, 'created_plot', None)
                stage = getattr(exc, 'plot_stage', None)
                keys = ('module_id', 'graph_id', 'variant_id', 'plot_id')
                if (stage in ('initialize', 'persist') and isinstance(ref, dict)
                        and all(isinstance(ref.get(k), str) and 0 < len(ref[k]) <= 256 for k in keys)):
                    response['plot_creation'] = {'ref': {k: ref[k] for k in keys}, 'stage': stage}
            if hasattr(exc, 'native_outcome'):
                response['native_outcome'] = exc.native_outcome
        except Exception as exc:
            print(traceback.format_exc(), file=sys.stderr)
            response = {"ok": False, "identifier": "GXTXT:ScriptBridge:Transport", "message": str(exc)}
        sys.stdout.write(json.dumps(response, ensure_ascii=False, separators=(",", ":")) + "\n")
        sys.stdout.flush()
        if request.get("action") == "stop":
            break


class _TerminationRequested(BaseException):
    """Unwind a live server before preserving the process's SIGTERM status."""


class _TerminalSignal:
    """Defer SIGTERM during ownership acquisition and release in the standalone server."""

    def __init__(self):
        self.requested = False
        self.interruptible = False

    def request(self, signum, frame):
        self.requested = True
        if self.interruptible:
            self.interruptible = False
            raise _TerminationRequested()

    @contextlib.contextmanager
    def serving(self):
        try:
            self.interruptible = True
            if self.requested:
                raise _TerminationRequested()
            yield
        finally:
            self.interruptible = False


if __name__ == "__main__":
    terminal_signal = None
    if len(sys.argv) == 2 and sys.argv[1] != "--metadata-tcl" and signal.getsignal(signal.SIGTERM) == signal.SIG_DFL:
        terminal_signal = _TerminalSignal()
        signal.signal(signal.SIGTERM, terminal_signal.request)
    try:
        main(terminal_signal)
    except _TerminationRequested as termination:
        for note in getattr(termination, "__notes__", ()):
            print(note, file=sys.stderr)
    if terminal_signal is not None and terminal_signal.requested:
        signal.signal(signal.SIGTERM, signal.SIG_DFL)
        signal.raise_signal(signal.SIGTERM)
