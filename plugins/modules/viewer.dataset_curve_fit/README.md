# viewer.dataset_curve_fit

SPDX-License-Identifier: GPL-3.0-or-later

Scientific Dataset fitting with the accepted numerical engine, resizable controls/plot layout, grouped existing commands and exact-ID named Session Workspaces. Existing source/selection/accepted-result algorithms are preserved.

Explicit nonlinear profile likelihood retains constrained trials, physical
parameter identities and shared CORE interpretation across GUI, recipes and
Python/Octave result pages. See [the public API](../../../docs/api/DATASET_CURVE_FIT_API_v1.md#retained-profile-likelihood).

See [MANUAL.md](MANUAL.md), [CHANGELOG.md](CHANGELOG.md) and
[TEST_RESULTS.md](TEST_RESULTS.md). Install this normal module package through
the existing Plugin Manager; dependencies and public API entrypoints are declared
in module.ini.

## P011 results and History

Curve Fitter uses four spacious results tabs: Fit & Plot, Residuals,
Parameters & Statistics, and Technical Details. Residuals have exact anchored
200-row pages and17-digit numeric cells. Residual Zoom/Fit operates the visible
diagnostic independently of the main geometric aspect; saved presentation
retains that view and tab through the existing Workspace auxiliary channel.

Ordinary Preview reuses its exact current successful GUI result only after
validating live source, selected observations and every existing fit setting.
This prevents unchanged clicks from creating History entries solely for repeated
Resource receive timestamps. **Fit → Recompute Preview** explicitly runs the
original computation again, including its existing stochastic/solver semantics.
The public fitting API is unchanged. Registered asynchronous models keep their
existing execution path. Accepted results retain their accepted state on reuse.
Resource audit metadata is preserved; no scientific History is silently pruned.
Clear History uses the existing guarded CORE confirmation/optional backup for
saved Workspaces and unsaved drafts. Return to latest before clearing a browsed
history. Save Workspace and publishing a fitted scientific Dataset are separate.

Result and source tables use the shared CORE font/row/column metric owner,
including larger Tk text scaling. Explanatory notes in statistical, covariance,
bootstrap, profile and solver settings scroll within their original forms.
Short assumption labels retain the same stored statistical model identifiers;
no numerical assumption or solver setting changes automatically.

Technical Details is read-only and participates in normal Tab traversal. Focus
the report to scroll with Page Up/Page Down or select/copy its exact text.
Changing tabs or scrolling the report does not recompute a fit or resize the
main plot within its tab. Screen-reader compatibility requires an actual
platform test and is not inferred from keyboard navigation.

Shared Surface Fitter restoration and Undo/Redo describe the actual retained
accepted/preview/History state. This feedback does not change a fitted result,
source binding, model calculation or saved Workspace payload.

### Distinguishing source curves

New source curves retain the original blue color and cycle Solid, Dashed and Dotted line patterns. The Sources table maps each unchanged curve ID to its current pattern in the **Curve / pattern** column; scroll the existing table horizontally to inspect its Dataset and variable identities. **Style sources…** remains the explicit color/opacity/width/pattern editor. Custom and restored styles take precedence, including Reload and Workspace reopen. This presentation default does not alter scientific points, fits or provenance.


P011-bis retains provider-authored direct solver method evidence for newly
computed linear and polynomial fits, including degree 2. The canonical training
statistical result records iterative applicability independently of numerical
outcome, rank and conditioning. Technical Details and retained scientific fit
reports use that same CORE status. Accept, publication metadata and typed
Workspace storage retain the interpretation. Direct or unknown results omit the
old optional top-level `converged` completion flag; genuine iterative receipts
retain their boolean. Earlier saved results remain unchanged and receipt-less
history stays unknown until an explicit new computation. Non-converged native
fits and rank-deficient direct results cannot be accepted/published as valid
identifiable fits. No fitting algorithm or scientific source data is changed.

## Explicit metric applicability and coefficient coordinates (P011-bis)

New results retain each existing numeric quality alias unchanged and add adjacent
`<alias>_status` and `<alias>_reason` from the same canonical Statistical Result.
For exact PCHIP interpolation, `train_r2` remains `NaN`;
`train_r2_status=not_applicable` and its explicit reason explain that exact interpolation does not establish
regression goodness of fit. A nodal RMSE of zero
does not turn this statistic into an inferential goodness-of-fit claim. The
original Quality report already uses the canonical applicability. These additive
fields also survive Accept, published Dataset metadata and CSV metadata.

Linear and polynomial results add `coefficient_basis`, schema
`gxtxt.curve_fit.coefficient_basis.v1`. It captures the actual retained
`translated_fit` coordinates, full resolved additive translation, orientation,
parameter IDs/powers/units, legacy vector order and canonical covariance order.
Coefficients describe `v=P(u)` with `u=X+delta_u`, `v=Y+delta_v`; the physical curve
is `Y=P(X+delta_u)-delta_v` (with the corresponding oriented axis names).
Automatic translation can depend on the output query range. The coefficient
vector can therefore change while the physical predictions remain identical.
The solver's internal design normalization has already been undone before
returning these coefficients; this is a separate transformation from Fitter
coordinate translation. No coefficient, covariance, residual or prediction is
recalculated for this description.

The basis appears immediately above the Parameters table, in accepted scientific
reports, public `result_info`, parameter Dataset rows, published curve Dataset
metadata and exported metadata. For retained older results, consultation may
derive the description only from complete matching captured coordinates, marking
`retention=derived_from_retained_context`; it does not modify the stored record.
Unsupported, absent or mismatched coordinates return `status=not_reported` with
a reason. Older records and old public numeric fields remain valid. New optional
status/basis fields are validated against the retained scientific context;
contradictory aliases or coordinate descriptions are refused.

## Scientific and geometric Fit view

Ordinary `Y=f(X)` and `X=f(Y)` plots use the existing Native2D `auto` aspect,
so different physical axes can fill their independent padded data ranges.
Parametric and radial coordinate modes keep `xy_equal`. A visible accepted
geometric fit also keeps equal scale when a different scientific source is
active. Hiding the geometric fit allows an ordinary scientific view to use
independent scales again. The Fitter applies this module-specific view policy
through the original per-scene API; Native2D defaults and geometry are unchanged.
The original grid form controls grid and background; its Fitter button now names
those actual controls. Aspect changes no observations, fit parameters or units.

## Managed retained-result consultation and registered Projects

Public Script reads `result_reference`, `result_info`, `result_report`,
`result_export` and `recipe_capture` use CORE's existing committed-snapshot
reader scope. The GUI writer stays open; reads consult saved state and cannot
write, flush or replace that writer. Unsaved GUI drafts are not committed
results. Mutating operations retain the original exclusive-writer ownership.

Registered multi-file Project fits retain the exact entry-file Resource, every
source file and the original manifest as owned Document Resources. The
composite Project SHA, individual file SHAs, revision and callable declaration
remain distinct. CORE's existing Project writer/verifier validates the complete
retained closure in an owned temporary allocation; validation executes no user
code, and cleanup preserves any primary failure. `result_info.registered_project`
reports the composite identity, entry file, manifest SHA and individual file
identities. Single-file historical Resources remain unchanged. Independent
fitted-model code export keeps its existing single-file UTF-8 contract; a
Project receives a precise refusal rather than an incomplete executable.

## Direct-model parameter meanings

New Fourier Previews display `C0`, `Ccos_1`, `Csin_1`, then higher harmonics in
original Numeric order, with the response unit. Quadratic Bezier Previews display
`P0x,P1x,P2x,P0y,P1y,P2y`, with each control coordinate's axis unit. Stable public
IDs remain the original Numeric `constant/cos_n/sin_n` and `x_control_n/y_control_n`
conventions. The same owned metadata mapping covers cubic controls. CORE validates
these labels/units through reports, parameter rows and typed saved semantics;
new fields are optional for old generic saved requests. Existing old canonical
values/IDs/units are not rewritten on consultation.

Values describe the actual returned fit coordinate basis. For example, automatic
positive response translation can shift Fourier C0; the retained translation and
physical formula explain that shift. Labels do not silently subtract it. Bezier
parametric coordinates retain their own units; the original geometric unit/orientation
admission guards remain in force. Metadata does not change direct/iterative status,
endpoint constraints, uncertainty eligibility, source values or model predictions.
