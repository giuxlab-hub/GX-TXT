<!-- SPDX-License-Identifier: GPL-3.0-only -->

# OpenFOAM SurfaceCheck

OpenFOAM SurfaceCheck prepares a boundary surface diagnostic from an original binary STL Dataset. The viewer is in **Engineering**. Tasks and job receipts are stored as Workspaces. Use **New task document**, select the canonical `geometry.mesh` STL, enter the independently checked export SHA-256, then bind and save. Use **Prepare** to review the selected destination, then **Submit** to run. **Inspect actual Job** opens the standard GX-TXT job details. Keep the Job and its outputs with the task if you export the Session for later review.

The adapter uses the coordinate unit in `geometry.working_unit`. For an STL with no unit metadata, explicitly select its original unit, **m** or **mm**, and record the evidence. GX-TXT checks the Dataset and retained Resource revisions and preserves the exact STL bytes. Counts are dimensionless. Lengths, areas and volumes use the original coordinate convention. Mesh generation and CFD readiness are outside the scope of this diagnostic.

## Local and remote execution

Open the module settings in Configuration. Select **local** for local execution or enter the ID of an enabled Compute Node and its granted logical Session. A profile name or ID can be specified. A blank profile uses the node selection saved in GX-TXT, or the first profile in the installation grant. A remote request never runs locally.

Install this same module on the node. Add `elec.openfoam_surfacecheck` to `provider_modules` in the node's administrator configuration and grant the client installation the exact provider ID `elec.openfoam.surfacecheck` in Compute Node setup. Restart the node after applying the configuration. The node uses its own runtime configuration and libraries. It receives the staged STL, while GX-TXT retains the source Workspace and Dataset revision checks on the client.

The bundled runtime manifest preserves ELEC's reviewed **OpenFOAM Foundation 14** Linux executable, dependencies, configuration and loader paths. Another build of OpenFOAM requires a separately reviewed manifest update. The Node setup package does not install OpenFOAM. A tool shown as available in node discovery still has to pass the worker's exact runtime checks before it can run. Install and review the tool before enabling it for scientific work.

## Results and limitations

The managed job invokes a fixed command with self-intersection checking and preserves the original STL, a scoped JSON diagnostic report, and stdout or an explicitly marked tail. Inspect the complete job log. A missing section, warning, changed input, or failed process produces a failed or unassessed report. The parser checks named diagnostic sections and adverse patterns. Interpret results alongside independent review of topology, orientation, dimensions and physical meaning.

The GX-TXT integration was checked using synthetic STL and diagnostic fixtures. OpenFOAM execution and scientific results remain unverified.
