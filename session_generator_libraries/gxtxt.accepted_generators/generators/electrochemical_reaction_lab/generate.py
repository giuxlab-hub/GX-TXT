#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Produce the input data and closed-form references for the electrochemistry lab."""

import argparse
import json
import os
from pathlib import Path
import subprocess


FARADAY = 96485.33212  # C/mol, CODATA 2022 rounded for this exercise.
FE_VOLUME = 0.001  # m³
FE_INITIAL = 0.010  # mol per reactant
FE_RATE = 0.1  # m³/(mol·s)
CU_INITIAL = 2e-5  # mol
CURRENT_KNOTS = [(0.0, 0.010), (0.1, 0.030), (0.2, 0.030), (0.3, 0.010), (0.4, 0.010)]  # min, A


def species(identifier, formula, element, charge, initial):
    return {
        "id": identifier,
        "formula": formula,
        "elements": {element: 1},
        "charge": charge,
        "initial_value": initial,
        "initial_basis": "amount",
        "unit": "mol",
        "signed_reservoir": False,
        "absolute_tolerance_mol": 1e-12,
    }


def network(identifier, description, volume, end, max_step, species_rows, parameters, reaction):
    return {
        "schema": "gxtxt.reaction_network.v1",
        "id": identifier,
        "description": description,
        "volume_m3": volume,
        "species": species_rows,
        "parameters": parameters,
        "reactions": [reaction],
        "time": {"start_s": 0, "end_s": end, "samples": 5},
        "solver": {"method": "ode45", "reltol": 1e-7, "abstol": 1e-12, "max_step": max_step},
    }


def reference(identifier, parent, columns, rows, method):
    return {
        "id": identifier, "parent": parent, "columns": columns, "rows": rows, "method": method,
    }


def exercises():
    redox = network(
        "FeCeRedox", "Synthetic well-mixed Fe(II)–Ce(IV) electron transfer.",
        FE_VOLUME, 2, 0.125,
        [
            species("Fe2", "Fe(II)", "Fe", 2, FE_INITIAL),
            species("Ce4", "Ce(IV)", "Ce", 4, FE_INITIAL),
            species("Fe3", "Fe(III)", "Fe", 3, 0),
            species("Ce3", "Ce(III)", "Ce", 3, 0),
        ],
        [{"id": "k", "value": FE_RATE, "unit": "m^3/mol/s"}],
        {
            "id": "redox", "kind": "homogeneous",
            "stoichiometry": {"Fe2": -1, "Ce4": -1, "Fe3": 1, "Ce3": 1},
            "rate_type": "mass_action", "rate_basis": "concentration",
            "rate_constant": "k", "orders": {"Fe2": 1, "Ce4": 1},
        },
    )
    copper = network(
        "CopperDeposition", "Synthetic current-driven Cu deposition at unit current efficiency.",
        0.0001, 24, 1.5,
        [species("Cu2", "Cu(II)", "Cu", 2, CU_INITIAL), species("Cu0", "Cu(s)", "Cu", 0, 0)],
        [{"id": "F", "value": FARADAY, "unit": "A*s/mol"}],
        {
            "id": "deposit", "kind": "boundary",
            "stoichiometry": {"Cu2": -1, "Cu0": 1},
            "rate_type": "expression", "rate_basis": "amount",
            "expression": "drive/(2*F)", "orders": {},
        },
    )
    copper["forcings"] = [{
        "id": "drive", "dataset_id": "echem.cu.current", "namespace": "base",
        "time_variable_id": "time_min", "value_variable_id": "current_A",
        "row_start": 0, "row_count": len(CURRENT_KNOTS),
        "method": "linear", "extrapolation": "error", "clock": "elapsed",
    }]
    # Equal initial concentrations reduce the second-order law to dn/dt = -k*n²/V.
    redox_rows = []
    for time in (0, 0.5, 1, 1.5, 2):
        remaining = FE_INITIAL / (1 + FE_RATE * FE_INITIAL * time / FE_VOLUME)
        formed = FE_INITIAL - remaining
        fast = FE_INITIAL / (1 + 2 * FE_RATE * FE_INITIAL * time / FE_VOLUME)
        redox_rows.append((time, remaining, remaining, formed, formed, fast))

    # Integrate the prescribed piecewise-linear current exactly at its knots.
    copper_rows = []
    charge = 0.0
    last_time, last_current = CURRENT_KNOTS[0]
    for time, current in CURRENT_KNOTS:
        charge += 60 * (time - last_time) * (last_current + current) / 2
        deposited = charge / (2 * FARADAY)
        copper_rows.append((60 * time, charge, CU_INITIAL - deposited, deposited, -2 * deposited))
        last_time, last_current = time, current

    models = [
        {"id": "echem.fe_ce.model", "file": "fe_ce_network.json", "data": redox},
        {"id": "echem.cu.model", "file": "copper_network.json", "data": copper},
    ]
    tables = [
        reference("echem.fe_ce.reference", "echem.fe_ce.model",
                  [("time_s", "s"), ("v_Fe2", "mol"), ("v_Ce4", "mol"), ("v_Fe3", "mol"),
                   ("v_Ce3", "mol"), ("Fe2_double_k", "mol")],
                  redox_rows, "Closed-form second-order solution for equal starting amounts"),
        reference("echem.cu.current", "",
                  [("time_min", "min"), ("current_A", "A")], CURRENT_KNOTS,
                  "Prescribed synthetic cathodic current magnitude, piecewise linear"),
        reference("echem.cu.reference", "echem.cu.current",
                  [("time_s", "s"), ("charge_C", "C"), ("v_Cu2", "mol"), ("v_Cu0", "mol"),
                   ("formal_charge_exchange_mol", "mol")],
                  copper_rows, "Exact piecewise-linear current integral divided by twice the Faraday constant"),
    ]
    return {"models": models, "tables": tables}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target-session", required=True, type=Path)
    parser.add_argument("--library-id")
    parser.add_argument("--generator-id")
    parser.add_argument("--framework", default=os.environ.get("GXTXT_FRAMEWORK_ROOT"))
    args = parser.parse_args()
    if not args.framework:
        parser.error("GXTXT_FRAMEWORK_ROOT or --framework is required")
    framework = Path(args.framework).resolve()
    session = args.target_session.resolve()
    here = Path(__file__).resolve().parent
    if not (framework / "gxtxt_pipeline.tcl").is_file() or not (session / "metadata/manifest.ini").is_file():
        parser.error("A GX-TXT framework and a generator-created Session are required")
    plan = exercises()
    for model in plan["models"]:
        with (session / "raw" / model["file"]).open("x", encoding="utf-8") as source:
            json.dump(model.pop("data"), source, ensure_ascii=False, indent=2)
            source.write("\n")
    subprocess.run(
        ["tclsh", str(here / "publish.tcl"), str(framework), str(session), str(here / "EXPERIMENT.md")],
        input=json.dumps(plan), text=True, encoding="utf-8", check=True,
    )
    # The New Session dialog can explicitly copy the previous Experiment's
    # notes over the defaults. Keep the walkthrough available in either case.
    with (session / "EXPERIMENT.md").open("xb") as guide:
        guide.write((here / "EXPERIMENT.md").read_bytes())


if __name__ == "__main__":
    main()
