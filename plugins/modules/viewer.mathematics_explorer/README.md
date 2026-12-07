# Mathematics Explorer

A generic bounded real1D mathematical model with named shared/local parameters,
reusable relations, physical units, small explicit linear systems, recorded
families, multiple functions and explicit branches/gaps. Existing schema1 models
retain their original expressions, controls and native Workspace format.

The separately owner-approved bounded controls reuse the original toolbar,
splitter and interactive Plotv4 widget. Managed Numeric workers retain the last
valid graph during pending/error states and support owned cancellation. Original
Numeric/Unit Registry, Workspace/Session, Publication and Plot owners remain the
only scientific/persistence authorities. No valve preset, private evaluator,
renderer or fitting engine is added.

Read the [user guide](docs/USER_GUIDE.md), [architecture](docs/ARCHITECTURE.md),
[model2 contract](../../../docs/api/MATHEMATICS_EXPLORER_MODEL_v2.md) and
[public API](../../../docs/api/MATHEMATICS_EXPLORER_API_v1.md).
The standalone synthetic2D21 reference is example material, not experimental data.
Original-source provenance is retained separately in integration documentation.

SPDX-License-Identifier: GPL-3.0-or-later.

### Undo and redo an Algebra operation

In Algebra, choose **Workspace → Undo Algebra operation** or **Redo Algebra operation**.
Ctrl+Z and Ctrl+Y work when focus is in the Algebra controls or formula Canvas.
Each completed Apply adds one scientific step after GX-TXT verifies the two source
Datasets and Units. Looking at a formula, scrolling and zooming keep the same
History position. Starting another calculation from an earlier step asks for
confirmation. Its result replaces the later steps when it passes verification.
A separate Dataset already published from a result keeps its identity and contents.

Use **File → Save model** to retain the current position and its redo steps.
Opening that Workspace restores the saved results for inspection. Older notebooks
open with their original ordered results as the starting point for new operations.

### Study a stored piecewise Function

Open **Study → Study a piecewise Function…** and choose a stored Function Dataset. Enter a maximum sample count, optionally set both ends of a finite coordinate window, and choose **Review intervals**. The report names each original branch and shows its exact interval and its first and last representable samples. A round bracket excludes the endpoint. A square bracket includes it. Each connected interval has its own series, so the Graph preserves gaps.

Review registers the installed Study client in the Session Script Library and runs a supervised Job. To keep the curve, enter a new Dataset ID prefix and a Graph title, then choose **Publish Graph**. The Job checks the reviewed Function revision and creates the canonical sample tables before rendering the Graph. If a later stage fails, inspect the reported committed IDs before retrying. **Cancel Job** requests cancellation through the Jobs service. After closing the dialog, submitted Jobs remain accessible in Jobs.
