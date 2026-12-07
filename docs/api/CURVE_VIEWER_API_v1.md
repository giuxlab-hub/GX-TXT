# CURVE_VIEWER_API_v1

Version 1 is the compatibility API of `viewer.curve_viewer`. Its Tcl entrypoint
is `api/curve_viewer_api_v1.tcl` and its namespace is `::GX::CurveViewer`.
Presentation and Workspace edits preserve canonical source Datasets. Use the
[Curve Viewer v2 API](../../plugins/modules/viewer.curve_viewer/CURVE_VIEWER_API_v2.md)
for renderer receipts and explicit Plot publication.

## All non-underscore host calls

| Exact namespaced signature | Return / effect |
|---|---|
| `datasetIds` | Registry IDs with at least two rank-one Variables whose dtype is not literal string; this discovery heuristic is not full numeric/admission validation |
| `open ?context={}?` | Opens/focuses `.curve_viewer`, returns its Tk path; may start asynchronous saved-source restoration |
| `viewerDispatch action scene` | open/rerender only; delegates scene.open_context (default empty) to open; returns Tk path |
| `add w record ?token=""? ?prepared={}?` | Adopts one canonical series into the owned 2D Plot v4 draft, returns the adopted ID and closes the supplied token. Declining a History branch raises `GX HISTORY EDIT_CANCELLED` and leaves the token with its caller. |
| `snapshot w` | Raises `GXTXT CURVE_VIEWER LEGACY_SNAPSHOT_UNAVAILABLE` for the Plot v4 Viewer. Use the v2 `nativeReceipt w` operation for the live renderer receipt. |
| `workspaceValidate payload` | Checks required payload keys/version; no meaningful success receipt beyond normal Tcl return |
| `workspaceOpen id` | Activates this API and opens the named existing Workspace, returns Tk path |

The Workspace provider declares the last two calls. The registered
`datasetIds` operation is available to Python and Octave. The Tk/window
operations require the owning GUI host. Native, Curve Source and Plot SDK
grants have separate contracts.

## Context and lifetime

`open` requires Tk and an active Session. For a new Viewer window,
`workspace_id new` starts an empty draft and `workspace_name` names it for
Workspace Save. A saved Workspace ID opens that document through its owner.
Use `plot_ref` to start from a source Plot. When a Viewer window already
exists, `open` raises it and returns its path. Use the Workspace host to
switch documents with its pending-work and dirty-state handling.

The Viewer owns its live presentation and checks the captured Session for
renderer receipt requests. Dataset Catalog changes validate live source
identities and mark changed sources unavailable. Closing releases the Viewer’s
pending loading, subscriptions and native presentation through their owners.

## Source record and add ownership

`add` takes an inert record with a canonical Dataset ID and stable X/Y Variable
IDs under `request`. The compatibility adapter accepts the original filters,
row ordinals and display-budget option. It maps supported styles and visibility
to a Plot v4 series. Unsupported options, styles and visible direction markers
raise an error.

Plot v4 reads the canonical source and owns the rendering. The optional
`prepared` argument remains available for caller compatibility. Existing
prepared geometry stays with its original owner. On adoption, the call returns
the supplied series ID or a generated ID and closes the supplied Curve Source
token.

When a user declines to branch Scientific History, the call raises
`GX HISTORY EDIT_CANCELLED`. The draft and redo steps remain available, and the
caller can continue to use or close its token. Ordinary render or validation
errors also leave token ownership with the caller. Successful adoption edits
the Plot draft and records History. Explicit Graph publication and Workspace
Save use their own operations.

## Renderer receipts and Workspace persistence

The legacy `snapshot` command raises
`GXTXT CURVE_VIEWER LEGACY_SNAPSHOT_UNAVAILABLE`. Activate
`CURVE_VIEWER_API_v2` and call `nativeReceipt` once the Viewer has rendered a
valid source. The result is the live Native2D widget or Native3D draft-host
receipt. For canonical scientific values, use the Dataset or Curve Source API.

Current Plot v4 Workspace Save writes format version 2. Its required keys are
`draft`, `published_ref`, `source_pins`, `next`, `layout` and `view_axes`.
The legacy format version 1 requires `records`, `next`, `presentation` and
`view_requested`. An existing version-1 Workspace opens read-only. Its
explicit conversion creates a new Plot Workspace when the original records
can be faithfully represented.

`workspaceValidate` checks the format version and presence of its required
keys. Actual decoding, Dataset admission, and source/revision checks happen
through the Workspace and Plot owners during open, restore and Save.

## Source-backed activation example

Run this in the Tk host with a Session open and the Curve Viewer closed. Set `datasetId`, `xVariableId` and
`yVariableId` to an existing canonical Dataset and its numeric X/Y Variable IDs.

```tcl
::GX::modulePublicApiActivate viewer.curve_viewer CURVE_VIEWER_API_v1
set w [::GX::CurveViewer::open [dict create workspace_id new workspace_name {Inspection draft}]]
set request [dict create dataset_id $datasetId x_variable_id $xVariableId y_variable_id $yVariableId]
set seriesId [::GX::CurveViewer::add $w [dict create request $request name {Measured curve}]]
::GX::modulePublicApiActivate viewer.curve_viewer CURVE_VIEWER_API_v2
set receipt [::GX::CurveViewer::nativeReceipt $w]
```
