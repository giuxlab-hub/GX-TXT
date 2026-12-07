# Dataset Transform API v1 and Manifest v1

TASK210 source proposal: the admitted Viewer baseline form delegates one explicit
Create to existing `datasetTransformExecuteResponsive`, reads actual
`datasetTransformProvenance`, and binds the committed canonical Dataset through
Plot v4. Only the form's captured execution may be cancelled. A subsequent UI or
Plot failure does not erase a successful canonical commit. This adds no Script
responsive grant or new numerical backend. See the
[form contract and pending validation](../development/task210/ic_baseline_form/README.md);
central adoption and real GUI/scientific acceptance remain pending.

`concat_rows` also accepts an owned `native_geometry` source: `xy_resource`
(`native2d.float64_xy_le_v1`), `x_variable`/`y_variable` descriptors, optional
`row_resource` (uint64 source-row ordinals; maximum uint64 means no source row),
and optional byte `gap_resource`. Caller filesystem paths are forbidden. CORE
validates ownership/hash/shape/lifetime, stages bounded resource chunks and uses
its existing disk-backed complete-tuple worker and Dataset publication APIs.

A geometry source bound to a real Dataset retrieves the complete immutable
source tuple for each row ordinal and replaces only XY with accepted geometry
coordinates. Unbound Native samples inherit the compatible Dataset schema when
mixed, without inventing a source Dataset ID. Mixed XY requires explicit
float64/equal units; incompatible complete schemas reject. Generated
`<lineage_prefix>auxiliary_valid` marks whether non-XY source values exist.
When0, zero/empty placeholders are explicitly absent values, never scientific
observations. Integer dtype/precision and text descriptors remain intact.
`<lineage_prefix>break_before` retains gaps/member boundaries, including reversed
direction. Geometry remains local until explicit publication; no technical
temporary Dataset is registered.

Owner: CORE. API ID `DATASET_TRANSFORM_API_v1`, provider `dataset_transform`.
Tcl commands are available after framework initialization; Python and
Octave/MATLAB use the same Script Bridge registration and scientific authority.
Callers supply Dataset/Variable IDs and dictionaries, never canonical file paths.

The common request, `DATASET_TRANSFORM_MANIFEST_v1`, is:

```json
{
  "api_version": 1,
  "operation": "project_variables",
  "sources": [{"dataset_id": "measurements", "variable_ids": ["x", "signal"]}],
  "output": {"dataset_id": "projected_measurements", "contract": "auto", "storage": "auto"},
  "options": {},
  "schema_policy": {},
  "metadata_policy": "inherit_single_source"
}
```

Output IDs are exact validated public IDs; collisions reject create-only
publication. Views may omit the output ID. An explicit `display_name` is separate
from the ID. `storage` accepts auto/csv/hdf5; auto uses the shared size-aware
publication policy. There is no caller-controlled destination path or overwrite.
`schema_policy` supports `dtype_policy=strict`, `unit_policy=explicit` defaults.

Sources may specify ordered `variable_ids`, `member_id`, `variable_map` mapping
source to output IDs, `start/count`, zero-based `rows` with `row_operation=keep`
or `exclude`, safe `row_filters`, explicit `convert_units`, or a compatible
Dataset `selection_id`. `selection_filters` carry a canonical interval/rectangle
separately from ordinary series filters; `selection_operation=exclude` complements
only that selection predicate. Curve sources specify `x_variable_id/y_variable_id`.
Family sources also specify `family_coordinates`. Source/member order is the
request order; ordinary row order is source order. Interpolation is never implicit.

For `project_variables` and `rename_reorder`, coordinate relationships retain
only referenced Variables selected into the output, remapped through the existing
`options.rename` or per-source `variable_map`. Excluded coordinate references are
omitted; no unrequested coordinate column is added and an alias cannot make a
different source Variable impersonate an excluded coordinate. Reordering and
display labels do not change ID-based relationships. The existing provenance
`transform.effective.effective_options.coordinate_reference_policy` records this
preserve/remap/omit policy. Other transform materialization policies are unchanged.

**Signed-zero representation in ordinary projection (project_variables).**
An IEEE 754 negative zero (-0.0) may be materialized as positive zero (+0.0)
in the derived Dataset. Both compare numerically equal and have the same ordinary
graphical representation. Numerical equality does not imply bitwise preservation.
The sign of zero can matter in subsequent sign-sensitive computations, such as
reciprocal or atan2. Where it matters, use the unchanged source or a transform
with an explicit preservation guarantee. This documented behavior concerns
ordinary projection only; it does not change the policies of other operations.
See documentation case 269, accepted behavior; no corrective code patch.

Per-source `assume_units` maps undeclared numeric Variable IDs to explicitly
chosen input units. It cannot override a known unit or hide variable-specific
calibration. Combine it with `convert_units` to normalize otherwise undeclared
coordinates without editing the source Dataset schema. The effective report
contains `unit_assumptions` with source/member/variable identity, the assumed
unit, empty original unit and `source_schema_mutated=false`. Both Script Bridge
languages return these descriptors as typed nested records. Assumptions and
conversion definitions persist in the normal Transform provenance.

Per-source `order_variable_ids` explicitly sorts complete tuples by the supplied
keys, with stable original-row ties. Per-source boolean `reverse` reverses the
resulting complete order, including equal-key tie order. This composes ordering
and intended direction during concatenation/publication without GUI-side tuple
sorting or an intermediate Dataset. Numeric keys must be finite/non-null; uint64
keys retain exact integer precision. Ordered preprocessing with `reverse_range`
is rejected; express that as separate explicit transformations. Provenance stores
both per-source preprocessing choices.

| Operation | Options and semantics |
| --- | --- |
| project_variables | Optional row_index as documented below; ordered source or `options.variable_ids`; `rename` and `display_labels` dictionaries; preserve complete selected numerical values and schema semantics; ordinary projection may normalize signed zero as documented above. |
| subset_rows | Source start/count, explicit rows keep/exclude, Selection bounds or safe predicates. Filters use `filter_variable_id`, `predicate` and value/lower/upper/values; numeric inequalities, exact text matching, contains, finite/nonfinite and in-set are supported. |
| combine_selection | Shared Graph Selection/Extract operation. Compatible schemas use complete-row concat plus member/Dataset/SHA/source-row lineage; heterogeneous schemas use a long curve bundle. Compatibility conflicts and effective operation are recorded. |
| concat_rows | Ordered sources; ordered IDs, dtype, units, semantic roles, value kinds and dimensions must agree. Contracts must agree unless output explicitly requests `table.generic`. Conversion requires an explicit source `convert_units` map. |
| merge_columns | `mode=row_index` requires equal row counts; Variable ID collisions require explicit maps. `mode=exact_key` uses paired `keys` and requires complete equal unique key sets. |
| join_by_key | `keys` is a list of left/right source Variable ID pairs. `join=inner` or `left`; `duplicate_policy=error` by default, or explicit `all`. No fuzzy matching. Missing right-side numeric values use NaN, text uses empty string. Integer values requiring more than exact float64 precision reject left-join NaN promotion. |
| rename_reorder | `rename`, `display_labels`, and `reorder` (every output ID exactly once). Creates a derived Dataset; source schema is unchanged. |
| curve_bundle | `representation=wide` uses one X and one Y per member; equal point count, units and X values are required, with optional explicit nonnegative `x_tolerance`. `long/family` retains unequal grids/counts and explicit member, source Dataset/hash, source-row ordinal, source variable IDs and per-member units. |
| build_family | Long curve family with one or two explicit `family_axes`; source `family_coordinates`, optional `family_units`, ordered members. Duplicate combinations and incomplete rectangular 2-D coordinate grids reject planning. |
| extract_family_member | `member_variable_id` defaults to member_id; explicit `members`. Projection may omit the member variable. Produces an ordinary derived Dataset. |
| split_family | Explicit `output.member_outputs` maps every selected member to its requested Dataset ID. All member publications form one logical transaction; a failure rolls back newly created members and emits no catalog event. |
| convert_units | Explicit `target_units` or per-source `convert_units`. Uses public Unit Registry conversion plans, persisting the source/target definitions and applied formula/scale, including variable-specific canonical calibration. |
| calibrate_variables | One complete canonical table source; explicit `calibration_variable_ids` and `expected_coordinate_revision`. Freezes verified Dataset Metadata settings and materializes `output_origin + factor * (canonical - input_origin)` only for the selected Variables. No implicit unit conversion or row selection. Nonidentity calibrated columns become float64; exact identity keeps dtype. |
| transform_xy | Explicit X/Y output IDs and six finite `matrix` entries `{a b c d tx ty}`; computes `(a*x+b*y+tx,c*x+d*y+ty)`. Mixing coordinates requires equal units or explicit conversion. Ancillary tuple values remain intact. |
| reverse_rows / reverse_range | Complete tuples reverse together. Ranges are zero-based `{start count}` pairs, disjoint and bounded. `source_member_ids` or `member_id` scopes input sources. `members` with `member_variable_id` reverses only selected family members, preserving unrelated member positions/order. |
| reverse_sequence | A single source's ordered `steps={{start count} ...}` each reverse a span of the current complete tuple order. Later steps may overlap earlier steps because they are sequential transformations. Bounds are validated for the entire private recipe; source preprocessing order/reverse is applied first. A disk-backed integer permutation preserves all columns and original row lineage. It creates no Dataset unless explicitly materialized. |
| sort_rows | One source, explicit ordered `order_variable_ids`, optional boolean `descending`. Sorts complete selected tuples in a disk-backed index. Equal keys preserve original source order; text uses exact lexical ordering and uint64 keys retain integer precision. Numeric keys must be finite/non-null. Optional lineage maps every sorted tuple to its original source row. |

Metadata policy is `inherit_single_source`, explicit `inherit_primary`,
`merge_common`, or `explicit` (`options.metadata`). Conflicting multi-source
values are omitted and recorded as conflicts; source notes are not concatenated.
The additive `options.metadata_overrides` dictionary applies explicit publication
annotations after any inheritance policy. Unspecified inherited fields remain;
the new values win on named user-metadata keys. Reserved framework metadata and
`transform.*` provenance overrides are rejected during planning. This does not
change the legacy meaning of `options.metadata`, which is used only by `explicit`.
Overrides are published in the same atomic Dataset transaction, in both Script
languages and the responsive GUI path. Workbench uses this extension to preserve
source metadata while publishing its own coordinate/sketch provenance.
The persisted `transform.manifest` is the validated request and
`transform.effective` records output schema/mapping, exact source IDs and SHA-256,
conversions, member information, actual contract/provider/output ID, ordering and
bounded-read diagnostics. Producer/version and timestamp are also persisted.

### Inherited statistical column bindings

A structural transform does not recompute the statistical interpretation of its sources. Inherited `gxtxt.statistical_result.column_binding.v1` receipts are kept in `transform.statistical_binding_lineage` as source-only provenance (source Dataset ID, payload SHA-256, metadata key, record name, original binding and applicability). Subsequent transforms retain this lineage. Only a single canonical-source `project_variables` or `rename_reorder` with unchanged row order/span, no value transformation, and a complete unique mapping of all bound columns with compatible shapes, types and units may rebind the active result. The original source seal is verified; the publication authority validates and seals the output binding. Otherwise the historical receipt is not exposed as an active output binding. Other inherited metadata policies are unchanged; explicitly supplied new statistical metadata is still subject to normal publication validation. This is a conservative policy, not uncertainty propagation for numerical or multi-source transforms.

### Persistent coordinate settings (dev097)

Plans also snapshot the existing Dataset coordinate context; edits to it invalidate
prepared plans. `calibrate_variables` records exact consumed coefficients/revision
in the public `calibrations` report, preserves complete tuple order and unselected
columns, and creates a new Dataset. A selected integer that cannot be represented
exactly in binary64 rejects nonidentity calibration. Floating overflow rejects;
NaN/infinity and signed zero in untouched floating columns remain representable.
Missing numerical cells retain Transform's existing NaN output convention.

Publication and coordinate adoption share one Dataset Authority transaction.
Selected Variables' active calibration resets to identity; their view pivot is
mapped to the new calibrated coordinates. Unconsumed Variable settings persist.
The original payload and its settings are unchanged.

Structural transforms use the existing source-to-output Variable mapping to
inherit compatible settings. Affine unit conversion transforms physical pivots
and calibration origins through Unit Registry. Conflicting contributors, stale
source settings, nonlinear unit-frame conversions, or changed geometry do not
silently inherit a calibration: `transform.coordinate_inheritance` records the
reason, and `transform.source_coordinate_contexts` retains the original context
and payload SHA. This lineage is separate from the derived Dataset's active
context. Ordinary Dataset IDs and canonical Variable identities are unchanged
unless the caller explicitly requests the existing rename/mapping operation.

Tcl services:

```tcl
datasetTransformOperations
datasetTransformDescribeOperation operation
datasetTransformValidate session manifest
datasetTransformPlan session manifest
datasetTransformReleasePlan plan_id
datasetTransformOpenView session manifest_or_plan ?split_member?
datasetTransformOpenViewStream view ?variable_ids? ?chunk_rows? ?options?
datasetTransformCloseView view
datasetTransformExecute session manifest_or_plan
datasetTransformPlanResponsive session manifest ?options?
datasetTransformExecuteResponsive session manifest_or_plan ?options?
datasetTransformCancel job_id
datasetTransformResponsiveApiInfo
datasetTransformProvenance session dataset_id
```

Planning validates actual data-dependent constraints and caches a private
disk-backed index and transformed row stream. It writes no Session Dataset or
Registry entry. Public results expose no scratch/provider file paths. Input reads
are bounded at 65536 rows, using public typed binary transport where available;
effective diagnostics record actual chunk size/count and binary columns. SQLite
cache is 4 MiB and disk-backed ordering avoids a
whole-Dataset Tcl list. Release an explicit plan when finished. A view opened
directly from a manifest owns and releases its plan; an explicit plan remains
caller-owned. `close_view` closes its streams. Script execution cleanup releases
all owned views/plans. Source payload SHA, schema and metadata are checked before
opening streams/materializing; stale plans reject use.

View streams use ordinary Table Stream v3 `metadata/next/diagnostics/close`.
Chunk rows are 1..65536; start/count select a bounded logical output range. Views
are read-only, process/Session-scoped logical tokens, never hidden Datasets.
Materialization publishes payload, schema and metadata through Publication v2.

For interactive single-output workflows, `datasetTransformExecuteResponsive`
uses the same validated manifest, exact disk-backed plan and canonical parent
publication authority. Planning runs as an owned process through public CORE
Parallel Execution. Materialization yields between complete bounded chunks;
default `chunk_rows` is 8192, configurable from 1..65536. It retains the complete
input and never publishes display-reduced data.

`datasetTransformPlanResponsive session manifest ?options?` uses this same
cooperative planning owner and returns a normal ready `plan_id` without publishing.
The caller must release it with `datasetTransformReleasePlan` after use. Pass the
returned plan to `datasetTransformExecuteResponsive` to materialize without starting
another planning worker; Session, source fingerprints and geometry-owner revisions
are checked again. Plan before entering a Publication v2 batch transaction, then
materialize its validated plans inside the existing atomic batch. A worker which
reads canonical sources must not be started while the parent holds that authority's
exclusive transaction lock. This additive operation does not change batch atomicity,
source authority or existing synchronous/execute signatures.

Options are `progress_command`, `cancel_command`, and `chunk_rows`.
`progress_command` receives a dictionary with `api_id`, `api_version`, opaque
`job_id`, `stage`, `current`, `total`, and `cancellable`. Stages are `planning`,
`planned`, `materializing`, and `precommit`; planning has an indeterminate total
and reports periodically while its worker runs. `cancel_command` is a command
prefix returning a boolean. Alternatively, pass the active receipt's `job_id`
to `datasetTransformCancel`. Cancellation reaps an owned planning process or
aborts a staged publication, returning error code `{GX DATASET_TRANSFORM
CANCELLED}`. No failed/cancelled Dataset or catalog revision is committed.
Progress/cancel callback errors are propagated explicitly and staged resources
are closed. Session lifetime is checked across every event boundary, including
A→B→A; source fingerprints are verified after the final boundary before commit.
Canonical commit does not yield and cannot be cancelled after registry writes.

Only one responsive Transform may run at a time in the current CORE interpreter.
Existing synchronous APIs and Script Bridge operations retain their behavior.
Responsive `split_family` is explicitly unsupported; use the existing atomic
bundle API. This limitation is reported by `datasetTransformResponsiveApiInfo`.

Script operations have the same snake-case names. `open_view_stream` takes
`view, variable_ids, chunk_rows, options`; then use `TABLE_STREAM_API_v3` to read.
`execute` returns the exact ID, count, contract, provider and digest, or explicit
`dataset_ids/datasets` for a split. Tokens are scoped to the current execution.

Long families record complete `member_descriptors`: source X/Y schema, labels,
units, value kinds, IDs and row count. A single-member extraction restores that
member's axis descriptors even when the original family has heterogeneous units.

`examples/scripts/dataset_transform_examples.py` and `.m` are runnable Script
Workspace examples for projection, compatible concatenation, long curve-family
publication and ordinary member extraction. Their headers specify the source
Dataset/Variable IDs to configure. Each example plans, publishes one explicit
create-only ID and releases its plan; both languages have been executed against
the same disposable CSV/HDF5 Session.

Standard Octave modules may use `gxtxt_dataset_transform_execute(config_path,
manifest)`, the public CORE JSON transport. CORE owns bootstrap, canonical reads,
scientific validation and transactional publication. The helper uses the normal
runtime's Session/owner; request/result paths are transport scratch files, never
physical Dataset destinations. An optional `selection_id` with
`selection_operation=keep|exclude` resolves a saved Selection before execution;
`selection_trace=true` projects each member's explicit X/Y bindings. Consumers
must not implement their own multi-source row join or Dataset writer.


## TASK-9 dev-052 final behavior

`concat_rows`, `curve_bundle` and `build_family` accept an optional `native_geometry` source containing CORE-owned `xy_resource`, optional `row_resource`/`gap_resource`, and scientific `x_variable`/`y_variable` descriptors. The public manifest contains resource receipts, never worker filesystem paths. CORE validates owner generation/revision and stages bounded binary chunks; Native XY must have finite float64 coordinates and explicit compatible length units. Real Dataset source-row lineage recovers complete original tuples with exact integer/string types. Unbound Native auxiliaries use an explicit `<lineage_prefix>auxiliary_valid` mask; zero/empty placeholders with mask0 are absent readings. `<lineage_prefix>break_before` preserves scientific gaps and reversal moves the flag with the same edge.

`preserve_auxiliary=1` requests complete per-member tuples in long/family or wide bundles. Long output adds member-prefixed original auxiliary schemas and `member_present_<id>` masks. Wide output adds independent Y, member auxiliary fields and source-row ordinals; exact shared X/count is required, with only explicitly requested X tolerance and no interpolation. Legacy bundle defaults retain their prior XY projection. `variable_mapping`, member descriptors and effective policies preserve provenance.

`polar_output` contains `representation=polar|both`, Native `frame`, explicit X/Y IDs and optional theta/radius/angle-defined IDs. Conversion is a bounded public Native bulk operation. Output declares deg/rad angle units, working-unit radius, frame/orientation, positive-full-turn normalization and explicit undefined-origin mask. Cartesian-only leaves input coordinates unchanged. Original Dataset payload/schema are immutable. Plans reject changed resource owners before commit; responsive progress/cancel boundaries preserve atomic publication.

## dev095 missing-cell read-only filters

The existing typed-tuple adapter recognizes canonical missing numeric cells from
Tcl value transport as null. Read-only subset/family views retain the row and
lineage when a different field matches; finite/nonfinite predicates recognize
absence, and explicit conversion preserves it. Numeric nulls use the existing
view transport's NaN representation. Canonical source cells/dtypes are unchanged.
# Baseline correction (additive dev097 operation)

`baseline_correct` takes one canonical Dataset source, optional explicit row
selection/filters, and options `x_variable_id`, `y_variable_id`, `baseline_options`.
It delegates estimation to public NUMERIC_API_v1. Supported methods are `asls`
(default), `constant`, `linear` and `polynomial`; full estimator settings follow
Numeric. Axes must be float32/float64 with distinct stable IDs. No implicit
integer-to-floating conversion, sorting, unit conversion or combined geometry
operation is performed. Maximum selected rows: 2,000,000. Nonconverged AsLS rejects
publication; the low-level Numeric API retains its inspectable failure receipt.

The create-only output retains all selected source columns and appends float64
`baseline`, `corrected_y` in source Y units, plus uint64
`baseline_source_row_ordinal` (zero-based). Override their IDs using
`baseline_variable_id`, `corrected_variable_id`, `row_variable_id`; collisions
reject. With `nonfinite=omit`, original positions remain, while baseline/corrected
values at excluded pairs are NaN. Original data and fitted models remain separate.

`effective.baseline_receipt` freezes source SHA/IDs, settings, convergence and
the unpropagated-baseline-uncertainty policy. `provenance.baseline_lineage` maps
current corrected Variable aliases to immutable correction receipts through later
projections, renames, unit changes and row transforms. Removed Variables lose their
active binding; historical scientific IDs in the receipt are never relabelled.
Both Script languages use the existing `execute`, `plan` and `provenance` operations.
The Fitter uses the existing responsive execution/cancellation service.

## Explicit dimensionless logarithmic columns (dev097)

Operation `log_variables` accepts one canonical Dataset and 1..16 `options.logarithms`
bindings, each with exactly `source_variable_id`, new `output_variable_id`, and a
finite positive `reference` in the source Variable's units. Selected columns must
be float32/float64. Source row selections/filters are supported; simultaneous unit
conversion, renaming or numerical transforms require a subsequent explicit step.
Nonfinite or nonpositive selected values reject atomically without silent omission.

The create-only Dataset retains every selected original column and appends each
log column with unit `1`, followed by uint64 `log_source_row_ordinal` (override with
`row_variable_id`). Original zero-based Dataset row identities and auxiliary exact
integers/signed zero/nonfinite values remain intact. Bounded 65,536-row typed chunks
call the registered Numeric `log_ratio`; CORE does not calculate logarithms.

`effective.logarithm_receipt` records the chunk limit, row identity and individual
`gxtxt.log_variable_transform.v1` receipts with reference, units, original IDs and
source SHA. `logarithm_lineage` binds current column aliases to immutable receipts.
Rename/projection and certified row-only transforms retain inverse eligibility.
Numerical calibration/conversion of a log column, or uncertified multi-source or
geometry operations, preserve ancestry with `inverse_eligible=false` and a reason.
Removed Variables lose their active binding; historical scientific identities are
never renamed. Both Script languages expose structured receipts through existing
`execute`/`plan`/`provenance`, including numeric references and boolean eligibility.

## Smoothing into a separate Dataset

`smooth_curve` takes one canonical source, explicit `x_variable_id` and
`y_variable_id`, and `smoothing_options` containing the public Numeric `method`,
`window`, `degree`, optional LOWESS `robust_iterations`, and explicit
`nonfinite=error|omit`. It preserves every selected original column and row and
adds `smoothed_y`, `smoothing_residual` and uint64
`smoothing_source_row_ordinal`. Override generated names with
`smoothed_variable_id`, `residual_variable_id` and `row_variable_id`.
Original Dataset ordinals are zero based. Omitted pairs remain explicit NaN gaps
in the added response columns. Publication is create-only; generated IDs must
be distinct from each other and from the source columns.

Numeric owns the computation through the same public `smooth` implementation.
Axes must be float32/float64, increasing and distinct; convert other coordinate
types explicitly. A source has at most one million selected rows; LOWESS has its
additional public work bound. This operation uses Dataset row filters/selections,
not a Fitter graphical rectangle. Cancellation uses the existing responsive
transform and atomic publication lifecycle.

The `gxtxt.smoothing_transform.v1` receipt captures exact source SHA, original
variable identities, requested and effective settings, selected/smoothed/omitted
counts and the policy
`smoothing_induces_correlated_errors_no_parameter_inference`.
`transform.smoothing_lineage` binds those immutable receipts to current output
variable IDs. Both smoothed and removed-component columns inherit dependency.
Renames, projections, log columns, baseline correction, subsequent smoothing,
affine mixing and polar-only output preserve the actual dependency chain;
affine ancestry follows nonzero coefficients. Original scientific identities
inside receipts remain unchanged when an output alias changes.

Both Script languages use `gxtxt_api_call('DATASET_TRANSFORM_API_v1','execute',...)`
and public `provenance`. Returned settings/counts have numeric types and lineage
has structured bindings. Subsequent consumers must carry smoothing ancestry into
CORE statistical interpretation before presenting independent-error inference.

### Optional isolated row index (MP022)

For a complete single canonical table, use `project_variables` with
`options.row_index = {variable_id: "row_number", base: 0}` (or base 1).
The source may contain only dataset_id and optional member_id. No projection,
filter, sort, conversion, native lineage or other transform options are combined;
metadata and metadata_overrides remain permitted. The new ID must be valid and
not collide with an output Variable. The CORE appends one auxiliary uint64
dimensionless column (unit 1), derived from the exact original row ordinal plus
the requested base. Enabled rank-one Variables, their relative order and existing
IDs are preserved; the source is unchanged. The manifest and effective recipe
retain the explicit ID and base. An index is relative to the immediate source
revision, not a universal sample identity. Existing include_lineage recipes
retain their original six-column, zero-based semantics. No independent statistical
result or active statistical binding is asserted by adding the index.

### Optional Lag / Lead column (MP023)

Use project_variables with options.lag_lead, as an exclusive complete-table
operation (one canonical Dataset, optional source member_id, metadata options
only). The dictionary must contain source_variable_id, nonzero signed integer
offset (abs <= 2147483647), scope (global or by_group), group_variable_id
(empty for global), boundary_policy=masked, output_variable_id,
valid_variable_id, source_row_variable_id. All three output IDs are distinct
and new. Positive offset k takes the value k positions before the target row;
negative offset takes the value |k| positions after it. The order is original
canonical row order, not a coordinate sort or time delay. Grouped mode uses
exact nonmissing string, boolean or integer group keys and the original
subsequence within each key, including interleaved members. It never wraps or
crosses groups. Floating group keys are not supported. Source data/schema and
relative order are preserved within enabled rank-one Variables. One binding per
recipe; successive recipes can add multiple shifts.

Three appended auxiliary Variables: shifted value retains its source dtype,
unit and value representation but is not a new coordinate; boolean validity
indicates whether a shifted source row exists, NOT whether its value is
finite; signed int64 source ordinal (unit 1) refers to the immediate source,
zero-based, with -1 at the boundary. Boundary values: NaN for float,
empty for string, zero for integer/boolean; these placeholders are invalid
where validity=false and must never be treated as measurements. An existing
NaN or empty string at a matched row is unchanged (validity=true). No
interpolation, implicit imputation, unit conversion, sorting or wrap. The
manifest/effective recipe records policy, grouping, offset and count of matches.
Statistical bindings are not recomputed; inherited smoothing/baseline ancestry
is propagated to shifted values, and shifted log lineage is not inverse-eligible.

### Optional Missing Values operation (MP024)

The existing safe row predicate authority handles nonfinite and exact
equality; MP024 adds is_nan_or_missing and is_infinite predicates. The
complete-table adapter uses options.missing_values with eight fields:
action, policy, source_variable_id, mask_variable_id, replacement,
output_variable_id, flag_variable_id, source_row_variable_id. One canonical
source (dataset_id and optional member_id), no other transform options apart
from metadata/metadata_overrides. All generated IDs must be new and distinct.

Actions: drop_missing and keep_missing use subset_rows, table.generic
output, retain original row order and append the original zero-based uint64
row ordinal (unit 1). Empty results are rejected under the existing
nonempty transform contract. flag and fill_constant use project_variables,
keep every row, append a bool matching the selected policy and original
ordinal. fill_constant also appends a typed auxiliary copy with substitution
ONLY at matching rows; originals remain unchanged. Preserve source dtype,
unit and value representation; no coordinate identity is assigned to the
new value. Replacement is explicit, finite decimal for floats (float32
rounded to representable value; overflow rejected), exact in-range decimal
integer, 0/1 for bool, nonempty string for text. No automatic replacement,
no default zero. No unit conversion. No replacement is accepted for other
actions. Unused IDs must be empty.

Policies: nonfinite (NaN/blank/+Inf/-Inf), nan_or_missing (NaN/blank only),
infinite (+Inf/-Inf only), all for float32/64; empty_text (exact empty
string, not whitespace); mask_false (a separate explicit complete bool
Variable equals false). Canonical numeric blanks and NaN are not
distinguished. Integer/boolean types have no native NaN; an explicit mask
can identify invalid placeholders, never infer missingness from zero.
mask_false does not additionally test the value's finiteness. Counts,
source digest, original ordinal and declared/effective replacement are
in provenance. Derived substitutions are not new observations or inverse
log ratios; inherited smoothing/baseline history is retained. The module
must not bypass the CORE to filter or replace rows.

### Optional Duplicate Rows operation (MP025)

Use subset_rows with output contract table.generic and options.duplicate_rows,
a dictionary with six fields: key_mode (all_columns or selected_keys),
key_variable_ids (empty for all_columns; otherwise ordered unique nonempty
Variable IDs), retention (first, last or error), missing_policy (reject,
equal or distinct), count_variable_id and source_row_variable_id. Exactly
one complete canonical Dataset; no filters, slices, joins or other
transform options except metadata/metadata_overrides.

Keys are exact typed tuples of enabled rank-one columns. all_columns uses
all enabled tabular variables, including existing auxiliary/lineage
columns. selected_keys may identify equal keys despite different payloads.
Integers, including uint64, remain exact; strings use exact Unicode
contents (no trimming, normalization or case folding). Float equality is
numeric in the stored representation, +0 and -0 equal, +Inf and -Inf
separate. NaN/numeric blank and empty string are missing keys:
reject aborts on any such key, equal matches the missing marker component
by component, distinct makes each row with any missing key unique.
Whitespace-only strings are not empty. No tolerance, unit conversion,
digest key, or implicit mask/sentinel interpretation. Native integer and
boolean columns cannot encode NaN; an unrepresentable source value cannot
be repaired by deduplication.

first/last keep the complete corresponding original tuple, in ascending
retained original row ordinal (last is not order of first appearance).
error rejects any repeated key, otherwise keeps all rows. Two new auxiliary
uint64 Variables (unit 1) record class size including the retained row and
the retained immediate source row ordinal (base zero). Names must be new
and distinct. No averaging, aggregation of measurements, or inferred
statistical independence; source revision and recipe are recorded. The
CORE uses a disk-backed lossless BLOB tuple index, not a join with a second
Dataset. Effective options record keys, groups, repeated groups, removed
rows and order/missing semantics. Source values are unchanged.

### Optional Group Rows operation (MP026)

Use project_variables with output contract table.generic and options.group_rows:
key_variable_ids (ordered unique nonempty list of enabled rank-one Variable
IDs), missing_policy (reject, equal, distinct), order (original or grouped),
group_variable_id, count_variable_id and source_row_variable_id. Exactly one
complete canonical Dataset, no other transformation options except
metadata/metadata_overrides. All three output Variable IDs are new and distinct.

Shares the exact typed tuple comparator with Duplicate Rows. Integers remain
exact; strings compare literally, signed zeros compare equal, infinities compare
by sign. NaN/numeric blank and empty text follow the explicit missing policy:
reject fails on missing keys; equal matches each missing component; distinct
makes every row with any missing key its own group. All source rows and enabled
rank-one columns are retained, including the original value and sign of zero.
No tolerance, key hash, sorting by key value, aggregation or inferred statistical
independence. Groups are assigned contiguous zero-based IDs by first appearance
in the immediate source. original preserves source order; grouped forms
contiguous partitions in ascending group ID, stable within each group. Both
orders give identical membership and counts. Three auxiliary uint64 columns
(unit 1) record group ID, group size including the current row, and original
source row ordinal (base zero). IDs are scoped to this source revision and recipe;
they are not global identifiers. Group sizes are repeated on member rows, not
a table of statistical aggregates. Metadata records the recipe, source revision,
group counts and ordering. The CORE uses disk-backed SQLite tuple/membership
relations without digest-based equality.

### Optional Grouped Aggregation operation (MP027)

Use project_variables, output table.generic, metadata_policy=explicit,
one complete canonical source and options.grouped_aggregation with
key_variable_ids, value_variable_id, missing_policy (reject/equal/distinct),
nonfinite_policy (omit/error) and nonempty prefix. No other transform
options. Keys are nonempty, ordered, distinct IDs; value differs from keys.
The exact partition owner of Group Rows assigns group IDs by first occurrence.
All key dtypes supported there are supported here. The result contains one
row per group, with the original first-occurrence key tuple and the following
prefixed columns: group_id, n_total, n_valid, n_excluded, sum, mean,
sum_defined, mean_defined, first_source_row. Count and ordinal columns are
uint64 unit 1; defined flags bool; sum/mean float64 in the value unit.
Keys are auxiliary representatives, not sampled coordinates. Generated IDs
must not collide with any source Variable. Source is unchanged.

One numerical value Variable per recipe, real float32/64 or signed/unsigned
integers up to 32 bits; wider integers require explicit conversion. The
value must have an explicit linear unit admitted by Unit Registry arithmetic
addition (1 for dimensionless). Absolute affine, nonlinear, unknown units,
per-Variable calibration formulas and absolute-time representations require
explicit normalization first. Binary64 arithmetic is Numeric-owned, not
an exact-integer summation guarantee. For finite observations use Numeric
reduce_summary and Statistical Result Semantics math.numeric.summary.
The all-omitted group uses Numeric statistics with empty_policy=undefined;
sum and mean are NaN with false flags, never invented zero observations.
Nonfinite error aborts the recipe. A nonfinite estimate from arithmetic
overflow is undefined, with the corresponding flag false. The structural
row counts and Numeric/semantics finite counts must agree. No confidence
interval, sampling error or independence claim. No source statistical binding
is promoted to a new aggregate result. Source fingerprint, recipe, total
counts, policies, and authority are recorded. The first-source ordinal is a
representative, not the sole contributing observation. Use the same Group
Rows recipe to recover membership. Bounded initial scope: at most 1,000,000
source rows and 256 groups, one group vector at a time; no large-scale
performance guarantee.

### Optional Pivot Long to Wide (MP028)

Use project_variables, output table.generic, metadata_policy=explicit,
one complete canonical Dataset and options.pivot_long_wide containing
row_key_ids, column_key_ids (nonempty ordered lists), value_variable_id,
absent_policy (error or masked), prefix. All input role IDs distinct.
Both key tuples use the exact typed Group Rows comparator, rejecting
NaN/numeric blank and empty text keys; signed zeros compare equal,
infinities by sign. Rows and column categories follow first appearance.
Duplicates of a row/column tuple are always rejected, even if the value
is identical. Aggregate or select first through an explicit separate recipe.

Retain only row keys (auxiliary representatives), then one typed value,
bool exists flag, and int64 source ordinal (unit 1, -1 absent) for each
column category, with IDs prefix000, prefix000_exists,
prefix000_source_row, prefix001, etc. IDs may not collide with any source
Variable. No conversion/aggregation or inferred coordinate association.
Value dtype, unit and representation metadata are retained. For masked
absence the placeholder is NaN (float), empty text (string), or zero
(integer/bool); exists=false is mandatory for absent cells. An existing
NaN/empty/zero is not absent. Error policy rejects incomplete grids.
Missing integer values in existing rows cannot be represented and reject.
The effective recipe records pivot_column_map (column index, exact
representative key values encoded as text in the corresponding recorded
dtypes, generated IDs and first source ordinal), pivot_input_variables,
key/order policies and counts. Each present cell retains its immediate
source ordinal. This is not a universal inverse: unselected columns and
differences among numerically equivalent key representatives are not
retained. A subsequent unpivot may restore selected roles and original
row order using the recipe/masks within that compatible scope.

Bounded initial scope: 1,000,000 input rows, 128 column categories and
2,000,000 logical value cells, each with a flag and ordinal. No large-scale
performance guarantee. No active statistical results are inherited, and
existing log-ratio lineage is not certified invertible after a pivot.

### Optional Pivot Wide to Long (MP029)

Use project_variables, output table.generic, metadata_policy=explicit,
one complete canonical source and options.pivot_wide_long containing
mode, row_key_ids, wide_value_ids, category_variable_id, value_variable_id
and lineage_prefix. No other transform options.

explicit_columns: nonempty ordered distinct row key and wide value ID
lists; output category and value IDs new and distinct. All selected value
columns must have identical dtype, unit and physical representation fields
(including calibration formulas and time reference). Incompatible columns
reject; normalize explicitly first. No numerical conversion is performed.
Output keys, category (original wide Variable ID), typed value, and
lineage_prefix+"wide_row" (zero-based uint64, unit 1) and
lineage_prefix+"wide_variable_id" (string). Original wide row order, then
explicit value ID order. All cells retained; NaN/Inf/empty text not
automatically interpreted as absence. Existing missing typed integer/bool
values reject. No claim that keys uniquely identify an original wide row.

restore_pivot: explicit binding fields must be empty. Only a direct CORE
Pivot Long Wide Dataset with its matching canonical receipt is admitted.
The CORE supplies the private envelope from its current source snapshot,
not from caller metadata. Validate original descriptors, wide schema,
category mapping, mask and ordinal consistency, counts and unique contiguous
original ordinals. Restore row keys, column category keys and value under
original IDs and dtypes/units, ordered by original Long row ordinal. Omit
only masked absent cells. Existing NaN/Inf/zero/empty text remains.
Also emit wide_row, wide_variable_id and original_row (uint64, unit 1)
under the explicit lineage prefix. Original long source fingerprint is
recorded in effective provenance; the immediate source is the wide Dataset.
Keys use first representative from the pivot, not discarded equivalent
representations. Unselected Long columns cannot be reconstructed. Output
variables are auxiliary, without claiming original sampled coordinate
relationships or new independent observations. No active statistical
binding inherited. No claim of log-ratio inverse eligibility.

Both modes: 1..1000000 wide rows, at most 128 value columns/categories,
at most 2000000 logical cells. Existing source revision checks and atomic
publication apply. No new installation integrity requirements or hash-based
key comparisons. Round-trip is for selected IDs/typed values/units/order,
not byte identity of the complete original Dataset or all metadata.

### Split by Intervals (MP030)

New operation split_intervals, one complete canonical source, output
table.generic, metadata_policy=explicit. Only options.split_intervals:
mode (coordinate or temporal_set), axis_variable_id, intervals (ordered
list of {start,end} records), boundary_policy (half_open or last_closed),
overlap_policy (reject or allow), nonfinite_policy (error or omit),
prefix (Dataset ID prefix), row_variable_id, temporal_set_id.
Coordinate mode uses an enabled real numeric axis in stored units, no
implicit calibration or unit conversion. Decimal bounds are explicit,
integer bounds must be exact decimal integers (within +/-2^64);
floating bounds use finite binary64. Each start < end. Half-open [start,end)
by default; last_closed includes the final declared upper endpoint only
if it is the greatest end. Overlap rejects geometrically overlapping
intervals unless allow. Omit explicitly excludes nonfinite axis rows;
other source values remain untouched. Unassigned rows are counted, not
published. Rows may be unsorted; preserve source order per output.

Temporal_set mode resolves an existing segment_set or window_set on the
same source through Temporal Set API, including its parent Selection,
duration/sample generator and partial-window policy. No coordinate
overrides: axis empty, intervals empty, boundary half_open and nonfinite
error. Resolved zero-based row ranges are captured once during planning,
not live-linked to subsequent changes to the set; Dataset source revision
remains pinned. Overlap checks resolved row ranges; allow copies an
observation into all applicable parts without inferring independence.
Output IDs prefix001, prefix002, ... in declared/resolved part order;
optional member_outputs must equal that generated mapping. No single
dataset_id. All requested parts must be nonempty; any failure rejects
the entire bundle. Uses the same atomic catalog transaction and rollback
as split_family, not a sequence of module publications. Each output
retains complete enabled rank-one tuples and an auxiliary uint64 ordinal
in the immediate source (unit 1). Canonical effective options record
part bounds/ranges/IDs/counts, unassigned/overlap/nonfinite rows, total
assignments, and captured Temporal Set resolution where applicable.
No active source statistical binding promoted. No crash-atomicity claim
beyond existing catalog authority. Bounded: 1..128 parts, 1..1000000
source rows, 20000000 row/part tests. Multi-output responsive execution
remains unsupported; use the atomic execute operation.

### Optional Transpose Matrix/Table (MP031)

Use project_variables with output table.generic, metadata_policy=explicit,
one complete canonical source and the exclusive options.transpose_table
dictionary: value_variable_ids (nonempty ordered distinct list),
row_label_id (optional string Variable distinct from values), id_policy
(ordinal or label_ids), prefix (nonempty for ordinal, empty for label_ids),
output_row_id. The latter and output_row_id+"_label" are string auxiliary
columns containing original value Variable IDs and display labels. Output
value columns represent original rows, in original row order, with
prefix000, prefix001, ... or the exact distinct valid row label IDs.
Ordinal mode retains the source text labels as display labels and in
provenance; empty labels use the generated ID for display. In label_ids
mode labels must be unique, nonempty valid Variable IDs without trimming.
All generated IDs must be distinct within the output.

Actual numerical transpose uses NUMERIC_API_v1 foundation tensor
transpose. Finite real homogeneous numerical columns only, identical
dtype/unit and representation; a declared unit (1 for dimensionless);
normalize calibrated or absolute-time representations first. Binary64
provider transport is exact for all finite float32/64 values, and
integer inputs are admitted only when each can be represented exactly as
binary64. Reject nonfinite or missing data, text in the value matrix,
mixed dtype/unit, and inexact integers. Original dtype and unit are
published; no implicit promotion, unit conversion or interpolation.
No axis or covariance interpretation. A source Variable is now a row:
ordinary column-to-column mapping would be misleading; instead record
transpose_row_map and transpose_column_map, matrix dimensions, source
revision and provider authority. Selected matrix only; unselected fields
not reconstructed. Transpose a second time with explicitly chosen
columns and source IDs as label_ids to recover the selected matrix
and original value IDs. With valid original row-label IDs the original
row labels also return; ordinal names do not reconstruct arbitrary
labels or full metadata automatically. No active statistical result
or log inverse certificate promoted.

Initial bounded table scope: 1..256 source rows (one output value column
per row) and 1..1024 input value columns. This is a finite numeric table
representation, not an arbitrary rank-n tensor editor or a large matrix
benchmark.

### Bounded result preview for standard Analysis (MP034)

The shared Octave transport gxtxt_dataset_transform_execute accepts an
optional third argument: the host-owned private preview result path.
With that argument the same manifest is passed to the CORE transport in
preview mode, which plans the complete result, opens the appropriate
logical views (one per shown split part), reads bounded samples and closes
streams/views/plans in finally blocks. No writer or Dataset publication
is opened. The returned packet is the generic native form display contract
documented in MODULE_API_v1.md. Exact typed cell strings are preserved in
the sample (long text shortened explicitly), avoiding JSON floating-point
conversion of integers. The sample is not a reduced approximation of the
computation. Publication remains the ordinary execute path. Preview does
not reserve destination IDs or retain an execution token; Run revalidates
the current recipe, source and destination.
