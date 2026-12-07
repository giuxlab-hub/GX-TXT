"""Trusted-host structural dispatch; this module grants no mathematical admission.

The installed owner supplies immutable schema bytes and external pins. Dataset
data cannot register schemas, choose files, fetch references or enable operators.
Run expensive validation inside the original cancellable worker boundary before
exposing this helper to public publication/read/operation entry points.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from dataclasses import dataclass
import hashlib
import json
import re
import tkinter

from jsonschema import Draft202012Validator
from referencing import Registry, Resource


class StructuralError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


@dataclass(frozen=True)
class SchemaDocument:
    schema_id: str
    sha256: str
    data: bytes


@dataclass(frozen=True)
class OperatorBinding:
    operator_id: str
    schema_id: str
    schema_sha256: str


class NativeJsonCodec:
    """One private interpreter using the already reviewed CORE byte codec.

    library is a trusted host-selected library, never a payload field. Instances
    remain on their creating thread, following the original Tcl owner lifetime.
    """
    def __init__(self, library):
        self._tcl = tkinter.Tcl()
        self._tcl.call("load", str(library), "Gxtxt_workspace")

    def canonical(self, data):
        if type(data) is not bytes:
            raise StructuralError("InputType", "Explicit UTF-8 bytes are required")
        if len(data) > 16777216:
            raise StructuralError("InputLimit", "JSON exceeds 16 MiB")
        try:
            return self._tcl.call("::GX::workspaceNative", "mathematical_json_canonical", data)
        except tkinter.TclError as error:
            raise StructuralError("Canonical", str(error)) from error

    def decode(self, data):
        # Native validation precedes Python allocation: UTF-8, duplicate keys,
        # integer-only structural JSON, depth/value/string/aggregate bounds.
        return json.loads(self.canonical(data))

    def decode_value(self, data):
        """Decode one exact JSON value within a fixed object-root envelope.

        Native mathematical JSON deliberately requires an object root. The ten
        envelope bytes and its depth/value cost count against the same native
        limits; no alternate parser rescues floats, duplicate keys or -0.
        """
        if type(data) is not bytes:
            _fail("InputType", "Explicit UTF-8 bytes are required")
        if len(data) > 16777206:
            _fail("InputLimit", "JSON value exceeds the native envelope budget")
        envelope = self.decode(b'{"value":' + data + b'}')
        if type(envelope) is not dict or set(envelope) != {"value"}:
            _fail("Canonical", "Supply exactly one JSON value")
        return envelope["value"]

    def digest_value(self, value):
        encoded = json.dumps(value, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
        canonical = self.canonical(encoded).encode("utf-8")
        return str(self._tcl.call("::GX::workspaceNative", "mathematical_json_sha256", canonical))


def _fail(code, message):
    raise StructuralError(code, message)


def _refuse_retrieval(uri):
    _fail("ReferenceUnavailable", "Schema reference is absent from the held local catalog")


class SchemaCatalog:
    """A closed snapshot assembled by the trusted installation owner only.

    Standard Draft 2020-12 validation is reused. No numeric evaluator, source
    lease, provider execution, Unit Registry law or notation fidelity is implied.
    A schema-valid but scientifically false object remains unadmitted.
    """
    _node_fields = {"id", "operator_id", "operator_schema_sha256", "children", "attributes"}
    _draft = "https://json-schema.org/draft/2020-12/schema"

    def __init__(self, codec, documents, operators):
        self._codec = codec
        if type(documents) is not tuple or not 1 <= len(documents) <= 512:
            _fail("CatalogLimit", "Supply one to 512 host-pinned schemas as a tuple")
        if type(operators) is not tuple or not 1 <= len(operators) <= 256:
            _fail("CatalogLimit", "Supply one to 256 host-pinned operators as a tuple")
        self._schemas = {}
        self._pins = {}
        self._references = {}
        total = 0
        for document in documents:
            if type(document) is not SchemaDocument or type(document.data) is not bytes:
                _fail("CatalogType", "Schema registrations require immutable host bytes")
            total += len(document.data)
            if len(document.data) > 1048576 or total > 8388608:
                _fail("CatalogLimit", "Schema snapshot exceeds its byte budget")
            uri = document.schema_id
            if type(uri) is not str or not uri.startswith("urn:gxtxt:") or len(uri) > 256 or "#" in uri:
                _fail("SchemaIdentity", "Schema identity must be an exact bounded GX-TXT URN")
            if uri in self._schemas:
                _fail("SchemaDuplicate", "Duplicate immutable schema identity")
            if type(document.sha256) is not str or not re.fullmatch("[0-9a-f]{64}", document.sha256) or hashlib.sha256(document.data).hexdigest() != document.sha256:
                _fail("SchemaIntegrity", "Schema bytes differ from the external installation pin")
            schema = codec.decode(document.data)
            if type(schema) is not dict or schema.get("$id") != uri or schema.get("$schema") != self._draft:
                _fail("SchemaIdentity", "Schema root identity or dialect differs from its registration")
            try:
                Draft202012Validator.check_schema(schema)
            except Exception as error:
                raise StructuralError("SchemaProfile", "Installed schema fails its declared dialect") from error
            references = []
            stack = [(schema, True)]
            while stack:
                value, root = stack.pop()
                if isinstance(value, dict):
                    if ("$id" in value and not root) or any(key in value for key in ("$dynamicRef", "$dynamicAnchor", "$recursiveRef", "$recursiveAnchor", "$anchor")):
                        _fail("SchemaProfile", "Nested identities and dynamic/anchor resolution require another reviewed catalog profile")
                    if "$ref" in value:
                        ref = value["$ref"]
                        if type(ref) is not str:
                            _fail("SchemaReference", "Schema reference must be text")
                        target, _, fragment = ref.partition("#")
                        target = target or uri
                        if not target.startswith("urn:gxtxt:") or (fragment and not fragment.startswith("/")):
                            _fail("SchemaReference", "Only held GX-TXT URNs and JSON Pointer fragments are permitted")
                        references.append((target, ref))
                    stack.extend((child, False) for child in value.values())
                elif isinstance(value, list):
                    stack.extend((child, False) for child in value)
            self._schemas[uri] = schema
            self._pins[uri] = document.sha256
            self._references[uri] = references
        self._registry = Registry(retrieve=_refuse_retrieval).with_resources(
            (uri, Resource.from_contents(schema)) for uri, schema in self._schemas.items())
        # A resolved reference can point to a root checked above or to the
        # same fragment as another reference. Hold checked objects for this
        # catalog construction only. Every reference still goes through lookup.
        checked_targets = {id(schema): schema for schema in self._schemas.values()}
        for uri, references in self._references.items():
            for target, ref in references:
                if target not in self._schemas:
                    _fail("ReferenceUnavailable", "The full schema dependency closure must be installed and pinned")
                try:
                    resolved = self._registry.resolver(base_uri=uri).lookup(ref).contents
                    if type(resolved) not in (dict, bool):
                        _fail("SchemaReference", "A local reference must target a schema object or Boolean")
                    if id(resolved) not in checked_targets:
                        Draft202012Validator.check_schema(resolved)
                        if len(checked_targets) < 1024:
                            checked_targets[id(resolved)] = resolved
                except Exception as error:
                    raise StructuralError("SchemaReference", "A local schema reference does not resolve") from error
        self._operators = {}
        self._validators = {}
        for binding in operators:
            if type(binding) is not OperatorBinding or type(binding.operator_id) is not str or not re.fullmatch(r"[A-Za-z][A-Za-z0-9_.:-]{0,127}", binding.operator_id):
                _fail("OperatorIdentity", "Operator registration requires an exact bounded identity")
            if binding.operator_id in self._operators:
                _fail("OperatorDuplicate", "Duplicate installed operator identity")
            if type(binding.schema_id) is not str or type(binding.schema_sha256) is not str or self._pins.get(binding.schema_id) != binding.schema_sha256:
                _fail("OperatorIntegrity", "Operator full-node schema differs from its installed pin")
            schema = self._schemas[binding.schema_id]
            properties = schema.get("properties", {})
            if schema.get("type") != "object" or schema.get("additionalProperties") is not False or set(properties) != self._node_fields or set(schema.get("required", [])) != self._node_fields:
                _fail("OperatorSchema", "Every installed operator requires its own closed complete five-field node schema")
            if properties["operator_id"] != {"const": binding.operator_id}:
                _fail("OperatorSchema", "Full-node schema must pin its exact operator identity")
            attributes = properties["attributes"]
            if type(attributes) is not dict or attributes.get("type") != "object" or attributes.get("additionalProperties") is not False or "patternProperties" in attributes:
                _fail("OperatorSchema", "Operator attributes must have an explicitly closed object schema")
            self._operators[binding.operator_id] = binding
            self._validators[binding.operator_id] = Draft202012Validator(schema, registry=self._registry)
        self._catalog_sha256 = codec.digest_value({
            "schema": "gxtxt.math.structural-schema-snapshot.v1",
            "schemas": [{"schema_id": uri, "sha256": self._pins[uri]} for uri in sorted(self._pins)],
            "operators": [{"operator_id": key, "schema_id": self._operators[key].schema_id,
                           "schema_sha256": self._operators[key].schema_sha256} for key in sorted(self._operators)]})
        self._document_validators = {}
        # Schema definitions belong to this closed, pinned catalog snapshot.
        # Reusing a successful definition check never skips value validation.
        self._resolved_document_references = set()

    def resolve_document_reference(self, schema_id, schema_sha256, reference=""):
        """Resolve an inert data-schema reference inside this held snapshot.

        The host pins the declaring schema. A payload reference can select only
        a schema already held here; it cannot install a resource or fetch one.
        No mutable schema objects or executable validators escape this owner.
        """
        if type(schema_id) is not str or type(schema_sha256) is not str or self._pins.get(schema_id) != schema_sha256:
            _fail("DocumentSchemaIntegrity", "Document schema differs from its installed pin")
        if type(reference) is not str or len(reference) > 512:
            _fail("DocumentSchemaReference", "Document schema reference must be bounded text")
        selected = reference or schema_id
        target, separator, fragment = selected.partition("#")
        target = target or schema_id
        if target not in self._schemas or (fragment and not fragment.startswith("/")):
            _fail("DocumentSchemaReference", "Document schema reference is absent from the held local snapshot")
        absolute = target + ("#" + fragment if separator else "")
        key = (schema_id, schema_sha256, absolute)
        if key in self._resolved_document_references:
            return absolute
        try:
            resolved = self._registry.resolver(base_uri=schema_id).lookup(absolute).contents
            if type(resolved) not in (dict, bool):
                _fail("DocumentSchemaReference", "Document reference must select a schema")
            Draft202012Validator.check_schema(resolved)
        except StructuralError:
            raise
        except Exception as error:
            raise StructuralError("DocumentSchemaReference", "Document schema reference does not resolve") from error
        if len(self._resolved_document_references) >= 1024:
            self._resolved_document_references.clear()
        self._resolved_document_references.add(key)
        return absolute

    def _validate_document_value(self, value, absolute):
        if absolute not in self._document_validators:
            # Bounded independently of source size and number of callers.
            if len(self._document_validators) >= 1024:
                self._document_validators.clear()
            self._document_validators[absolute] = Draft202012Validator(
                {"$ref": absolute}, registry=self._registry)
        if next(self._document_validators[absolute].iter_errors(value), None) is not None:
            _fail("DocumentSchema", "Document fails its installed local schema")

    def validate_document(self, json_bytes, schema_id, schema_sha256, reference=""):
        """Validate a complete document/default using the same local owner.

        This is structural validation only. In particular, a provider claiming
        installed operation authority or a scientifically false C02 object can
        be structurally valid while remaining unavailable or unadmitted.
        """
        absolute = self.resolve_document_reference(schema_id, schema_sha256, reference)
        value = self._codec.decode(json_bytes)
        self._validate_document_value(value, absolute)
        return {"schema": "gxtxt.math.structural-document-receipt.v1",
                "input_canonical_sha256": self._codec.digest_value(value),
                "schema_snapshot_sha256": self._catalog_sha256,
                "declaring_schema_id": schema_id, "declaring_schema_sha256": schema_sha256,
                "selected_schema_ref": absolute, "structural_valid": True,
                "mathematical_admission": False}

    def validate_json_value(self, json_bytes, schema_id, schema_sha256, reference=""):
        """Validate a scalar/array/null/default without weakening source JSON.

        The identity is explicitly domain-separated from object-source hashes;
        it hashes the fixed typed-value projection, not imaginary bare native
        scalar canonical bytes. This method neither installs nor admits data.
        """
        absolute = self.resolve_document_reference(schema_id, schema_sha256, reference)
        value = self._codec.decode_value(json_bytes)
        self._validate_document_value(value, absolute)
        return {"schema": "gxtxt.math.structural-json-value-receipt.v1",
                "canonical_value_envelope_sha256": self._codec.digest_value(
                    {"projection_id": "gxtxt.math.json-value-envelope.v1", "value": value}),
                "schema_snapshot_sha256": self._catalog_sha256,
                "declaring_schema_id": schema_id, "declaring_schema_sha256": schema_sha256,
                "selected_schema_ref": absolute, "structural_valid": True,
                "mathematical_admission": False}

    def _validate_node(self, node):
        if type(node) is not dict or set(node) != self._node_fields:
            _fail("NodeEnvelope", "Node must contain exactly the five typed envelope fields")
        # This shared contract precedes every installed schema. A future
        # extension cannot weaken typed graph identities or rescue attributes
        # through a permissive full-node schema.
        def identity(value):
            return type(value) is str and re.fullmatch(r"[A-Za-z][A-Za-z0-9_.:-]{0,127}", value) is not None
        if not identity(node["id"]) or not identity(node["operator_id"]):
            _fail("NodeEnvelope", "Node and operator identities must be bounded ASCII identifiers")
        if type(node["operator_schema_sha256"]) is not str or not re.fullmatch("[0-9a-f]{64}", node["operator_schema_sha256"]):
            _fail("NodeEnvelope", "Node schema pin must be an exact lowercase SHA256")
        children = node["children"]
        if type(children) is not list or len(children) > 128 or any(not identity(child) for child in children):
            _fail("NodeEnvelope", "Node children must be at most128 exact typed identifiers")
        if type(node["attributes"]) is not dict:
            _fail("NodeEnvelope", "Node attributes must be a bounded object before full-schema dispatch")
        operator = node["operator_id"]
        if operator not in self._operators:
            _fail("OperatorUnavailable", "Operator is absent from the held installed snapshot")
        binding = self._operators[operator]
        if node["operator_schema_sha256"] != binding.schema_sha256:
            _fail("OperatorIntegrity", "Node schema pin differs from the installed full-node schema")
        # Stop at the first structural error: no unbounded rendered diagnostic
        # or error list containing hostile source values is returned.
        error = next(self._validators[operator].iter_errors(node), None)
        if error is not None:
            _fail("NodeSchema", "Node fails its installed closed full-node schema")
        return operator

    def validate_nodes(self, json_bytes):
        request = self._codec.decode(json_bytes)
        if type(request) is not dict or set(request) != {"nodes"}:
            _fail("NodeEnvelope", "Node batch requires exactly the nodes field")
        nodes = request["nodes"]
        if type(nodes) is not list or not 1 <= len(nodes) <= 8192:
            _fail("NodeLimit", "Supply one to 8192 nodes within the native JSON budget")
        selected = set()
        identities = set()
        for node in nodes:
            selected.add(self._validate_node(node))
            if node["id"] in identities:
                _fail("NodeDuplicate", "Mathematical node identities must be unique")
            identities.add(node["id"])
        return {"schema": "gxtxt.math.structural-dispatch-receipt.v1",
                "input_canonical_sha256": self._codec.digest_value(request),
                "schema_snapshot_sha256": self._catalog_sha256,
                "node_count": len(nodes), "operator_ids": sorted(selected),
                "structural_valid": True, "mathematical_admission": False}
