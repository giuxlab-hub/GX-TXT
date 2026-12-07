<!-- SPDX-License-Identifier: GPL-3.0-only -->

# SurfaceCheck adapter contract

- Module `elec.openfoam_surfacecheck`, headless registration API `OPENFOAM_SURFACECHECK_PROVIDER_API_v1`, registered scientific provider `elec.openfoam.surfacecheck`.
- Workspace provider `elec_openfoam_surfacecheck` preserves `elec.openfoam.surfacecheck.v1` source tasks and receipts. New receipts may record a requested compute profile. Saved revision, generation and SHA remain the original Workspace guards.
- The worker accepts one managed Resource alias, `stl`, and the typed parameters `expected_stl_sha256`, `source_unit`, `unit_basis` and `unit_declaration`. Binary length, triangle count, SHA and finite coordinates/normals must agree. Evidence is required for a manually declared unit. Same-unit intake uses factor 1.
- The fixed command `surfaceCheck -checkSelfIntersection source_original.stl` runs through Scientific Execution from managed scratch. The worker checks the reviewed runtime closure before and after the command. The service account's actual home is checked for the same absent OpenFOAM override files recorded by the ELEC review. The module does not change it.
- Job outputs retain the binary source, text diagnostics and `elec.openfoam.surfacecheck.report.v1` JSON. Failed Jobs can expose a `failure_report`. No implicit Dataset publication occurs.
- The bundled pins are byte-identical to the ELEC 0.1.7 reviewed delivery (module ZIP SHA-256 `6f9b2639a47c4422488de6422a02fd11930be32a38dba39fa61bc3dcf2277828`). The closed boundary diagnostic does not establish a volume mesh, material model or CFD acceptance.
