"""Resolve analytical derivative operands on a proved piecewise definition.

The public caller owns operation admission. This stage returns exact polynomial
branch models for the registered Numeric owner, with a status for each query.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from bisect import bisect_left, bisect_right
from fractions import Fraction
import math
import sys

from finite_polynomial_program_v1 import fail
from piecewise_program_v1 import _source_plan


ZERO = Fraction(0)
ONE = Fraction(1)
MAX_DEGREE = 63
MAX_BINARY64 = Fraction.from_float(sys.float_info.max)
MIN_NORMAL = Fraction.from_float(sys.float_info.min)


class UnsupportedPolynomial(ValueError):
    """The scientific source is outside the declared polynomial profile."""


def _polynomial(request, root, coordinate, cache):
    """Return exact ascending coefficients. Charge before each bounded operation."""
    def arithmetic(name, left, right=None):
        request.charge()
        return request.exact(name, left, right)

    def multiply(left, right):
        if len(left) + len(right) - 2 > MAX_DEGREE:
            raise UnsupportedPolynomial("degree_limit")
        coefficients = [ZERO] * (len(left) + len(right) - 1)
        for i, a in enumerate(left):
            for j, b in enumerate(right):
                product = arithmetic("multiply", a, b)
                coefficients[i + j] = arithmetic("add", coefficients[i + j], product)
        return coefficients

    def visit(identity):
        request.charge()
        if identity in cache:
            return cache[identity]
        node = request.nodes[identity]
        op = node["operator_id"]
        attr = node["attributes"]
        if op == "gxtxt.math.symbol.reference.v1" and attr["symbol_id"] == coordinate:
            result = [ZERO, ONE]
        elif op == "gxtxt.math.literal.scalar.v1":
            result = [request.scalar(attr["value"])]
        elif op == "gxtxt.math.parameter.reference.v1" and attr["symbol_id"] in request.parameters:
            result = [request.scalar(request.parameters[attr["symbol_id"]])]
        elif op == "gxtxt.math.constant.reference.v1":
            assignment = request.symbols[attr["symbol_id"]].get("declared_assignment", {})
            if assignment.get("kind") != "scalar":
                raise UnsupportedPolynomial("unbound_constant")
            result = [request.scalar(assignment["value"])]
        elif op == "gxtxt.math.arithmetic.negative.v1":
            child, = node["children"]
            result = [arithmetic("negative", x) for x in visit(child)]
        elif op in ("gxtxt.math.arithmetic.add.v1", "gxtxt.math.arithmetic.subtract.v1",
                    "gxtxt.math.arithmetic.multiply.v1", "gxtxt.math.arithmetic.divide.v1",
                    "gxtxt.math.arithmetic.power.v1"):
            left_id, right_id = node["children"]
            left, right = visit(left_id), visit(right_id)
            if op in ("gxtxt.math.arithmetic.add.v1", "gxtxt.math.arithmetic.subtract.v1"):
                result = list(left) + [ZERO] * max(0, len(right) - len(left))
                for i, coefficient in enumerate(right):
                    if op == "gxtxt.math.arithmetic.subtract.v1":
                        coefficient = arithmetic("negative", coefficient)
                    result[i] = arithmetic("add", result[i], coefficient)
            elif op == "gxtxt.math.arithmetic.multiply.v1":
                result = multiply(left, right)
            elif op == "gxtxt.math.arithmetic.divide.v1":
                if len(right) != 1 or right[0] == ZERO:
                    raise UnsupportedPolynomial("nonconstant_or_zero_divisor")
                result = [arithmetic("divide", x, right[0]) for x in left]
            else:
                if len(right) != 1 or right[0].denominator != 1 or not 0 <= right[0] <= MAX_DEGREE:
                    raise UnsupportedPolynomial("unsupported_power")
                result = [ONE]
                for _ in range(int(right[0])):
                    result = multiply(result, left)
        else:
            raise UnsupportedPolynomial("unsupported_branch_expression")
        while len(result) > 1 and result[-1] == ZERO:
            result.pop()
        cache[identity] = tuple(result)
        return cache[identity]

    return visit(root)


def _boundary_value_and_slope(coefficients, q, request):
    value, slope = coefficients[-1], ZERO
    for coefficient in reversed(coefficients[:-1]):
        request.charge(4)
        slope = request.exact("add", request.exact("multiply", slope, q), value)
        value = request.exact("add", request.exact("multiply", value, q), coefficient)
    return value, slope


def _derivative_model(coefficients, request):
    """Convert the exact derivative polynomial to descending Numeric operands."""
    request.charge(len(coefficients))
    derivative = tuple(request.exact("multiply", Fraction(k), value)
                       for k, value in enumerate(coefficients) if k) or (ZERO,)
    magnitude = max(map(abs, derivative))
    shift = 0
    if magnitude and (magnitude > MAX_BINARY64 or magnitude < MIN_NORMAL):
        shift = magnitude.numerator.bit_length() - magnitude.denominator.bit_length()
        if abs(shift) > 4096:
            raise UnsupportedPolynomial("coefficient_scale_budget")
    scale = Fraction(2) ** shift
    normalized = [request.exact("divide", coefficient, scale) for coefficient in reversed(derivative)]
    binary = [float(coefficient) for coefficient in normalized]
    rounded = [i for i, (x, coefficient) in enumerate(zip(binary, normalized, strict=True))
               if Fraction.from_float(x) != coefficient]
    underflow = [i for i in rounded if binary[i] == 0.]
    return derivative, dict(coefficients=binary, output_scale_exponent=shift,
                            rounded_coefficient_indices=rounded, zeroed_coefficient_indices=underflow)


def _reference(derivative, q, request):
    """Bracket the exact polynomial to qualify the independent Numeric reply."""
    value = derivative[-1]
    for coefficient in reversed(derivative[:-1]):
        request.charge(2)
        value = request.exact("add", request.exact("multiply", value, q), coefficient)
    if abs(value) > MAX_BINARY64:
        return None
    nearest = float(value)
    represented = Fraction.from_float(nearest)
    lower = math.nextafter(nearest, -math.inf) if represented > value else nearest
    upper = math.nextafter(nearest, math.inf) if represented < value else nearest
    return dict(nearest=nearest, lower=lower, upper=upper)


def compile_ordinary_derivatives(source, authority, coordinates):
    """Find two-sided derivatives of the source expression at finite binary64 queries.

    Definition neighborhoods decide differentiability. The evaluation and query
    domains restrict the requested point alone. Signed query bits pass through to
    Numeric; exact rational coordinates select the mathematical interval.
    """
    budget = source["evaluation_policy"]["budgets"]
    if not 1 <= len(coordinates) <= min(4096, budget["max_samples"]):
        fail("EvaluationBudget", "Derivative queries exceed the declared sample allowance")
    if any(type(x) is not float or not math.isfinite(x) for x in coordinates):
        fail("QueryValues", "Derivative coordinates must be finite binary64 values")
    operand_bytes = 7 * len(coordinates) * 8
    if operand_bytes > budget["max_retained_bytes"]:
        fail("EvaluationBudget", "Derivative query vectors exceed the declared retained-byte allowance")
    profile, request, output = _source_plan(source, authority, min(1000000, budget["max_primitive_work"]))
    spans = profile["intervals"]
    def edge(row, side, infinite):
        endpoint = row[side]
        return request.scalar(endpoint["value"]) if endpoint["kind"] == "finite" else infinite
    lower = [edge(r, "lower", -math.inf) for r in spans]
    upper = [edge(r, "upper", math.inf) for r in spans]
    upper_closed = [(bound, r["upper_closed"]) for bound, r in zip(upper, spans, strict=True)]
    nodes, derivatives, models, rows = {}, {}, {}, []
    symbol = profile["coordinate"]
    definition = source["definition"]
    root = request.nodes[definition["root_node_id"]]
    ordinals = {}
    for index, node_id in enumerate(root["children"]):
        ordinals.setdefault(node_id, index)
    for coordinate in coordinates:
        request.charge()
        q = Fraction.from_float(coordinate)
        at = bisect_left(upper_closed, (q, True))
        row = dict(coordinate=coordinate)
        rows.append(row)
        if at == len(spans) or lower[at] > q or (lower[at] == q and not spans[at]["lower_closed"]):
            row["status"] = "outside_definition"
            continue
        current = spans[at]
        row.update(branch_node_id=current["branch_node_id"], branch_id=current["branch_id"],
                   branch_ordinal=ordinals[current["branch_node_id"]], predicate_node_id=current["predicate_node_id"],
                   value_node_id=current["value_node_id"])
        if not current["admitted_evaluation"] or current["requested_query_or_sample"] is False:
            row["status"] = "outside_evaluation_or_query"
            continue
        left, right = bisect_left(upper, q), bisect_right(lower, q) - 1
        if left >= len(spans) or not lower[left] < q <= upper[left] or right < 0 or not lower[right] <= q < upper[right]:
            row["status"] = "no_two_sided_definition_neighborhood"
            continue
        try:
            left_id, right_id = spans[left]["value_node_id"], spans[right]["value_node_id"]
            row.update(left_branch_node_id=spans[left]["branch_node_id"], right_branch_node_id=spans[right]["branch_node_id"])
            left_model = _polynomial(request, left_id, symbol, nodes)
            basis = "polynomial_in_definition_neighborhood"
            if left_id != right_id or left_id != row["value_node_id"]:
                right_model = _polynomial(request, right_id, symbol, nodes)
                point_model = _polynomial(request, row["value_node_id"], symbol, nodes)
                lv, ls = _boundary_value_and_slope(left_model, q, request)
                rv, rs = _boundary_value_and_slope(right_model, q, request)
                point_value, _ = _boundary_value_and_slope(point_model, q, request)
                if lv != point_value or rv != point_value:
                    row["status"] = "discontinuous"
                    continue
                if ls != rs:
                    row["status"] = "unequal_one_sided_slopes"
                    continue
                basis = "exact_value_and_slope_match"
            if left_id not in derivatives:
                size = 8 * max(1, len(left_model) - 1)
                if operand_bytes + size > budget["max_retained_bytes"]:
                    fail("EvaluationBudget", "Derivative models exceed the declared retained-byte allowance")
                derivatives[left_id] = _derivative_model(left_model, request)
                operand_bytes += size
            derivative, model = derivatives[left_id]
            reference = _reference(derivative, q, request)
            if reference is None:
                row.update(status="unavailable", reason="derivative_outside_binary64_range", basis=basis)
                continue
            models[left_id] = model
            row.update(status="ready", numeric_model_node_id=left_id, basis=basis, reference=reference)
        except UnsupportedPolynomial as exc:
            row.update(status="unavailable", reason=str(exc))
    authority.assert_current()
    return dict(coordinate=symbol, output=output, coordinate_unit=profile["coordinate_unit"],
                source_work=profile["primitive_proof_work"] + request.work, models=models, rows=rows)


def qualify_derivative_samples(plan, responses):
    """Combine registered Numeric results without filling undefined coordinates.

    Responses contain the actual returned query and ordinate vectors in group
    order. Each finite scaled result is compared with the exact CORE bracket.
    The published value must always originate with the registered Numeric actor.
    """
    expected = {key: [] for key in plan["models"]}
    for index, row in enumerate(plan["rows"]):
        if row["status"] == "ready":
            expected[row["numeric_model_node_id"]].append(index)
    if responses.keys() != expected.keys():
        fail("EvaluationCorrespondence", "Numeric returned a different set of derivative models")
    rows = [{key: value for key, value in row.items() if key != "reference"} for row in plan["rows"]]
    for key, positions in expected.items():
        reply = responses[key]
        model = plan["models"][key]
        if (reply["derivative_order"] != 0 or reply["degree"] != len(model["coefficients"]) - 1
                or len(reply["xq"]) != len(positions) or len(reply["yq"]) != len(positions)):
            fail("EvaluationCorrespondence", "Numeric returned a different polynomial degree, order or vector length")
        for index, x, raw_value in zip(positions, reply["xq"], reply["yq"], strict=True):
            source = plan["rows"][index]
            row = rows[index]
            if type(x) is not float or x.hex() != source["coordinate"].hex() or type(raw_value) is not float:
                fail("EvaluationCorrespondence", "Numeric changed a derivative coordinate, its sign or its value type")
            try:
                value = math.ldexp(raw_value, model["output_scale_exponent"])
            except OverflowError:
                value = None
            if value is None or not math.isfinite(value):
                row.update(status="unavailable", reason="nonfinite_numeric_result")
                continue
            ref = source["reference"]
            estimate = Fraction.from_float(value)
            error = max(abs(estimate - Fraction.from_float(ref[side])) for side in ("lower", "upper"))
            row.update(status="evaluated", value=value, rounded_reference_match=value.hex() == ref["nearest"].hex())
            if error > MAX_BINARY64:
                row["error_bound_status"] = "outside_binary64_range"
            else:
                bound = float(error)
                if Fraction.from_float(bound) < error:
                    bound = math.nextafter(bound, math.inf)
                row.update(absolute_error_bound=bound, error_bound_status="bounded")
    return rows
