# Dataset Preview API v1

## P031 framework activation and readiness

Preview ON/OFF belongs solely to the framework User Configuration field
`preview.module_enabled`; Session manifests never set or reset it. Explicit
Configuration Save persists toggles and unsaved choices survive Session changes.
See CONFIGURATION_API_v1.md and MODULE_API_v1.md for legacy compatibility.

Provider info separately exposes `dependency_ready`. An ON component whose
dependency is unavailable in the current Session remains globally ON but is not
available for selection/admission. This readiness participates in cache/source
identity. Descriptor, installed/runtime version, pending-generation, asset SHA
and actual native admission checks remain separate and mandatory.

The existing private worker activation snapshot is an ephemeral projection of
these framework choices. It retains exact Session, descriptor/version and
dependency identity checks; it is not a Session activation store or a public
script grant. Core fallback and Dataset applicability remain independent from
the saved ON/OFF choice.

The private durable Preview service marks the existing process-local Preview
worker guard before loading its Session/catalogue. Bootstrap notifications cannot
recursively enqueue more Preview Jobs. The matching service/reference pair and
normal Job admission remain required; the host's saved Preview preference and
ordinary Script preparation keep their existing behavior.

Stock numeric Preview routes a single unfiltered, unordered signal without a
declared continuity column through the existing individual Curve Source bounded
extrema display. Full source rows stay canonical; only presentation is reduced.
Actual grouping, predicates, ordering and declared continuity keep the existing
batch semantics and its retention guard. The renderer fingerprint includes the
preparation source, so routing changes invalidate old cached representations.
Within its supervised worker, Preview uses the existing synchronous bounded
Curve Source display pass (65536-row chunks, full verification at admission and
completion). The GUI remains outside that worker and its normal Job owner
handles cancellation. Interactive Curve Source consumers retain the asynchronous
4096-row event-loop adapter. No content-integrity guard is disabled.

The shared table measures headings with the active Tk heading font and includes
unit suffixes in its minimum column widths (bounded to 480 pixels). Horizontal
navigation handles wide tables. Page refresh retains user column sizing; schema
or font changes refresh only the affected heading configuration. Narrow-window
paging/Go controls use the shared UI_FIELD adaptive layout, preserving keyboard
and mouse access. These presentation changes leave exact values/source rows and
the 1000-row/32-variable preview bounds unchanged.

SPDX-License-Identifier: GPL-3.0-or-later

`datasetPreviewPage(session, dataset_id, options={})` returns a bounded,
backend-neutral table page using Canonical Dataset metadata and Table Stream v3.
Options are zero-based `start` (default 0), `count` (default 100; range 1–1000),
and ordered `variable_ids`. Default projection includes at most 32 rank-1
variables. Table Stream validates the shared row dimension and dtype.

A successful page includes Dataset identity, storage provider (informational),
total row count (`-1` when unknown), start/count/page size, complete selected
column schemas/labels/units, rows, one-based original `source_rows`, and previous/
next availability. Non-table resources report `available=0` and a textual reason.
Invalid variables or ranges fail explicitly. For a known positive row count the last valid zero-based start is one less than the row count. An empty Dataset accepts start zero for schema inspection and returns no source rows. Scientific data is never reduced
or changed. CSV and HDF5 pages use the same table model.

`datasetPreviewCreateTable(parent, session, dataset_id, ?variable_ids?)` embeds a
paged Tk tree with source-row identities, units, vertical/horizontal scrolling,
Previous/Next, and direct row entry. `datasetPreviewOpenTable(dataset_id)` opens
the reusable table window. These GUI operations remain host-only.
The legacy `datasetPreviewTableSnapshot` delegates to the same page authority.

**Column details** reveals a read-only, scrollable inspection of the displayed
columns' exact Variable IDs, labels, declared dtypes/value kinds, units, semantic
roles and shapes. Missing metadata says `(not declared)`; it is never inferred
from values. The panel states how many columns are displayed out of the full
schema. Page and Dataset changes refresh it from the same `datasetPreviewPage`
result. Ctrl+C copies the selected schema row without editing data.
`datasetPreviewTableInspect(parent)` observes that same bounded page, current
selected one-based source rows, read-only state and details visibility. These
host operations introduce no schema parser, data store or publication route.

Script Bridge `DATASET_PREVIEW_API_v1/page` takes Dataset ID and an options
struct, returns the same bounded model, and never exposes a provider path.
Preview is read-only. A displayed page is not the input for fit-all or publication.

The GUI provides optional Z and read-only XYZ scatter beside existing X/Y Render.
It consumes the same canonical schema/Table Stream and shared Native3D consultation
host. The paged table API and its 1000-row bounds remain unchanged. XYZ limits and
source-row reduction receipts are documented in DATASET_VIEWER_API_v1 and the
shared Native3D preview guide; no scientific Dataset is created by activation.


## Native graphical consultation

`native3DPreviewAcquire` retains the existing shared DatasetViewer host/worker
and RAM frame. Plots' eligibility control is a placed canvas child and does not
reserve a layout row. The shared Graph Workflow owner resolves the exact selected
Graph reference and verifies its scientific 3D source before consultation.
Plot Dataset v4-owned `plot.dataset.xyz` references use the v4 compatibility,
source-fingerprint and preview-export contract. Existing legacy Plot Dataset
XYZ references remain readable through CORE's v3 compatibility path; this does
not authorize direct v3 use in new restricted Viewer authoring.

A different producer Graph can use its declared scientific 3D bridge when the
retained preparation, runtime geometry kind, current canonical Dataset SHA,
Variable IDs/units/bindings, coordinate receipt and presentation agree. CORE
retains the original producer/Graph/Variant identity and uses the existing Plot
Dataset 3D exporter and Native3D consultation. A retained compatible preparation
may be used even when its representation Variant is not currently registered;
consultation does not create a Variant or rename the provider. A static PNG
alone supplies no interactive geometry. No persistent Viewer Document is needed,
and ordinary 2D/static double-click is unchanged.
The compact controls provide orbit left/right/up/down, native camera roll clockwise/
counterclockwise, exact reset, Exit and a presentation-only scientific axes/grid toggle.

`::GX::native3DPreviewEnlarge host` moves the shared consultation into a resizable
independent Tk window. It reuses the same prepared VTP/native objects/worker/camera.
Resize uses the existing native target/viewport APIs; no Dataset reload or Octave
preparation occurs. Closing returns the synchronized camera to the embedded host.
The frame remains cached across unchanged tabs. Source/Session guards and cancellation
remain authoritative. Destroying the original owner closes enlarged/export resources.

Only explicit Render & Publish in Save High-Resolution Image creates a Dataset.
Full HD (1920×1080) and 4K (3840×2160) use native offscreen rendering and the current
CORE graphics export-supersampling policy; intermediate pixel/GPU/worker budgets apply.
The PNG includes the current geometry, calibrated axes/grid when enabled, original
scalar-bar palette/limits/label when present, compatible title/legend and opaque
background. No Tk screenshot enlargement. Existing IDs are rejected; no replacement.
CORE `DATASET_FILE_PUBLICATION_API_v1` publishes `image.raster`, binary PNG/image/png
transactionally and verifies SHA-256. Structured metadata retains graph/Variant identity,
source IDs/digests/bindings, exact camera/projection, dimensions, figure calibration,
scalar palette/limits and graphics settings. The normal Dataset GUI lists/reopens it.

Calibrated axes use linear increasing displayed scientific ranges mapped to effective
aspect-scaled world bounds. Original units/labels and scalar mapping are retained.
The native cube axes follow projection, orbit and roll, with camera-calibrated label
margins. Flat source surfaces retain constant per-cell RGB on both triangles of each
original quad; interpolated source colors remain interpolated. No scientific smoothing.
Ticks/grid/font layout follows Native3D's scientific presentation rather than Octave's
pixel layout. Logarithmic/reversed axes still require a nonlinear calibrated coordinate
mapping contract and are rejected, never labeled as linear. The producer bridge
admits its declared `surface`, `mesh`, `contour3`, `scatter3`, `line3`, `trisurf`
or `heatmap` preparation only after the shared source/configuration checks above.
Missing or inconsistent scientific preparation is refused with its actual
diagnostic; an unrelated provider or PNG is never relabelled as compatible
geometry. Transparent figure backgrounds remain unsupported.

## Persistent Session Preview cache

After a successful canonical catalog commit, CORE schedules standard Preview preparation through the existing Script Job Supervisor. Publication success is independent of preparation success. Native2D prepared Plot models, Digitalizer raster/Quality summaries and supported image/PDF/audio derivatives are disposable representations. Unsupported graphical contracts retain an honest descriptive/table Preview. Existing Native3D consultation remains the owner of supported interactive XYZ and prepared 3D scenes.

A table with text categories and no declared curve partition remains inspectable.
When the curve-planning owner reports GXTXT SCIENTIFIC_DATASET
CURVE_MEMBERSHIP_AMBIGUOUS, Standard Preview prepares the existing canonical table
and returns kind=descriptive, curve_status=grouping_required, and
table_available=1, without creating a native curve model. The Table pane is
selected and its visible status explains that grouping must be configured to draw
a graph. The original, unfiltered table rows are not presented as the result of
plot predicates. This applies to automatic Standard preparation and explicit
Standard Render; curve-only scientific consumers still receive the typed refusal.

Axes, dimensions and saved selections remain available for explicit configuration.
No grouping, single-series confirmation, schema, value or scientific metadata is
invented or changed. Invalid axes, ordering, predicates and actual reader, source-identity or
renderer failures remain errors. The accepted table must be readable through the
existing Dataset Preview/Table Stream owner; a failed table read is not converted
into successful preparation. Saved grouping or explicit single-series confirmation
continues to permit the normal curve route. Explicit source-window previews keep
their existing source contract. The filter summary names an explicit single series
only when that confirmation is actually set. With no grouping and no confirmation,
it says curve grouping is not configured; this does not impose grouping on the
ordinary numeric-only implicit-series route.

`datasetPreviewCacheRequest dataset_id ?options? ?callback?` returns a source-bound key and prepares outside Tk. Callback receipts report preparing with the genuine Supervisor state, then ready/error, key, Job ID and cache hit. `datasetPreviewCacheStatus key`, `datasetPreviewCacheCancel key`, `datasetPreviewCacheRead dataset_id key ?allow_stale?`, `datasetPreviewCacheInventory session`, and `datasetPreviewCacheClear session ?keys?` inspect/manage the same owner. `datasetPreviewCacheGenerate` is the worker operation, not a GUI-thread reader. Python/Octave expose `cache_generate`, `cache_inventory`, and `cache_clear`; widget lifecycle operations are host-only.

Entries live only under `Session/cache/dataset_previews/SHA256`. Keys bind canonical identity/content/schema, coordinate/calibration metadata, source revision, rendering code and exact render options. Representation and derived artifacts carry SHA checks. Symlink entries are refused. Missing, stale or damaged entries are regenerated; an explicitly restored stale custom view is visibly labelled previous render. Configurable preparation policy and a default 64 MiB Session budget apply. Clearing/eviction never deletes canonical payloads, Graphs, Workspaces or original images. This subtree is hidden from ordinary Session Files and omitted from portable exports.

Fresh generic curve defaults keep declared `calibration_identity` Variables as
independent calibration grouping dimensions alongside family/curve/trace/replicate
identities. A single enabled compatible numeric rank-one `point_order` Variable
supplies within-series order; multiple such roles require an explicit choice.
Existing genuine Digitizer schema defaults retain their own authority. Variable
IDs, producer names and ad hoc `source_grouping_variables`/`source_order_variable`
metadata do not establish a separate binding contract. Manual grouping remains
available through the existing controls and Graph Series validation.

Saved Preview axes, selections, order and processed-image choice supply omitted
render options. Processed images retain their existing source/lineage checks. Explicit
options take precedence, including `ordering {}` for original acquisition order.
The controls, renderer and cache use the same metadata defaults; the cache binds
their current values before lookup/task coalescing and again before publication.
A changed saved default invalidates an older derivative even when a caller still
holds its resolved options. These are presentation choices; canonical values,
row identities, calibration roles and source images remain unchanged.

Sessions → Preview Cache shows Dataset, representation, generation date, source/render key, size, status and errors and offers refresh, regenerate, clear selected/all and policy. Standard automated previews and explicit custom Render have separate keys. Successful Render saves its exact captured options and cache key as `last_render` in the existing Dataset Preview private metadata. Completion preserves all saved scientific configuration and opaque fields; automatic discovery does not turn default controls into new saved scientific selections. Explicit Apply, axis and processed-image choices retain their existing persistence before requesting Render. Controls and the last-render receipt restore on reopen; changing axes, filters, grouping, calibration or ordering keeps the previous successful frame until explicit Render. Failed/cancelled preparation preserves that frame. Source changes are labelled stale rather than current. Automatic schema reconciliation requires both saved `selections` and `ordering` keys, including legitimate empty values; receipt-only, visibility-only and partial profiles do not acquire scientific defaults.

Before any successful render exists, the Plot placeholder and Source pane show
the same current preparation, cancellation or failure message as the 2D status.
A terminal failure must leave no obsolete Loading/Preparing message in those
initial panes. Once an accepted representation replaces the placeholder, later
status changes preserve its frame and source contents. This is presentation of
the existing lifecycle receipt; it neither validates an unavailable source nor
starts another preparation.

The Digitalizer chart is a resizable retained Plot Dataset native viewport. Visibility changes affect existing XY objects and raster overlay primitives, retain camera/zoom/pan, and start no reader or Job. Visibility preferences are saved after a short idle period. Expensive scientific reads, raster decoding and Quality preparation run through the existing managed execution owner. Session lifetime, generation and source guards reject stale completions; asynchronous status polling does not block Tk. Processed-image choices require verified identity-preserving raster lineage and retain the original source alongside the chosen derivative.

Retained visibility uses the same `_gxtxt.framework.dataset_preview` owner, in
`retained_visibility {version 1 hidden_filters LIST}`. Each entry has exactly
`filter_variable_id`, `predicate not_equal`, and `value`: the captured curve
Variable ID and opaque text curve key must match literally (`01` and `1` differ).
This field is excluded from scientific render options and does not change the
scientific cache-key contract. If absent, the historical
`selections.@hidden_filters` remains readable. A present valid empty list means
show all and overrides that legacy value; reads do not migrate metadata.

Only currently represented curves are patched by a visibility save. Well-formed
hidden identities outside the current scientific subset are preserved as inactive
preferences, without claiming complete publication membership or scanning rows.
The field accepts at most 4096 unique entries, 16384 encoded Tcl string bytes per
curve identity, 1024 per Variable ID, and 1 MiB for the complete preference.
These are saved-preference limits, not canonical data or scientific curve limits.
Malformed, unsupported or oversized preferences produce a local notice and are
not applied or overwritten: the admitted scientific view remains available,
with all its curves initially shown, and further visibility changes in that view
are temporary. No silent truncation or legacy fallback occurs for a present
invalid field.

Toggle and the pending 750 ms save/Release flush compare the representation's
original preparation source with the current source, together with its Session
and widget lifetime. A restored previous representation is not certified using
the source observed at display time. A stale refusal retires its pending timer;
changing scientific settings alone does not invalidate a matching source's
retained presentation. Private preference writes preserve scientific selections,
ordering, axes, schema, types, processed-image choice and unrelated metadata.

Array-only Datasets use a bounded exact storage plane (at most 128×128 original
cells, with earlier dimensions fixed at zero). Canonical Dataset Access remains
its sole reader; typed binary hyperslabs are preferred when the provider supports
them, with the existing values transport retained otherwise. The shared Native2D
C++ adapter computes the finite range and nearest-cell palette without Tcl cell
loops. Signed/unsigned 64-bit range labels remain exact, including values above
2^53; adjacent integers remain distinct in the display normalization. Gray denotes
missing or nonfinite values. PNG encoding uses the configured codec and a temporary
PPM beside the requested output, removed on success or failure. It is an overview,
not a coordinate interpolation or replacement Dataset. Image, PDF and audio
preparation uses the existing configured codecs. Supported mesh formats use the
same Native3D layer contract and installed read-only renderer as live consultation;
the disposable standard frame uses Software policy. Open Dataset retains the
interactive camera, navigation and resize. Missing codecs/native support report
the actual limitation without changing publication success or source bytes.

The retained 2D generation status is independent of an active XYZ overlay.
While XYZ is visible, the shared status reports its actual preparation/frame
state and checks its existing source/configuration contract. A source or mapping
change remains explicitly stale. Exiting XYZ restores the retained 2D status;
this transition does not apply pending 2D options, acknowledge a revision or
request a new scientific Job. An explicit 2D Render keeps its existing meaning.

When the matching shared native adapter is installed, standard 2D cache
preparation resolves the existing grouping policy into a Curve Source batch plan.
It avoids the separate Tcl row-wise combinations scan and per-series Transform
reads. The existing individual request planner remains available to its other
consumers and to older native runtimes. Canonical filters, explicit single-series
confirmation and mandatory grouping roles retain their existing authority.
Transient plans are not persisted as render options: cache identity retains the
actual user selections/order and the renderer implementation. Native source
preparation alone does not establish installed GUI/scientific/performance results.


Preview cache subscriptions use the existing Script Job managed-request owner
with a fixed trusted Tcl worker on supported hosts. Requests have bounded stdin,
timeout/output limits, an owned process group, cancellation and UI lifetime;
there is no additional worker pool. Preparing/terminal receipts disclose
`execution_kind=managed_request`, their actual `request_id` and an empty `job_id`.
A request token is never presented as a durable Job. A cached hit requires no new
execution. Default direct `datasetPreviewCacheRequest` calls retain the existing
durable CORE service Job route, including its real Job identity and persisted
record (CORE services remain excluded from ordinary user Job lists). Platforms
without the required process-group/Tcl tools retain that route.

Subscribers/direct callers joining an existing preparation receive its actual
execution kind. Unsubscribing the final UI consumer cancels only a UI-owned
preparation with no legacy consumer, including consumers waiting on a queued
retry. Cancelled work drains through its existing owner before retrying; malformed
worker responses become terminal errors. The fixed worker validates framework,
Session, request schema, source key and resulting cache entry without evaluating
request data. Normal framework messages are bounded diagnostics, separate from
its control dictionary. It removes the Preview Python launcher from that managed
route; canonical HDF5, remote and Resource Management owners retain their existing
runtime boundaries. No zero-Python or performance claim follows from this change.
# Published raster overlay collection

The existing Digitizer Preview host can use the precompiled CORE overlay
collector when registered in Native2D. It consumes the same canonical projected
Table Stream value chunks (2048 rows), retains exact curve/point lexemes and
first labels, and rejects conflicting repeated raster identities. Graph
Selection remains the predicate authority; Tcl's existing integer admission and
integer sort retain historical behavior. No canonical values, calibration,
source image, public descriptor or vendor Viewer is rewritten.

The existing65536 unique-point limit remains. Retained token payload is bounded
to64MiB and distinct-value validation cache payload to2MiB; these counters exclude
Tcl/allocator bookkeeping. Collection and final sorting execute synchronously in
the caller, normally the existing managed Preview worker. This is not a promised
event-loop latency or total-RSS bound. Missing native support keeps the existing
collector; failed native preparation cannot publish a partial overlay. Canonical
source identity is checked before and after collection, and the outer Preview
cache owns Session/source lifetime. Visibility still uses the retained host.
## Published Quality versus independent host source verification

The installed Curve Digitizer Quality dictionary remains provider-owned and is
retained unchanged. Its reported integrity/digest fields are labeled as provider
results: a provider may measure current bytes or may compare only recorded
registry metadata. In unchanged vendor2.0.9 these fields do not establish live
source-byte verification. CORE does not replace registry SHA meanings or modify
the vendor API to disguise that limitation.

The existing Digitizer Preview representation additionally carries the internal
`host_source_verification` receipt: source Dataset ID, published expected SHA256,
registered canonical expected SHA256, observed SHA256, status, owner/method,
observation UTC time and reason. The ordinary successful local path reuses
`SESSION_INSPECTION_API_v1`'s verified Dataset Payload receipt already needed for
the source raster; it adds no second routine source hash pass. `verified` requires
a valid publication SHA, registered canonical identity and successful owner
verification matching both expected identities. A publication mismatch is
`changed`; the original aligned-overlay refusal remains in force. Published
curve data, point ordering, diagnostics and uncertainty are not rewritten.
An absent or malformed registered canonical identity or observed digest is
`unverified`, with an explicit reason; it is not evidence that source bytes
changed. The ordinary payload owner already refuses invalid registered digests,
and the successful-receipt branch retains this defensive distinction.

Only after a failed payload check may the existing linked-source/resource owner
measure current bytes for explanation. A measured mismatch is `changed`; a later
matching observation cannot waive the earlier canonical-owner refusal and stays
`unverified`. Missing/rejected sources retain the actual owner reason. This local
raster route reports `unsupported_remote` rather than asserting a remote source
was checked locally. Missing/invalid publication identity is `unverified`.

The Quality host shows this CORE receipt separately from provider fields. Old
numeric Quality row selectors remain unchanged; added rows use stable semantic
IDs (`host_source_status`, `host_source_digest`, `host_source_expected`,
`host_source_registered`, `host_source_method`, `host_source_checked_at`,
`host_source_reason`). Source/cache invalidation qualifies both the provider's
old report and the host's old observation as previous-render data. A receipt is
evidence at its preparation epoch, not continuous verification. Source/Session
lifetime, linked identity and Preview cache remain owned by existing services.
This is an internal representation extension, not another public data pipeline.


TASK210 failure-inspection extension: each `datasetPreviewCacheInventory` row
also contains `execution_kind`, `job_id` and `request_id`, with empty defaults.
Error rows project only identities already retained by the same cache owner in
its preparation-failure record or current terminal outcome. Execution kind is
`durable_job` or `managed_request`; only a bounded ASCII Job token or a bounded
`job-request-N` token is returned for its matching kind. Unknown kinds, missing
or malformed identities remain empty. These fields support the existing public
Job engineering inspection; they confer no Job authority and do not expose logs,
parameters or scientific data. No additional cache file is read or written.
A retained request ID is historical and does not imply a still-live request.
The cache-owner fingerprint includes this source file: updated source can make
previous prepared representations stale, following the existing normal source
identity policy. This diagnostic change does not fix a failed Render or establish
its cause, geometry support, native3D behavior or performance.

## Installed Preview components (DEV111-P002)

Configuration → Modules contains a dedicated Preview Components tab, separate
from Acquisition and Viewers. It reuses normal Module activation and Plugin
Manager installation. Acquisition also has its own Configuration tab; Export
retains its previous position and implementation.

Compatible Preview components contribute named, data-dependent panes alongside
the standard Plot/source/Quality workspace. Matching uses the registered Dataset
contract, structured metadata/provenance and actual availability. Providers are
ordinary installed modules, discovered from the existing catalog; no separate
Preview registry or canonical Dataset rewrite is required. The presentation
callback and descriptor fields are documented in PREVIEW_DESCRIPTOR_API_v1.md.

The Preview cache identity includes the compatible component code/asset identity
and activation, in addition to the existing canonical source/metadata/settings
identity. Changed or pending components cannot silently reuse an incompatible
prepared result. Native processing and tab presentation remain separate: a
presentation-only component is not reported as native-admitted.

## Metadata-aware component choice (DEV111-P004)

The shared Preview first retains an applicable specialized CORE owner. Curve
Digitizer compatibility uses the existing `datasetPreviewCurveManifest` / Dataset
Schema API, including semantic variable mappings and mode/contract validation.
Existing media, geometry and remote Preview routes also retain their owners.
Generic numerical plots and bounded table inspection remain available.

Ordinary Preview modules may add these optional `[preview_provider]` declarations:

- `view_role=primary|complementary`: presentation defaults to complementary;
  the existing native processing profile defaults to primary.
- `match_producer_modules`, `match_source_modules`, `match_producer_versions`:
  semicolon-separated exact canonical identities or versions.
- `match_provenance`: exact canonical publication provenance text.
- `match_metadata`: a Tcl dictionary of exact structured metadata key/value pairs.
  Scientific matching requires current, verified module contributor attribution;
  user-only or unclassified opaque metadata does not acquire scientific priority.
- `match_semantic_roles`: semicolon-separated roles present in enabled, validated
  canonical Variable Schema records.
- `match_source_contracts`: semicolon-separated contracts represented by current,
  registered canonical `source_dataset_ids`. Missing lineage IDs reject the match.

All specified constraints must match, in addition to `dataset_contracts`.
Canonical producer/source module identity, attributed metadata, semantic roles,
non-generic exact Dataset contracts or non-generic linked source contracts establish
specialization. Version, provenance or generic linked-contract constraints alone
only narrow compatibility. No installation order or arbitrary priority number
sets scientific precedence. Equally suitable alternatives require an explicit
choice; the standard CORE renderer remains the fallback until that choice.

The existing Preview context additionally exposes `producer_module`, `source_module`,
`producer_version`, `provenance`, `source_dataset_ids`, `core_specialized` and
`core_id`. Prepared source-image and Quality availability follow the existing
verified source receipt and successfully parsed published Quality report. A host
verification receipt is not a published Quality report. Empty Digitizer records
are not attached to generic numerical representations.

`datasetPreviewProviderTabs` retains `tabs` and `diagnostics`, adding a derived
`selection` dictionary: `core_specialized`, `core_id`, `primary_components`,
`specialized_components`, `default_component`, `conflict`, `generic_available`
and `reason`. Each normalized tab has `role=primary|complementary`. Existing P002
`{tabs ...}` responses remain complementary. A callback may mark an additional
view complementary, but cannot promote itself beyond its descriptor's match or
replace a specialized CORE view. Failed/empty contributions do not become defaults.

The existing render option `primary_component` is additive: absent means automatic,
`generic` explicitly retains standard CORE rendering, and an eligible component ID
requests that native alternative. It is part of the existing cache option identity,
not Dataset scientific metadata or a separate preference registry. Native candidates
use the same matching/conflict policy and existing byte/ABI admission; invalid
assets never create an equal-suitability conflict. Missing, disabled or failing
components leave standard Preview available.

Preview preparation captures current ON and OFF states through the existing Module
owner when a request starts. The derived private snapshot binds the Session,
complete Preview catalog, descriptor bytes/versions and declared dependency closure.
Both the fixed managed worker and durable CORE Preview Job apply it only in their
child-local Module state after loading the Session. Unsaved Configuration changes
therefore affect the next Preview without saving the Session Manifest. An OFF
component cannot be resurrected from an older saved Manifest. Catalog/Session drift
is refused before applying the snapshot; unrelated module IDs are not accepted.

The durable runtime transport is restricted to the installed CORE Preview service
and its existing verified Script Execution origin/snapshot classifier. It is separate
from public render options; ordinary registered scripts receive no activation grant.
Optional fields remain absent-compatible for previous worker/runtime envelopes.
A native processing candidate, automatic or explicit, uses the existing fixed
managed worker so its original package/ABI/native admission boundary remains intact.
Ordinary presentation/generic requests retain the durable route where applicable.

The existing managed request owner has optional `separate_stderr=1` for non-duplex
requests (default0 preserves merged behavior). Preview uses it to retain strict
stdout control dictionaries while native diagnostics remain a bounded tail. Both
pipes share `max_bytes`, timeout, cancellation, process-group escalation and cleanup;
completion waits for both EOFs. No unbounded diagnostic file or second manager is
introduced. A cached representation whose source changed cannot invoke new component
callbacks; the user can render the current Dataset again. Source-less P002 minimal
contexts remain supported.

## Optional embedded GUI (DEV111-P006)

Installed Preview modules may opt into host-owned controls, shared stock/project
icons, callbacks and shared panels over the current Plot surface. Existing
descriptor tabs, metadata selection, CORE precedence and native workers retain
their contracts. See [Preview Component GUI API v1](PREVIEW_COMPONENT_GUI_API_v1.md)
for exact operations, lifecycle and the native-provider/Tk host boundary.

`datasetPreviewImageMemory(bytes, callback)` is a host-only asynchronous image
consultation companion. It returns the existing managed-request token; cancel
with `scriptJobRequestCancel`. The callback receives `{ok result}` or a generic
`{ok 0 error}` envelope. A result contains bounded PNG `data_base64`, media type,
display width/height, original dimensions, and separate `original_sha256` and
`preview_sha256`. It uses the configured ImageMagick runtime and existing image
preview enable/byte/width/height settings. JPEG, PNG and first-frame GIF use fixed
raster coders through binary stdin/stdout. Both metadata probe and conversion
have disk/map cache disabled, 128MiB memory and six-second tool limits, eight-second
worker deadlines and an eighteen-second managed cancellation bound. Sources
above forty million pixels are refused. No source response, URL or derivative
is written to a temporary file/cache/log. Errors omit source bytes and tool text.
The derived PNG is display-only; it never replaces the scientific source bytes
or source identity. This operation needs no Session and publishes no Dataset.
Local or already persistent image resources continue to use the existing
`datasetPreviewImageArtifact` owner and normal managed Resource allocations.

## P031 metadata matching and presentation retention

Provider metadata admission verifies each declared required key's exact value
and SHA-256 against its protected canonical origin, requiring module actors for
both original and latest contribution (legacy owner fallback is supported).
The publisher and Preview provider may differ. Missing, malformed or changed
required origins refuse admission. Unrelated metadata is not independently
digested for each provider watch; all public scientific metadata and exact
protected origin records still participate in source/cache identity.

A preference-only watch change retains mounted panes when authoritative source
and the complete scientific cache key are unchanged. Session, source, provider
assets/admission/enablement, render policy and genuine scientific selection
changes retain existing invalidation and managed lifecycle controls. This does
not add a component-cache API. A full multi-calibration representation must
cover all requested rows/groups; a single-calibration cache cannot be claimed
as complete. Existing cooperative paginated preparation remains available.

## P035 Cache Bridge 022 integration

The existing persistent scientific cache now owns canonical page subresources
and asynchronous retained scientific-model preparation. The bounded host API,
coalescing, cancellation and exact source/Session/revision/option guards are
documented in [Preview Component GUI API](PREVIEW_COMPONENT_GUI_API_v1.md).
Canonical pages retain exact typed cells and original source rows; persisted
models/pages are disposable representations, never canonical Dataset storage.
Changing source content, schema, scientific metadata, preparation settings or
code identity invalidates reuse. Cache clearing and regeneration do not rewrite
scientific payloads, Sessions or RAW. Cold reuse still verifies its full identity
and each stored artifact checksum. Errors, cancellation and retired hosts cannot
replace the last valid view or deliver a stale scientific result.

External Preview components remain ordinary Plugin Manager modules. Their
Catalog visibility does not add private cache writers or native capabilities.
For a module requiring Bridge022, apply CORE first and verify its exact current
postimages before normal Manager installation/update. Standard CORE Preview
remains an alternative and fallback under the existing generic replacement-role
policy. Synchronous native widget creation remains a documented limitation.

### Typed Script parameter Datasets

The `gxtxt.script_parameters.v1` Dataset contract represents one typed invocation preset. CORE automatic post-publication prewarming does not submit a curve preparation Job for it. Explicit cached preparation uses the existing descriptive/table representation, with canonical names, types and values; numeric/boolean parameters are not inferred as curve axes. Original scientific grouping, source identity and X/Y safety checks remain unchanged for observation Datasets. This does not change successful parameter publication or classify a failed CORE service as a user Script Run.
