"""Review or publish samples from the selected canonical Function in a supervised Session Job."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
from hashlib import sha256
import json

from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare


gxtxt_parameter_declare("study_request", "string", required=True)
request = json.loads(base64.b64decode(gxtxt_context()["parameters"]["study_request"], validate=True))
api = "MATHEMATICS_EXPLORER_API_v1"
dataset = request["dataset"]
window = request.get("window")
if request["action"] != "bounded_extrema":
    count = request["samples"]
    plan = gxtxt_api_call(api, "planPiecewiseGraph", [dataset, count] + ([] if window is None else [window]))
    receipt = plan["function"]["receipt"]
    revision = receipt["dataset_revision"]
    revision_hash = sha256(revision.encode("utf-8")).hexdigest()
    grid = json.loads(plan["plan_json"])


def bound(endpoint):
    number = endpoint["value"]
    if number["kind"] == "integer":
        return number["decimal"]
    return f"{number['numerator']}/{number['denominator']}"


def interval_text(interval):
    left = "[" if interval["lower_closed"] else "("
    right = "]" if interval["upper_closed"] else ")"
    return f"{left}{bound(interval['lower'])}, {bound(interval['upper'])}{right}"


if request["action"] == "review":
    lines = []
    for part in grid["components"]:
        xs = part["coordinates"]
        limits = interval_text(part["sample_interval"])
        lines.append(f"{part['branch_id']} ({part['branch_node_id']}) on {limits}: "
                     f"{len(xs)} samples, first {xs[0]!r}, last {xs[-1]!r}")
    summary = (f"{dataset} — {grid['coordinate_count']} samples of "
               f"{grid['partition']['coordinate']} [{grid['partition']['coordinate_unit']}]\n"
               + "\n".join(lines))
    result = {"action": "review", "summary": summary, "source_revision": revision_hash}
elif request["action"] == "bounded_extrema":
    args = [dataset, request["expected_dataset_revision"]]
    if window is not None:
        args.append(window)
    study = json.loads(gxtxt_api_call(api, "analyzePiecewiseExtrema", args)["study_json"])
    if study["dataset_revision"] != args[1] or study["dataset_id"] != dataset:
        raise ValueError("The extrema result belongs to another Function revision.")
    lines = []
    if study["status"] == "empty_domain":
        lines.append("The selected domain is empty. There is no minimum or maximum.")
    else:
        for kind, attained_label in (("infimum", "Minimum"), ("supremum", "Maximum")):
            item = study[kind]
            label = attained_label if item["attained"] else kind.capitalize() + " (unattained)"
            lines.append(f"{label}: {item['value']} [{study['output_unit']}]")
            for where in item["locations"]:
                if where["position"] == "constant_interval":
                    span = where["interval"]
                    a = "[" if span["lower_closed"] else "("
                    b = "]" if span["upper_closed"] else ")"
                    place = f"{a}{span['lower']}, {span['upper']}{b}"
                else:
                    place = where["x"]
                qualification = where["position"].replace("_", " ")
                lines.append(f"  {where['branch_id']}: {place} [{study['coordinate_unit']}] ({qualification})")
    result = dict(action="bounded_extrema", summary="\n".join(lines), source_revision=study["dataset_revision"])
elif request["action"] == "publish":
    if revision_hash != request["source_revision"]:
        raise ValueError("The Function changed after interval review. Review the current Dataset again.")
    options = {"expected_dataset_revision": revision, "title": request["title"],
               "output_id": request["output_id"]}
    if window is not None:
        options["window"] = window
    result = gxtxt_api_call(api, "publishPiecewiseGraph", [dataset, count, options])
    result["action"] = "publish"
else:
    raise ValueError("Choose interval review or Graph publication.")
result.update(dataset=dataset, request_id=request["request_id"])
payload = json.dumps(result, ensure_ascii=False, allow_nan=False, separators=(",", ":")).encode()
if len(payload) > 128 * 1024:
    raise ValueError("The Study report exceeds the available Job result size.")
print("GXTXT_PIECEWISE_STUDY " + base64.b64encode(payload).decode("ascii"), flush=True)
