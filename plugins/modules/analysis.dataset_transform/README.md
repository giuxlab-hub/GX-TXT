# Dataset Transform 1.0.0

## Installation and compatibility

Dataset Transform is an optional, independently installable GX-TXT Analysis
module, ID **analysis.dataset_transform**. It is declared available starting
with **DEV112 P013 and later framework releases**, provided that the CORE
extensions developed for Dataset Transform are integrated. The alternative
already tested configuration is **DEV112 P012 with all applicable micropatches
through MP035** (MP020 replaces withdrawn MP019). An unpatched P012 is not
a supported configuration. P013 and later releases have not yet been
independently tested here; this is the declared distribution target.

Install the ZIP via **Configuration → Modules → Plugin Manager… → Install…**.
Select the archive as supplied, without extracting it. Then enable Dataset
Transform in Analysis & Services. The existing math.numeric dependency and
public CORE APIs provide the scientific operations. There is no custom
installer, no framework version-range gate (both framework_min and
framework_max are empty), and no new system-library or framework hash
verification. The normal native package format, plugin identity, version
and dependency handling remain unchanged.

On the development installation the previous unmanaged 0.38.0 directory
must be backed up outside the plugin tree before the first managed install.
An ordinary subsequent managed update uses Update selected… and a newer
module version. The package does not replace CORE files or install the
micropatches. Follow the framework distribution's documented procedure to
obtain the compatible CORE.

The module is GPL-3.0-or-later (see LICENSE, copied from the framework).
The [illustrated Italian manual](manuale/MANUALE.md) contains 230 actual
GUI figures in 45 chapters. The GUI is in English.

## Current operation and validation scope

Choose the source Dataset(s), Category, Operation and the applicable
parameters in Analysis. Choose Variables by canonical ID, inspect **Preview
result…**, then use the normal Run action to publish a new Dataset. No
source is overwritten. The release preserves the 0.38.0 interface, all 34
operation IDs and all scientific recipes. Preview computes the complete
result and shows a bounded display sample; it does not reserve the output ID.
The complete positive GUI acceptance matrix on P012 with the micropatches
covers 34/34 operations and 37 canonical results byte-identical to their
previous references, schema/units/provenance and 244 original payloads
unchanged. This is representative-case acceptance, not an exhaustive
validation of every input, platform, DPI or size. Performance benchmarks
remain CORE work. See the accompanying validation report for the final
release checks.

## Historical implementation notes

The following operation-by-operation development notes describe the
versions in which each feature was implemented. References to features
not yet implemented or earlier test limits are historical, not the current
release status. For the current controls and procedures use the manual,
especially chapters 43–45.

### Build Family (initial development)

Enable Dataset Transform in Configuration → Modules → Analysis & Services. In Analysis select the primary source and additional canonical Dataset sources with Add source. Select build_family, enter one or two distinct numeric family axis IDs and their units, and add an ordered member row per curve. Source role matches the configured source ID (primary, etc.). Enter exact X/Y variable IDs and optionally an exact-equality filter variable and value. For example, filter curve_label=Fig2b_left_visible. Assign each member a distinct family coordinate combination. A 2-D family must be rectangular. Enter a new Dataset ID and run the analysis. CORE performs validation and publication; no interpolation is performed and source data are unchanged. Output is a long curve family with native source/member/row lineage. This initial adapter selects X/Y only; other source columns (including uncertainty columns if present) remain available via lineage in the original dataset, not propagated automatically. Preview, alternative filters and auxiliary propagation are not yet implemented. GUI acceptance: one- and two-axis builds passed in DEV112 P012 using the Chua calibration dataset.

## Curve Bundle

Select `curve_bundle` and choose `long` or `wide`. Reuse the same source/member rows, X/Y IDs and optional exact filters. Family axes and coordinate cells are ignored. Long produces a `curve_family.table` with original X/Y, member and source-row lineage, allowing distinct X grids and counts. Wide produces a `table.generic` with a common X from the first member, a Y column per member and a source-row ordinal column per member. All members must have equal point counts and identical X units; the X coordinates must agree row by row within the absolute tolerance (default 0, in X units). A positive tolerance explicitly allows a difference; no values are interpolated and other X values remain in the original sources. Each Y column retains its own unit. The CORE checks and publishes the result. Enter a new Dataset ID.

**Development test status:** Long and Wide passed in DEV112 P012 with local micropatches 010 and 011. CORE micropatch 010 retains source-only statistical column-binding history and avoids invalid active bindings. Exact and nonzero-tolerance Wide, incompatible-grid and incompatible-count rejection, and Build Family regression passed.

[Illustrated user manual (Italian; English GUI labels)](manuale/MANUALE.md).

## Extract Family Member (0.3.0)

Choose `extract_family_member`, select a canonical long family as `primary`, enter the exact `member_id` value in **Member ID**, and enter a new **New Dataset ID**. Leave **Variables to retain** blank for all enabled table variables, or supply an ordered semicolon-separated list of canonical Variable IDs. The other construction fields are ignored. One member is selected per run. CORE filters the original rows, preserves the requested column order and applicable member-specific axis descriptors, and publishes a `table.generic` Dataset. No interpolation or source mutation. The source and transform recipe remain in canonical provenance; projected row-level lineage columns must be explicitly retained when needed.

GUI acceptance: complete extraction (14 rows, 12 columns), projected extraction (15 rows, 4 columns), correct original row order/values and X/Y units, rejection of absent member, unknown variable and existing output ID. No additional CORE patch was required.

## Split Family (0.4.0)

Choose `split_family` and a long family with a canonical `member_id` variable as `primary`. Populate **Member-to-output mapping** using **+ Add**; each nonempty row needs the exact member value and a distinct new Dataset ID. The global single-output ID and construction/extraction fields are ignored. All enabled table variables and row order are retained; CORE publishes the requested member datasets in one transaction. One-member, selected three-member and full ten-member splits passed; invalid members and destination collisions rejected the whole request. Duplicate member/output mappings are rejected. A separate controlled late-failure test confirmed rollback after the first real materialization. No interpolation, source mutation or implicit unit conversion. For heterogeneous member units, inspect the output schema and per-row units; this case is not yet validated. Local micropatch 012 fixes repeatable-table layout.


## Concatenate Rows (0.5.0)

Choose `concat_rows` and select at least two canonical tabular Datasets using the source map in the required order. **Output contract** defaults to `same_contract` (same source contract required and retained); explicitly choose `table.generic` when different input contracts are appropriate for a generic output. **Common variables** is blank for all enabled table columns, or an ordered semicolon-separated list of distinct canonical Variable IDs common to all sources. CORE requires compatible ordered schemas. **Append row lineage** defaults to `yes`; **Lineage column prefix** defaults to `concat_` and must not collide with existing IDs. The generated lineage identifies immediate source roles, Dataset IDs, SHA-256 and zero-based source ordinals; X/Y binding fields are empty for ordinary table concatenation. A new output Dataset ID is mandatory. Concatenation preserves source order and original row order, including duplicates. No interpolation, alignment, unit conversion or source mutation. The generic contract option does not bypass scientific schema compatibility.

GUI acceptance: 44 ordered rows with lineage, exact 145-row reconstruction without extra columns, 159-row mixed-contract common projection, 58 rows preserving curve_family.table; rejected incompatible contract/schema/semantic role, lineage and destination collisions, and a single source. Split Family regression passed (29 exact rows). Tests used compatible common units and CSV datasets; no dedicated mismatched-unit or HDF5 test yet. No additional CORE patch was required.


## Project Variables (0.6.0)

Choose `project_variables`, select the canonical primary table, and enter an explicit ordered semicolon-separated list of distinct canonical Variable IDs in **Variables to retain (Project Variables; semicolon-separated)**. A blank list is rejected. Enter a new output Dataset ID. CORE publishes an ordinary `table.generic` Dataset containing all original rows, in original row order, and only the requested columns, in the requested order. No rename, interpolation, row filtering, unit conversion or source mutation. The canonical provenance records the source and recipe; existing row-lineage columns must be explicitly selected if needed. Other operation-specific fields are ignored. The input field is textual in this version.

GUI acceptance: 145 rows/4 columns from Chua, 200 rows/2 columns and 200 rows/40 columns from the statistical profile. Values, dtype, units, semantic roles and row order checked. MP010 preserves historical bindings for partial projection and reseals applicable active bindings for the complete projection. Duplicate, blank and unknown variable lists and existing output IDs rejected; no invalid output registered. Concatenate Rows regression passed (29 exact rows). No additional CORE patch required. Tests used CSV; HDF5 and all possible coordinate-reference cases are not claimed as validated.


## Subset Rows (0.7.0)

Choose `subset_rows` and a canonical primary table. **Row selection mode** selects exactly one of `slice` (zero-based start, positive count or -1 to end), `keep_indices` / `exclude_indices` (distinct semicolon-separated zero-based ordinals), or `keep_filters` / `exclude_filters` (one or more safe AND predicates in the repeatable table). Exclude Filters complements the entire conjunction. All original enabled table columns, values and original row order are retained; the output is `table.generic`. The predicate choice offers exact_equal, not_equal, less_than, less_equal, greater_than, greater_equal, between_inclusive, in_set, contains, like, is_finite and is_nonfinite. Use the actual source units; numerical operands must be finite real values. For text, contains and like require a nonempty pattern; like uses SQL-style % and _ wildcards. In-set takes a semicolon-separated list. Upper is used only by between_inclusive. Finite/nonfinite predicates take no operands. Inactive mode fields are ignored. **Append row lineage** defaults to yes, with prefix `subset_`; generated IDs must not collide. No interpolation, reordering, value conversion or source mutation. The output ID must be new; empty selections are rejected.

GUI acceptance: eight positive cases, all five modes and all twelve predicates; 8/4/141/50/95/29/45/200 exact rows with expected schema and lineage. Six negative cases rejected; previous Project Variables operation passed regression (145 rows). Statistical bindings become source-only lineage after row selection. No additional CORE patch. Tests used CSV and NaN; other storage backends, missing-value representations and implicit-axis cases are not claimed as validated. General Boolean groups and saved graphical selections are outside this implementation.


## Rename/Reorder (0.8.0)

Choose `rename_reorder` and a canonical primary table. In **Column changes**, each active row specifies the original **Source ID**, an optional **New ID**, and an optional **Display label**. Blank New ID/Display label means unchanged; blank rows are ignored. IDs are mapped simultaneously, not sequentially; final IDs must be unique. **Output order** is blank for the original column order or lists every final ID exactly once, separated by semicolons. At least one change or a complete explicit order is required. Set a new output Dataset ID. CORE publishes a `table.generic` Dataset, retaining all enabled table columns, values, units, row order and applicable schema metadata. Labels are not unit conversions. Source data remain unchanged. No projection, filtering or interpolation. MP010 remaps and reseals applicable statistical column bindings; historical provenance is retained.

GUI acceptance: five distinct successful recipes (rename/labels/reorder together, labels only, order only, simultaneous ID swap, statistical profile rename), exact 145-row/4-column and 200-row/40-column comparisons, preserved schema and labels, active statistical bindings remapped and resealed. Seven invalid requests correctly rejected; previous Subset Rows regression passed. The shorter UI labels were checked after restarting, and the final example produced the identical CSV. No new CORE patch required. Tests were CSV-based; not a comprehensive validation of disabled variables, HDF5, implicit axes or all coordinate relationships. Variable IDs/order are still text fields.


## Sort Rows (0.9.0)

Choose `sort_rows` and a canonical primary table. **Sort keys** lists distinct existing canonical Variable IDs in priority order, separated by semicolons. **Direction** is `ascending` or `descending` and applies to all keys. CORE sorts complete rows using the native stable ordering; equal keys retain source order. Numeric keys must be finite and non-null; text keys use exact lexical order. **Append row lineage** defaults to yes with prefix `sort_`, which must not collide with existing IDs. All original enabled table variables and values are retained; output is `table.generic` with a new Dataset ID. No filtering, interpolation, unit conversion or source mutation. The original source row ordinal is retained if lineage is enabled. Statistical bindings are kept as source-only history after reordering (MP010).

GUI acceptance: ascending numeric, descending two-key, lexical text, mixed text/numeric (each 145 rows), and statistical profile (200 rows, 46 columns including lineage); exact tuple ordering, schema and lineage checks. Six invalid requests rejected; Rename/Reorder regression passed. No additional CORE patch. Tested CSV with NaN outside the keys and rejection of NaN keys. Separate per-key directions, graphical selection, HDF5 and all edge-case dtypes are not claimed as validated.

 
## Reverse Rows (0.10.0)

Choose reverse_rows and a canonical primary table. Scope = all_rows reverses the complete row sequence. Scope = selected_members requires a Member identity Variable ID (default member_id) and a nonempty distinct semicolon-separated list of exact Member values; each member reverses within its original positions, leaving unrelated rows unchanged. Append row lineage defaults to yes with prefix reverse_. Output is table.generic with a new Dataset ID. CORE owns permutation and publication; no interpolation, sorting by value or source mutation. GUI acceptance: full reversal, two selected members and double reversal (145 rows each); exact tuple/lineage/schema checks, missing-member and destination-collision rejection. No new CORE patch. Tests used CSV and contiguous text-identified members; large datasets, HDF5, interleaved members and numeric identities not specifically validated.

 
## Reverse Range (0.11.0)

Choose reverse_range and a canonical primary table. Set the shared Reverse Rows / Range Scope to all_rows or selected_members. Populate the repeatable Ranges table with disjoint Start/Count pairs: Start is zero-based; Count is positive. For selected_members, the same ranges are relative to each selected member's row sequence and must fit every member. Adjacent ranges are valid; overlaps and out-of-bounds intervals are rejected by CORE. Completely blank rows are ignored, incomplete rows are rejected. Set a new output Dataset ID; optional row lineage uses the configured prefix. Output is table.generic, preserves complete tuples, and does not change the source. GUI acceptance: disjoint global and member-local ranges (145 rows, 18 columns each), adjacent ranges without new lineage (145 rows, 12 columns), three expected rejections without publication, and Reverse Rows regression (inactive range configuration ignored). No new CORE patch; tested CSV and contiguous text-identified members. Large-Dataset profiling remains a separate CORE task.

 
## Reverse Sequence (0.12.0)

Choose reverse_sequence. Use the shared Ranges / ordered steps table; each zero-based Start / positive Count pair is a sequential reversal of the current complete primary row order. Overlapping and repeated steps are allowed, and table order matters. Scope and member fields are ignored for this operation. Optional row lineage uses the configured prefix. Output is table.generic, preserves all complete tuples and never changes the source. CORE owns the permutation, bounds validation and publication. GUI acceptance: overlapping AB and BA recipes, inverse sequence, single step (145 rows each), two expected rejections without publication, and Reverse Range regression. No new CORE patch; tested CSV. Large-Dataset profiling remains a separate CORE task.

 
## Merge Columns (0.13.0)

Choose merge_columns and at least two canonical Dataset sources. In row_index mode, all source row counts must agree; the user must establish positional correspondence before merging. In exact_key mode, exactly two sources are required, with explicit original left/right Variable ID pairs, compatible key types/units, and complete equal unique key sets. The output follows left-source order. Select variables and optional output aliases in the repeatable column table. A source without selection rows contributes all enabled table columns. Output IDs must be unique. Existing selected row-lineage columns are retained; no additional row-lineage columns are generated by this operation. CORE records source fingerprints and variable mappings in canonical provenance. GUI acceptance: three-source positional merge (145 x 6), reordered two-source composite-key merge (145 x 9), five rejected requests covering four rejection conditions, and Reverse Sequence regression. No new CORE patch; tested CSV. No implicit interpolation, alignment, unit conversion or source mutation.

 
## Join by Key (0.14.0)

Choose join_by_key and exactly two canonical table sources. Reuse the Merge / Join selection, alias and original exact-key pair tables. The Merge-only mode is ignored. Join type is inner or left, and duplicate policy defaults to error; explicit all produces all matching pairs in left/right source order. Left join preserves unmatched left rows and emits numeric NaN and empty text for unmatched right cells. All right numeric columns become float64 in left mode, with CORE integer precision safeguards. Existing selected lineage columns and canonical provenance are retained; no automatic per-pair lineage. No implicit interpolation, fuzzy matching, unit conversion or source mutation. GUI acceptance: inner 15×8, left 145×8 (130 unmatched), inner/all 225×4, duplicate rejection and empty-result rejection, schema/provenance checks, unchanged sources and Merge regression. Tested CSV; no new CORE patch.

 
## Combine Selection (0.15.0)

Choose combine_selection. Use regions to define independent source roles, canonical X/Y IDs, inclusive numeric min;max bounds in source units, and keep/exclude for each region. Multiple regions may refer to one source; overlapping selections remain separate members. Saved_members accepts a saved multi-source Graph Selection (members) with selected/unselected. Variables all retains compatible complete tuples and requests per-member auxiliary preservation for heterogeneous bundles; trace retains X/Y. CORE chooses compatible tuple concatenation or a heterogeneous long curve bundle. The configured lineage prefix is used in compatible concatenation; bundles have native lineage. Presence flags distinguish heterogeneous auxiliary placeholders from actual member values. No alternate scientific engine, interpolation or source mutation. The saved resource is expanded into a canonical source recipe; the original resource ID remains in the report.

GUI acceptance: independent compatible regions 15×18, heterogeneous all 25×16 and trace 25×10, inverted bounds rejection. Real two-series Scientific Dataset Plot graphical X-range saved as sel_002 (seven rows each); selected 14×18 and unselected 16×18, verified against original bounds and source identities. Dataset Extract 1.3.0 produced byte-identical CSVs for both selection modes, with no modification to that module. Schema and source checks, Join by Key regression passed. Tests used CSV; graphical rectangle/point, saved trace, stale selections and large-data/HDF5 cases were not exhaustively tested. No new CORE patch.

 
## Convert Units (0.16.0)

Choose convert_units and a primary canonical table. In Unit changes enter a distinct original Variable ID and Target unit per active row. Assumed unit is permitted only for an undeclared numeric variable, and is required when the source has no unit. Assumed unit and target may be equal for an explicit unit declaration without rescaling. CORE Unit Registry supplies conversion definitions, formulas and scale factors; Dataset Transform owns materialization and provenance. All enabled table columns, IDs and row order are retained; output is table.generic. Nonidentity conversions use float64. Related uncertainty columns, labels and scientific metadata are not automatically converted. The adapter rejects nonidentity x/y changes or assumptions when corresponding x_unit/y_unit member columns are present; per-member normalization needs a coherent explicit operation. No alternative numerical engine. GUI acceptance: V→mV, mA→A, inverse round trip and dimensionless identity assumption (145 rows, 4 columns each); numerical/schema/provenance checks, five rejections without publication, unchanged sources, Combine Selection regression. Tested CSV; affine and variable-specific formulas, nonfinite/extreme values, HDF5 and performance not comprehensively tested. No new CORE patch.

 
## Calibrate Variables (0.17.0)

Choose calibrate_variables and a primary canonical table. Configure and review effective calibration in the existing Dataset coordinates editor. Enter distinct semicolon-separated original Variable IDs and the explicitly observed saved coordinate revision, then a new Dataset ID. CORE verifies the revision, materializes only those saved calibrations and atomically consumes the active calibration on the derived Dataset. Compatible unselected settings remain inherited; display units and view magnification are not materialized. Output is table.generic, complete tuples in source order. Identity keeps the original dtype. No alternative numerical engine or automatic uncertainty propagation. GUI acceptance: x nonidentity calibration plus int64 identity (145×4); source y unchanged bitwise as binary64, pending y calibration inherited; second calibration x identity/y nonidentity (145×4), pivot mapping verified. Four rejected requests, stale revision, missing/duplicate IDs, text variable; unchanged sources/settings, canonical receipts, Convert Units regression. Tested CSV; integer extremes, nonfinite/signed-zero cases, HDF5, concurrent edits and member-specific calibration not comprehensively tested. No new CORE patch.

 
## Transform XY (0.18.0)

Choose transform_xy, two distinct real numeric primary table Variable IDs, and six finite affine coefficients (a,b,c,d,tx,ty). X'=a*X+b*Y+tx and Y'=c*X+d*Y+ty use original working coordinates. Optional explicit working units are converted by CORE first; cross-axis mixing requires identical declared working units. No implicit calibration, interpolation or uncertainty propagation. The adapter rejects working-unit changes and cross-axis mixing for member-specific x/y unit columns. Output table.generic preserves source order, ancillary columns and selected IDs; transformed coordinates are float64. Optional six-column native row lineage uses xy_ by default. Previous transformed-axis coordinate settings are historical only. GUI acceptance: independent scale/reflection/translation 145×10, 90-degree rotation 15×11, affine with mA-to-A conversion 15×5, canonical transformation of calibrated source 145×4; full numeric/schema/provenance checks, four rejections, unchanged sources and Calibrate Variables regression. Tested finite CSV; nonfinite/missing coordinates, extreme numbers, HDF5 and performance not comprehensively tested. Polar output is separate. No new CORE patch.

 
## Complementary tools and development inventory (step 19; module remains 0.18.0)

The installed CORE reports 21 Dataset Transform operations. This release exposes the 18 validated operations above. Baseline correction, logarithmic variables and smoothing are already used by Curve Fitter; polar output is an existing Native2D-backed option used by Curve Workbench. They are not yet exposed by this module. Grouped Statistics, Dataset Expression, Worksheet and Temporal Sets remain separate workflows. Inventory verifies availability and code contracts, not scientific acceptance of additional operations. No module runtime or CORE modification.

 
## Baseline Correction (0.19.0)

Choose baseline_correct, one primary table and distinct float32/float64 X/Y Variable IDs. CORE Dataset Transform delegates constant (explicit/mean/median), linear, polynomial and AsLS estimation to Numeric. Method-specific options are read only for the selected method. Output table.generic preserves original rows/columns and appends baseline and corrected response (float64, Y unit), plus original zero-based uint64 ordinal. Explicit omit preserves nonfinite-pair positions as NaN in the generated columns; error rejects them. New output IDs must be distinct and unused. Canonical baseline receipt and active corrected-variable lineage are retained. The whole primary table is processed; select a subset explicitly first if needed. No baseline estimation uncertainty propagation. GUI acceptance: constant, linear, polynomial, converged AsLS, mean/omit, four atomic rejections, schema and provenance checks, source hashes and Transform XY regression. CSV fixtures; median/sample_index positive cases, HDF5, extreme values and performance not comprehensively tested. No CORE patch.

 
## Logarithmic Variables (0.20.0)

Choose log_variables and one primary table. Enter 1 to 16 explicit source/output/reference bindings. The CORE uses Numeric log_ratio for ln(value/reference), where reference is finite, strictly positive and in the original variable unit. Source variables must be float32/float64. All source rows and enabled columns are retained; each generated log is float64 with unit 1, plus the original zero-based uint64 ordinal. The whole request rejects nonpositive/nonfinite selected inputs; no omission or clipping. New IDs must be distinct and unused. Canonical logarithm receipt and inverse-eligibility lineage preserve original scientific identities across certified rename operations. GUI acceptance: 14×14 single and 200×43 dual bindings, six rejected requests, numerical inverse checks, rename lineage and Baseline regression. A first adapter guard was refined to admit extracted/homogeneous axes with declared common units; no CORE change. No new inverse-publication command, uncertainty propagation or statistical interpretation. CSV fixtures only; float32, mixed-member axes, extreme references, multiple chunks, maximum bindings, HDF5 and performance not comprehensively tested.

 
## Smooth Curve (0.21.0)

Choose smooth_curve, one primary Dataset via its namespace, and distinct float32/float64 X/Y Variable IDs. X must be strictly increasing and unique. CORE Dataset Transform delegates all smoothing to Numeric: moving_mean, moving_median, savitzky_golay (uniform X), local_polynomial, lowess and loess. An explicit positive odd window is a sample count; optional polynomial degree uses the method default when blank, and robust iterations apply only to LOWESS/LOESS. Output table.generic preserves original rows and enabled columns, and adds smoothed and residual float64 columns in the original Y unit and a zero-based uint64 ordinal. Omit preserves NaN positions but neighborhoods operate on retained samples and can cross gaps. Canonical smoothing receipt and both lineage bindings document correlated errors; no automatic uncertainty propagation. GUI acceptance: six methods, omit, six atomic rejections, rename retaining both receipts, and cross-namespace Logarithmic Variables regression. Tested CSV; no exhaustive HDF5, float32, extreme-window, gap-segmentation or performance validation. No CORE patch.

 
## Polar Coordinates (0.22.0)

Choose polar_coordinates: an adapter for the public project_variables operation with polar_output, not a new CORE operation. One primary canonical table; distinct float32/float64 axes with declared equal units or an explicitly requested compatible common working unit. Origin in that unit, theta-zero in degrees counterclockwise from +X, positive clockwise/counterclockwise direction and rad/deg output. Native2D owns the conversion and normalization; false angle-defined flag and zero angle placeholder at zero radius. Both retains Cartesian variables (converted if explicitly requested); polar removes only the two selected Cartesian columns. Three new distinct output IDs and optional six-column row lineage. Canonical provenance always retained. GUI acceptance: three 200-row fixtures, all four quadrants, exact undefined origin, unit conversion, frame/units, both/polar, smoothing ancestry, five atomic rejections, MP014 and Smooth Curve regression. MP014 corrects missing XY diagnostics before float conversion; no algorithm change. Tested CSV; no exhaustive multi-chunk, HDF5, extreme values, float32, both with unit conversion or polar-only smoothing ancestry validation.

 
## Resample Grid (0.23.0)

Choose resample_grid with one primary canonical numeric XY series. The adapter calls the existing public Numeric dataset_resample_uniform or dataset_resample operation; the numeric provider uses canonical Table Stream. Publication v2 creates a new two-column float64 table and grouped report with expected source revision, producer namespace, units, coordinate relationship and JSON recipe provenance. Uniform requires explicit start/stop/positive step; explicit requires increasing unique coordinates. Five native method choices (Octave cubic is a PCHIP alias), five extrapolation policies, error/omit for nonfinite pairs. Omit may bridge gaps. No original row ordinal, auxiliary data, independent-observation interpretation, automatic covariance or active source statistical binding transfer. Local capacity limits: 1,000,000 input/output rows; 4096 explicit points / 32768 characters. GUI acceptance: six HDF5 outputs, five interpolation choices, all five extrapolation policies, omit, seven rejections, revision guard preflight and Polar Coordinates regression. No new CORE operation or patch. No full performance, input HDF5 or extreme-grid validation.

 
## Align by Coordinate / Time (0.24.0; CORE MP018)

Choose align_by_coordinate, primary target and a distinct right source role, canonical left/right coordinates and right response. The public Scientific Analysis Definition canonical-source adapter uses Table Stream v3 and the existing alignment kernel in opt-in strict mode. Exact/nearest/linear, explicit tolerance and extrapolation policy, optional paired groups and explicit nonfinite policy. Right coordinate converts to left unit, elapsed time to seconds; require the same declared origin or explicitly confirm shared zero when both are absent. Absolute or unequal origins require prior normalization; origin retained in receipt, not materialized as a timestamp. Every left row is kept in order; output contains coordinate, one derived response, original typed zero-based target/right ordinals (-1 absent), status/reason and optional original group. No implicit auxiliary columns, covariance or independent observation inference. Guarded Publication v2 checks both source revisions and publishes the recipe/report and Dataset to the producer namespace. CORE MP018 adds the public adapter and opt-in dynamic source revision capture without changing legacy kernel behavior or Viewer code. Eight HDF5 GUI results from CSV inputs, six rejected configurations, strict/legacy targeted checks, stale-right revision preflight and Resample Grid regression. Current work limits: 1,000,000 rows per source and product <= 50,000,000, plus group enumeration guard. No benchmark or exhaustive input HDF5, float32, HMS, declared origin or absolute-time validation.

 
## Add Identifiers (0.25.0, native subset)

Choose add_identifiers and a single primary canonical table. The adapter exposes public project_variables with include_lineage and a configurable nonempty prefix. Preserve the source contract or request table.generic. CORE keeps original enabled table variables and row order, appends six native lineage columns, including source Dataset ID, canonical SHA-256 and exact signed int64 zero-based row ordinal. Existing IDs remain intact; generated ID collisions reject. No independent index algorithm, intermediate Dataset or CORE change. Six GUI results, including explicitly typed HDF5 input with exact int64/uint64 extrema and values beyond 2^53, checked for values/schema/lineage; two atomic rejections, repeated recipe byte-identical and alignment regression passed. The log receipt is retained; source statistical bindings are archived by CORE, not certified as active in the derived result. The isolated index mode introduced in 0.26.0 is described below. No blanket performance or storage acceptance.

### Add Identifiers: isolated index (0.26.0, MP022)

Select row_index, specify the new Variable ID and index base 0 or 1. The public CORE project_variables row_index option adds exactly one uint64 auxiliary column, unit 1, in original row order. Native lineage remains available unchanged. Three new GUI results (including repeat), two atomic GUI rejections, five public validation rejections, original typed data/schema, source integrity and byte-identical native lineage regression PASS. Source and index refer to the immediate table revision. No general large-Dataset, output-HDF5, disabled-column or uniform-coordinate validation.

## Lag / Lead Columns (0.27.0, MP023)

Select lag_lead, primary canonical table, source Variable, signed nonzero offset, scope and optional group ID, masked policy and three new output IDs. CORE appends shifted typed value, row-exists mask and immediate source ordinal (-1 absent). Positive offset uses earlier rows, negative later rows. Original order, no wrap. Mask false makes boundary placeholder invalid. Five GUI outputs, three atomic GUI rejections, ten public validation rejections, schema, typed source values, masks, ordinals and byte-identical Add Identifiers regression PASS. One binding per recipe; explicit grouping by exact integer, boolean or string key. No wrap, no implicit interpolation. Tested on small float64, uint64, int64 and string inputs; not a blanket acceptance of every dtype, grouping/storage combination, inherited-lineage scenario or performance.

## Missing Values (0.28.0, MP024)

Select one source variable and an explicit policy: nonfinite, nan_or_missing, infinite, empty_text or mask_false. Drop/keep use CORE subset_rows; flag/fill use project_variables with original rows, bool and original row ordinal. Explicit typed constant fill adds a derived auxiliary value, without overwriting originals. No implicit zero or interpolation. Six GUI outputs, four atomic GUI rejections, eleven public preflight rejections, original typed data/schema, source integrity, signed zero, nonfinite categories, explicit uint64 fill and byte-identical Lag/Lead regression PASS. One binding per recipe; no blanket validation of all dtype combinations, HDF5 output, large datasets or inherited scientific receipts.

## Duplicate Rows (0.29.0, MP025)

Select all_columns or selected_keys, first/last/error retention and explicit reject/equal/distinct missing policy. Exact typed tuple equality, no tolerance, original row order. The CORE retains the complete selected row, adds key multiplicity and original row ordinal. Five GUI outputs, three atomic GUI rejections, eleven public preflight rejections, exact typed composite keys, signed-zero equality, NaN and empty-text policies, source integrity and byte-identical Missing Values regression PASS. No blanket validation of all dtype combinations, HDF5 output, large datasets or inherited scientific receipts.

## Group Rows (0.30.0, MP026)

Select explicit composite key IDs, missing policy and original/grouped order. Exact typed comparison shared with Duplicate Rows. All rows retained, with zero-based first-occurrence group ID, group size and source ordinal. No aggregation. Four GUI outputs, two atomic GUI rejections, nine public preflight rejections, exact composite membership, stable group IDs across both output orders, group counts, all source tuples preserved, source integrity and byte-identical Duplicate Rows regression PASS. No blanket validation of all dtype combinations, HDF5 output, large datasets or inherited scientific receipts.

## Grouped Aggregation (0.31.0, MP027)

Exact multi-key groups through the same structural owner as Group Rows; one numeric value Variable with explicit linear unit. Numeric sum and mean, finite/total/excluded counts, flags and first-source ordinal, no inferential estimates. Existing Grouped Statistics remains available for single-key descriptive summaries and graphs. Four GUI outputs, two atomic GUI rejections, eleven public preflight rejections, exact composite membership, Numeric sum and mean, undefined empty groups, units, finite counts, and byte-identical Group Rows regression PASS. Initial bound: 1,000,000 rows and 256 groups, one explicitly unit-bearing value per recipe.

## Pivot Long to Wide (0.32.0, MP028)

Exact row/column key tuples, one value binding, first-appearance category IDs and explicit mapping. Missing keys and duplicate cells reject; absent cells reject or use typed placeholders, existence mask and immediate source ordinal. No aggregation. Four GUI outputs, two atomic GUI rejections, thirteen public preflight rejections, exact composite keys, typed values, category mapping, masks, source ordinals, integrity and byte-identical Grouped Aggregation regression PASS.

## Pivot Wide to Long (0.33.0, MP029)

Explicit homogeneous wide columns or restore direct CORE Pivot Long Wide receipt. Typed values and units, category mapping, row lineage, original ordinal order for restore. No implicit conversion. Five GUI outputs, two atomic GUI rejections, fourteen public preflight rejections, four typed projection round trips and byte-identical Pivot Long Wide regression PASS.

## Split by Intervals (0.34.0, MP030)

Coordinate intervals or existing native Temporal Set. Explicit boundary/overlap/nonfinite policies, original source ordinal and atomic multiple-output publication. Seven GUI requests, thirteen output Datasets, two GUI rejections, fourteen API rejections, actual rollback after injected second-part failure, and byte-identical Pivot Wide Long regression PASS.

## Transpose Matrix/Table (0.35.0, MP031)

Ordered finite homogeneous numeric columns, optional string row labels, ordinal IDs or exact label IDs. Numeric foundation tensor transpose and canonical publication; explicit row/column mapping, dtype and unit preservation. Four GUI outputs, two GUI rejections, seventeen public preflight rejections, double transpose of a non-square matrix, exact integer admission, labels and units, and byte-identical Split by Intervals regression PASS.

## Contextual Analysis form (MP032, step 21.01)

Six operation categories, contextual fields and source-aware native Variable pickers. Saved configuration IDs are unchanged. GUI step 21.01 PASS: 34 operations, 2–16 visible configuration rows, conditional modes, preserved inactive settings, source-aware ordered pickers, native Temporal Set selector, trace cleanup and rebuild. Project Variables GUI publication PASS for numerical equality, order and provenance; signed-zero normalization in ordinary projection accepted and documented (case 269); no bitwise preservation guarantee for signed zero. Non-destructive result preview not yet implemented. Full acceptance remains open. Non-destructive result preview remains separate.

## Result preview (step 21.02, MP034)

Shared recipe and numerical preparation; nonpublishing, bounded logical result view with per-part dimensions, typed schema, sample cells and recipe. Targeted GUI preview acceptance PASS: common Transform plan/view, two split views, exact 64-bit values, Numeric resampling, canonical alignment, two rejected requests, unchanged catalog/runtime/report/sources, and subsequent ordinary Project Variables publication. All operations share the existing recipe or numerical preparation; full per-operation preview regression remains open at step 22.

## Interface refinements (step 21.03, MP035)

Responsive repeatable tables, searchable Variable picker, field help and concise preview diagnostics. Targeted GUI acceptance PASS at 1024x768 and 1600x1000 with a width round-trip; responsive rows, Variable search, order/Cancel, tooltips, concise preview errors and read-only preview. All 34 operations reconfigured in the real current GUI; six alternative modes. Illustrated manual 230 figures (42 current operation views and six current interaction views added). Historical result evidence retained. Full numerical and per-operation preview acceptance remains open at step 22.
