"""Publish deterministic Curve Viewer tutorial data in a new practice Session.

Run as a genuine managed GX-TXT Python Script. Existing Dataset IDs are refused.
The script uses only the public Dataset Publication API; no private host calls.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import math
import sys

import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_api_require

gxtxt_api_require(["DATASET_PUBLICATION_API_v2"])


def publish(dataset_id, columns, units, coordinates, provenance):
    """Publish equal-length rank-one columns without replacing existing data."""
    writer = gxtxt_api_call("DATASET_PUBLICATION_API_v2", "begin", [{
        "dataset_id": dataset_id,
        "contract": "table.generic",
        "storage": "hdf5",
        "replace_owned": False,
        "source": "Deterministic Curve Viewer manual example",
        "provenance": provenance,
    }])
    try:
        gxtxt_api_call("DATASET_PUBLICATION_API_v2", "declare_dimension",
                      [writer, "sample", 0, {"extendible": 1}])
        for variable_id in columns:
            schema = {
                "name": variable_id,
                "display_label": variable_id.replace("_", " "),
                "dtype": "int64" if variable_id == "family_id" else "float64",
                "rank": 1,
                "dimension_ids": "sample",
                "axis_kind": "explicit",
                "coordinate_role": ("coordinate" if variable_id in coordinates
                                    else "auxiliary" if variable_id == "family_id"
                                    else "data"),
                "unit": units[variable_id],
            }
            if schema["coordinate_role"] == "data":
                schema["coordinate_variable_ids"] = ";".join(coordinates)
            gxtxt_api_call("DATASET_PUBLICATION_API_v2", "declare_variable",
                          [writer, variable_id, schema])
        arrays = {key: np.asarray(value, dtype=np.int64 if key == "family_id"
                                 else np.float64)
                  for key, value in columns.items()}
        gxtxt_api_call("DATASET_PUBLICATION_API_v2", "append",
                      [writer, "sample", arrays])
        receipt = gxtxt_api_call("DATASET_PUBLICATION_API_v2", "finalize", [writer])
        writer = None
        print(f"Published {dataset_id}: {len(next(iter(columns.values())))} rows",
              flush=True)
        return receipt
    except BaseException:
        # Cleanup diagnostics must not replace the original publication failure.
        if writer is not None:
            try:
                gxtxt_api_call("DATASET_PUBLICATION_API_v2", "abort", [writer])
            except BaseException as cleanup_error:
                print(f"Dataset writer cleanup also failed: {cleanup_error}",
                      file=sys.stderr, flush=True)
        raise


time = [i / 2 for i in range(21)]
voltage = [0.5 + 0.2 * t + 0.01 * math.sin(t) for t in time]
signals = {
    "time_s": time,
    "voltage_v": voltage,
    "reference_v": [0.52 + 0.198 * t for t in time],
    "current_ma": [2 + 0.8 * t for t in time],
    "sigma_v": [0.02] * 21,
    "lower_v": [v - 0.02 for v in voltage],
    "upper_v": [v + 0.02 for v in voltage],
}
publish("cvm_signals", signals,
        {key: "s" if key == "time_s" else "mA" if key == "current_ma" else "V"
         for key in signals}, ["time_s"],
        "21 rows, i=0..20, t=i/2 s; voltage=.5+.2t+.01sin(t) V; "
        "reference=.52+.198t V; current=2+.8t mA; sigma=.02 V; "
        "lower/upper=voltage-/+.02 V. Explicit synthetic values, not measurements.")

groups = {
    "time_s": time + time,
    "voltage_v": voltage + [v + 0.05 for v in voltage],
    "family_id": [0] * 21 + [1] * 21,
}
publish("cvm_groups", groups,
        {"time_s": "s", "voltage_v": "V", "family_id": "1"}, ["time_s"],
        "42 rows: family0 then family1, 21 times i/2 s each; "
        "voltage=.5+.2t+.01sin(t)+.05*family V. No rows overwritten by filtering.")

x = [(i % 11) / 5 for i in range(121)]
y = [(i // 11) / 5 for i in range(121)]
surface = {"x": x, "y": y,
           "z": [0.2 * a * a + 0.1 * b * b + 0.15 * a * b
                 for a, b in zip(x, y)]}
publish("cvm_surface", surface, {"x": "1", "y": "1", "z": "1"}, ["x", "y"],
        "121 explicit dimensionless XYZ points; x fastest, 11x11 grid0..2 step.2; "
        "z=.2x^2+.1y^2+.15xy; 100 grid cells, no fitted/interpolated source values.")
