"""Classify extrema of finite, admitted piecewise polynomials of degree at most two."""
# SPDX-License-Identifier: GPL-3.0-or-later
from fractions import Fraction
import math
import struct


OPERATION = "bounded_piecewise_extrema"


def _interior_point(left, right):
    middle = (left + right) / 2
    try:
        value = float(middle)
    except OverflowError:
        value = -math.inf if middle < 0 else math.inf
    if value <= left:
        value = math.nextafter(value, math.inf)
    elif value >= right:
        value = math.nextafter(value, -math.inf)
    if not math.isfinite(value) or not left < value < right:
        raise ValueError("The component contains no interior binary64 coordinate for the Numeric witness.")
    return Fraction.from_float(value)


def analyze(source, authority, window=None):
    from piecewise_derivative_program_v1 import UnsupportedPolynomial, _boundary_value_and_slope, _polynomial
    from piecewise_program_v1 import _policy_budget, _source_plan

    budget = _policy_budget(source)
    partition, request, output = _source_plan(source, authority, min(1000000, budget["max_primitive_work"]))
    coordinate = partition["coordinate"]
    candidates = []
    witnesses = {}
    cache = {}
    if window is not None:
        if (not isinstance(window, dict) or set(window) != {"lower", "upper", "lower_closed", "upper_closed"}
                or any(type(window[key]) is not bool for key in ("lower_closed", "upper_closed"))
                or any(type(window[key]) not in (int, float) or not math.isfinite(window[key])
                       for key in ("lower", "upper")) or window["lower"] > window["upper"]):
            raise ValueError("Choose finite ordered bounds and state whether each endpoint is included.")
        low, high = Fraction(window["lower"]), Fraction(window["upper"])

    def arithmetic(operation, a, b):
        request.charge()
        return request.exact(operation, a, b)

    def witness(row, point, value):
        try:
            supported = math.isfinite(float(value)) and Fraction.from_float(float(point)) == point
        except OverflowError:
            supported = False
        if not supported:
            raise ValueError("A witness coordinate or response is outside the supported binary64 verification profile.")
        actual = row["branch_node_id"], value
        if witnesses.setdefault(point, actual) != actual:
            raise ValueError("The partition assigned inconsistent values or branch identities at one point.")

    def candidate(row, index, point, value, position, attained, interval=None):
        request.charge()
        record = dict(branch_id=row["branch_id"], branch_node_id=row["branch_node_id"],
                      value_node_id=row["value_node_id"], interval_index=index, position=position,
                      x=str(point), value=str(value), attained=attained)
        if interval is not None:
            record["interval"] = interval
        if attained:
            witness(row, point, value)
        candidates.append((value, record))

    for index, row in enumerate(partition["intervals"]):
        left, right = (request.scalar(row[side]["value"]) if row[side]["kind"] == "finite" else None
                       for side in ("lower", "upper"))
        left_closed, right_closed = row["lower_closed"], row["upper_closed"]
        if window is not None:
            if left is None or low > left:
                left, left_closed = low, window["lower_closed"]
            elif left == low:
                left_closed = left_closed and window["lower_closed"]
            if right is None or high < right:
                right, right_closed = high, window["upper_closed"]
            elif right == high:
                right_closed = right_closed and window["upper_closed"]
        if left is None or right is None:
            raise ValueError("The Study requires finite effective bounds on each component.")
        if left > right or (left == right and not (left_closed and right_closed)):
            continue
        if not row["admitted_evaluation"] or row["requested_query_or_sample"] is False:
            raise ValueError("The selected domain includes a defined component outside numerical admission.")
        try:
            coefficients = _polynomial(request, row["value_node_id"], coordinate, cache)
        except UnsupportedPolynomial as error:
            raise ValueError(f"The branch {row['branch_id']} has no admitted polynomial representation: {error}") from error
        if len(coefficients) > 3:
            raise ValueError(f"The branch {row['branch_id']} exceeds the supported quadratic degree.")
        if left == right:
            value, _ = _boundary_value_and_slope(coefficients, left, request)
            candidate(row, index, left, value, "singleton", True)
            continue
        request.charge()
        midpoint = _interior_point(left, right)
        if len(coefficients) == 1:
            # Every point attains this branch value, including an open interval's interior.
            candidate(row, index, midpoint, coefficients[0], "constant_interval", True,
                      dict(lower=str(left), upper=str(right), lower_closed=left_closed, upper_closed=right_closed))
            continue
        # Check a real interior point even when both bounds are unattained.
        midpoint_value, _ = _boundary_value_and_slope(coefficients, midpoint, request)
        witness(row, midpoint, midpoint_value)
        for side, point, closed in (("lower", left, left_closed), ("upper", right, right_closed)):
            value, _ = _boundary_value_and_slope(coefficients, point, request)
            candidate(row, index, point, value, side + ("_endpoint" if closed else "_one_sided_limit"), closed)
        if len(coefficients) == 3:
            stationary = arithmetic("divide", -coefficients[1], arithmetic("multiply", Fraction(2), coefficients[2]))
            if left < stationary < right:
                value, _ = _boundary_value_and_slope(coefficients, stationary, request)
                candidate(row, index, stationary, value, "interior_stationary_point", True)

    if len(witnesses) > min(4096, budget["max_samples"]):
        raise ValueError("Checking the original attained witnesses exceeds this Function's sample allowance.")

    def bound(value):
        matches = [record for exact, record in candidates if exact == value]
        return dict(value=str(value), attained=any(record["attained"] for record in matches), locations=matches)

    authority.assert_current()
    report = dict(schema="gxtxt.mathematics.piecewise-extrema.v1", coordinate=coordinate,
                coordinate_unit=partition["coordinate_unit"], output_symbol=output,
                output_unit=authority.unit(request.symbols[output]["type"]["unit"]),
                frame_id=partition["frame_id"], orientation=partition["orientation"],
                domain_ids=partition["domain_ids"], branches=partition["branch_order"], window=window,
                status="nonempty" if candidates else "empty_domain", candidates=[record for _, record in candidates])
    if candidates:
        report["infimum"] = bound(min(value for value, _ in candidates))
        report["supremum"] = bound(max(value for value, _ in candidates))
    return report, witnesses


def source_window(window):
    """Use the native mathematical JSON representation for exact binary64 query inputs."""
    if window is None:
        return None
    if (type(window) is not dict or set(window) != {"lower", "upper", "lower_closed", "upper_closed"}
            or any(type(window[k]) is not bool for k in ("lower_closed", "upper_closed"))):
        raise ValueError("Choose both bounds and state which endpoints are included.")
    encoded = dict(lower_closed=window["lower_closed"], upper_closed=window["upper_closed"])
    for key in ("lower", "upper"):
        x = window[key]
        if type(x) not in (int, float) or not math.isfinite(x) or float(x) != x:
            raise ValueError("Bounds must be finite binary64 values in the source coordinate unit.")
        encoded[key] = dict(kind="binary64", bits=struct.pack(">d", x).hex())
    return encoded


def study(host, read, dataset, revision, window):
    """Check the exact result against the registered Numeric evaluator at its witnesses."""
    from gxtxt_script_bridge_server import NumericArray, encode_value

    source, proof = read.source, read["receipt"]
    if (proof["provider_id"] != "function.piecewise_real_v1" or proof["dataset_id"] != dataset
            or proof["dataset_revision"] != revision):
        raise ValueError("Review the current revision of the selected piecewise Function.")
    if (not proof.get("bounded_piecewise_extrema_available")
            or OPERATION not in source["evaluation_policy"]["operations"]):
        raise ValueError("The source revision does not authorize the bounded piecewise extrema Study.")
    report, witnesses = analyze(source, read.owner.authority, window)
    report.update(window=source_window(window), dataset_id=dataset, dataset_revision=revision, carrier_sha256=proof["carrier_sha256"],
                  source_definition_sha256=proof["source_definition_sha256"], numeric_witnesses=[])
    if not witnesses:
        return report

    api = "MATHEMATICAL_MODEL_PROVIDER_API_v1"
    numeric = "evaluate_dataset_function"
    owner = host.modules[api]
    xs = sorted(witnesses)
    # The Study owns this read until its complete result has been validated.
    # The public Model Provider and this Study share the same evaluation code.
    from gxtxt_function_object_host_v1 import evaluate_admitted_dataset

    queries = owner._queries(NumericArray([float(x) for x in xs]))
    result = evaluate_admitted_dataset(read, queries)
    owner.validate_encoded_result(host, numeric, result, encode_value(result))
    observed = result["dataset"]
    response = result["evaluation"]["result"]
    evaluation = result["evaluation"]["receipt"]
    if (result.admitted["receipt"]["dataset_revision"] != revision or observed["id"] != dataset
            or observed["definition_sha256"] != proof["source_definition_sha256"]
            or observed["carrier_sha256"] != proof["carrier_sha256"]
            or response["coordinate_unit"] != report["coordinate_unit"] or response["unit"] != report["output_unit"]
            or not evaluation["registered_execution_performed"] or evaluation["query_count"] != len(xs)):
        raise ValueError("The original Numeric response does not match this Function, revision and Unit context.")
    definition = source["definition"]
    root = next(node for node in definition["nodes"] if node["id"] == definition["root_node_id"])
    for exact_x, query, value, index in zip(xs, response["xq"].values, response["values"].values,
                                            response["branch_indices"].values, strict=True):
        branch, exact_y = witnesses[exact_x]
        if (int(index) != index or not 0 <= index < len(root["children"])
                or root["children"][int(index)] != branch or query != float(exact_x)
                or not math.isfinite(value) or value != float(exact_y)):
            raise ValueError("Numeric witness disagrees with the selected branch or rounded exact value.")
        report["numeric_witnesses"].append(dict(x=str(exact_x), branch_node_id=branch,
            exact_value=str(exact_y), numeric_binary64=struct.pack(">d", value).hex()))
    report["numeric_receipt"] = evaluation
    return report
