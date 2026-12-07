<!-- SPDX-License-Identifier: GPL-3.0-only -->

# EI transformer characterization API v1

The Electromagnetic Simulation module advertises `EM_EI_TRANSFORMER_API_v1`.
The Tcl owner is `::GX::EMTransformer`. The existing Native3D owner produces
the STEP B-Reps. This is a geometry and characterization interface.

- `apiInfo` lists the version, operations and working unit.
- `describe parameters` validates the EI and winding dimensions and returns
  the derived transverse dimensions, effective area and separate oriented
  profile definitions. Linear dimensions use millimetres. A nonzero
  `reference_primary_turns`, `reference_voltage_rms` and
  `reference_frequency_hz` enables the ideal sinusoidal flux estimate in
  tesla. That estimate follows the ideal voltage-flux relation.
- `materialize parameters directory` exports five exact STEP solids and a
  dimension table from a temporary Native3D document in the active Session.
  Existing output files are rejected.
- `publish session id parameters namespace` uses normal Dataset acquisition
  and creates a group with the dimensions and the five canonical geometries.
  Each geometry identifies the dimension Dataset and source assumptions.
- `openRegion dataset_id` opens a retained geometry in the normal Dataset
  viewer. It checks the Dataset's transformer-region role and contract.

Geometry uses XY as the lamination plane, X as the shared winding axis and Z
across the stack. The E and I mating separation is explicit. Both windings and
the insulating bobbin are independent hollow solids. The provider has no
automatic material or current assignment. Use the existing Magnetics API for
calculations involving an independently supplied material law or curve.
