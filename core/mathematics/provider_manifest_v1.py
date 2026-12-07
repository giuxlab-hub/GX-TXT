"""Inert C01 manifest structure and cross-reference coherence.

The installed model owner selects immutable bytes and external schema pins.
This helper neither discovers files nor loads code, activates an API, grants a
permission, admits mathematical meaning or declares an operation available.
Use it inside the bounded original worker before public inspection/dispatch.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import json
from dataclasses import dataclass

from schema_dispatch_v1 import StructuralError


class ProviderManifestError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def _fail(code, message):
    raise ProviderManifestError(code, message)


def _unique(values, code):
    if len(values) != len(set(values)):
        _fail(code, "Manifest declaration identities must be unique")


@dataclass(frozen=True)
class PreparedProviderArguments:
    """Immutable argument data, without a callable or invocation permission.

    Canonical JSON preserves exact typed scientific scalar objects. In
    particular this holder never converts them to Python/Octave numbers.
    """
    _canonical: bytes
    _names: tuple
    _defaults: tuple
    _request_sha256: str
    _manifest_sha256: str
    _schema_snapshot_sha256: str
    _operation_id: str
    _operation_version: int

    def named(self):
        return json.loads(self._canonical)

    def positional(self):
        values = self.named()
        return [values[name] for name in self._names]

    def canonical_bytes(self):
        return self._canonical

    def receipt(self):
        return {
            "schema": "gxtxt.math.provider-arguments-structure.v1",
            "manifest_raw_sha256": self._manifest_sha256,
            "schema_snapshot_sha256": self._schema_snapshot_sha256,
            "operation_id": self._operation_id,
            "operation_version": self._operation_version,
            "request_raw_sha256": self._request_sha256,
            "normalized_named_sha256": hashlib.sha256(self._canonical).hexdigest(),
            "normalized_named_bytes": len(self._canonical),
            "argument_order": list(self._names),
            "defaults_applied": list(self._defaults),
            "argument_structure_valid": True,
            "registered_operation_authority_checked": False,
            "argument_semantics_admitted": False,
            "execution_authorized": False,
            "mathematical_admission": False,
        }


class ProviderManifest:
    """Hold exact immutable source; return fresh inert projections only.

    Schema references beginning with # are relative to the externally pinned
    C01 SCHEMA document, never to this manifest instance. Absolute URNs select
    their own already-held resources. An unknown family is not a schema error.
    """
    def __init__(self, codec, catalog, source, schema_id, schema_sha256,
                 provider_id, provider_version):
        if type(source) is not bytes or not 1 <= len(source) <= 1048576:
            _fail("ManifestInput", "Installed companion requires one to 1048576 immutable bytes")
        self._codec = codec
        self._catalog = catalog
        self._source = source
        self._schema_id = schema_id
        self._schema_sha256 = schema_sha256
        self._structural = catalog.validate_document(source, schema_id, schema_sha256)
        value = codec.decode(source)
        if value.get("schema") != "gxtxt.mathematical_provider.v1":
            _fail("ManifestSchema", "Companion is not the C01 provider protocol")
        if (type(provider_id) is not str or type(provider_version) is not str or
                value["provider_id"] != provider_id or value["provider_version"] != provider_version):
            _fail("ManifestIdentity", "Companion identity/version differs from its original installed descriptor")
        self._coherence(value)
        self._provider_id = provider_id
        self._provider_version = provider_version
        self._family_id = value["family_id"]
        self._operation_count = len(value["operations"])
        self._canonical_sha256 = self._structural["input_canonical_sha256"]

    def _reference(self, reference):
        return self._catalog.resolve_document_reference(
            self._schema_id, self._schema_sha256, reference)

    def _coherence(self, value):
        dependencies = value["required_apis"]
        dependency_ids = [item["dependency_id"] for item in dependencies]
        _unique(dependency_ids, "DependencyDuplicate")
        for item in dependencies:
            _unique(item["capabilities"], "CapabilityDuplicate")
            _unique(item["required_for"], "DependencyUseDuplicate")
        pinned = value["pinned_dependencies"]
        identities = []
        for item in pinned:
            ref = item["reference"]
            identities.append((ref["kind"], ref["id"], ref["revision"], ref["content_sha256"]))
            _unique(item["required_for"], "DependencyUseDuplicate")
        _unique(identities, "PinnedDependencyDuplicate")
        _unique(value["symbol_kinds"], "SymbolKindDuplicate")
        self._reference(value["input_schema_ref"])
        notation = value["notation"]
        self._reference(notation["definition_schema_ref"])
        self._reference(notation["notation_schema_ref"])
        _unique(notation["safe_package_ids"], "NotationPackageDuplicate")
        _unique([item["intent_id"] for item in value["presentation_intents"]], "IntentDuplicate")
        for intent in value["presentation_intents"]:
            self._reference(intent["input_schema_ref"])
            _unique(intent["required_capabilities"], "CapabilityDuplicate")
        _unique([item["operation_id"] for item in value["operations"]], "OperationDuplicate")
        default_bytes = 0
        for operation in value["operations"]:
            self._reference(operation["result_schema_ref"])
            for key in ("input_kinds", "result_kinds", "semantic_validator_ids", "dependency_ids"):
                _unique(operation[key], "OperationReferenceDuplicate")
            if not set(operation["dependency_ids"]) <= set(dependency_ids):
                _fail("DependencyMissing", "Operation references an undeclared API dependency")
            if operation["classification_policy"] == "fixed" and len(operation["possible_classifications"]) != 1:
                _fail("ClassificationPolicy", "A fixed classification must declare exactly one possible class")
            if operation["script_admission"] != "script_callable" and not operation["restriction_reason"].strip():
                _fail("ScriptRestriction", "A restricted operation must explain its restriction")
            for key in ("max_work_units", "max_wall_time_ms", "max_output_bytes", "max_ast_nodes", "max_depth"):
                if operation["budget"][key] > value["budget"][key]:
                    _fail("OperationBudget", "An operation budget exceeds its provider envelope")
            _unique([item["identifier"] for item in operation["stable_errors"]], "ErrorDuplicate")
            arguments = operation["arguments"]
            _unique([item["name"] for item in arguments], "ArgumentDuplicate")
            optional = False
            for argument in arguments:
                self._reference(argument["schema_ref"])
                if argument["required"]:
                    if optional:
                        _fail("ArgumentOrder", "Required arguments must precede optional arguments")
                    continue
                optional = True
                encoded = argument["default_json"].encode("utf-8")
                default_bytes += len(encoded)
                if len(encoded) > 65536 or default_bytes > 524288:
                    _fail("DefaultBudget", "Defaults exceed their 64 KiB individual or 512 KiB aggregate byte budget")
                try:
                    default = self._codec.decode_value(encoded)
                    if default is None and not argument["nullable"]:
                        _fail("DefaultNull", "A nonnullable argument cannot default to null")
                    self._catalog.validate_json_value(encoded, self._schema_id,
                        self._schema_sha256, argument["schema_ref"])
                except StructuralError as error:
                    raise ProviderManifestError("ArgumentDefault", "An operation default fails its exact local schema") from error

    def receipt(self):
        return {"schema": "gxtxt.math.provider-manifest-declaration-receipt.v1",
                "provider_id": self._provider_id, "provider_version": self._provider_version,
                "family_id": self._family_id, "manifest_raw_sha256": hashlib.sha256(self._source).hexdigest(),
                "manifest_canonical_sha256": self._canonical_sha256,
                "schema_snapshot_sha256": self._structural["schema_snapshot_sha256"],
                "declaring_schema_id": self._schema_id, "declaring_schema_sha256": self._schema_sha256,
                "operation_count": self._operation_count, "manifest_declaration_valid": True,
                "registered_operation_authority_checked": False, "provider_admission": False,
                "mathematical_admission": False}

    def declaration(self):
        # A caller cannot mutate a validated snapshot by retaining a returned dict.
        return self._codec.decode(self._source)

    def prepare_arguments(self, operation_id, named_json):
        """Apply declared defaults and validate supplied named argument data.

        The trusted common dispatcher must separately bind the actual installed
        executable owner, rules, permissions and mathematical context before
        using these data. Never interpret an authority claim in a manifest as
        a callable. Run this potentially expensive gate in the bounded worker.
        """
        if type(operation_id) is not str or not 1 <= len(operation_id) <= 128:
            _fail("OperationIdentity", "An exact bounded operation ID is required")
        if type(named_json) is not bytes or not 1 <= len(named_json) <= 16777216:
            _fail("ArgumentInput", "Named arguments require one to 16 MiB of immutable JSON bytes")
        operation = next((row for row in self.declaration()["operations"]
                          if row["operation_id"] == operation_id), None)
        if operation is None:
            _fail("OperationMissing", "The operation is absent from this exact provider manifest")
        # Native parsing rejects duplicate keys, floats, malformed UTF-8 and
        # other noncanonical scientific source representations before schemas.
        try:
            supplied = self._codec.decode(named_json)
        except StructuralError as error:
            raise ProviderManifestError("ArgumentEncoding", "Named arguments fail native source JSON admission") from error
        names = tuple(row["name"] for row in operation["arguments"])
        if type(supplied) is not dict or not set(supplied) <= set(names):
            _fail("ArgumentNames", "Supply only arguments declared by the selected operation")
        defaults = []
        parts = []
        total = 2  # The normalized named object's braces count toward 16 MiB.
        for argument in operation["arguments"]:
            name = argument["name"]
            if name in supplied:
                value = supplied[name]
            elif argument["required"]:
                _fail("ArgumentRequired", "A required operation argument is missing")
            else:
                value = self._codec.decode_value(argument["default_json"].encode("utf-8"))
                defaults.append(name)
            if value is None and not argument["nullable"]:
                _fail("ArgumentNull", "A nonnullable operation argument cannot be null")
            encoded = json.dumps(value, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
            key = json.dumps(name).encode("utf-8")
            total += len(key) + 1 + len(encoded) + (1 if parts else 0)
            if total > 16777216:
                _fail("ArgumentBudget", "Applied arguments exceed the 16 MiB named-data budget")
            try:
                self._catalog.validate_json_value(encoded, self._schema_id,
                    self._schema_sha256, argument["schema_ref"])
            except StructuralError as error:
                raise ProviderManifestError("ArgumentSchema", "An operation argument fails its exact held schema") from error
            parts.append(key + b":" + encoded)
        try:
            canonical = self._codec.canonical(b"{" + b",".join(parts) + b"}").encode("utf-8")
        except StructuralError as error:
            raise ProviderManifestError("ArgumentBudget", "Applied arguments exceed a native combined-data limit") from error
        return PreparedProviderArguments(canonical, names, tuple(defaults),
            hashlib.sha256(named_json).hexdigest(), hashlib.sha256(self._source).hexdigest(),
            self._structural["schema_snapshot_sha256"], operation_id, operation["operation_version"])
