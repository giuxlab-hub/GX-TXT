# GX-TXT DEV112-P012

GX-TXT organizes scientific work in Projects and Sessions. Within a Session, import the original measurements, describe each Variable, inspect the Dataset and publish a result through its scientific owner. Save the Workspace to resume editing. Publish a Dataset to reuse a table or Function in another analysis, or publish a Graph to retain the chosen presentation.

## Working with mathematical Functions

A Function Dataset can store a formula, its parameters, units, domain and provenance without storing a table of samples. Open the Dataset in **Mathematics Explorer** to inspect its definition. In **Algebra**, choose the operands and an operation offered by their provider. **Apply** produces a calculation result. **Copy whole formula LaTeX** copies the selected formula with its qualifications. **Publish result…** saves it as a new Function Dataset.

For a first calculation, open the illustrated **Inspect a stored mathematical function** chapter in Mathematics Explorer Help. Its Python and GNU Octave examples use two saved polynomials. Adding them gives `4x + 2` on the closed interval [−1, 2]. Evaluating the published Function at −1, 0 and 2 gives −2, 2 and 10. The starter is `examples/mathematics_algebra/create_operands.py` in the extracted framework.

To publish a scientific Graph, the Help chapters **Fourier partial sums from a measured curve** and **Study a saved voltage surface** walk through a measured time series and a two-coordinate Function. The Fourier Graph links the original observations to their reconstruction. The voltage example publishes a sampled Dataset and a native 3D Graph that can be reopened from the Session tree.

## Working with Datasets and plots

In Scientific Worksheet, select a rectangular table and choose **Publish Dataset** from the Data menu or the grid context menu. **Publish Plot** opens the chart workflow. In the Dataset Browser, inspect the Variables tab to edit labels and physical units. Labels can contain spaces, punctuation and Unicode. Use the stable Variable ID for programmatic references. See the Dataset and Session guides in the extracted framework under `docs/help/`.

In Curve Viewer, changing the horizontal display unit from seconds to hours converts the retained viewport and tick spacing. A separately edited limit stays in the newly selected display unit. Save the Workspace to retain the view for further editing. Publish the Graph to retain the plotted range and unit label. The active-development **3D CAD Workbench** has its own modeling guide under `plugins/modules/viewer.scientific_3d_workbench/MANUAL.md`.

## Package contents

The source archive and file inventory belong together. Open the copies of `API_CONTRACTS.md` and `CHANGELOG.md` at the root of the extracted framework to follow their source-relative links. The reversible source patch includes the exact accepted P011-bis preimages. Use the build identity, file checksums and accompanying independent acceptance receipt to identify the delivered build. See [installation and recovery](INSTALLAZIONE.md), [public API contracts](API_CONTRACTS.md), [scientific ownership](CORE_REUSE_AND_GAP_AUDIT.md), [changes](CHANGELOG.md) and [owner handoff](OWNER_HANDOFF.md).
