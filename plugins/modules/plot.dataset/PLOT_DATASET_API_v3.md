# Plot Dataset API v3 — DEPRECATED

**Historical compatibility only. Every new or rebuilt Viewer scientific 2D or
3D plot must use [Plot Dataset API v4](docs/api/PLOT_DATASET_API_v4.md).**
Restricted C++ projects must not declare or invoke v3. Existing historical
consumers and persisted scientific documents retain their original behavior.

GX-TXT retains this API in `plot.dataset` for historical compatibility. Existing
consumers may activate
`::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v3`.
The namespace is `::GX::PlotDatasetAPIv3`. It loads its stable v1/v2
dependencies as needed; callers do not activate v2 separately.

API version and persisted data schema are separate. Normal declarative plots
still use `PLOT_DATASET_PLOTSPEC_v2`. Existing public APIs v1 and v2 remain
supported with their prior signatures and behavior. v3 delegates to them;
it does not copy the renderer or the approximately 1,400-line v2 PlotSpec
implementation.

## Declarative plots

The following v3 calls delegate directly to the same-named v2 operation and
preserve its arguments, return value and error behavior:

`newSpec`, `validateSpec`, `createPlotFromSpec`, `applySpec`, `saveSpec`,
`loadSpec`, `reconcilePersistentPlots`, `deriveSpec`, `removeSpec`, `readPlot`,
`setSeriesPresentation`, `multiPanelEnabled`, `setMultiPanel`, `panelIds`,
`panelInfo`, `addPanel`, `removePanel`, `movePanel`, `setPanelTitle`,
`setPanelAxis`, `setSeriesPanel`, `plotRefForArtifact`,
`panelIdsForArtifact`, `render`, `rerender`, `artifacts`, and `openEditor`.

`capabilities`, `supports` and `requireCapability` include all v2
capabilities and the v3 snapshot and interactive capabilities. `apiInfo`
reports API version 3 and the current module version.

For existing persistent graphs, v3 also delegates the stable v1 lifecycle:
`createPlot`, `openPlot`, `deletePlot`, `setPlotEnabled`, `setConfig`,
`getConfig`, `setTitle`, `setSeries`, `getSeries`, `listSeries`,
`removeSeries`, `setSeriesEnabled`, `moveSeries`, `setSeriesOrder`, and
`renderCommand`. Normal new 2D and 3D graphs should use a PlotSpec.

Script Bridge v3 exposes `create_plot(spec, kind, source_variant?)` through
`createPlotFromSpec`. It returns `module_id`, `graph_id`, and `variant_id`
without a producer key. For a normal script-owned Variant, use `kind=variant`.
`upsert_plot` remains the stable producer-owned operation.

`upsertPlotFromSpec producerModuleId providerKey spec` gives a producing
module a stable graph/Variant identity across reruns. The key must begin
with `producerModuleId:`. Plot Dataset finds its own matching Variant or
creates one, applies the validated PlotSpec, and returns the public plot
reference. Modules do not read or edit private Variant registries.

```tcl
::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v3
set spec [::GX::PlotDatasetAPIv3::newSpec -graph_id plot.dataset.xy -title "Result"]
# Fill the PlotSpec's panels with stable Dataset and Variable IDs.
set ref [::GX::PlotDatasetAPIv3::createPlotFromSpec $spec variant]
::GX::PlotDatasetAPIv3::render $ref
set artifact [dict get [::GX::PlotDatasetAPIv3::artifacts $ref] graph_artifact]
```

## Interactive 3D graph sources

`interactiveSources` enumerates resolvable persistent 3D graph/Variant
references. `interactiveSourceInfo plotRef` returns the graph configuration,
stable X/Y/Z and optional Family/Color bindings, source Dataset SHA-256 and a
deterministic source fingerprint. No PNG/PDF filename is source identity.

`buildScene plotRef ?representationId?` asks Plot Dataset to prepare and export
scientific VTP geometry. Without a representation ID it creates an independent
Viewer representation; with the exact existing ID it explicitly synchronizes
that representation. `openInteractive plotRef` creates and opens a new view.
`refreshInteractive plotRef` synchronizes an existing matching view when one
exists. The dedicated `PLOT_DATASET_3D_API_v1` remains supported and is the
implementation behind these convenience calls.

`interactiveRepresentations` lists persistent Viewer representation IDs,
plot references and status. `interactiveStatus representationId` returns one
of `SYNCED`, `OUT OF SYNC`, or `SOURCE MISSING`. `activateInteractive
representationId` makes an existing representation the active Viewer scene.
`syncInteractive representationId` explicitly rebuilds it from its exact
source and opens the result. `sourceFingerprint plotRef` exposes the current
authoritative source digest.

The source graph/Variant and Viewer representation have **separate persistent
identities**. One source may have multiple views. Source changes leave each
existing view unchanged and report `OUT OF SYNC` until the user invokes Sync.
Deleting the exact graph/Variant reports `SOURCE MISSING`; the independent
derived Viewer artifacts and presentation remain saved. A successful Sync
preserves valid camera, projection, clipping, background, lighting and
compatible layer presentation, then records the new last-sync fingerprint.

## Detached snapshots and point identity

The existing v3 calls remain: `captureForArtifact artifact destinationDir`
captures a live graph's prepared scientific data into a detached HDF5
snapshot; `renderSnapshot cloneDir graphId` renders that snapshot without
reading the original Dataset; `writePointIndex artifact destination` writes
displayed 2D points with exact canonical source-row identities. The caller
owns the destination and cleanup. An existing valid render cache is required
for capture and point indexing.

## Transient scientific curve previews (3.11.0)

`renderTransientOverlay artifact xValues yValues label destinationDir` captures an existing 2-D Plot Dataset graph, adds one unpublished XY curve through the same Octave renderer, and returns a PNG artifact path. `renderTransientCurve3D xValues yValues zValues label destinationDir` renders an unpublished ordered XYZ curve through the 3-D Plot Dataset renderer. Coordinates must be finite, vectors equal length and at least two samples. The caller owns the destination directory. These calls do not create a Graph Series, Dataset, PlotSpec or Session object; the Curve Builder uses them before explicit Publish.

Graph Series family and category fields accept text or numeric source values. Family selection supports one, selected values or all. The second field's behavior is explicit: `Filter` keeps matching rows without creating combinations; `Style category` assigns stable colors to category values across family curves; `Split into series` creates only observed family/category combinations.

`renderTransientCurves2D xValues series label destinationDir ?xUnit?` renders
manual or computed vectors directly through the Plot Dataset 2-D renderer. Each
series is a dictionary with `label`, `values`, and optional `unit`. All series
must align with the same finite X vector. The call accepts 2–200,000 rows and
1–16 Y series, returns an artifact dictionary, and writes only into the
caller-owned destination. It creates no persistent graph, Dataset, or Variant.
Source units remain visible; the renderer applies no implicit conversion.

## Script Bridge operations (GX-TXT dev-037)

Octave/MATLAB and Python call the following positional operations through `gxtxt_api_call('PLOT_DATASET_API_v3', operation, arguments)`. `create_plot` uses the normal `createPlotFromSpec` path and accepts a PlotSpec, `base` or `variant`, and optional source Variant; it does not require producer identity. `upsert_plot` remains producer-owned and prefixes its provider key with the current script module ID. Plot/Variant creation, deletion, enabled state, Graph Series presentation, and `apply_spec` persist through the public framework lifecycle. `save_spec`, panel edits, and series placement save the existing PlotSpec; they do not implement a second layout engine.

`render` and `rerender` return the public execution result with nested `artifacts`; `artifacts`, panel information, interactive source information and representation results retain nested dictionary/list structure. Empty list results are returned as script cells/lists. `save_spec` returns integer `1` on success instead of a private PlotSpec filename. A script may delete only a Variant; base plots are disabled with `set_plot_enabled`. `open_plot` opens a persistent graph reference, not a GUI window. `interactive_sources`, `interactive_source_info`, `interactive_representations`, `source_fingerprint`, and `interactive_status` are read-only discovery calls. Existing `build_scene` creates or synchronizes a persistent representation, and `sync_interactive` synchronizes it and opens the Viewer; these two mutating public calls are also registered. Separate `openInteractive`, `refreshInteractive`, and `activateInteractive` GUI actions remain host-only.

| Script operation | Public v3 mapping | Positional arguments | Result |
| --- | --- | --- | --- |
| `api_info` | `::GX::PlotDatasetAPIv3::apiInfo` | none | descriptor struct |
| `new_spec` | `::GX::PlotDatasetAPIv3::newSpec` | `graph_id`, `title` | PlotSpec v2 struct |
| `validate_spec` | `::GX::PlotDatasetAPIv3::validateSpec` | `spec` | logical |
| `create_plot` | `::GX::PlotDatasetAPIv3::createPlotFromSpec` | `spec`, `kind`, `source_variant` (optional) | plot reference struct |
| `upsert_plot` | `::GX::PlotDatasetAPIv3::upsertPlotFromSpec` | `provider_key`, `spec` (producer is the current script module) | plot reference struct |
| `read_plot` | `::GX::PlotDatasetAPIv3::readPlot` | `plot_ref` | plot record, including a nested `plotspec` for 2D |
| `render` | `::GX::PlotDatasetAPIv3::render` | `plot_ref` | render result struct |
| `artifacts` | `::GX::PlotDatasetAPIv3::artifacts` | `plot_ref` | artifact struct |
| `build_scene` | `::GX::PlotDatasetAPIv3::buildScene` | `plot_ref` | representation struct |
| `interactive_status` | `::GX::PlotDatasetAPIv3::interactiveStatus` | `representation_id` | status string: `SYNCED`, `OUT OF SYNC`, or `SOURCE MISSING` |
| `sync_interactive` | `::GX::PlotDatasetAPIv3::syncInteractive` | `representation_id` | scene struct; also opens the Viewer |
| `rerender` | `::GX::PlotDatasetAPIv3::rerender` | `plot_ref` | render result struct |
| `apply_spec` | `::GX::PlotDatasetAPIv3::applySpec` | `plot_ref`, `spec` | updated plot record; 3D returns its plot record |
| `load_spec` | `::GX::PlotDatasetAPIv3::loadSpec` | `plot_ref`, `derive_if_missing` (optional) | PlotSpec struct |
| `save_spec` | `::GX::PlotDatasetAPIv3::saveSpec` | `plot_ref`, `spec` | integer `1` on success |
| `remove_spec` | `::GX::PlotDatasetAPIv3::removeSpec` | `plot_ref` | integer `1` if removed, else `0` |
| `open_plot` | `::GX::PlotDatasetAPIv3::openPlot` | `graph_id`, `variant_id` (optional) | plot reference struct |
| `delete_plot` | `::GX::PlotDatasetAPIv3::deletePlot` | `plot_ref` | integer `1` on success |
| `set_plot_enabled` | `::GX::PlotDatasetAPIv3::setPlotEnabled` | `plot_ref`, `state` | integer `0` or `1` |
| `set_series_presentation` | `::GX::PlotDatasetAPIv3::setSeriesPresentation` | `plot_ref`, `series_id`, `fields` | series struct |
| `multi_panel_enabled` | `::GX::PlotDatasetAPIv3::multiPanelEnabled` | `plot_ref` | integer `0` or `1` |
| `set_multi_panel` | `::GX::PlotDatasetAPIv3::setMultiPanel` | `plot_ref`, `state` | integer `0` or `1` |
| `panel_ids` | `::GX::PlotDatasetAPIv3::panelIds` | `plot_ref` | cell of panel IDs |
| `panel_info` | `::GX::PlotDatasetAPIv3::panelInfo` | `plot_ref`, `panel_id` | panel struct |
| `add_panel` | `::GX::PlotDatasetAPIv3::addPanel` | `plot_ref`, `panel_id` | updated PlotSpec struct |
| `remove_panel` | `::GX::PlotDatasetAPIv3::removePanel` | `plot_ref`, `panel_id` | updated PlotSpec struct |
| `move_panel` | `::GX::PlotDatasetAPIv3::movePanel` | `plot_ref`, `panel_id`, `delta` | PlotSpec struct (changed or unchanged at an edge) |
| `set_panel_title` | `::GX::PlotDatasetAPIv3::setPanelTitle` | `plot_ref`, `panel_id`, `title` | panel struct |
| `set_panel_axis` | `::GX::PlotDatasetAPIv3::setPanelAxis` | `plot_ref`, `panel_id`, `axis`, `fields` | panel struct |
| `set_series_panel` | `::GX::PlotDatasetAPIv3::setSeriesPanel` | `plot_ref`, `series_id`, `panel_id` | updated PlotSpec struct |
| `interactive_sources` | `::GX::PlotDatasetAPIv3::interactiveSources` | none | cell of plot references |
| `interactive_source_info` | `::GX::PlotDatasetAPIv3::interactiveSourceInfo` | `plot_ref` | source struct |
| `source_fingerprint` | `::GX::PlotDatasetAPIv3::sourceFingerprint` | `plot_ref` | fingerprint string |
| `interactive_representations` | `::GX::PlotDatasetAPIv3::interactiveRepresentations` | none | cell of representation structs |

`openEditor`, `openInteractive`, `refreshInteractive`, and `activateInteractive` remain GUI/host actions. `sync_interactive` is different: its registered script operation does open the Viewer as part of synchronization. `captureForArtifact`, `renderSnapshot`, `writePointIndex`, `renderTransientOverlay`, `renderTransientCurve3D`, and `renderTransientCurves2D` remain unavailable to scripts until a safe destination policy is designed and validated (SB-014). Other public facade calls not listed above are classified individually in `SCRIPT_BRIDGE_COVERAGE_v1.json`; their absence from the Bridge is intentional or tracked as not yet bridged.

The host-only `sharedXAxisGet` and `sharedXAxisSet` facade calls use the v2
PlotSpec state. They let Plot Dataset graph settings and the framework Plots
tab read and edit one shared 2D X scale, major step, and minor grid across all
panels. A log10 major step of `1` is one decade; minor-grid `auto` draws the
unlabelled `2..9 × 10^n` subdivisions in each panel.

```octave
spec = gxtxt_api_call('PLOT_DATASET_API_v3', 'new_spec', {'plot.dataset.xy', 'Result'});
% Add public panels and Series to spec, then validate and create a normal Variant.
ref = gxtxt_api_call('PLOT_DATASET_API_v3', 'create_plot', {spec, 'variant'});
result = gxtxt_api_call('PLOT_DATASET_API_v3', 'render', {ref});
```


## dev087 ordinary preview export

`previewExportCommand plotRef temporaryDirectory`

delegates to the dedicated 3D
API's ordinary read-only export. Capability: `readonly_native3d_preview_export`.
It returns a command, not a persistent representation. The host owns cancellation,
source validation, bounded common lifecycle and transient cleanup. Existing
`buildScene`, `openInteractive` and explicit Sync retain their persistent semantics.


## Dev087 manual-acceptance scientific figure correction

`native3DPreviewAcquire` retains its existing shared DatasetViewer host/worker and
RAM frame. Plots' eligibility control is a placed canvas child, with no layout row;
`PLOT_DATASET_API_v3.previewCompatibility ref` gates supported prepared XYZ Variants.
No persistent Viewer Document is needed. Ordinary 2D/static double-click is unchanged.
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
mapping contract and are rejected, never labeled as linear. Other providers/base graphs
need an exact prepared-scene identity API. Transparent figure backgrounds remain unsupported.

## Coordinate snapshots (module3.18 / dev097)

Public API versions and PlotSpec v2 identities are unchanged. Main/rerender reads
current `DATASET_METADATA_API_v1` contexts through CORE's read-only presentation
scope, attaches bounded Variable snapshots to prepared metadata, and preserves
canonical arrays and row identities. Captured Clones serialize these snapshots;
`renderSnapshot` uses their captured policy without consulting source Datasets.
See the [GUI guide](GUI_MANUAL.md#dataset-coordinate-presentation) for precedence,
shared-axis conflicts, numerical calibration and region-selection limitations.

`coordinate_presentation.ini` is a derived successful-render receipt containing
Dataset IDs, context revisions and source hashes. It is not a settings store.
Native3D preview validates it against current public contexts. Missing receipts
remain compatible with legacy identity contexts; changed settings require rerender.
A failed render never installs a new successful-render receipt. XYZ preview export
adds `coordinate_policies` and `calibration_applied=false` to its existing captured
presentation descriptor; canonical scientific identities and geometry are retained.


## Historical scene camera compatibility (P009)

The retained GNUplot source hardcopy uses orthographic projection. Its original
Axes dialog identifies this toolkit boundary; the same saved projection setting
does control the existing interactive Native3D consultation. Perspective there
remains supported. Other Octave toolkits retain their original best-effort
projection contract. This does not change a historical Graph's renderer owner.

The original line-width parameter reaches the existing Mesh and Contour3 graphics
handles as well as Line3. Marker size applies to Scatter3; filled surfaces retain
their original edge-free presentation. The original parameter labels identify
these supported kinds. These presentation settings never alter canonical values.
Invalid nonfinite, nonpositive or nonnumeric sizes and noninteger contour counts
are refused through the existing CORE numeric admission before a Variant draft,
public configuration change or PlotSpec is committed. The existing blank/inherit
defaults remain supported. The retained Octave runtime also refuses invalid
values instead of silently substituting a successful default rendering.
Historical case-insensitive `INHERIT` and blank numeric defaults retain their
original meaning and stored text. An unavailable mathematical colormap produces
an owned error; it cannot silently retain another palette and report success.
Available maps still come from the original Octave colormap facility.

A fresh historical XYZ representation starts with the existing Viewer's spatial
defaults and native bounds fit. A previously active v4 normalized camera or clip
box cannot place this raw-coordinate geometry off screen. Existing representation
Sync/reopen retains its own saved spatial state. Native parallel scale maps to the
existing Viewer `orthographic_height` as twice the parallel scale; restore applies
the inverse conversion. Camera events carry round-trip double precision. These
repairs preserve the legacy frontend, scientific source and existing public API.

Configuration-title edits for an existing 2D Variant now update its canonical
PlotSpec title through the original specification owner before the config value
is committed. The normal Title and labels dialog and public title/config setters
therefore agree with historical Octave rendering. Explicit multi-panel axis labels
remain more specific than graph-wide label fallbacks in the v4 effective-spec
projection; a panel-local override can still replace that panel's label.
Scientific Dataset, series and panel identities are preserved.

## Historical 2D line opacity and panel metadata

For historical v3 Octave 2D output, partial line opacity uses the existing
GNUplot Cairo exporter. The adapter changes only native style color commands
to GNUplot ARGB; scientific inline binary records, coordinates, axes and layout
remain owned by the original Octave/GNUplot path. PNG, SVG and PDF exports use
actual source-over compositing, including overlapping curves. Opacity zero is
transparent; one retains the existing opaque export path. Hidden lines do not
participate. The transport restores line colors/markers and scientific arrays,
removes private temporary files, and publishes the target only after successful
completion. A selected toolkit without a native RGBA line facility is refused
explicitly for partial line opacity. Current v4 Native2D opacity already used
Cairo and retains that implementation.

Legacy multi-panel metadata identifies the scientific primary panel first and
excludes native and custom legend axes. Original source/display units remain
available to axis controls. Region Selection API v1 continues to report its
existing multi-panel topology restriction explicitly.
