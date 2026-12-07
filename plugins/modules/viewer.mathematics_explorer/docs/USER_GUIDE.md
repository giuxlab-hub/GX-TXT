# Mathematics Explorer

## Illustrated walkthroughs

- [Add two saved Functions in Algebra](STORED_FUNCTIONS.md) starts with two example Datasets, follows their sum through publication, and includes the equivalent Python and Octave calls.
- [Save and reopen an Algebra calculation](COMMANDS.md) explains saved results, verified operands, formula selection and Workspace layout.

- [Find the original Mathematics Explorer commands](COMMANDS.md) maps the former toolbar and shows which function Integrate uses in named and historical Workspaces.
- [Inspect a stored Function](STORED_FUNCTIONS.md) covers formulas, fixed Parameters, domains, keyboard navigation and LaTeX export.
- [Fit a Fourier series to observations](FOURIER_STUDY.md) follows a 125 Hz example from the measured curve to the saved Function, Algebra sample table and native Graph.
- [Read angles on the unit circle and periodic curves](TRIGONOMETRY_STUDY.md) connects the sine and cosine readouts at 30° and 90° to the phase shift on the plot. It also shows the 3–4–5 triangle in millimetres.
- [Compare series and parallel RLC responses](RLC_STUDY.md) shows which voltage or current each Graph measures and how to check the response at resonance.
- [Read a continuous transfer response](TRANSFER_STUDY.md) checks a stage at DC, compares two stages and explains how to read a notch in the sampled Graph.
- [Sample a Laplace transform or store its formula](LAPLACE_STUDY.md) evaluates a causal step and stores the finite-pulse integral as a Function Dataset.
- [Compare a prescribed path with a solved trajectory](VARIATIONAL_STUDY.md) interprets the signed residual, the energy scale and the momenta at a single state.
- [Study a piecewise Function](PIECEWISE_GRAPH.md) follows two branches from interval review to their saved native Graph.
- [Study a voltage surface](VOLTAGE_SURFACE.md) samples six physical values, locates the minimum and maximum of the bilinear voltage Function on a rectangle, and reopens the 3D Graph.

In the manual text, press Tab or Shift+Tab to move between links. Press Enter to follow a chapter link or open a screenshot at full size. Escape closes the screenshot and returns focus to its link.

## Commands and workspace layout

**File** opens, creates and saves models. **Operations** contains Plot / Refresh, Analyze, Integrate and Cancel calculation. **Publish** can save the selected Function declaration, a sampled Dataset, or a Graph. **Workspace** provides the original Session document actions. **Help** opens the module manual (F1).

Select **Graphs** to use the native plot, **Algebra** to work with Function Datasets, or **Study** to analyze roots, intersections, extrema and fitted shape or calculate an integral. The Study page retains its last completed result while you switch pages. Its methods use the selected function and its domain, units and parameter values.

In **Algebra**, select a published Function as operand A or B and wait for its formula. Choose **Evaluate samples…** to enter coordinates separated by spaces or commas. **Evaluate** submits a read-only numerical Job. The table preserves coordinate order and repeated values, with the input and output Units in its column headings. The status shows the Job ID. The stored Function determines the permitted domain. **Cancel** stops an active request. A refused request leaves the last completed table available.

For a published finite polynomial sum that permits binary64 sampling, the third column shows the absolute roundoff bound for adding the delivered terms in their declared order. Read its Unit from the column heading. A value in mV can have an addition bound in V because the bound applies before final Unit conversion. Use the horizontal scrollbar to see long labels. A finite Function created for notation only opens with sampling disabled.


Alt+F, Alt+O, Alt+P, Alt+S, Alt+W and Alt+H open the six command menus in order. Alt+V also opens **Settings**. Hiding the active tab selects another visible tab. The last visible tab stays available. Use **Settings → Panels** to show or hide controls on the active page.

Drag the splitter or use the space commands in **Settings**. The available window width can limit the split. **Restore default layout** shows Graphs, Algebra and Study, selects Graphs, and restores the panels and inspector split. See [Workspace layout and scientific History](#workspace-layout-and-scientific-history) for saving a layout.

Finish or undo an unfinished edit before changing the layout. A numeric entry remains available for correction. Return keeps its original validation behavior. Calculations requested by an edit can finish while you change pages.

## Named model2 and retained Workspaces

New work opens a generic named model. Existing version1 Workspaces open their
original three-function controls and keep their original expressions and units.
Save model uses the original versioned Session Workspace owner. The old model
is never implicitly replaced with a model2 record.

The command menus stay in a single row. In a narrow Inspector, scroll a declaration table horizontally to read its remaining columns. The left declaration area scrolls, and keyboard focus
reveals offscreen fields. The right area retains the original interactive native
graph, zoom, pan, Fit and picking. Read the status before using a retained frame:
a changed or failed model keeps the last valid graph until a new result succeeds.
Calculation and numerical studies run through managed, cancellable workers.

The bounded function list shows visibility, name and output unit. Select a
function, then a branch. Right-click or Shift+F10 opens Add, Edit, Duplicate and
Delete; Enter/double-click edits. The function menu also toggles visibility and
selects all its branches for calculus. At least one function must stay enabled.

Branch editors retain the expression, explicit inclusive/open bounds, independent
sample count (0 inherits), uniform/explicit grid and excluded intervals. An empty
bound uses the common outer domain. Explicit X values are space-separated real
coordinates. Each exclusion line is `lower ; upper ; include lower ; include upper`,
where inclusion flags are0/1. Numeric expressions and named parameters may define
bounds. Branch order and boundary ownership are explicit; overlapping branches
are refused. Gaps stay disconnected. No smooth derivative is invented at a corner.

The named parameter list shows exact values, physical units and scope. Select an
input to enter an exact value or use its configured linear/logarithmic slider.
Enter or leaving the exact field commits it. Text and slider values are not rounded to four
significant figures, including the retained schema1 slider handler. Edit a declaration to set its unit, shared/local scope,
description and slider range. Local inputs explicitly shadow shared inputs only
inside that function. Derived and solved values are visibly read-only.

To vary a positive parameter by a ratio, select it and press Enter. In **Parameter declaration**, choose **logarithmic**, enter a positive minimum and a larger maximum, then select **Apply**. With endpoints `0.1` and `100`, the middle of the track is near `3.16`. Dragging fully left or right selects the declared endpoint. A zero minimum or reversed limits leaves the form open so you can correct it. To enter values only from the keyboard, choose **none**. The exact-value field stays editable, including outside the slider range.

The parameter context menu opens reusable definitions, small linear systems and
named family managers. Definitions use bare named relations such as
`VoltageDrop=Resistance*Current` (enter the identity and expression separately).
Original Numeric owns expression grammar, functions and dimensional arithmetic.

### Elementary editor expressions and trigonometric identities

The existing Expression field accepts the following elementary editor
commands. No new menu, tab, toolbar or analysis panel is needed. Enter a
command and Apply the existing declaration. The editor expands the command
to an ordinary Numeric expression, and the saved declaration displays and
retains that expanded expression. The graph, calculus and Function
publication use the existing numerical and mathematical owners.

| Command entered | Meaning |
|---|---|
| `pi()`, `e()` | Existing constants `pi` and `e` |
| `deg2rad(x)`, `rad2deg(x)` | Convert numerical angular coordinates using the registered degree/radian scale |
| `sind(x)`, `cosd(x)`, `tand(x)` | Trigonometric functions with degree coordinates |
| `product_to_sum(2*cos(x+a)*cos(x))` | `cos(a) + cos(2 * x + a)` |
| `sum_to_product(sin(x)+sin(a))` | Sum/difference to product |
| `trig_expand(cos(x+a))` | Addition, subtraction and double-angle formulae |
| `power_reduce(sin(x)^2)` | Quadratic sine/cosine power reduction |
| `trig_simplify(sin(x)^2+cos(x)^2)` | Selected exact identities, including the Pythagorean identity |

Use bare mathematical expressions as operands, not quoted strings.
The five symbolic commands also accept the prefix `symbolic.`. The
same bounded rewrite rules are used by Scientific Worksheet; numerical
evaluation remains the original Numeric expression service, so there is no
separate `symbolic.evaluate` command here. The rewrite is performed once at
declaration application, not on each numerical sample. For an existing
three-slot Workspace the legacy 180-character, 55-token and 32-node
limits still apply after expansion.

The angular commands in this expression editor use numerical coordinates
with unit `1` (degrees or radians according to the command). They validate
dimensionless arguments and use the registered angular scale. They are
not a new typed angular Unit algebra. Use the existing Trigonometry Study
for explicitly labelled degree/radian quantities, or Scientific Worksheet
for typed angular conversions. The usual sine/cosine/tangent expressions
retain their original radians convention. Degree trigonometry is evaluated
through the corresponding radian operation; small floating-point residuals
at a theoretical zero remain possible.

The symbolic commands check the dimensions of the input and result with
the original Numeric owner. They accept bounded real sine/cosine
expressions without possible poles or hidden derived-function domains:
division by a nonzero literal (or pi/e) and positive literal integer powers
up to 16 are supported. Tangent, a variable denominator, other
domain-dependent functions and reusable definitions inside the symbolic
operand are refused rather than erasing their domain restrictions.
Expand a reusable definition explicitly if its domain permits it.
No general CAS, equation solver, symbolic differentiation or arbitrary
source execution is added. Algebra over existing canonical Function
Datasets is unchanged.

For a system, enter one `unknown ; unit` per line, then one equation per line:
coefficients in that same unknown order, right side, and row unit, separated by
semicolons. Declare every coefficient explicitly, including zero. Only bounded
square, full-rank systems are supported. Family rows use `name = value` for shared
numeric overrides. Selecting a family does not infer an interpolation law.
Editing an effective shared value switches to manual inputs while preserving the
other effective values and the original recorded family.

For example, select a family with amplitude 4 and offset 2.75. Select amplitude
in the parameter list, type `1.2345678901234567` in the exact-value field and
press Tab. The editor switches to manual inputs and keeps the offset at 2.75.
For the model `coefficient*amplitude*sin(x)+offset` with `2*coefficient=6`,
the solved coefficient stays read-only at 3. The curve still crosses 2.75 at
`x=0`. Save the Workspace to retain the manual values. Selecting the recorded
family again restores its amplitude of 4.

![Mathematics Explorer with the edited amplitude selected, the offset and solved coefficient in the parameter list, and the recalculated curve](figures/functions/manual-family.png)

Global domain/default sampling and common X unit stay in their original left
regions. Function and optional branch output units belong to their declarations.
Different output quantities use existing native data panels. Derivative,
Integrate selected and Analyze use the selected function/branch. Analyze opens an
owned modal for an optional study subinterval and an explicit other-function
choice for intersections. Results remain sampled, bounded numerical evidence;
they do not prove all roots/extrema or measurement uncertainty. Integrals report
actual sampled limits separately for each connected component.

### Plot a branch with a hole and change its output unit

Open a named model and set **Common X unit** to `s`. In the function declaration, set **Output unit** to `s`. Give the shared parameter `amplitude` a value of 4 and unit `s`. In the branch editor, enter `x` as the expression, `-amplitude` as the lower bound and `amplitude` as the upper bound. Clear **Include lower bound** and select **Include upper bound**.

Choose **explicit** sampling and enter `-4 -3 -2 -1 0 1 2 3 4` in **Explicit X**. Enter the following two lines in **Exclusions**. Each line specifies a lower bound, an upper bound, and whether each boundary belongs to the excluded interval.

```text
-1 ; 1 ; 1 ; 0
2 ; 2 ; 1 ; 1
```

Apply the declaration. The first exclusion removes −1 and 0. The second removes the single point 2. The lower branch boundary already excludes −4. The plot shows three separate pieces, at `−3, −2`, at `1`, and at `3, 4` seconds. Leave the branch output unit empty to inherit seconds. Enter `ms` to display the five values as −3000, −2000, 1000, 3000 and 4000 milliseconds. The horizontal axis still uses seconds. Save the model to retain the declaration.

![Native branch graph with two short lines and one isolated point, X in seconds and function output in milliseconds](figures/functions/branch-output-milliseconds.png)

### Publish a saved Function declaration

Save the Mathematics Workspace and select its Function. Choose **Publish →
Publish selected Function Dataset…** and enter a new Dataset ID. The registered
Session Job checks the saved Workspace revision again before committing the
Dataset. Open the result in the Dataset Browser to inspect the original
formula, LaTeX, Units, parameters and connected or disconnected domains. The
sampled Dataset and Graph commands remain available in the same menu.

Dimensionless declarations use the original scalar Function provider. The
coherent quantity provider currently covers linear `s`, `V`, and `V/s` at
scale one. Other units, scaled conversions and unsupported expression operations
are refused with the reason shown in Jobs.

Save the exact current model before Publish Dataset/Graph. Each admitted connected
component becomes its own canonical Dataset with its own X grid, units and full
synthetic/formula/domain/family provenance. No false common grid is fabricated.
Create-only output IDs never overwrite scientific data. Later publication failure
reports already committed components rather than deleting them. Original Plotv4
owns graph publication. Bridge/API details are in the model2 and API manuals.

The standalone `examples/mathematics_2d21` reference is synthetic model-generated
theory. The generic viewer has no 2D21 mode, fitting engine or family predictor.

---

## Reopen a historical three-function Workspace

Open the Session that contains the saved model. In Mathematics Explorer, choose **File → Open…**, select its document ID and choose **Open**. A version 1 Workspace opens with the original F1, F2 and F3 rows. Read each row’s checkbox, formula and preset, then check the shared parameters, units and sampling interval. **Operations → Plot / Refresh** evaluates the saved settings and displays the result.

![Reopened version 1 Workspace with the sine and quadratic rows enabled, the third row disabled, and 32 samples from −6 to 6.](figures/functions/reopened-three-function-workspace.png)

In the example, F2 contains `x^2+2*x+1`. The empty plot and the status “Model loaded. Plot to evaluate and inspect it.” show the state immediately after reopening. An exact parameter field can hold a value beyond the slider range; the saved value of `a` in this example is 17.123456789012345.

Use **File → Save model** to save edits to the version 1 Workspace. To start a named, branched model, choose **File → New**, handle any pending edits and save the new model with its own name. You can reopen either document by ID. To carry an existing saved model and its resources to another Session, use the Workspace export and import steps below.

For a registered Script Job, `MATHEMATICS_EXPLORER_API_v1` reads both versions. The current Session token and document ID identify the source. The returned provider, format version, generation and revision identify what your Job actually read. The API reference includes Python and GNU Octave examples. The supplied-value operations `finiteNumber`, `tokenize` and `parseExpression` are also available for inspecting expression inputs.

## Functions, parameters and units

Enable up to three functions. Each row provides a label, preset and editable
formula. The accepted bounded formula grammar contains `x`, `a`, `b`, `c`, `pi`, `e`,
parentheses, `+ - * / ^` and `sin`, `cos`, `tan`, `exp`, `log`, `log10`, `sqrt`,
`abs`. Powers associate right to left; `-x^2` means `-(x^2)`. Expressions are data,
not Tcl, Python, Octave or shell commands.

Set parameters using their numeric fields or sliders. The sliders cover −10 to 10. The fields accept other finite values. Set an increasing X interval and choose 32–1201 samples. Edits schedule a plot update after 900 ms. Choose **Operations → Plot / Refresh** to start the calculation immediately.

Declare the units of X, each parameter and Y. Use `1` for dimensionless values.
Compatible scales are converted by the shared Unit Registry. For example,
`a*x+b`, with X in V, a in1 and b in V, can display Y in mV. A dimensioned sine,
incompatible sum, unknown unit, absolute affine arithmetic, nonfinite result or
invalid real domain produces an explicit error. Trigonometric arguments are
normalized dimensionless quantities; the radians convention applies. A failed
edit retains the previous valid graph with an explicit error status.

### Study a saved Curve Fitter polynomial

Open **Study** and choose **Study a fitted polynomial…**. Select an accepted Function Dataset, choose **roots** or **extrema**, and enter an increasing interval in the original predictor Unit. Choose **Find candidates**. The report identifies the Dataset, its scientific revision and the training interval. Read the Unit and qualification beside each result. A finite search can miss roots or stationary points.

For a definite integral of the saved fitted response, choose **integral** and
**Estimate integral**. Use increasing bounds inside the fitted Function's
admitted evaluation interval. The result is signed. It integrates the stored
response over its original predictor, so a reverse fit integrates a different
quantity. The report gives the original Units, the product Unit, the number
of samples outside training, and the difference between the coarse and fine
trapezoidal estimates. That difference provides neither an error bound nor
fit uncertainty. Absolute affine Units require an explicit physical transformation.

For the saved linear fit shown below, the interval is 0 to 10 seconds. The reported sign change is at approximately 0.916667 s, where the original fit evaluates to 0 V. In the saved quadratic example on the same interval, the search detects no local extremum and reports endpoint responses of approximately 1 V and 31 V. Endpoint values remain visible even when the candidate list is empty.

![Fitted polynomial Study showing the saved linear Function, its scientific revision and a verified sign change at approximately 0.916667 seconds](figures/functions/saved-fit-roots.png)

#### Read the second derivative and inflection candidates

In **Study a fitted polynomial…**, select an accepted Function Dataset and
choose **shape**. Enter an interval inside its admitted evaluation domain and
use the original predictor Unit. Choose **Study shape**. The Job records 129
ordered original fitted values and analytic second derivatives. The report
shows the derivative range, intervals with opposite sampled signs, and how
many samples lie outside the fit's training interval.

The illustrated fit uses the observed pairs `(−2, −6)`, `(−1, 2)`, `(0, 4)`,
`(1, 6)`, and `(2, 14)`, with Unit `1` on both axes. Fit a degree-three
polynomial in Curve Fitter, accept it, save the Workspace and publish the
accepted fit as a Function Dataset. In Shape, enter −2 and 2 and select
**Equal-scale Euclidean metric (two Unit 1 axes)**.

![Shape Study for the saved cubic, with the selected metric and a sampled concavity reversal between 0 and 0.03125.](figures/functions/saved-fit-shape.png)

For the retained fit the second derivative is about −6 at x = −1 and 6 at
x = 1. The unsigned curvature at both points is about 0.08560. The samples
bracket a concavity reversal between 0 and 0.03125. The fitted derivative at
zero is slightly negative at binary64 precision. Treat the bracket as a
candidate interval. The finite grid gives neither an exact crossing coordinate
nor a completeness guarantee.

For a fitted response in volts over seconds, the second derivative has Unit
V/s². The quadratic voltage example with measured values 1, 4, 5, 4 and 1 V
at −2, −1, 0, 1 and 2 s reports about −2 V/s² throughout and no sampled
concavity reversal. The equal-scale Euclidean metric is unavailable for
these axes. The original response and second-derivative traces remain
available in the completed Job. [Shape request and result fields](../../../../docs/api/MATHEMATICAL_MODEL_PROVIDER_API_v1.md#shape-of-a-stored-fit)

## Numerical analysis

Save the current model, choose **roots**, **intersections** or **extrema**, then **Analyze**. Roots and
extrema use Function1; intersections require Functions1 and2 enabled. The
analysis uses the displayed interval, explicit parameter/unit declarations and
public Numeric root/minimization methods. Results show status, residuals,
physical units, evaluation count and limitations.

The service samples a bounded grid to locate candidate intervals. It verifies
crossing roots and may identify non-crossing residual candidates. Neither finite
sampling nor a small residual proves all roots, continuity or exact
multiplicity. An identically near-zero sampled function remains indeterminate.
Local extrema are interior candidates; endpoint values are reported separately.
The reported values carry no estimate of measurement uncertainty. Use **Operations → Cancel calculation** to cancel an active request. The Explorer checks that the Session and model still match before applying the result. If a request is cancelled, the last valid Graph remains available.

**Show sampled derivative of F1** adds a separate native panel with its actual
unit. **Integrate F1** returns a composite trapezoidal integral and product unit.
Both depend on the selected sample grid. Compare suitable grids independently
when numerical accuracy matters.

## Native graph interaction and persistence

Wheel input zooms; middle-button drag pans; double-click fits the complete
sampled scientific extent, including negative coordinates. Clicking uses native
point identities. Resize changes presentation only. **Save model** persists
formulas, parameters, units and current numerical viewport through the Session's
Interactive Document authority. **Open…** restores a saved model and its view.
A Session switch cannot transfer an old window's work into another Session.

**Publish → Sampled Dataset…** requires a saved current model and a new Dataset ID. It
creates canonical `x`, enabled `f1`/`f2`/`f3`, and optional `f1_derivative`
Variables with actual units, formula and Document provenance. **Publish → Graph…**
also creates a retained native Graph Variant in Plots. Publication freezes
sampled values; later model edits do not change the published Dataset or Graph.
If a later Graph phase fails, its already committed Dataset remains available
and is identified in the error. Existing scientific data are never replaced.

The GUI does not overlay experimental Datasets or edit arbitrary multivariable
models. Scripts may use the public [Numeric expression operations](../../../../docs/api/NUMERIC_EXPRESSION_OPERATIONS.md)
for bounded canonical Dataset inputs, richer registered pointwise functions and
managed Script Job cancellation. The GUI's expression and sampling bounds remain
explicit. This is a numerical explorer, not a symbolic algebra system.

## Supplied-value Script Bridge operations

The existing provider now exposes its supplied-value model/predicate operations through normal Python/Octave admission. Complete representation, defaults, weak predicate semantics and resource limits: `docs/api/P006_SUPPLIED_VALUE_BINDINGS.md`. No GUI, renderer, scientific producer or publication authority is added.

## Workspace layout and scientific History

Open **Settings → Tabs** to show Graphs, Algebra or Study. At least one tab stays visible. **Settings → Panels** controls the inspector and its sections. In Algebra you can also change the visibility of the formula canvas, operation palette, results and History. Hiding the canvas expands the available space for the ordered History when it contains operations. Use **Workspace → Cancel Algebra request** to cancel pending work while the operation palette is hidden. In Study the palette and results controls affect its actions and report.

A new Workspace uses your user layout defaults. Settings changes made before its first save update those defaults. **File → Save** stores the active tab, visible tabs and panels, and inspector split with the Workspace. Subsequent changes in a saved Workspace apply to that window. A message at the bottom of the window identifies an unsaved layout and its Save command. Saving or returning to the stored layout clears the message. Older Workspaces without a stored layout use the user defaults. **Restore default layout** resets the view. Scientific data, calculations and the History cursor retain their values when you change the layout.

To compare two saved fits, choose **intersections**. Select the first and second accepted Function Datasets, enter bounds inside both admitted intervals, and use the first fit's predictor Unit. The report gives both reevaluated ordinates and the residual in the first fit's response Unit. Compatible proportional Unit scales are converted by the Unit Registry. Check the training flags, the solver's warnings, and the stated tolerances. An indeterminate sampled result does not identify an isolated crossing.

### Move a saved Mathematics Workspace to another Session

1. Save the model and choose **Workspace → Export…**. In **Export workspace package**, select a new ZIP filename.
2. Open the destination Session and Mathematics Explorer. Choose **Workspace → Import…**, select the ZIP, then enter a unique Workspace name.
3. Choose **Workspace → Session Workspaces…**, select the imported entry, and open it. Use **Notes…** to read its note or **Preview…** to inspect its saved image.

For example, exporting and importing the *Portable sine* Workspace preserves its nine-sample model declaration, note and original preview image. The imported Workspace has its own identity. Open its model to work with the declared function. The preview shows the image that was saved with the Workspace.

## Graph sampling for piecewise Function Datasets

The public Mathematics Explorer operation `planPiecewiseGraph` takes a canonical piecewise Function Dataset ID and a sample allowance. An optional third argument supplies finite `lower` and `upper` bounds in the stored coordinate Unit. The stored policy must permit sampling. Each returned component has its own ordered coordinates, source branch position and exact interval. Parentheses exclude an endpoint and square brackets include it.

A registered Python Job can request a plan as follows.

```python
import json
from gxtxt import gxtxt_api_call

result = gxtxt_api_call("MATHEMATICS_EXPLORER_API_v1", "planPiecewiseGraph",
                        [dataset_id, 9, {"lower": -2.0, "upper": 2.0}])
components = json.loads(result["plan_json"])["components"]
```

The `function` field contains the canonical read and its scientific receipt. Request numerical values through `MATHEMATICAL_MODEL_PROVIDER_API_v1/evaluate_dataset_function`. Keep each component in a separate Graph series when plotting the samples. Markers show sampled binary64 values. Lines between consecutive samples show interpolation.

To publish directly, pass the selected Function revision from the read receipt. The owner calculates the samples, writes one Dataset per connected interval and renders a new native Graph Variant.

```python
published = gxtxt_api_call("MATHEMATICS_EXPLORER_API_v1", "publishPiecewiseGraph",
                           [dataset_id, 9, {
                               "output_id": "piecewise_samples",
                               "title": "Piecewise function samples",
                               "expected_dataset_revision": result["function"]["receipt"]["dataset_revision"],
                               "window": {"lower": -2.0, "upper": 2.0},
                           }])
```

The operation rejects a stale Function selection and an occupied output ID. The returned `dataset_ids` identify the committed sample Datasets. Successful rendering returns `status = rendered` and a `graph` reference. If the later Graph operation fails, the result identifies the failed stage, the error and any Graph already created.

### Publish a stored physical Function as a Graph

The registered Mathematics Explorer operation `publishPhysicalFunctionGraph` samples a saved one-coordinate physical Function and publishes a native Graph. It supports physical declarations, stored mixed sums, declared scaled polynomials (including saved Algebra sums), accepted Curve Fitter polynomials, and saved finite Fourier Functions when their original saved numerical operation permits evaluation. Each connected sampled region gets its own Dataset and Graph series. The original coordinate and response Units appear on the axes. The Study chooser lists Function Datasets. The Job checks whether the selected provider, revision and saved sampling permission are eligible. Declared polynomial support carries no training observations. Fitted Graphs identify samples outside the saved training bounds, within the admitted evaluation interval. For a saved Fourier fit, select the Dataset containing the desired stored order: order zero is the DC term, and other saved orders retain their own fitted coefficients. The window clips the saved display bounds; the measured training span describes the observations used for the original fit. Samples outside that measured span are identified as extrapolated. The Graph does not extend the saved display bounds periodically. Graph publication supplies sampled values and no new fit or uncertainty estimate.

Read the Function first to capture its Dataset revision. Supply a sample allowance, a new output ID and a Graph title. An optional `window` restricts sampling to finite `lower` and `upper` coordinates in the saved input Unit. The operation checks the selected revision before publishing.

```python
from gxtxt import gxtxt_api_call

read = gxtxt_api_call("MATHEMATICAL_MODEL_PROVIDER_API_v1",
                     "read_dataset_function", [dataset_id])
published = gxtxt_api_call("MATHEMATICS_EXPLORER_API_v1",
                          "publishPhysicalFunctionGraph", [dataset_id, 129, {
                              "output_id": "physical_response_samples",
                              "title": "Physical response",
                              "expected_dataset_revision": read["receipt"]["dataset_revision"],
                          }])
```

Octave Jobs use the same operation with the three arguments in a cell array and the options in a struct. A successful response includes `dataset_ids` for the sample Datasets and a `graph` reference. The receipt identifies committed outputs if a later Graph stage fails.

### Study a stored physical surface

Open **Study → Study a physical surface…**. Select a physical Function that permits sampling. Enter two or more increasing, space-separated coordinates on each axis. For the declared voltage response `z = x(1 + 2y)`, enter `-2 0 1` for X in volts and `0.25 1` for dimensionless Y. **Review grid** samples the Function and reports the declared domain, the sampled extent and the response range at the requested points. Changing either coordinate list requires a fresh review.

After **Review grid**, choose the X and Y grid coordinates under **Sampled partial derivatives**, select an endpoint policy, and click **Evaluate partials**. Each component shows the change in response per unit of its own coordinate. At an interior coordinate, Study divides the difference between the two neighboring responses by the distance between those neighbors. On a nonuniform grid this secant can differ from the analytical derivative at the selected point. **One-sided** uses the nearest pair at an endpoint. **Unavailable** leaves only the component on that boundary undefined. Editing the grid requires a fresh review.

Choose **surface** or **mesh**, enter a new Dataset ID and a Graph title, then select **Publish Graph**. The output is a canonical HDF5 Dataset with physical X and Y coordinates and a Y-by-X response matrix. The native 3D Graph is stored as a new Variant. The Job report identifies any Dataset or Graph committed before a later error.

The same operation is available to registered Python and Octave Jobs as `MATHEMATICS_EXPLORER_API_v1/publishSurfaceGraph`. Pass the stored Function Dataset ID, the `grid_yx` request accepted by `MATHEMATICAL_MODEL_PROVIDER_API_v1/sample_surface_dataset`, and publication options containing `output_id`, `title` and the selected Function's `expected_dataset_revision`. Use `style="surface"` for a filled surface, `"mesh"` for a mesh, or `"contour3"` for native lines of equal sampled response. With `"contour3"`, the optional integer `contour_levels` requests 2 to 512 levels across the sampled response range. A level that touches only a corner can produce no line. The native renderer interpolates across the selected grid. A finer grid can better approximate a curved analytic isoline.

For a 2D section, select **hold X** or **hold Y** under **Graph view**. Enter one coordinate for the held axis and increasing coordinates on the other. The review identifies the fixed coordinate, the varying interval and the sampled response range. **Publish Graph** creates the canonical slice Dataset and a native XY Graph. Its provenance includes the original Function identity, exact held coordinate and Unit, and the complete physical sampling receipt. A registered client can use `publishSurfaceSlice` with a `points_xy` request and an explicit `held_axis` option of `x` or `y`.

### Study a stored static 6BX7-GT Function

Select the retained Koren Function in **Study a physical surface**. The first coordinate is plate-to-cathode voltage (vak) in volts. The second is grid-to-cathode voltage (vgk) in volts. The response is plate current in milliamperes. Use **hold X** for a transfer curve at fixed plate voltage or **hold Y** for a plate characteristic at fixed grid voltage.

A review or Graph uses the registered static model for up to 2,048 requested points. The review reports how many points lie outside the packaged training hull. Points inside the permitted voltage envelope but outside the hull represent extrapolation. The published Dataset records this qualification at each sampled point. A request outside the envelope fails before publication.

Choose **Koren parameter study…** to examine the retained model at one fixed electrode pair. Enter `vak` and `vgk` in volts and choose **Local sensitivities** to inspect each coefficient's local current sensitivity in mA per unit increment of the original normalized descriptor coefficient, together with its dimensionless elasticity and refinement difference. Results that fail the numerical resolution check are explicitly unavailable. Zero or subnormal currents are marked as not numerically resolved.

For **Sweep parameter**, choose `mu`, `Kp`, `Kvb`, `Kg1` or `Ex` and enter 1–128 values in the desired order; duplicates remain separate. The report lists the frozen nominal current first, followed by the requested values and currents in milliamperes. The original descriptor's computational bounds are `mu` 1–100, `Kp` 0.1–1000, `Kvb` 0–100000, `Kg1` 0.001–100000 and `Ex` 0.5–3. These coefficients use the original normalized descriptor conventions; the labels do not imply additional physical units. The electrodes and all other coefficients remain fixed. This is neither a refit nor an uncertainty estimate. Training-hull coverage qualifies the baseline voltage, not the validity of altered parameter models. These analyses do not publish a Dataset; review the original grid or slice again before publishing its Graph.

Registered Python and Octave clients can pass the coordinate IDs `vak`, `vgk` and units `V`, `V` to `publishSurfaceGraph` and `publishSurfaceSlice`. Grid rows correspond to grid voltage and columns to plate voltage. The slice Dataset uses the varying voltage ID and `ia` for plate current.

#### Read the static 6BX7-GT example

In the example Session, select `e01_koren_static_function`. Open **Koren parameter study…**, set `vak` to `100` V and `vgk` to `-5` V, then choose **Local sensitivities**. The retained model gives **28.79325 mA** at those voltages. The negative sensitivity for `mu` means that increasing this coefficient slightly reduces the calculated plate current with both electrode voltages fixed. The coefficient uses the model's normalized convention. The dimensionless elasticity gives the local fractional change in current per fractional change in the coefficient.

![Mathematics Explorer at 100 V plate and minus 5 V grid showing the nominal plate current, five local sensitivities, and the training-hull qualification.](figures/koren/parameter-study.png)

To read the saved load-line example, open its published native XY Graph. The blue curve is the model characteristic at a fixed grid voltage of −10 V. The red line gives the current through a 5 kΩ plate resistor from a 250 V supply. At the marked operating point both currents agree. The stored result is **141.93176 V and 21.61365 mA**. As a check, subtract the plate voltage from 250 V and divide by 5 kΩ to obtain the current in mA. The Graph covers 90–190 V and shows one crossing in that interval.

![Reopened native Graph with plate voltage in volts and current in milliamperes. The blue characteristic and red load line cross at the green circle near 142 V and 21.6 mA.](figures/koren/load-line.png)

#### Interpret the operating point and check the SPICE export

At the marked operating point, the local transconductance is approximately 6.658 mS and the incremental plate resistance is 1.532 kΩ. Their product gives a local amplification factor of 10.198. The fitted Koren parameter `mu` is 10.814. The local values describe the numerical slopes at this bias. The load-line example establishes one crossing within the displayed interval.

To export the same static model, open **SPICE Build and Validation**. Choose `triode.koren_v1` under **Mathematical model** and select the five fitted values under **Frozen parameter CSV**. The parameter names are `mu`, `Kp`, `Kvb`, `Kg1` and `Ex`. Supply the training-domain CSV to classify measurement coordinates against the original fitted region. To compare measured currents, select the canonical validation Dataset and specify its relationship to the fitting data. The Job writes `spice_model.lib` using the model’s registered adapter. SPICE expresses plate current in amperes. Multiply by 1,000 to compare it with the model output in milliamperes.

In the reference exercise, the exported subcircuit and the analytical model agreed to within 1.07 × 10⁻¹³ mA at 41 readings from two GE curve families. Their agreement checks the exported equation. Against independently digitized readings of the manufacturer’s published curves, the model’s root-mean-square error was 2.00 mA at the 30 readings inside the training hull and 4.34 mA at the 11 outside it. These are static plate-current predictions. Grid current, interelectrode capacitance and thermal behavior require additional physical models.

## Study the frequency response of an ideal RLC circuit

Open **Study** and choose the circuit that matches your excitation and measurement.

| Study | Excitation | Quantity shown on the Bode Graph |
|---|---|---|
| Series RLC frequency response | Voltage across the series circuit | Capacitor voltage divided by the input voltage |
| Parallel RLC current response | Current injected into the common node of the three parallel branches | Current leaving that node through the resistor divided by the injected current |

Enter positive R, L and C in ohms, henries and farads. Enter 2–512 positive, increasing frequency samples and select **Hz** or **rad/s**. **Review response** calculates the result in a Session Job. To keep it, enter a new Dataset ID and choose **Publish Graph**. The Dataset contains both frequency coordinates, complex input impedance in ohms, its magnitude and phase, and the complex transfer ratio with its gain in dB and phase in degrees.

For the parallel circuit, the input admittance is `1/R + j(ωC − 1/(ωL))`. The resistor current ratio is `Zin/R`. At resonance the reactive branch currents cancel, the input impedance is R, and the resistor current ratio has unit magnitude and zero phase. A finite sweep samples this peak exactly only when it includes the resonant frequency.

## Inspect a continuous transfer function

Choose **Continuous transfer response…** in Study. For example, enter `1 2` for the numerator and `1 4 3` for the denominator to study `(s + 2) / ((s + 1)(s + 3))`. Enter real SI coefficients in descending powers of the Laplace variable `s`, measured in inverse seconds. The ratio is dimensionless. Positive frequencies may be entered in Hz or rad/s. The denominator supports degree zero through two and must start with a nonzero coefficient. The numerator may include leading zero padding and must have degree at most the denominator degree.

**Review response** lists the roots of both polynomials, the provider's DC gain assessment, and the complex response at the requested frequencies. Common numerator and denominator roots stay visible. The strict stability indicator reports whether all computed denominator roots have negative real parts. Internal stability depends on the realization of the system.

**Publish Graph** saves the complex values, magnitude, gain in dB, principal phase in degrees and a flag identifying finite Bode values. A sampled response of zero has zero magnitude, negative-infinite dB gain and undefined phase. The Graph uses individual markers when an axis root or a phase jump makes a line between samples misleading. If every response is zero, the Review explains why a finite Bode Graph is unavailable. If the Signal provider cannot resolve a sampled denominator, the Review keeps the root characterization and reports the refused sweep. Its denominator check can also refuse a sufficiently small, finite value.

### Cascade two transfer functions

In **Continuous transfer response…**, enter the first stage, then choose **Cascade (A then B)** under **Combination** and enter its numerator and denominator. The second stage starts at unity gain. Each stage accepts a dimensionless proper transfer of order zero to two. The combined denominator can reach order four. This connection assumes the output of stage A drives stage B without loading it.

For two buffered low-pass stages, enter numerator `1` for each stage and denominators `1 1` and `2 1`. **Review response** gives the unreduced denominator `2 3 1`, poles −1 and −0.5 per second and DC gain 1. At 1 rad/s the response is −0.1 − 0.3j. **Publish Graph** saves the sampled response and records both stage definitions in order. Edits to either stage require a new review. A shared pole and zero remain in the reported factors. At a singular stage evaluation, check the frequency range and the status before publishing.

In a managed Python script, declare `MATHEMATICS_EXPLORER_API_v1@1;SIGNAL_API_v1@1` and call:

```python
from gxtxt import gxtxt_api_call

first = {"numerator": [1], "denominator": [1, 1]}
second = {"numerator": [1], "denominator": [2, 1]}
result = gxtxt_api_call("MATHEMATICS_EXPLORER_API_v1", "composeContinuousCascade", [first, second])
print(result["denominator"])
```

In a managed GNU Octave script with the same required APIs:

```octave
first = struct('numerator', 1, 'denominator', [1, 1]);
second = struct('numerator', 1, 'denominator', [2, 1]);
result = gxtxt_api_call('MATHEMATICS_EXPLORER_API_v1', 'composeContinuousCascade', {first, second});
disp(result.denominator);
```

The public operation returns the coefficients and original stages without publishing a Dataset.

### Add or subtract two transfer functions

In **Continuous transfer response…**, choose **Ideal parallel sum (A + B)** or **Ideal parallel difference (A − B)** under **Combination** and enter both stages. The stages share an ideal input. The output is A + B or A − B in that order. Each stage accepts the same proper dimensionless transfer of order zero to two. Review keeps the poles of both stages, including shared factors, and reports the zeros of the combined numerator. A frequency must be valid for both stages. Review again after changing the connection or either stage.

For the two low-pass stages above, A + B has numerator `3 2` and A − B has numerator `1 0`. Both use the unreduced denominator `2 3 1`. **Publish Graph** saves the sampled response together with the connection and both ordered stage definitions.

Enter coefficients in decimal or scientific notation. The Study checks integral values exactly, including entries such as `9007199254740993.0` or `9.007199254740993e15`. Both spell the same integer, which binary64 cannot represent. The editor identifies the coefficient before Review. Ordinary fractions such as `0.1` round to the nearest binary64 value, with ties rounded to even. Review reports the coefficients used in the calculation. The published Dataset retains the entered coefficient spellings and the binary64 stages in provenance. Overflow and a nonzero input that rounds to zero require a change to the input.

For managed scripts, declare `MATHEMATICS_EXPLORER_API_v1@1;NUMERIC_API_v1@1;SIGNAL_API_v1@1`. With the two stages from the examples above, use one of these calls:

```python
result = gxtxt_api_call("MATHEMATICS_EXPLORER_API_v1", "composeContinuousParallel", [first, second, "add"])
```

```octave
result = gxtxt_api_call('MATHEMATICS_EXPLORER_API_v1', 'composeContinuousParallel', {first, second, 'add'});
```

Use `subtract` for A − B. The operation returns the unreduced coefficients and original stages without publishing a Dataset.

### Divide two transfer responses

Choose **Response quotient (A / B)** to divide the response of stage A by the response of stage B at the same frequencies. Both original stages must be defined and B must be nonzero. An exact hole in either stage is preserved even if its factors cancel in the quotient. A very small denominator may also reach the Signal provider's numerical limit.

For the two low-pass stages above, A/B has numerator `2 1` and denominator `1 1`. At 1 rad/s the response is 1.5 + 0.5j. Reversing the stages gives 0.6 − 0.2j. Each input must be proper. The quotient may have a negative relative degree and can still be inspected as a frequency response. The review lists the denominator roots and the original domain exclusions. A quotient with a missing DC value can still be reviewed at regular positive frequencies.

**Review response** shows the sampled values. **Publish Graph** retains the ordered stage inputs, their decimal coefficient spellings, the units and the reviewed samples. The Python and Octave calls below return the coefficient representation, including the original stage domains, through the same required APIs as cascade.

```python
ratio = gxtxt_api_call("MATHEMATICS_EXPLORER_API_v1", "composeContinuousQuotient", [first, second])
```

```octave
ratio = gxtxt_api_call('MATHEMATICS_EXPLORER_API_v1', 'composeContinuousQuotient', {first, second});
```

## Fourier partial sums

The review gives the fitted angular frequency in radians per source time unit. It lists the minimum and maximum observed times separately from the endpoints of the sampled reconstruction. When the observations span less than one period, the Graph includes model values beyond the last observation. The published Dataset records both ranges and the original numerical frequency.

Open **Study → Fourier partial sums…** and select a Dataset, its time variable and its response. Enter the original period in the time variable's unit. **Fit and review** uses every selected observation in its original row order. The fit accepts 3–4096 observations and 1–32 harmonics, subject to the Numeric owner's sample-count and rank checks. Set **Retained harmonics** to zero for the fitted DC, or choose a value up to the fitted order. Changing the retained order takes a prefix of the fitted coefficients; on an irregular grid a new fit of smaller order can give different coefficients.

Enter one retained order or a space-separated list, for example **1 0 2**. Zero selects the fitted DC level. Review gives the maximum absolute residual at the original measurements for each requested order. Publish includes the selected partial sums in one Dataset and Graph. Their coefficients come from the same fit. The first requested order keeps the existing partial column and the fitted column always contains the full fit.

For period T, phase origin t₀ and θ = 2π(t − t₀)/T, the displayed sum is Sₙ = a₀/2 + Σ [aₖ cos(kθ) + bₖ sin(kθ)] through harmonic n. In the continuous Fourier series of a suitable periodic function f, aₖ and bₖ are (2/T) times its one-period integrals against cosine and sine. This Study fits measurements: it uses Numeric's orthogonal DFT solver on a uniform full-period grid, or least squares on other admitted grids. Coefficients carry the response unit. Reported frequencies are cycles per second. Reported phase uses A cos(kθ − φ), in radians relative to t₀. The report keeps small fitted coefficients; phase becomes unreliable as amplitude approaches numerical noise.

The two maximum absolute residuals refer to the observed time coordinates. They provide no general bound between samples and no proof of convergence for an underlying infinite series. The operations here do not compute a continuous Fourier transform or a general FFT spectrum. **Publish Graph** creates an HDF5 Dataset containing the evaluated full and partial models on the documented time grid and a native Graph showing the canonical observations and reconstruction. Equal fitted and retained orders produce one coincident reconstruction curve. The Job and Dataset provenance retain source IDs, fingerprints, coefficients, period, grid and solver.

After publishing the reconstruction, choose **Store Function…**. Select a retained order, enter a new Dataset ID and give the Function a title. Order zero stores the fitted DC level. Higher orders include the selected harmonics using the original fit. You can store another order under a different ID from the same publication. Opening the Function Dataset shows its formula and coefficient table.

The stored Function evaluates time coordinates in the source time unit and returns values in the response unit. Its supported interval is the reconstructed time range shown in the review. The measured range is reported separately. A portable Session containing the stored Function can be reopened and evaluated on another installation with the provider available.

## Trigonometry and plane geometry

Open **Study → Trigonometry and plane geometry…**. Choose degrees or radians explicitly. **Angle and phase shift** reports the unit-circle coordinates, tangent and periods. An odd quarter turn entered in degrees has an undefined tangent. For a radian value close to a pole, the result identifies the loss of numerical precision. **Inverse trigonometry** returns principal real angles. Cartesian and polar conversion measure angles counterclockwise from positive X. The origin has zero radius and an undefined direction. For a nonzero radius the report gives the signed principal angle and the nonnegative direction in the registered polar frame. The polar frame snaps samples close to its angular cut to zero.

In **Angle and phase shift**, choose **Calculate**, then **Unit circle…**. The open circle marks the original angle. The filled diamond marks the angle after adding the phase shift. Click a marker, or choose **Original angle** or **Angle + phase**, to project that point onto both axes and read its signed cosine (X) and sine (Y). Both axes have the same scale. If the endpoints coincide, both markers share the same position. Editing either input or its angle unit clears the construction until the next calculation. The companion window can stay open while you change the Study inputs.

After **Calculate**, select **Periodic curves…** to compare the original and shifted sine or cosine. The horizontal axis is angular displacement δ from the entered angle θ, in the selected degrees or radians. It spans one turn on either side of θ. The solid curve shows the value at θ + δ. The dashed curve shows the value at θ + φ + δ, where φ is the phase shift. A positive φ moves the shifted curve to the left. Both readouts at δ = 0 correspond to the points shown on the unit circle.

The first request runs a registered Session Job and samples 64 equal intervals per turn. The display connects the 129 samples. **Sine**, **Cosine**, **Fit view**, resizing and reopening reuse the verified result. Editing the scientific inputs clears both views. Choose **Calculate** and then **Periodic curves…** to sample the new angles. The display creates no Dataset.

For **Triangle · cosine law**, enter the two sides and their included angle. For **Triangle · sine law**, enter side a, its opposite angle A and a second angle B. Sides use one common length unit. Use 1 for dimensionless geometry. Each calculation runs in a registered Session Job.

### Lagrangian action and residual

Open **Study → Lagrangian action and residual…** with a Session open. Select the straight-line reference or a Dataset with time and displacement variables. Enter the mass in kg and stiffness in N/m. **Evaluate path** runs two public Numeric operations on the prescribed samples in their original order.

The generalized coordinate is one Cartesian displacement **q**, measured from the potential origin. The Lagrangian is **L(q,v) = ½mv² − ½kq²**, where v = dq/dt. Positive mass is required. Zero stiffness describes a free mass and negative stiffness an inverted quadratic potential. The action **S = ∫ L dt** has units of J·s. For variations that vanish at both endpoints, the stationary condition is **R = d(∂L/∂v)/dt − ∂L/∂q = m d²q/dt² + kq = 0** in N. There are no additional constraints.

The reference follows q(t) = 1 m + (2 m/s)t from 0 to 1 s at 17 times. Its prescribed velocity is 2 m/s. With the numerical values of m and k entered in the displayed SI units the analytic action in J·s is 2m − 13k/6. Compare it with Numeric's sampled trapezoidal action. With m = 3 kg and k = 0 N/m both give 6 J·s and the residual is zero throughout. With a nonzero stiffness an imposed straight path generally has nonzero residual.

For a measured trajectory, select 3–512 finite, distinct and strictly increasing timestamps and their displacement observations. The Unit Registry converts compatible homogeneous units to seconds and metres. The job retains the canonical source identity, variable IDs, original units and sample digest. Sampled differences estimate velocity, and finite differences of L estimate momentum. Time differencing amplifies noise and cancellation. Endpoint estimates depend on one-sided differences. The output describes the trajectory supplied by the user. It does not solve a boundary-value problem or establish a minimum from a small residual.

The scrollable review gives action, endpoint and interior diagnostics, and up to twelve numerical rows. To keep every sampled result, enter a new Dataset ID and choose **Publish Graph**. The result Dataset contains time, position, velocity, Lagrangian, momentum and signed residual. Its native Graph shows displacement, Lagrangian and residual in separate panels. After changing inputs, evaluate the current path again.

### Legendre transform at one state

Open **Study → Legendre transform at one state…**. Each row describes an independent Cartesian coordinate at the same instant. Enter a distinct label, position in m, signed velocity in m/s, positive mass in kg and signed stiffness in N/m. **Add coordinate** appends another pair and **Remove last** removes the final row. The editor supports 1–32 coordinates and preserves their displayed order.

**Evaluate state** applies the registered Numeric operation `foundation.variational.legendre` to the diagonal model L(q,v) = ½ Σ(mᵢvᵢ² − kᵢqᵢ²). The report gives each momentum in kg·m/s and one total Hamiltonian in J. The Numeric owner calculates pᵢ = mᵢvᵢ analytically and accumulates all signed binary input products for the quadratic Hamiltonian before rounding once to binary64. The Study independently computes mᵢvᵢ and ½ Σ(mᵢvᵢ² + kᵢqᵢ²) with exact rational arithmetic on the entered binary64 values. It rounds each reference once before checking the returned momenta and total. Assessing conservation or stationarity requires additional information about a trajectory.

The Study compares each momentum and the total energy separately. The allowed absolute difference is 1e-7 kg·m/s for momentum or 1e-6 J for energy, plus 1e-7 times the absolute quadratic reference. These are numerical comparison tolerances. If a comparison fails, Review identifies the affected quantity, shows both results, and disables Dataset publication.

Enter a new Dataset ID and title, then choose **Store state Dataset**. Its single row contains five SI variables per coordinate in entry order and one total Hamiltonian. The provenance preserves the labels and recipe, Numeric operation, method, review digest and quadratic reference. Changing a coordinate invalidates the review.

## Unilateral Laplace transform

Open **Study → Unilateral Laplace transform**. Choose a causal step, exponential, damped sine or damped cosine. Enter the signed amplitude in a linear signal unit, the applicable damping and angular frequency, one real coordinate in reciprocal seconds and the ordered imaginary coordinates in radians per second. The integral uses elapsed time beginning at zero. The review reports the formula, convergence domain and complex values from the registered Numeric operation. For a nonzero exponential damped at rate α, each sample must satisfy Re(s) > −α. A zero waveform admits the entire finite plane. For a 3 V step at s = 2 + 4i per second, the result is 0.3 − 0.6i V·s.

Publish a reviewed set of samples to retain its canonical Dataset and native Graph. The Graph displays real and imaginary values along the chosen vertical line in the complex plane. Arbitrarily ordered samples use points. This guided operation covers the four listed causal waveforms. It does not provide an inverse transform.

## Saving a large Algebra notebook

Use the usual Workspace Save command. For a large notebook, the Workspace keeps its ordered steps, Function data and scientific History in managed Resources. Wait for the Save confirmation before closing the Session. Reopening restores the selected step. A historical result can be inspected with its original source information. Publication still requires a current, eligible result.

## Create a formal chart Function

Choose **Publish → Create a formal chart Function…**. The dialog reads the installed provider's current source chart context in a managed Job. Choose a listed regime and family, enter a new Dataset ID and label, and select **Create stored Function**. The published Dataset appears in the Dataset Browser. The chart is a formal source reference: it does not supply interpolation, a fitted curve, or numerical evaluation.

**Cancel Job** requests cancellation; the terminal outcome and any committed Dataset remain visible in Jobs. Closing the dialog after submission leaves its Job in Jobs. If the Session or provider context changes, reopen the dialog and check Jobs before retrying. Press F1 for this Viewer manual.
