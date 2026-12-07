<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Perfboard Dataset v1

The canonical Dataset contract is `electronics.perfboard`, format `json`.
The UTF-8 payload declares `schema=gxtxt.perfboard.v1`, integer `version=1`,
an identifier, title and `units=mm`. Canonical geometry is parametric and has
no dependence on mesh cache files.

| Field | Representation |
|---|---|
| `boards` | Ordered nonempty board records with persistent IDs, row/column counts, pitch, substrate/copper thicknesses, finished hole/pad diameters, top Z, substrate, pattern and the isolated rows in a mixed pattern |
| `parts` | Unique placed references, value, body style and optional dimensions, ordered pin-to-hole mappings, optional original terminal coordinates, optional pinned Scientific Library identity and nominal package recipe |
| `links` | Unique routed conductors with two pad endpoints, material, optional jacket and route waypoints. A Cable link references the original Cable Dataset and its SHA-256, with a specific one-based conductor and the available nominal routing dimensions |
| `cuts` | Hole keys identifying an open span to the next hole in that row |
| `assignments` | Optional intended electrical net names at individual holes |
| `standoffs` | Four-corner M2 stack support selection, with spacers drawn between facing board surfaces. Stock profiles include 40 and 60 mm in brass and nylon |
| `materials` | Nominal or representative material declarations. Source links and applicability accompany documented properties. Uncharacterized grades remain partial |

Coordinates use physical millimetres. X increases with the column index, Y
increases with the row index, and Z points from the solder side toward
components. The first grid centre is (0,0) on every board. Hole keys have
the format `board:row:column`, with one-based row and column numbers. Four
corner bores are mechanical. Copper geometry uses circular annuli and the
specified copper thickness. Board overall size is column count × pitch by
row count × pitch. Components mount on top and each route terminates on the
underside. Route waypoints are stored in assembly coordinates. Changes to
stack height move board-bound endpoints while preserving the explicit
waypoints. Review clearances after changing the stack.

Component placement fits a planar translation and rotation to the selected
hole pattern and the available nominal terminal coordinates. The native
package library generates the body surfaces when a package recipe is present.
A C++ lead-forming step joins the original terminals to the bores. Manual
parts can supply an axial, LED, header, or rectangular body with dimensions.
Solder fillets, hardware and cable jackets are nominal geometric models.
The Cable API remains the owner of the source cable's full construction and
electrical properties. Each routed conductor has a separate connection
definition in the Perfboard Dataset.

Electrical verification computes the connected pad groups from actual
conductive spans, cut strips and explicit wires or solder links. Coincident
3D geometry does not create an electrical connection. Intended net labels
expose disconnected groups or multiple labels joined by copper. Unlabeled
single-terminal groups are reported. This verifies declared connectivity.
Physical clearances, solder wetting and manufacturing continuity require
separate engineering checks.

The material catalog includes a representative FR-4 thermal reference with
its applicability stated explicitly, nominal Cu-ETP bulk properties, and
the SAC305 composition, melting range, and bulk thermal and electrical properties. Estimated copper DC resistance
uses conductor length and area at 20 °C and excludes joints and interface
resistance. Unknown solder, lead and hardware thermal coefficients are
unpopulated. See the [Isola laminate data](https://www.isola-group.com/wp-content/uploads/data-sheets/370hr.pdf),
[Kemper Cu-ETP properties](https://www.kemper-group.com/en-en/rolled-products/alloys/cu-etp/)
and [AIM SAC305 comparison data](https://www.aimsolder.com/wp-content/uploads/legacy-files/rel22_lead_free_solder_alloy_tds.pdf).

## Access and persistence

Activate the `PERFBOARD_DATASET_API_v1` module service for model reads,
native validation/edits, verification, persistence and derived geometry.
`read(id)` verifies the canonical identity. `save(json, expectedSha)` uses
owned Dataset File Publication and rejects stale revisions. Tabs in the
Dataset Browser provide read-only geometry, board dimensions and connectivity.

The asynchronous renderer stores a content-addressed Native3D receipt and
colored VTP surfaces in `cache/perfboard/` under the Session. Equivalent
views are reusable across reopening. The viewer imposes no cache volume
quota. Caches are derived and can be rebuilt from the package or model
snapshot. Physical Dataset contents remain the source of truth.

The Netlist action publishes an ordinary `circuit.netlist` connectivity
Dataset and preserves the original serialized board revision with a digest.
The Assembly action publishes independently addressable VTP layers for the
whole stack or a selected board and references them in a Circuit Assembly
Dataset. The Assembly also references the saved Perfboard Dataset and its
connectivity Netlist Dataset. Connector holes are published as connection
points for further Assembly cable routing. Layers retain the direct cell
colors. Individual edits to the construction are made in Perfboard Workbench.

## Viewer development

The installed standalone Viewer is an Interface Builder design exported
through C++ Viewer Workspace. Its compiled event handler emits the
declared model actions. The native C++ worker owns all geometric construction,
lead fitting, conductor routing, validation and connectivity. A trusted
GUI service bridges the declared controls to canonical Dataset, Library and
Native3D owners. Module registration and UI presentation do not duplicate
their persistence or rendering logic.

The shared retained-model host admission closes the gap between a compiled
Workspace event and a Native3D model owned by a selected scientific module.
The Native3D retained geometry host also supports a draft with no Dataset
registry until its first publication. See VIEWER_GUI_HOST_API_v1.

## Bare board resource

The independent contract is `electronics.perfboard.board` with JSON schema
`gxtxt.perfboard.board.v1`, version 1 and units `mm`. Its payload contains
`id`, `title`, and one `board` definition. The board uses the same grid, hole,
pad, substrate thickness, copper thickness and pattern fields as an assembly
board. The standalone coordinate frame puts the first hole at X=Y=0 and the
top face at Z=0. `color` is an optional hexadecimal RGB appearance setting.
`substrate` names the construction material. Optional `material_properties` and
`source` retain known properties and provenance. Material names and appearance
carry no implied physical coefficients. The current stock geometry reserves the
four corner holes as mechanical bores.

The resource has no placements, wires, cuts, or stack hardware. The bare board
preview uses the same native substrate and copper mesh generator as the assembly
preview. `boardSave` and `boardRead` publish and resolve a complete Dataset
revision. `boardModel` provides the compatible empty one-board view used for
geometry preparation. Installed library sources are discoverable through
`boardCatalog`.


## Component placement and Dataset association

Choose **Placement Mode** to use the board canvas on the left and the
package canvas and palette on the right. The board is locked to the
orthographic **Top side** or **Bottom side** view. Pan and zoom remain
available. Choose a board in the palette when working on a stack. Returning
to the normal assembly view restores 3D rotation and the inspector.

Choose a family and package from **GX-TXT Perfboard Components**. Selecting
a package from the list starts placement. **Place selected** starts with
the currently listed package. Click the hole for terminal 1, then follow
the active terminal number and highlighted destinations. The installed
side is the side shown when placement begins. Bottom placements are
mirrored with the package body below the board. **Cancel action** clears
an unfinished placement or move.

Click a placed body to make it active. Clicking its lead highlights valid
destinations. An axial or supported radial lead can move by itself. A rigid
package moves as a unit using the selected lead as its anchor. Right-click
a placed component to move the component by terminal 1, move the selected
lead, or clear the selection. Flexible wire endpoints follow moved pins and
keep any existing waypoints. Solder bridges and bare copper connections
have to be removed before moving their connected terminals. Copper strips,
cuts and pad labels remain physical properties of the board. Check circuit
connectivity if the new position changes which copper the moved pin touches.

With a part or lead selected, choose **Move component** or **Rotate clockwise**
in the palette. The context menu also offers **Rotate counterclockwise**.
Quarter turns keep the selected lead fixed. With the body selected, terminal
1 is the pivot. Turns that conflict with holes, board edges or rigid copper
connections leave the part in its current position. The chosen side, pan
and zoom stay in the board view between clicks.

DIP, adapters, and straight-lead packages use quarter-turn orientations and
their defined pin spacing. Axial parts and designated radial or formed parts
use the available lead span stated by their nominal package design. Clearance
depends on the board's hole diameter. Mounting apertures and occupied terminal
holes are excluded. Wide leads may require a board with larger holes.

To bind a particular part, first import its Electronics Component Dataset into
the Session. In the **Components** tab, choose the placed reference and
the Dataset, then choose **Associate Dataset**. The compatible package and
terminal pattern are checked before storing the Dataset ID and its payload
SHA-256. The saved part retains its generic placement definition, actual hole
map, and connections. The placements table labels each pin with its hole. The
DIP body recess marks the pin-one end. Reassociate if the referenced component
is revised.

TO-3 models include a separate case lead for the assembly wiring. Mount the
flange using the actual component's specifications. The adapter footprints,
finish, and passive markings are nominal models. Use the actual package
drawing for manufacturing and check pin assignments against the selected
part's data sheet.
