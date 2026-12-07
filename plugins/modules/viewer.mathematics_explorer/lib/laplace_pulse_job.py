"""Review and store a declared rectangular-pulse transform through the public Function owner."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
import json
import math
import struct

import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare


PROVIDER = "function.laplace_rectangular_pulse_v1"
API = "MATHEMATICAL_MODEL_PROVIDER_API_v1"


def binary64(value):
    if type(value) not in (int, float) or not math.isfinite(value):
        raise ValueError("Supply a finite number for the pulse amplitude and duration.")
    return {"kind": "binary64", "bits": struct.pack(">d", value).hex()}


def run(request):
    action = request["action"]
    if action not in ("review", "publish"):
        raise ValueError("Unknown formal Laplace Study action.")
    recipe = {
        "amplitude": binary64(request["amplitude"]),
        "signal_unit": request["signal_unit"],
        "duration_s": binary64(request["duration_s"]),
        "title": request["title"],
    }
    raw = json.dumps({"recipe": recipe}, ensure_ascii=False, allow_nan=False).encode()
    carrier = gxtxt_api_call(API, "construct_declared_function", [
        PROVIDER, np.frombuffer(raw, dtype=np.uint8).reshape(-1, 1)])
    proof = carrier["receipt"]
    if proof["provider_id"] != PROVIDER or not proof["formal_only"]:
        raise ValueError("The returned Function belongs to a different provider.")
    revision = proof["source_definition_sha256"]
    result = dict(action=action, request_id=request["request_id"], dataset="", source_revision=revision)
    if action == "review":
        result["summary"] = "\n".join((
            proof["linear_expression"],
            f"A = {request['amplitude']!r} {proof['signal_unit']}, T = {request['duration_s']!r} s.",
            f"Transform unit: {proof['output_unit']}.",
            proof["region_of_convergence"],
            proof["zero_value"],
        ))
        return result
    if revision != request["source_revision"]:
        raise ValueError("The formal transform changed. Review the current pulse before storing it.")
    dataset = request["output_id"]
    publication = gxtxt_api_call(API, "publish_function", [
        PROVIDER, carrier["function_uint8"], {"dataset_id": dataset, "label": recipe["title"]}])
    if publication["dataset_id"] != dataset:
        raise ValueError("The committed Function identity differs from the request. Inspect the Job receipt.")
    result.update(status="function_stored", dataset_ids=[dataset])
    return result


gxtxt_parameter_declare("study_request", "string", required=True)
request = json.loads(base64.b64decode(gxtxt_context()["parameters"]["study_request"], validate=True))
answer = json.dumps(run(request), ensure_ascii=False, allow_nan=False).encode()
print("GXTXT_LAPLACE_STUDY " + base64.b64encode(answer).decode(), flush=True)
