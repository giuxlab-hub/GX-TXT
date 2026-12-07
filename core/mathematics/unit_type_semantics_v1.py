"""Original Unit Registry context and scalar/Boolean DAG type propagation.

The trusted caller supplies its existing Tcl interpreter, never a Dataset
callback or a registry reconstructed from source declarations. Full native and
registered schemas and binding relationships precede this internal gate.
This component does not establish domains, branches or mathematical admission.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from collections import deque
from copy import copy, deepcopy
import re

from definition_graph_v1 import DefinitionGraph
from scalar_semantics_v1 import check_scalar, _integer_text


class UnitTypeError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def _fail(code, message):
    raise UnitTypeError(code, message)


# Exact original complete-context identities before and after adding plane-angle Units.
_PRE_ANGLE_CONTEXT = '61c6f49f68c9bdbfe6c61fac58803498011f352212161d17bc9688c6f4f1c721'
_ANGLE_CONTEXT = 'c36b6abe3f5af51533f9c52436e000cf2607d7f7c4e2e015db378e9095255f48'
_LATER_ANGLE_UNITS = frozenset({'deg', 'rad'})
# Digest of the additive spatial catalog including all nine fields of each declaration.
_SPATIAL_ADDITIONS = '6252348915d04324c844abba9155ec5a4854cc18c72b20d46b59a9489b28bea8'
_LEGACY_METRE = re.compile(r'(?:da|[GMkhdcmunpµμ])?m')
_UNIT_TOKEN = re.compile(r'[A-Za-zµμ]+[²³23]?')


class OriginalUnitAuthority:
    """Hold actual original-owner state; source declarations have no authority."""
    FIELDS = ("label", "description", "owner_plugin", "canonical_unit",
              "conversion_kind", "scale", "offset", "to_canonical", "from_canonical")

    def __init__(self, tcl):
        self._tcl = tcl
        self._call = tcl.call
        self._snapshot = self._call("::GX::unitRegistryContextCapture")
        self._fingerprint = self._text(self._get(self._snapshot, "fingerprint_sha256"))
        context = self._get(self._snapshot, "context")
        self._definitions = {}
        for unit in self._tcl.splitlist(self._call("dict", "keys", context)):
            row = self._get(context, unit)
            self._definitions[self._text(unit)] = {k: self._text(self._get(row, k)) for k in self.FIELDS}
        self.assert_current()

    def _get(self, value, *keys):
        return self._call("dict", "get", value, *keys)

    def _text(self, value):
        return str(self._call("format", "%s", value))

    def assert_current(self):
        try:
            result = self._call("::GX::unitRegistryContextCheck", self._snapshot)
            if not int(self._get(result, "matched")):
                _fail("UnitContextChanged", "Original Unit Registry context changed")
        except UnitTypeError:
            raise
        except Exception as error:
            raise UnitTypeError("UnitContextChanged", "Original Unit Registry context is no longer current") from error

    def export_source_context(self):
        self.assert_current()
        return {"api_id": "UNIT_REGISTRY_API_v1", "api_version": 1,
                "fingerprint_sha256": self._fingerprint,
                "definitions": [{"unit_id": u, "original_definition": deepcopy(d)}
                                for u,d in sorted(self._definitions.items())]}

    def historical_read(self, source):
        """Reproject the held original owner after exact stored-contract selection."""
        self.assert_current()
        if type(source) is not dict or source.get('fingerprint_sha256') == self._fingerprint:
            self.check_source_context(source)
            return self
        target = source.get('fingerprint_sha256')
        projected = self._get(self._snapshot, 'context')
        projected_id = self._fingerprint
        spatial = frozenset()
        if projected_id != _ANGLE_CONTEXT:
            projected, spatial = self._before_spatial_catalog(projected)
            projected_id = self._text(self._call('::GX::_unitRegistryContextFingerprint', projected))
        angles = frozenset()
        if projected_id == _ANGLE_CONTEXT and target == _PRE_ANGLE_CONTEXT:
            angles = _LATER_ANGLE_UNITS
            projected = self._call('dict', 'remove', projected, *sorted(angles))
            projected_id = self._text(self._call('::GX::_unitRegistryContextFingerprint', projected))
        if projected_id != target:
            _fail("UnitContextIdentity", "The original Unit owner does not reproduce the historical context")
        authority = copy(self)
        authority._fingerprint = projected_id
        authority._definitions = {k: v for k, v in self._definitions.items() if k not in spatial and k not in angles}
        authority._later_units = angles
        authority._later_spatial = spatial
        authority.check_source_context(source)
        return authority

    def _before_spatial_catalog(self, live):
        # Derive from trusted CORE registrations, independently of any Dataset claims.
        original = set(self._tcl.splitlist(self._call('::GX::unitSelectorCandidates_before_unit_registry')))
        groups = self._call('::GX::unitSpatialSymbols')
        spatial = set()
        for kind in self._tcl.splitlist(self._call('dict', 'keys', groups)):
            spatial.update(self._tcl.splitlist(self._get(groups, kind)))
        spatial.difference_update(original)
        if not spatial <= self._definitions.keys():
            _fail("UnitContextIdentity", "The original spatial catalog is incomplete")
        rows = self._call('dict', 'create')
        for symbol in sorted(spatial):
            rows = self._call('dict', 'replace', rows, symbol, self._get(live, symbol))
        if self._text(self._call('::GX::_unitRegistryContextFingerprint', rows)) != _SPATIAL_ADDITIONS:
            _fail("UnitContextIdentity", "The original spatial declarations differ from the registered transition")
        return self._call('dict', 'remove', live, *sorted(spatial)), frozenset(spatial)

    def check_source_context(self, source):
        self.assert_current()
        if (type(source) is not dict or set(source) != {"api_id", "api_version", "fingerprint_sha256", "definitions"}
                or source["api_id"] != "UNIT_REGISTRY_API_v1" or type(source["api_version"]) is not int
                or source["api_version"] != 1 or source["fingerprint_sha256"] != self._fingerprint):
            _fail("UnitContextIdentity", "Source must identify the exact actual Unit Registry context")
        rows = source["definitions"]
        if type(rows) is not list or len(rows) != len(self._definitions):
            _fail("UnitContextDefinitions", "Source must preserve the complete actual original definition map")
        definitions = {}
        for row in rows:
            if type(row) is not dict or set(row) != {"unit_id", "original_definition"} or type(row["unit_id"]) is not str:
                _fail("UnitContextDefinitions", "Source Unit declarations have an invalid closed identity")
            unit = row["unit_id"]
            definition = row["original_definition"]
            if (unit in definitions or type(definition) is not dict or set(definition) != set(self.FIELDS)
                    or any(type(v) is not str for v in definition.values())):
                _fail("UnitContextDefinitions", "Original Unit definitions require unique IDs and their nine exact strings")
            definitions[unit] = definition
        if definitions != self._definitions:
            _fail("UnitContextDefinitions", "Source Unit definitions differ from original active authority; nothing is imported")

    def _plan(self, command, *args):
        try:
            raw = self._call(command, *args)
            result = {self._text(k): self._get(raw,k) for k in self._tcl.splitlist(self._call("dict", "keys", raw))}
            for name in ("output_unit", "dimension_key"):
                if name in result: result[name] = self._text(result[name])
            for name in ("left_scale", "right_scale", "argument_to_base_scale", "result_scale", "argument_offset"):
                if name in result: result[name] = float(result[name])
            return result
        except Exception as error:
            raise UnitTypeError("UnitPlanUnavailable", "Original CORE Unit Registry refused this quantity operation") from error

    def _check_plan_units(self, *units):
        if not hasattr(self, '_later_units'):
            return
        for unit in units:
            tokens = _UNIT_TOKEN.findall(unit)
            if self._later_units.intersection(tokens):
                _fail("UnitReference", "Later plane-angle Units are outside the historical source context")
            if unit in self._definitions:
                continue
            for token in tokens:
                if token in self._later_spatial and not _LEGACY_METRE.fullmatch(token):
                    _fail("UnitReference", "This spatial unit spelling is outside the historical source context")

    def arithmetic(self, operator, left, right):
        self._check_plan_units(left, right)
        plan = self._plan("::GX::unitRegistryArithmeticPlan", operator, left, right)
        self.power(plan["output_unit"], 1, 1)
        return plan

    def power(self, unit, numerator, denominator):
        self._check_plan_units(unit)
        plan = self._plan("::GX::unitRegistryRationalPowerPlan", unit, numerator, denominator)
        self._check_plan_units(plan["output_unit"])
        return plan

    def unit(self, reference):
        if (type(reference) is not dict or set(reference) != {"unit_id", "registry_context_sha256", "quantity_semantics"}
                or reference["registry_context_sha256"] != self._fingerprint):
            _fail("UnitReference", "A Unit reference must bind this exact context without unchecked dimension claims")
        unit = reference["unit_id"]
        if type(unit) is not str or not 1 <= len(unit) <= 128 or len(unit.encode('utf-8')) > 512:
            _fail("UnitReference", "An explicit bounded Unit identifier is required")
        # First scalar profile is homogeneous linear. Angle/frequency/affine/
        # opaque meanings need separate original-owner semantic capabilities.
        if reference["quantity_semantics"] != "linear":
            _fail("UnitProfileUnavailable", "This scalar profile does not establish the declared quantity semantics")
        self.power(unit, 1, 1)
        return unit


_ORDER = {"integer": 0, "real": 1, "complex": 2}
def _scalar(number, unit):
    return {"kind": "scalar", "number_kind": number, "unit": unit}
def _boolean():
    return {"kind": "boolean"}
def _numeric(value):
    if value["kind"] != "scalar": _fail("ScalarOperand", "Operator requires a scalar numeric operand")
    return value
def _logical(value):
    if value["kind"] != "boolean": _fail("BooleanOperand", "Condition requires a Boolean operand")
def _promote(*values):
    return max((_numeric(v)["number_kind"] for v in values),key=_ORDER.__getitem__)


def check_scalar_unit_types(source, authority, *, admitted_real_named_constants=frozenset()):
    """Infer scalar/Boolean types through the DAG using actual original plans.

    This local proof is intentionally independent of real-domain/complex-branch
    validity. A later evaluation owner must apply returned scales exactly once.
    No expression values are evaluated here. Unsupported types/operators refuse.
    """
    if type(authority) is not OriginalUnitAuthority:
        _fail("UnitAuthority", "The gate requires its original-owner context holder")
    authority.check_source_context(source["unit_context"])
    definition = source["definition"]
    graph = DefinitionGraph(definition["nodes"], definition["root_node_id"])
    if definition["kind"] != "expression_ast":
        _fail("TypeProfileUnavailable", "Retained models and formal relations need their complete original-owner profiles")
    symbols = {}
    declared = {}
    def scalar_kind(value):
        kind = check_scalar(value,admitted_real_named_constants=admitted_real_named_constants)["kind"]
        return "integer" if kind == "integer" else "complex" if kind == "complex" else "real"
    def assign(value, expected):
        if expected["kind"] == "boolean":
            if value.get("kind") != "boolean" or type(value.get("value")) is not bool:
                _fail("AssignmentType", "Boolean Symbol requires a Boolean assignment")
        elif value.get("kind") != "scalar" or _ORDER[scalar_kind(value["value"])] > _ORDER[expected["number_kind"]]:
            _fail("AssignmentType", "Assignment cannot narrow its declared scalar number kind")
    for row in source["symbols"]:
        identity = row["id"]
        if identity in symbols: _fail("SymbolDuplicate", "Symbol declarations must be unique")
        symbols[identity] = row
        typ = row["type"]
        if typ["kind"] == "scalar":
            declared[identity] = _scalar(typ["number_kind"], authority.unit(typ["unit"]))
            if row["role"] == "bound_index" and (typ["number_kind"] != "integer" or authority.power(declared[identity]["unit"],1,1)["dimension_key"] != "1"):
                _fail("IndexType", "Bound index must be a dimensionless integer")
        elif typ["kind"] == "boolean": declared[identity] = _boolean()
        else: _fail("TypeProfileUnavailable", "This profile supports scalar and Boolean Symbols only")
        if "declared_assignment" in row: assign(row["declared_assignment"],declared[identity])
    for row in source["parameters"]:
        identity = row["symbol_id"]
        if identity not in symbols or symbols[identity]["role"] != "parameter":
            _fail("ParameterSymbol", "Parameter must resolve its authoritative Symbol role")
        assign(row["value"], declared[identity])
    nodes = {r["id"]: r for r in definition["nodes"]}
    parents = {i: [] for i in nodes}
    pending = {}
    for identity,row in nodes.items():
        pending[identity] = len(row["children"])
        for child in row["children"]: parents[child].append(identity)
    ready = deque(i for i,n in pending.items() if n==0)
    inferred = {}; plans = {}
    binary = {"add":"+", "subtract":"-", "multiply":"*", "divide":"/"}
    relation = {"equal":"==", "not_equal":"!=", "less":"<", "less_equal":"<=", "greater":">", "greater_equal":">="}
    def combine(left,right,operator):
        kind = _promote(left,right)
        plan = authority.arithmetic(operator,left["unit"],right["unit"])
        if kind == "integer" and any(not plan[key].is_integer() for key in ("left_scale","right_scale")):
            kind = "real"
        return _scalar(kind,plan["output_unit"]),plan
    def dimensionless(value):
        _numeric(value)
        plan = authority.arithmetic("+","1",value["unit"])
        return plan
    while ready:
        identity = ready.popleft(); node = nodes[identity]
        op = node["operator_id"]; a = node["attributes"]; children = [inferred[c] for c in node["children"]]
        name = op.removeprefix("gxtxt.math.").removesuffix(".v1")
        plan = None
        if name == "literal.scalar": value = _scalar(scalar_kind(a["value"]),"1")
        elif name == "literal.boolean": value = _boolean()
        elif name in ("symbol.reference", "constant.reference", "parameter.reference"):
            symbol_id = a["symbol_id"]
            if symbol_id not in declared: _fail("SymbolMissing", "Reference has no authoritative Symbol")
            role = {"constant.reference":"constant", "parameter.reference":"parameter"}.get(name)
            if role and symbols[symbol_id]["role"] != role: _fail("ReferenceRole", "Typed reference disagrees with its Symbol role")
            value = declared[symbol_id]
        elif name in {"arithmetic."+n for n in binary}:
            operator = binary[name.split('.')[1]]
            value,plan = combine(children[0],children[1],operator)
            if operator == "/" and value["number_kind"] == "integer": value = _scalar("real",value["unit"])
        elif name in ("arithmetic.positive", "arithmetic.negative"):
            value = _numeric(children[0])
        elif name == "arithmetic.power":
            left,right = map(_numeric,children); exponent_plan = dimensionless(right)
            exponent_node = nodes[node["children"][1]]; exponent = None
            if exponent_node["operator_id"] == "gxtxt.math.literal.scalar.v1":
                raw = exponent_node["attributes"]["value"]
                if raw["kind"] == "integer": exponent = (_integer_text(raw["decimal"]),1)
                elif raw["kind"] == "rational": exponent = (_integer_text(raw["numerator"]),_integer_text(raw["denominator"],positive=True))
            if authority.power(left["unit"],1,1)["dimension_key"] != "1":
                if exponent is None or exponent_plan["right_scale"] != 1:
                    _fail("UnitPowerExponent", "Dimensionful power needs an exact literal bounded rational exponent")
                plan = authority.power(left["unit"],*exponent)
            else:
                plan = {"output_unit":"1", "base_to_dimensionless":dimensionless(left), "exponent_to_dimensionless":exponent_plan}
            kind = _promote(left,right)
            if kind == "integer" and (exponent is None or exponent[0]<0 or exponent[1]!=1
                    or exponent_plan["right_scale"] != 1
                    or ("result_scale" in plan and not plan["result_scale"].is_integer())
                    or ("base_to_dimensionless" in plan and plan["base_to_dimensionless"]["right_scale"] != 1)):
                kind = "real"
            value = _scalar(kind,plan["output_unit"])
        elif name.startswith("function.") and name.split('.')[1] in {"sin","cos","tan","exp","log","log10","sqrt","abs"}:
            operand = _numeric(children[0]); function = name.split('.')[1]
            kind = operand["number_kind"]
            if function == "sqrt":
                plan = authority.power(operand["unit"],1,2); kind = "complex" if kind == "complex" else "real"
                value = _scalar(kind,plan["output_unit"])
            elif function == "abs":
                value = _scalar("real" if kind=="complex" else kind,operand["unit"])
            else:
                plan = dimensionless(operand); value = _scalar("complex" if kind=="complex" else "real","1")
        elif name in {"relation."+n for n in relation}:
            left,right = children; operator = relation[name.split('.')[1]]
            kind = _promote(left,right)
            if kind == "complex" and operator not in ("==","!="):
                _fail("OrderedComplex", "An ordered comparison requires real or integer operands")
            _,plan = combine(left,right,operator); value = _boolean()
        elif name in ("condition.and", "condition.or", "condition.not"):
            for child in children: _logical(child)
            value = _boolean()
        elif name == "piecewise.branch":
            _logical(children[0]); _numeric(children[1]); value = {"kind":"branch", "value":children[1]}
        elif name == "piecewise":
            branches = []
            for child in children:
                if child["kind"] != "branch": _fail("PiecewiseBranch", "Piecewise requires actual typed branches")
                branches.append(child["value"])
            value = branches[0]; branch_plans = []
            for child in branches[1:]: value,p = combine(value,child,"+"); branch_plans.append(p)
            plan = {"branch_conversions":branch_plans}
        elif name in ("sum.finite", "series.formal", "series.partial_sum", "formal.qualify"):
            if len(children) != 1: _fail("TypeProfileUnavailable", "This profile needs a single scalar body")
            value = _numeric(children[0]); authority.power(value["unit"],1,1)
            if name == "series.formal" and value["number_kind"] == "integer": value = _scalar("real",value["unit"])
        else: _fail("TypeProfileUnavailable", "Operator has no admitted scalar/Boolean type rule in this profile")
        inferred[identity] = value
        if plan is not None: plans[identity] = plan
        for parent in parents[identity]:
            pending[parent] -= 1
            if pending[parent] == 0: ready.append(parent)
    if len(inferred)!=len(nodes): _fail("TypeTraversal", "Not all original DAG nodes acquired a type")
    outputs = definition["output_symbol_ids"]
    if len(outputs)!=1: _fail("TypeProfileUnavailable", "This profile requires one scalar/Boolean output")
    output_id = outputs[0]
    if output_id not in declared or symbols[output_id]["role"] != "output":
        _fail("OutputSymbol", "Result requires its authoritative output Symbol")
    actual = inferred[definition["root_node_id"]]; expected = declared[output_id]
    if actual["kind"] != expected["kind"]: _fail("OutputType", "Output type differs from its exact source result")
    output_plan = None
    if actual["kind"] == "scalar":
        if _ORDER[actual["number_kind"]] > _ORDER[expected["number_kind"]]: _fail("OutputType", "Output declaration narrows the inferred number kind")
        output_plan = authority.arithmetic("+",expected["unit"],actual["unit"])
        if expected["number_kind"] == "integer" and not output_plan["right_scale"].is_integer():
            _fail("OutputType", "Output unit conversion does not preserve integer coordinates")
    authority.assert_current()
    return {"schema":"gxtxt.math.scalar-unit-type-receipt.v1", "profile":"homogeneous-scalar-boolean-v1",
            "graph":graph.receipt(), "inferred_node_types":inferred, "original_Unit_plans":plans,
            "output_conversion_plan":output_plan, "unit_context_sha256":authority._fingerprint,
            "scalar_unit_type_relationships_valid":True, "dimension_arithmetic":"original_CORE_exact_integral",
            "scale_arithmetic":"original_CORE_binary64", "value_evaluation_performed":False,
            "domain_validity_checked":False, "complex_branch_validity_checked":False,
            "provider_admission":False, "mathematical_admission":False}
