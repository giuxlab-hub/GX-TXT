<!-- SPDX-License-Identifier: GPL-3.0-only -->

# Netlist Dataset Preview

In **Configuration → Modules → Preview Components**, enable **Netlist Dataset Preview** if it is off. GX-TXT keeps this choice in the profile's saved Configuration. Select a Netlist Dataset in the Dataset Browser and use its **Preview** action.

The five tabs show the original source, component instances, nodes, parameters, and commands. The source surface supports selection, copying, line numbers, and scrolling. It highlights comments and directives using the shared source palette. Preview tables are read-only and use the framework's scrolling and row-copy behavior. Use **Previous** and **Next** below a table to inspect additional rows. **Import details…** shows dependency status and line-specific diagnostics.

In **Components**, select a row and choose **Inspect selected…** to see its identifier and full value or expression together.

The header shows the known source dialect and netlister version. It counts definition-level instances and nodes, including those declared inside subcircuits. Global nodes are counted once. A parameter's numerical value inside a subcircuit describes the stored definition's defaults. Behavioral expressions are visible in Components, and LTspice directives appear in Commands. The status area reports parser coverage and missing files. Simulation readiness is never inferred.

The layout is an editable GX-TXT Interface Builder project at `source/design.gxtxt-viewer`. It uses the Preview host's own notebook, controls, and read-only tables. A small host adapter mounts the existing Source Surface inside the declared Netlist panel and projects canonical records into the declared tables.
