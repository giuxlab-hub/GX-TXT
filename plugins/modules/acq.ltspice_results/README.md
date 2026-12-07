<!-- SPDX-License-Identifier: GPL-3.0-only -->

# LTspice Simulation Results

Select **LTspice Simulation Results** on the Acquisition page. Choose a mode under **Importer options**, add a RAW or LOG file, then open its pending **Preview** to review the saved quantities, companion files and estimated canonical size.

| Mode | Canonical output |
| --- | --- |
| Summary only | Header and LOG tables with no saved waveforms |
| Final values | One last recorded sample per run, with the original independent coordinate where present |
| Selected data | Original samples for the named quantities, one-based runs and inclusive independent-axis limits |
| Full import | All saved samples in the supported plot type |

Use semicolons between exact quantity names, for example `V(in,out);I(R1)`. Leave a selection blank to include every quantity, run or bound. Limits use the original coordinate unit. Select a LOG directly to import its contents without waveforms. The **Import the accompanying LOG** setting controls whether a matching LOG is preserved and its result tables are published when the selected source is RAW. The importer can still use the LOG for step labels.

The RAW file remains at its original path. With an adjacent LOG, the importer also checks the RAW title against the LOG circuit when both identify a circuit path. Select an explicit companion path for files copied at different times. Pass an existing Netlist Dataset ID for an explicit link, or import the exact adjacent netlist before importing its simulation. A Group holds independently addressable result Datasets, and stores the original Netlist Dataset when group membership allows it. To associate a netlist imported later, use a Summary only import of the same RAW with the chosen Netlist Dataset ID.

Canonical numerical data uses CORE Publication v2 and the existing HDF5 provider. RAW input uses bounded binary reads. Large rank-one columns are transferred using CORE range writes. Multiple waveforms share the coordinate within each canonical table. Individual stepped runs get their own tables when they fit the prepared publication limit. Larger ensembles use contiguous rows indexed by step. AC traces retain the original real and imaginary values and include computed magnitude and phase in degrees.

A missing or failed measurement uses a missing numerical value and the LOG interpretation status. The original LOG bytes are stored in a text Dataset. Numeric, textual and diagnostic fields are available as ordinary tabular Datasets. The importer never executes simulator commands.

One binary plot per RAW is supported for transient, AC, DC, operating point and real Noise Spectral Density. Noise uses a frequency coordinate in Hz. Voltage and current noise ordinates are amplitude spectral densities in `V/sqrt(Hz)` and `A/sqrt(Hz)`, not PSD in squared units. The gain column keeps its transfer dimension (1, Ω or S when declared by LTspice). Original samples are preserved; no integration or resampling is applied during waveform import. For simple `.MEAS NOISE` integrals, LTspice reports the integrated RMS noise (V or A); direct density measurements retain ASD units. Units for ambiguous expressions are not inferred. Unsupported variants report the reason. When step boundaries and the LOG disagree, the import refuses that association. Saved intervals describe exported samples and may reflect LTspice waveform compression.

Build the C++ reader with `make` from this module directory. It requires a C++20 compiler and Qt 6 Core development files.
