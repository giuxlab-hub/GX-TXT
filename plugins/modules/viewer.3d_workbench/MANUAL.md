# 3D Workbench

This legacy Viewer is deprecated and remains functional for existing
`workbench3d.document.v1` Workspaces and their original Curve Workbench return
receipts. The staged successor is
`viewer.scientific_3d_workbench/scientific_3d_workbench`; its dev109 parity and
installed acceptance are still in progress. Keep using the legacy Viewer for
existing work until the successor compatibility gates are verified. No automatic
migration or loss of the original owner is implied.

**Compare complete geometry / deviations…** captures a named reference/target
comparison through Native. Inspect RMS, sampled Hausdorff/closest, exact Native
area/defined-volume differences, complete bounds and scientific policies. Source
changes make the result stale; Refresh explicitly. Scientific vertex budgets are
independent of display LOD, and B-Rep tessellation quality/limits are explicit.
Publish deviations uses the requested public Dataset ID, normal storage/Schema
and provenance, bounded row batches and standard Preview/consumer workflows.
Reference/construction geometry may participate in inspection. Unit conversion
reexpresses dimensional comparison parameters; captured metrics remain stale
until an explicit refresh. Compare/capture/refresh each has one Undo.

**Selection Sets / Layers / Saved Views…** manages three distinct persistent
records. Sets capture logical objects or explicit B-Rep vertex/edge/face anchors;
changes mark captured references stale rather than remapping them. Use Edit and
Recapture to repair the chosen Set. Activate selects its current logical rows.
Layers independently control color, opacity, visibility, selectability and edit
locks; locks apply to public Native3D geometry calls. Groups remain transform
containers. Names such as inlet/walls do not impose external solver semantics.

Saved Views capture camera/projection, background, clipping, working plane,
object visibility/styles and Layer presentation. Restore preserves complete
scientific geometry. Missing object/Layer references and changed coordinate units
reject before mutation; recapture explicitly after coordinate conversion.

Details includes shared regular/construction/reference roles. Native owns object
roles; copies and document/resource restore preserve them. All roles remain
available for inspection and constraints. Normal Dataset publication rejects
reference/construction results; explicitly create a regular copy when intended.
Role changes have one Undo.

**Scientific Recipe Recorder…** displays accepted semantic operations, validates
sources/APIs/plugins/units and replays through one staged Native transaction.
Export as Python, run unchanged in Script Workspace, and package the same source
with Builder profile W for invocation through **Extensions…**. Recipes retain
Session-owned scientific resources; move/copy their Session through normal APIs.
Extensions support structured primitive creation, translation/rotation/scale,
identity, deletion and recipe proposals with full candidate-scene rollback.

The Workbench uses the shared CORE Native3D host, isolated worker and OCCT
kernel. Exact B-Rep solids and complete meshes remain unpublished Interactive
Document resources until **Publish selected as Dataset…** is used. A typed
object tree distinguishes B-Rep and mesh records.

Choose an ordered X/Y Dataset with both coordinate units matching the explicit
working unit (initially mm). Choose the working plane in the shared view controls
and apply it before loading a closed profile. Enter a signed distance, choose
New/Join/Cut/Intersect and an unlocked B-Rep target where needed. Preview and
Accept use the same retained CORE result. Cancel removes the preview.

Box and Cylinder use the public analytical solid APIs. Shared navigation,
navcube, presentation and transform gizmos use the existing Native3D host.
Accepted geometry is stored as complete owned STEP resources for exact solids
and Float64 VTP resources for meshes. Local coordinates and the separate world
placement are retained without the Float32 rounding imposed by binary STL.
The separate STL display artifact is a derived presentation, not the mesh source
used for Document or History restoration. Existing saved STL/OBJ mesh resources
remain readable; reopening them cannot recover precision already lost when they
were written. STEP input is converted from millimetres back to the document
working unit on restore.
Undo/Redo store at most 32 semantic snapshots and recipes at most 128 operations.
Acknowledged body/profile/group/constraint/measurement allocation counters are
stored separately from undo snapshots. Undo retires committed logical IDs, and
new objects after undo/reopen receive unused IDs. A failed uncommitted action can
retry its pending ID. Older documents seed counters from retained snapshots.

Publication preserves the requested public Dataset ID, checks collisions and
uses the normal Dataset File Publication and Metadata APIs. STEP produces
`model.cad`; STL/VTP produces `geometry.mesh`. Tessellated output is derived
from the full B-Rep with explicit budgets and never from its display preview.

The current controller also provides shared typed forms for coordinate
transforms, complete tessellation, clean/weld/orient/heal, clipping/capping and
analytical sections. Profile and section lines render through complete Native3D
VTP resources. Group creation preserves logical object IDs; group transforms
use one CORE group placement and duplication uses atomic subtree copy.

Working-unit conversion uses Unit Registry and public coordinate rescaling.
It changes local coordinate numbers and translations while preserving physical
rotation/scale separately. Reset after conversion retains physical size in the
new unit. Profile intake can explicitly convert compatible Dataset coordinates
through an unpublished Dataset Transform; missing units require an explicit
assumption. Sources remain unchanged.

Constraint definitions are persisted and listed with references, target,
status, residual and tolerance. Fixed, point, line, plane, surface and axis
constraints use the public CORE solver. CORE can satisfy a target while leaving
degrees of freedom; this is reported as underdetermined. Incompatible sets
retain source geometry. Constrained group movement currently requires removing
or solving the relevant object constraints first.

Measurements use all twelve CORE kinds, explicit world/local points and working
units (angular results are radians). Supported value/marker annotations use
the shared Native3D presentation. A measurement retains its source snapshot;
inspection marks it stale if that geometry or a referenced surface changes.
Stale/missing records retain their previous value, while their Native markers and
value annotations stay hidden. **Inspect measurements…** offers explicit
**Refresh selected against current geometry** and **Delete selected measurements**.
Refresh resolves all selected anchors through CORE before saving any values;
invalid or missing topology aborts the entire action. Delete removes only the
selected records and their own annotations. Each action has one undo boundary.
Working-unit conversion also converts saved length anchors, plane origins and
length results; refreshed geometry references remain an explicit inspection step.

**Publish selected measurements as Dataset…** publishes a current inspection
table through the common Dataset Publication v2 writer. Enter the public Dataset
name/ID and choose Auto/CSV/HDF5. The requested ID is preserved and collisions
remain explicit. Stale or missing measurements require refresh before publication.
Rows contain stable measurement/object IDs, kind, value, unit, complete geometry
fingerprint, captured anchors and world placement. The numeric value variable has
a schema unit when selected measurements share one unit; mixed reports retain
their units in the explicit per-row unit column. Metadata retains document
revision, original real Dataset IDs and source fingerprints, including unpublished
unit-normalization Transform views. Shared Dataset Preview and normal Session
consumers can open the resulting Dataset. Anchor specifications are data-only
Tcl list/dictionary notation, declared in metadata; they are never executed.

Actions verify presentation staging before checkpointing the authoritative
document. A failed checkpoint restores the document-facing model, view, recipe
and undo state for retry. Resource cleanup follows a successful commit; cleanup
failure is reported as pending while preserving the committed action and undo.

**Combine B-Rep bodies…** previews Join, Cut or Intersect using an explicit target
and ordered tool IDs. Select bodies with Ctrl in the tree to prefill the form.
Combine requires validated closed B-Rep solids. Triangle meshes use their
separate mesh operations. Sources stay unchanged during review; Cancel disposes
only the preview. Accept transfers the identical reviewed Native result with
frozen source/provenance records. Choose a new derived body (default) or explicit
target replacement, and whether to keep tool bodies. One Undo restores target
and removed tools. Referenced constraints become stale/missing when replacement
or tool removal invalidates their geometry.

**Import mesh / CAD Dataset…** consumes a logical Session Dataset through the
public Native3D intake API. It owns complete geometry locally without changing or
publishing a Dataset. STEP uses embedded units. STL/OBJ/VTP use published mesh
unit metadata, or the explicitly chosen input-unit assumption when none exists.
Working-unit conversion, original SHA/resource and source ID remain in the
result provenance and survive save/reopen. Intake has one Undo boundary.

Undo and Redo hydrate a separate retained Native scene and verify presentation
before checkpointing history. A failed restore/checkpoint retains the original
live scene, authoritative document, history and settings for retry. Old scene
cleanup occurs after a successful commit and a cleanup error is reported visibly.

**Append / merge / stitch / bridge meshes…** derives a new complete mesh from
explicit source choices, preserving both sources and recording their snapshots
in one undo action. Tolerances use current working-coordinate units; Bridge uses
a positive maximum gap and requires compatible unambiguous open boundaries.
The Edit chooser adds **mesh_heal_seam** for exactly two compatible boundaries,
**mesh_lod** for an explicit derived reduced mesh, and **align_three_points** for
three congruent local/world point pairs with a positive alignment tolerance.
Rigid alignment derives an independent result and leaves its source available.

**mesh_boundaries** and **mesh_intersection_pairs** open a read-only inspector
with exact complete counts, bounded source identities/world coordinates and
visible truncation status. Inspection adds no document/history action. The
inspector supports vertical/horizontal navigation and Escape/Close. Append and
Merge remain separate from Boolean Combine; disconnected closed components
retain CORE's explicitly undefined volume status.

**Extrusion targets / keep tool…** accepts an explicit ordered list of unlocked
B-Rep target IDs (Ctrl-select tree rows to prefill), plus a separate keep-tool
choice. Empty targets use the main target control. The main New/Join/Cut/Intersect
mode and signed distance still define the operation. New creates one local body;
other modes review an independent CORE Boolean result for every target. All
results and the optional separate extruded tool are displayed before acceptance.
Cancel preserves every accepted source. Accept transfers the reviewed Native
results with frozen profile/target provenance in one checkpoint/undo action.
A failed checkpoint retains all preview bodies for retry. Replacement invalidates
attached constraint topology explicitly. No Dataset is created unless published.

The shared CORE recovery journal retains a consistent semantic checkpoint and a
separate last explicitly saved state, including owned solid/mesh resources,
source identities and operation provenance. After an unclean exit, the recovery
dialog offers **Recover**, **Open last saved state** and revision/receipt details.
Cancel leaves the saved Session untouched. Recover does not advance the saved
snapshot. **Save Workbench state**, Session Save and normal close compact valid
journals and mark them clean. Corrupt journals remain visible as warnings while
normal scientific Document open/save/close stays usable. A recovery-write failure
after acceptance explicitly reports that the geometry action committed and keeps
the preceding consistent checkpoint. Failed scientific or authoritative Document
staging does not advance recovery. Large geometry stays in content-addressed
owned resources protected by valid saved/checkpoint references.
See [CORE recovery API](../../../docs/api/WORKBENCH_RECOVERY_API_v1.md).

**Interactive Documents…** opens the shared owner/revision browser. Explicit
reviewed deletion closes the selected Document's live Native scope/renderer and
cleans unreferenced owned resources and recovery state. Other Documents, source
Datasets and published results remain available. Published provenance resources
survive as read-only retained resources. A changed revision or Session invalidates
the dialog's captured review; Refresh before confirming a new deletion.


## Native geometry and exports

**Export scientific animation/video…** uses the visible geometry at each selected
timeline sample. Without an enabled scientific figure, the caption requires
nonzero extent on X, Y and Z. On failure the dialog identifies the zero-based
source frame. [Scientific video export contract](../../../docs/api/SCIENTIFIC_VIDEO_EXPORT_API_v1.md)

The complete profile/plane/extrude, transforms/gizmos/group/alignment/constraint, B-Rep Combine, section, measurement/area/volume, tessellate/diagnose/clean/weld/orient/boundaries/intersections/clip-cap workflow is implemented through the shared Native3D host and public scoped CORE geometry API. Escape cancels an active native gesture at a coalesced worker-idle boundary before rebuilding presentation, preserves the authoritative document/history, and ignores its stale release. Orbit/pan/zoom/NavCube remain shared viewer actions; numeric alternatives use the same geometry authority.

Compare supports complete surfaces and sections in an explicit common plane. Section reports store captured contours, plane origin/normal/U axis, chaining tolerance, working units and bounded plane-XY projected distances; unit conversion makes old results stale until Refresh. Sampled RMS/Hausdorff are explicitly sampled science, independent of display LOD; closest section/curve policies are recorded.

Export geometry… discovers the official STEP/STL/VTP exporter and its shared tessellation quality/resource limits. Native/OCCT/VTK writes complete world geometry with declared units; a `.gxtxt.json` sidecar records logical identity, role, source provenance/SHA and tessellation. Atomic create-only publication rejects geometry or sidecar collisions without overwriting either file. Publish selected as Dataset… uses the same official provider and normal Dataset APIs, preserving the requested public ID (`model.cad` for STEP; `geometry.mesh` for STL/VTP). Reference/construction objects are excluded by default. The normal generic Native3D Viewer and Workbench Dataset intake consume the real published ID/SHA with explicit unit conversion, preserving canonical bytes. Restore reconstructs authoritative presentation layers before restoring measurement markers, including a Session saved only through the Workbench.

### Scientific comparison reports

Surface and section comparisons show shared CORE statistical labels and units.
The reported RMS and Hausdorff values describe the explicitly sampled vertices or
section points and the recorded projection/tessellation policy. They do not imply
regression inference or continuous-surface extrema. A saved historical receipt
without versioned semantics stays visible as **Refresh required**; refresh it
before publishing a new scientific report.

Section exports keep the `position` and `signed_residual` variable IDs and
values. Their labels state the actual meaning: physical section path distance
in the working unit and unsigned nearest-curve distance. The latter retains its
legacy field name for compatibility. Existing published Datasets are unchanged.


## Edit a section or projection in Curve Workbench

Select one accepted body, set and apply the physical working plane, then choose
**Edit section in Curve Workbench…** or **Edit projection in Curve Workbench…**.
The selected body, original 3D Workspace, geometry SHA, units and normalized plane
are captured explicitly. The source remains unchanged. A section is an actual
planar intersection; projection discards depth and can overlap. A closed solid
without an editable boundary reports this limitation instead of inventing one.

Curve Workbench opens retained editable contours plus its calibrated reference
image. Edit their true parameters or add valid retained curves in the same unit.
**Accept → 3D** first retains an accepted planar result, then commits a new profile
through this originating Workbench's existing transaction and History. The
original body stays available. Undo/Redo acts on the returned profile normally;
extrusion or replacing a body remains a separate explicit operation.

A changed/deleted/replaced origin rejects the return. Cancel preserves original
science. If the planar result committed but the destination failed, the accepted
planar result remains retained and **Commit staged result →3D** offers an explicit
retry. These are two owner transactions; GX-TXT does not claim an atomic commit
across both Documents. Reopening uses the actual captured Workspace ID.
See [origin, resources, units and failure contract](../../../docs/api/NATIVE_3D_PLANAR_RETURN_v1.md).

The existing editable host can also be mounted in a caller-owned frame through
[Native3D GUI Host](../../../docs/api/NATIVE_3D_GUI_HOST_API_v1.md). It remains the
same exclusive controller/worker with real editing tools, camera and selection.

## Managed transparent image on a planar face

Retain an extracted or composited RGBA PNG in the current Session. Click the
actual planar face of an owned solid, then choose **Managed image on picked
face…**. Select its retained image and enter explicit decorative width/height in
the displayed Workbench unit, rotation in radians and optional U/V flips. Apply
keeps transparent pixels transparent and clips the image to the actual coplanar
face. The native resolver preserves source face identity rather than trusting a
rendered display cell number. A stale view or changed Workspace requires a new
pick. **Remove selected object's image**, Undo/Redo and Session reopen use the
existing object style and History. The original solid and original image remain
unchanged. Explicit decorative resizing does not change source calibration.

See the [managed image, physical placement and limitations contract](../../../docs/api/NATIVE3D_MANAGED_TEXTURE_v1.md)
and [managed raster composition](../../../docs/api/NATIVE2D_RASTER_COMPOSITION.md).
Only one planar assignment per object is exposed here; curved wrapping and CAM
are separate capabilities, not implied by this operation.

### Native CORE History (DEV111-P017)

The existing scientific Workbench owner now uses the public CORE History
service. A successful operation is immediately accepted in RAM and available to
Undo/Redo. Acceptance and durable persistence are distinct: the History status
reports accepted and durable revisions, pending work and write errors. CORE
persists ordered journals on its background worker. No Tcl/Tk or scientific
Native3D callbacks run on that worker.

The original manual Viewer places CORE's Description / History strip below its
scientific view. It provides grouped operation rows, read-only browsing,
Undo/Redo, return to latest, explicit branching, clear confirmation and Details.
The sidebar visibility control restores a hidden strip. Generated scientific3D
hosts retain their existing architecture and delegate scientific Undo/Redo to
this same owner. The manual module does not own a second timeline or disk queue.

Save and normal Close drain accepted work and project the compatible complete
History into the existing Interactive Document. History retains every accepted
step up to CORE's explicit 4,096-step / 8 MiB bound; it no longer drops steps at
the former private 32-state Undo cap. Legacy checkpoints and recipe fields are
imported, and the exact former payload is retained in a managed Document
resource with its scientific dependencies. An import that exceeds the complete
retention bound fails visibly while preserving the saved source; it never
silently trims History. Explicit recovery can restore accepted journal state
that was not yet projected into the saved Document.

Native3D geometry hydration, scientific validation and current-state capture
remain on their existing owning thread. Explicit recipe export, Save/Close,
resource collection and legacy Workbench Extension revision handoffs can still
perform synchronous work proportional to the retained data. These are explicit
compatibility boundaries, rather than the ordinary GUI operation submission
path. Executable recipe export follows the active cursor; full Workspace
History still preserves Redo future steps.

The public CORE integration uses `scientificHistoryContextAttach`,
`scientificHistoryContextSetParent`, operation/state/status/navigation/flush
APIs and `scientificHistoryContextClose`. See the framework's
[CORE History service documentation](../../../docs/CORE_HISTORY_SERVICE_P017.md).

## Editable Sketch on the 3D working plane (DEV111-P021)

The Sketch menu creates or opens exact geometry directly inside the existing
Native3D viewport. Choose the scientific working plane first. The transparent
on-top grid, curves, controls, constraints and dimensions share that Canvas.
There is no mandatory second planar window. CAD overlays are editing feedback,
not depth-tested solids; the native Navigation Cube stays above them.

Use the shared Sketch tools panel for construction, selection and editing.
Finish completes an eligible construction and returns to Select. An incomplete
proposal stays available for correction or Cancel. Escape cancels; Alt/Space-drag
orbits, with Shift to pan; the wheel uses the existing native camera navigation.
The native Fit operation focuses the declared plane when opening a Sketch.

Undo/Redo and Save use P017 CORE History. Save rejects a pending edit rather
than silently discarding it. Close offers Finish, discard staged edit, or keep
open when necessary. The containing Workspace also detects a pending/dirty
associated Sketch. The parent Document retains the Sketch Document identity.
Length units and exact Native2D definitions remain authoritative.


### Saved Sketch display (P022)

Close Sketch saves the exact Document and keeps a derived, read-only 3D drawing
in the existing viewport. The closed drawing uses Native3D depth and occlusion;
active editing feedback remains the transparent, always-on-top CAD overlay.
Open associated Sketch restores that Document's defining geometry and P017 History.
Creating another Sketch retains the earlier saved drawing. Opening an already
active Sketch leaves its editor and staged state in place.

The display snapshot is prepared at close/Document restoration, never on pointer
motion. It is bounded visual sampling of the exact source, not scientific export,
measurement geometry or another canonical model. Source constraints and dimensions
remain in the Sketch Document and appear when its editor is reopened.

Close the Sketch editor before converting the Workbench length unit. Saved
Sketch displays use the public CORE unit conversion. Editing a borrowed viewport
requires matching working coordinate units; restore the original Workbench unit
before editing a Sketch saved with another scale. No source unit is changed
implicitly. Close with an unfinished construction still offers Finish, discard
only the staged proposal, or Cancel.


## DEV111-P023-EXP01 review-only integration

Saved associated Sketches can remain selectable native scene resources while the
editor is closed. Opening uses the same scientific Document. Native curves have
scene depth; grid, handles and annotations remain editing overlays. Unsupported
styles/high magnification use the existing faithful overlay. Consult the EXP01
API/development reports for cache limits and known paint-latency/recovery gaps.
This is an isolated experiment, not an installed or accepted production release.

## Saved camera views and external layers

Capture Saved View records the camera and view settings, including clipping. Restoring it keeps the current trajectory,
field and CAD layers, including layers added after capture. Use Workspace Save
to retain external layer bindings and scalar attributes for the next opening.
Each Workspace restores its own bindings and checks their original sources.

For an older Session whose Viewer manifest still holds external layers for one
identifiable Workspace, open that Workspace and save it to retain the bindings
there. If several historical Workspaces could own the same unassigned layers,
the Workbench reports the ambiguity. A missing or changed scientific source
requires the original matching resource before its layer can be restored.
