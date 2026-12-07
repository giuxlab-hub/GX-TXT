## DEV112 P012

- 3D Workbench keeps trajectory and field layers when capturing or restoring a camera view. Workspace Save records their source bindings for reopening.

- Workspace checkpoints retain the canonical Dataset binding when importing geometry and deriving a mesh. This also restores geometry export and publication from the saved document.

- Opening 3D Workbench from the Viewers catalog now creates the first Workspace in a fresh Session.

## 0.3.5 — DEV111-P023-EXP01 (review only)

Reuse shared resident Sketch display bindings and revision-safe quick-open metadata. Saved native curves survive editor close; exact Native2D/P017 ownership remains unchanged. This experimental package is not accepted or authorized for installation.

## 0.3.4 — DEV111-P022

- Keep the saved Sketch visibly represented in Native3D after closing its editor.
- Restore associated saved displays from exact Documents; reopen the original Sketch and History.
- Use CORE revision-guarded, explicitly prepared display snapshots with physical unit conversion.
- Keep native editing in the shared projected Canvas and reject mismatched borrowed coordinate units.

## 0.3.3 — DEV111-P021

- Edit the shared Sketch directly in the existing Native3D Canvas.
- Preserve pending constructions, explicit close decisions and associated Sketch save/dirty state.
- Retain native geometry, constraint, History and publication authorities.

## DEV111-P017 — shared native History

Replace private Undo/Redo stacks, recipe recording and per-operation Document /
recovery writes with the public CORE native History context. Preserve the
manual scientific owner, exact geometry, existing operations and generated host
delegation. Explicit Save/Close and legacy extension revision boundaries drain
persistence; normal accepted operations and Undo/Redo use RAM. Import preserves
old scientific recipes and private checkpoints, with an exact protected legacy
payload resource. Shared timeline controls replace private History ownership.

## 0.3.1 — 2026-10-17

Declare distinct native-resolution scientific catalog artwork, short title and semantic group through the existing Viewer Provider descriptor.


## 0.2.0 (dev097)

Native comparison reports, tables and Dataset publication consume public CORE
statistical records. Native3D uses Numeric reductions and records 3D or section
metric/sampling semantics. Preserve legacy field IDs; correct section path units
and unsigned distance labels. Keep old receipts inspectable with explicit refresh
before new publication. Runtime recipe/recovery/publication versions follow the
module catalog.

### 0.3.2 — DEV111-P020

Add finite Sketch create/open/close actions using the public managed CORE Sketch, current working plane/unit, existing parent association and native History. Existing 3D geometry operations are preserved.
