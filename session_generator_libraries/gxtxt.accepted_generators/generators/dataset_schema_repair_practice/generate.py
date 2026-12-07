#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only

import argparse
import csv
import hashlib
from pathlib import Path

DATASET_ID = "training.schema_repair"
COLUMNS = ("time_s", "temperature_K", "humidity_pct")
UNITS = ("s", "K", "%")
SAMPLES = (
    (0, 294.2, 45.0),
    (10, 294.3, 45.3),
    (20, 294.5, 45.8),
    (30, 294.6, 45.7),
    (40, 294.6, 45.4),
    (50, 294.4, 45.2),
)


def generate(session: Path) -> None:
    raw = session / "raw/schema_repair_practice.csv"
    canonical = session / f"datasets/{DATASET_ID}.csv"
    reference = session / "reference/schema_repair_walkthrough.md"
    for path in (raw, canonical, reference):
        path.parent.mkdir(parents=True, exist_ok=True)
    with raw.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(COLUMNS)
        writer.writerows(SAMPLES)
    payload = raw.read_bytes()
    canonical.write_bytes(payload)
    digest = hashlib.sha256(payload).hexdigest()

    # Publish a structurally valid Dataset with two deliberate teaching errors
    # in its declared variable schema. The CSV and its digest remain correct.
    registry = {
        "id": DATASET_ID,
        "kind": "table.generic",
        "contract": "table.generic",
        "format": "csv",
        "media_type": "text/csv",
        "storage_kind": "text",
        "source_module": "session_generator.dataset_schema_repair_practice",
        "source_raw": raw.relative_to(session).as_posix(),
        "path": canonical.relative_to(session).as_posix(),
        "source_sha256": digest,
        "canonical_sha256": digest,
        "sha256": digest,
        "row_count": len(SAMPLES),
        "sample_count": len(SAMPLES),
        "var_count": len(COLUMNS),
        "columns": ";".join(COLUMNS),
        "variables": "v0001;v0002;v0003",
        "units": ";".join(UNITS),
        "semantic_roles": "independent;temperature;measured",
        "variable_schema_api_version": 3,
        "canonical_access_api_version": 2,
        "canonical_delimiter": "comma",
        "source_delimiter": "comma",
    }
    for i, (name, unit, role) in enumerate(
        zip(COLUMNS, UNITS, ("independent", "temperature", "measured")), 1
    ):
        fields = {
            "variable_id": f"v{i:04d}",
            "enabled": 1,
            "source_column": i,
            "canonical_position": i,
            "original_header": name,
            "canonical": name,
            "unit": unit,
            "semantic_role": role,
            "semantic_source": "generator",
            "value_kind": "number",
            "dtype": "float64",
            "rank": 1,
            "shape": len(SAMPLES) - 1 if i == 3 else len(SAMPLES),
            "dimension_ids": "row",
            "coordinate_variable_ids": ("", "time_s", "v0001")[i - 1],
            "coordinate_role": "coordinate" if i == 1 else "data",
            "axis_kind": "explicit" if i == 1 else "none",
        }
        registry.update({f"var{i}_{key}": value for key, value in fields.items()})
    registry_text = "".join(f"{key}={value}\n" for key, value in registry.items())
    (session / "metadata/datasets.ini").write_text(
        f"[dataset.{DATASET_ID}]\n{registry_text}", encoding="utf-8"
    )
    reference.write_bytes(Path(__file__).with_name("README.md").read_bytes())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target-session", required=True, type=Path)
    parser.add_argument("--library-id")
    parser.add_argument("--generator-id")
    generate(parser.parse_args().target_session)
