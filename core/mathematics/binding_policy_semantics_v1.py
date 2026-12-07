"""Common local lexical/index policy/claim associations after full schemas.

This composes already checked local owners; no provider/rule, permission, Unit,
type, domain, retained-state, accumulation, convergence truth or notation proof
is manufactured. An actual public admission owner must establish them all.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from lexical_semantics_v1 import check_lexical_bindings
from finite_index_law_v1 import check_finite_index_law, _integer


class BindingPolicyError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def _fail(code, message):
    raise BindingPolicyError(code, message)


def _indexed(rows, field, code):
    if type(rows) is not list or len(rows) > 8192:
        _fail(code, "Association table exceeds the bounded source contract")
    result = {}
    for row in rows:
        identity = row[field]
        if identity in result:
            _fail(code, "Association identities must be unique")
        result[identity] = row
    return result


def check_binding_policy_relationships(source):
    """Check complete local links; all wider admission flags remain false."""
    definition = source["definition"]
    lexical = check_lexical_bindings(definition, source["symbols"])
    nodes = _indexed(definition["nodes"], "id", "NodeDuplicate")
    binders = _indexed(definition["binders"], "binder_id", "BinderDuplicate")
    policies = _indexed(source["evaluation_policy"]["finite_policies"], "policy_id", "PolicyDuplicate")
    claims = _indexed(source["convergence"]["claims"], "claim_id", "ClaimDuplicate")
    owners = {node["attributes"]["binder_id"]: node for node in nodes.values() if "binder_id" in node["attributes"]}
    # Lexical gate already checked one distinct owner per declaration, the
    # actual body edge, supported profile and every declared parent claim.
    root = definition["root_node_id"]
    for row in claims.values():
        scope = row["scope"]
        if scope["definition_root_node_id"] != root:
            _fail("ClaimScope", "Claim belongs to a different exact definition root")
        kind = scope["kind"]
        if kind in ("node", "binder") and scope["node_id"] not in nodes:
            _fail("ClaimScope", "Claim references an absent exact source node")
        if kind == "binder":
            binder_id = scope["binder_id"]
            if binder_id not in binders or owners[binder_id]["id"] != scope["node_id"]:
                _fail("ClaimScope", "Claim does not belong to its exact binder owner node")
        elif kind not in ("definition", "node"):
            _fail("ClaimScope", "Unknown convergence association scope")
    used_policies = set()
    for binder_id, binder in binders.items():
        semantics = binder["semantics"]
        if semantics["kind"] == "finite_integer_range":
            expected = [semantics["finite_policy_id"]]
        elif semantics["kind"] == "formal_integer_series":
            _integer(semantics["lower_index"])
            if _integer(semantics["step"]) <= 0 or semantics["upper_bound"] != {"kind": "positive_infinity"}:
                _fail("SeriesIndex", "Initial formal-series profile requires an exact positive step toward positive infinity")
            expected = semantics["finite_policy_ids"]
            claim_id = semantics["convergence_claim_id"]
            if claim_id not in claims:
                _fail("ClaimMissing", "Formal series references an undeclared convergence claim")
            required_scope = {"kind": "binder", "definition_root_node_id": root,
                              "node_id": owners[binder_id]["id"], "binder_id": binder_id}
            if claims[claim_id]["scope"] != required_scope:
                _fail("ClaimScope", "A whole-definition or other scoped claim cannot stand for this series")
        else:
            _fail("PolicyProfileUnavailable", "Binding policy needs another admitted semantics profile")
        for policy_id in expected:
            if policy_id not in policies:
                _fail("PolicyMissing", "Binder references an undeclared finite policy")
            if policies[policy_id]["binder_id"] != binder_id:
                _fail("PolicyBinder", "Finite policy is associated with a different exact binder")
            used_policies.add(policy_id)
    if used_policies != set(policies):
        _fail("PolicyUnused", "Finite policy is not associated with any declared binder use")
    summaries = []
    for policy_id, row in policies.items():
        binder_id = row["binder_id"]
        if binder_id not in binders:
            _fail("PolicyBinder", "Finite policy references an absent binder")
        binder = binders[binder_id]
        semantics = binder["semantics"]
        policy = row["policy"]
        metadata = policy["binder"]
        if (metadata["binder_id"] != binder_id or metadata["symbol_id"] != semantics["index_symbol_id"] or
                metadata["body_root_node_id"] != semantics["body_node_id"] or
                metadata.get("parent_binder_id") != binder.get("parent_binder_id")):
            _fail("PolicyBinding", "Policy binder/index/body/parent differs from the exact lexical declaration")
        bounds = policy["range"]
        if semantics["kind"] == "finite_integer_range":
            if bounds != semantics["range"]:
                _fail("PolicyRange", "Finite execution policy cannot change the mathematical range")
        else:
            if (bounds["lower"] != semantics["lower_index"] or bounds["step"] != semantics["step"] or
                    not bounds["lower_inclusive"]):
                _fail("SeriesPrefix", "Finite series policy must begin at the exact declared series origin and step")
        symbols = {row["id"]: row for row in source["symbols"]}
        for coefficient in policy["coefficient_bindings"]:
            identity = coefficient["symbol_id"]
            if identity not in symbols or symbols[identity]["role"] not in ("constant", "parameter"):
                _fail("CoefficientBinding", "Coefficient axis must resolve an authoritative constant or parameter Symbol")
        law = check_finite_index_law(policy)
        summaries.append({"policy_id": policy_id, "binder_id": binder_id, "index_law": law})
    for node in nodes.values():
        if node["operator_id"] != "gxtxt.math.series.partial_sum.v1":
            continue
        series = nodes[node["children"][0]]
        if series["operator_id"] != "gxtxt.math.series.formal.v1":
            _fail("PartialSumSource", "A partial sum must reference its actual formal series node")
        binder = binders[series["attributes"]["binder_id"]]
        if node["attributes"]["finite_policy_id"] not in binder["semantics"]["finite_policy_ids"]:
            _fail("PartialSumPolicy", "Partial sum references another series or undeclared finite policy")
    return {"schema": "gxtxt.math.binding-policy-relationship-receipt.v1",
            "lexical": lexical, "finite_policies": summaries, "claim_scopes_checked": len(claims),
            "binding_policy_relationships_valid": True, "registered_rule_authority_checked": False,
            "type_Unit_domain_checks_complete": False, "source_permission_checked": False,
            "coefficient_values_checked": False, "convergence_truth_checked": False,
            "infinite_evaluation_authorized": False, "notation_fidelity_checked": False,
            "provider_admission": False, "mathematical_admission": False}
