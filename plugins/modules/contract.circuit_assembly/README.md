<!-- SPDX-License-Identifier: GPL-3.0-only -->

# Circuit Assembly Dataset

The `circuit.assembly` contract stores a versioned reference graph for one
piece of equipment. Circuit Assembly Workbench opens the graph for editing.
Circuit Assembly Preview in Dataset Browser shows the resource inventory,
revision status and association counts. Other GX-TXT tools can activate
`CIRCUIT_ASSEMBLY_API_v1` through the module registry.

## Contract version 1

The canonical representation is UTF-8 JSON with media type
`application/json` and schema `gxtxt.circuit_assembly.v1`. Version 1 requires
`schema`, integer `version`, Dataset `id`, display `title`, coordinate
`frame`, and the ordered arrays `resources`, `objects` and `associations`.
The frame is right-handed, length is in millimetres, and an unrotated PCB
has its top face toward +Z. There is an optional `diagnostics` array with
source IDs and human-readable explanations.

| Collection | Required fields | Additional fields and meaning |
|---|---|---|
| Resource | `id`, `kind`, `role`, `contract`, `sha256` and the address for its kind | Display `label` and `format` |
| Object | `id`, `kind`, `label` | `resource`, original `entity`, identifying `collection`, `parent`, `transform_mm`, `placement_evidence` |
| Association | `id`, `kind`, `from`, `to`, `state`, `evidence` | A direction belongs to the relation, even when both objects are electrically connected |

A `dataset` resource addresses a Dataset in the active experiment by
`dataset_id`. An `experiment_dataset` adds `experiment_id` and resolves only
inside the same registered Project. A `library` resource uses `library_id`,
`entry_id` and the retained entry `revision` when available. Resources carry a
SHA-256 revision in every case. Reference addresses and revisions stay in the
graph if a source is missing or superseded. Absolute file paths and original
file bytes are excluded.

The object identity is derived from the source address, its entity and
containment identity at discovery. Use the resulting ID as the persisted
physical handle. It survives resaving, association review and explicit
placement edits. Native PCB component and pad IDs prefer a published CAD
UUID. A reassigned source identity may create a new object for review.
Manually added instances use an operator-chosen instance key within the
assembly. Separate instances can reference the same original model.

A placement is an optional invertible homogeneous matrix with 16 numeric
entries in column-major order. Translation is in millimetres relative to the
parent. With no parent it is relative to the assembly frame. With no matrix
the source coordinates are used. Containment is acyclic and independent of
electrical connectivity. Placement evidence records a source or a stated
assumption. The tool does not infer a common datum between separate
mechanical models.

Associations have stable IDs derived from kind and ordered endpoints. An
endpoint can be a resource or an object. Multiple links are valid, including
links from one terminal to several footprint pads, several simulations to one
schematic, and several geometry sources to one physical instance. States are
`proposed`, `confirmed` and `rejected`. The latter two remain in the graph
when candidate discovery is rerun. `confirmed` includes relationships directly
declared by sources as well as operator-confirmed links. Use the edge evidence
to distinguish these cases.

### Candidate discovery

The native worker indexes PCB, CAD and SPICE resources. It uses explicit
source provenance for simulation results and preserves the source scope of
each net. Cross-document candidates use shared schematic IDs, component
references and footprint evidence, explicit pad numbering, manufacturer part
numbers and SPICE top-level names. Cable endpoint proposals use declared
terminal labels. Multiple candidates remain visible for review. A user can
confirm, reject, reconsider or manually add multiple associations. Matching
does not establish electrical equivalence between a schematic and the PCB.

### Public operations and persistence

Activate the service with
`modulePublicApiActivate contract.circuit_assembly CIRCUIT_ASSEMBLY_API_v1`.
The public namespace is `::GX::CircuitAssembly`.

| Operation | Inputs and outputs |
|---|---|
| `apiInfo` | Contract, service version and operation inventory |
| `discover ?ids?` | Current Session resource descriptors and canonical revision pins |
| `read id` | Decoded `graph`, canonical `json`, `dataset_id` and `sha256` |
| `propose id title ?ids? ?rows?` | Canonical draft JSON for the chosen source descriptors |
| `edit json fields` | Updated draft. Operations include review, associate, add_resource, add_instance, placement, repin and refresh |
| `save json ?expected?` | Original Dataset publication receipt. Existing assemblies require their previously read SHA-256 |
| `resolve resource` | Current, missing, superseded or unavailable resource status |
| `scene json ?callback?` | A retained, read-only native scene. The callback form runs preparation through CORE-managed background jobs |

Dataset File Publication validates ownership, stores the graph and records the
local Dataset provenance. The compare-and-swap revision protects against stale
edits from a second Workbench. A pin update returns affected confirmed links
to review. Explicit decoders and contract version changes are required for
future incompatible schemas.

## Workbench

Open a saved Circuit Assembly directly from Dataset Browser, or open Circuit
Assembly Workbench from the Viewers menu. **New** starts a draft from the
selected sources. Use **Resources** to add and inspect sources, **Instances**
to add objects and set placement, and **Associations** to search and review
links. **Save** commits the graph. The selected 3D part displays its name and
persistent ID and is selected in the Instances table.

Use **Inspect** with a selected component, board or mechanical object to open
the Component Editor, the PCB preview or an independent 3D preview. An
unlinked PCB placement opens a component draft. Its source instance remains
in the PCB Dataset. Use **Hide enclosure** to reach internal geometry while
retaining the current camera.

The Assembly 3D tab uses the existing Native3D component for fit, orbit, pan,
zoom and picking. The renderer combines source geometry with derived PCB
profiles, footprint pads, and cable centre lines. Installed source STEP
models and finite transforms are used when associated. For nominal packages,
the worker aligns numbered leads to the PCB pad pattern with a rigid fit and
rejects incompatible patterns. Bare test lands and mounting holes remain
board features. The two outer PCB surfaces can show CAM copper and
silkscreen at the display resolution. The PCB preview provides individual
layers and the original source-vector information.

Derived scene layers persist in `cache/circuit_assembly` under each Session.
The cache key includes the worker, the available package catalogue, source pins, display placements and approved
geometry and component definitions. Reviewing an electrical edge or changing
the assembly title leaves the existing scene eligible for reuse. Separate
geometry variants are retained with no Workbench size or entry-count cap.
Original geometry remains under its source Dataset authority.

The installed Workbench uses Interface Builder for presentation and a compiled
C++20 contract service for discovery, validation and geometry. Independent
source parsing uses up to four concurrent tasks. The accompanying C++ Workspace
author project exercises the same evidence classifier through the restricted
SDK. Full graph processing remains in the contract service because the
restricted author runtime does not have the Dataset owner and retained-file
operations needed by the Workbench.
