"""Publish one dimensionless practice Function for the piecewise Algebra examples."""
import json

import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare


gxtxt_parameter_declare("operand", "string", default="A",
                        description="Choose practice Function A or B.")
gxtxt_parameter_declare("extrema", "string", default="no",
                        description="Choose yes to create a separate Function that authorizes a bounded extrema Study.")
extrema = gxtxt_context()["parameters"]["extrema"].strip().lower()
if extrema not in ("yes", "no"):
    raise ValueError("Choose yes or no for extrema.")
letter = gxtxt_context()["parameters"]["operand"].strip().upper()
if letter not in ("A", "B"):
    raise ValueError("Choose A or B.")

api = "MATHEMATICAL_MODEL_PROVIDER_API_v1"
provider = "function.piecewise_real_v1"
context = gxtxt_api_call(api, "construction_context", [provider])
operators = {row["operator_id"]: row["schema_sha256"] for row in context["operators"]}
unit = {"unit_id": "1", "quantity_semantics": "linear",
        "registry_context_sha256": context["unit_context"]["fingerprint_sha256"]}
origin = {"kind": "declared", "sources": [],
          "statement": "Dimensionless mathematical definition for the piecewise Algebra example."}


def integer(value):
    return {"kind": "integer", "decimal": str(value)}


def node(name, operator, children=(), **attributes):
    operator_id = "gxtxt.math." + operator + ".v1"
    return {"id": name, "operator_id": operator_id, "operator_schema_sha256": operators[operator_id],
            "children": list(children), "attributes": attributes}


def symbol(name, role):
    return {"id": name, "label": name, "role": role, "origin": origin,
            "type": {"kind": "scalar", "number_kind": "real", "shape": [],
                     "unit": unit, "precision_intent": "exact"}}


def domain(identifier, coverage):
    interval = {"symbol_id": "x", "lower": {"kind": "finite", "value": integer(-2)},
                "upper": {"kind": "finite", "value": integer(2)},
                "lower_closed": True, "upper_closed": True}
    return {"status": "available", "domain_id": identifier, "coordinate_order": ["x"],
            "coordinates": [{"role": "independent", "symbol_id": "x", "unit": unit}],
            "frame_id": "tutorial_frame", "orientation": "direct",
            "representation": {"kind": "cartesian_regions",
                               "regions": [{"intervals": [interval], "exclusions": []}]},
            "coverage": {"kind": coverage, "qualified_statement": "Closed interval from -2 to 2.",
                         "sources": []}, "origin": origin}


# A has a jump at zero. For B, the first branch covers the whole domain.
# B's second guard deliberately overlaps the first and has lower priority.
if letter == "A":
    description = "A(x) equals x below zero and x + 1 at and above zero on [-2, 2]."
    nodes = [
        node("root", "piecewise", ["negative", "nonnegative"],
             selection_policy="disjoint_domains", unmatched_policy="undefined"),
        node("negative", "piecewise.branch", ["below", "coordinate"], branch_id="negative"),
        node("nonnegative", "piecewise.branch", ["above", "sum"], branch_id="nonnegative"),
        node("below", "relation.less", ["coordinate", "zero"]),
        node("one", "literal.scalar", value=integer(1)),
        node("sum", "arithmetic.add", ["coordinate", "one"]),
    ]
else:
    description = ("B(x) equals 2x on [-2, 2]. The first matching branch takes priority "
                   "over a second branch with value 101 at nonnegative x.")
    nodes = [
        node("root", "piecewise", ["primary", "overlap"],
             selection_policy="ordered_first_match", unmatched_policy="undefined"),
        node("primary", "piecewise.branch", ["in_domain", "product"], branch_id="primary"),
        node("overlap", "piecewise.branch", ["above", "shadow"], branch_id="overlap"),
        node("in_domain", "relation.greater_equal", ["coordinate", "lower"]),
        node("lower", "literal.scalar", value=integer(-2)),
        node("two", "literal.scalar", value=integer(2)),
        node("shadow", "literal.scalar", value=integer(101)),
        node("product", "arithmetic.multiply", ["two", "coordinate"]),
    ]
nodes.extend([node("above", "relation.greater_equal", ["coordinate", "zero"]),
              node("coordinate", "symbol.reference", symbol_id="x"),
              node("zero", "literal.scalar", value=integer(0))])

title = "Piecewise practice " + letter
recipe = {
    "schema": "gxtxt.mathematical.ast-recipe.v1",
    "definition": {"kind": "expression_ast", "root_node_id": "root", "nodes": nodes,
                   "output_symbol_ids": ["f"], "binders": []},
    "symbols": [symbol("x", "free_input"), symbol("f", "output")],
    "constants": [], "parameters": [], "scientific_assumptions": [], "convergence": {"claims": []},
    "domains": {
        "definition": domain("domain.definition", "mathematical_definition"),
        "admitted_evaluation": domain("domain.admitted_evaluation", "declared_admission"),
        "requested_query_or_sample": domain("domain.requested", "requested_queries"),
        "training": {"status": "not_applicable", "reason": "Declared example.", "origin": origin},
        "held_validation": {"status": "not_applicable", "reason": "Declared example.", "origin": origin},
    },
    "evaluation_policy": {
        "default_action": "notation_only", "operations": ["evaluate"], "precision_intent": "binary64",
        "budgets": {"max_terms": 0, "max_samples": 9, "max_primitive_work": 1000,
                    "max_retained_bytes": 4096, "timeout_ms": 30000, "cancellation_required": True},
        "assumptions": [], "finite_policies": [],
    },
    "source_precision": {"source_exactness": "exact", "representations": ["integer", "rational"],
                         "rounding_policy": "exact_arithmetic", "origin": origin},
    "metadata": {"title": title, "description": description, "tags": ["tutorial"],
                 "references": [], "origin": origin},
}
if extrema == "yes":
    recipe["evaluation_policy"]["operations"].append("bounded_piecewise_extrema")
    recipe["evaluation_policy"]["budgets"]["max_retained_bytes"] = 65536
    title += " (bounded extrema)"
    recipe["metadata"]["title"] = title
request = json.dumps({"recipe": recipe}, ensure_ascii=False).encode("utf-8")
function = gxtxt_api_call(api, "construct_declared_function",
                          [provider, np.frombuffer(request, dtype=np.uint8).copy()])
target = {"dataset_id": "tutorial.piecewise." + letter.lower() + (".extrema" if extrema == "yes" else ""), "label": title}
published = gxtxt_api_call(api, "publish_function", [provider, function["function_uint8"], target])
print("Published", published["dataset_id"], published["sha256"])
