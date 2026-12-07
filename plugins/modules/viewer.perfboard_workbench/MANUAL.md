<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Perfboard Workbench

Open a Session and launch **Perfboard** under **Viewers → Engineering**.
Select **Load demo** for a two-board LED circuit. **Top side**, **Solder side**,
and **Fit** set the view. Drag to orbit, use the wheel to zoom, and use the
viewport navigation controls to inspect the work.

Create a new Dataset with **New**. Set a board identifier to add a board or
to edit an existing board. The mixed pattern puts strips on rows other than
the listed isolated rows. Rows and columns start at one. Use the clear
stack spacing to define the gap between facing surfaces. Enter 40 or 60 mm
for the standard M2 standoffs.

Use **File → Open Netlist** and select a Session Netlist Dataset. Select a row at
the top of **Components** to inspect its terminals and the other connected
component pins. Each row beneath **Electrical connections** shows one
terminal, its net and the peers on that net. Click a pin row to type
another branch directly into the table. Enter a component and pin,
such as `U3:1`. For a resistor or an identified non-polarized capacitor,
you can enter only its reference, such as `R2`, to use an interchangeable
pin. Separate multiple branches with commas and press Enter. Press Esc
to cancel. A draft node can join a named source node. Connections between
two different source nodes are refused to preserve their topology. The Workspace saves working-netlist connections. The source
Dataset and the physical board retain their own connectivity.

The **Nets** list below Electrical connections shows each net and its
connected component pins. Click the net name to edit it in place.
Enter saves the name and Esc cancels. Renaming updates the working
net's label while preserving its identity and every branch. The
Workspace records the name. Newly created unlabeled nets use
`N001`, `N002`, and so on, skipping names already in use.

Use **View → Components** to show or hide **Netlist**, **Package Manager**,
**Connection Editor**, and **Netlist Editor** independently. The check marks
show which blocks are displayed. Workspace Save records these choices.
The same layout is available before a Netlist Dataset is opened.

Select an existing netlist component in **Components**. The tab shows
the same family icons, Package menu and interactive 3D preview used in
Placement Mode. Choose a compatible package and click **Assign package**
to record it for that component. Use **Clear assignment** to remove it.
The picker is available as soon as the netlist opens, and uses the
reference designator to suggest compatible packages for the selected row.

Use **Add** above the family icons to start an empty working netlist or
add to the current one. Choose a package and click **Add component**.
The Workbench generates a free reference and creates its terminals. Use
**Electrical connections** to connect pins and click the assigned name in
**Nets** to rename the connection. In an open Session, save the
**Workspace** to retain the working netlist and its assignments.
If you switch to an imported Netlist Dataset, use **File → Open Netlist →
Netlist · Working netlist (Workspace)** to return to the local netlist.
You can do this before opening a board.

Save the perfboard and choose **Connectivity → Publish Netlist** to
publish the actual board connectivity. In the Dataset Browser, export
the resulting Netlist Dataset as **GX-TXT Netlist JSON**. On a board
with no wiring, separated copper pads remain separate in the export.

To place a component manually, search Scientific Libraries by part name or value. Select
a result and pick or enter its holes in pin order. Use the individual
physical terminals of the chosen base package. When no terminal coordinates
are available, the preview leads are nominal. Set the manual body dimensions
only when dimensions are known. With **Assign clicked hole to → Component pins**,
clicks append holes in the order selected. Edit the field to reorder them.

Use **Wiring** to enter or select the two endpoint holes. Enter intermediate
world coordinates as comma-separated triples, separated by semicolons.
Choose insulated wire, bare conductor, a solder bridge, or a pinned Cable
Dataset conductor. All routes have solder-side endpoints. Calibrated source
data and nominal reference properties are documented with the Perfboard
Dataset contract.

On **Connectivity**, assign the intended net name at each test pad. Leave the
name blank to remove the assignment. A strip cut removes the copper span
between the selected hole and its immediate neighbour in the same row.
**Check connectivity** reports one-terminal groups and discrepancies
between intended and actual connections.

**Save** stores the Perfboard Dataset. **Publish Netlist** produces a
connectivity Netlist Dataset from the saved revision. On **Boards**, use
**Publish to Assembly** to create a Circuit Assembly Dataset with the current
saved stack. Enter a board ID to publish that board alone. Open the published
Circuit Assembly Dataset to inspect it and route other Assembly cables to the
exported connector connection points.

Reopen from **Open Perfboard** using the Dataset ID, or use **Open active dataset** in
the Dataset Browser. A read-only Perfboard Preview is available separately.

## Bare Boards

Choose **Bare Boards** to load a nominal stock definition from a built-in or
installed library. Edit material, appearance, or dimensions and choose
**Preview bare board**. **Save bare Dataset** publishes the board by itself.
Enter a new Dataset ID to keep a customized variant separately.

**Use in layout** copies the settings to the assembly board editor. Select the
destination board ID and use **Apply board** to confirm. **Show assembly**
restores the populated layout view.

## Component Placement

In **Components**, assign a compatible through-hole package to a netlist
row. Right-click that row and choose **Add to board**. The board enters
Placement Mode and the Components layout stays in place. Choose the board
in the canvas controls when the assembly has several boards. Select Top
or Bottom, click the first terminal hole, then follow the highlighted
holes for the remaining terminals. Press Esc to cancel an unfinished
placement.

Click a placed part to select it. Click one of its leads to see where it
can move. Flexible two-lead parts can move one lead. Fixed pin patterns
move as a unit. Right-click a part or lead for **Move component**,
**Move selected lead** and **Clear selection**. Flexible wiring follows
the pins. Remove rigid connections to move their pins, and check the
connectivity report if a moved pin lands on a different strip.

With a part or lead selected, use its context menu to move it or rotate
it clockwise or counterclockwise.
Quarter turns keep the selected lead fixed. With the body selected, terminal
1 is the pivot. Turns that conflict with holes, board edges or rigid copper
connections leave the part in its current position. The chosen side, pan
and zoom stay in the board view between clicks.

In Placement Mode, right-click a placed part and choose **Associate
Component Dataset…** to select a compatible record from the current Session.
The association keeps the part's holes and wiring. The same menu offers
**Remove component**. Generic package records are available in **Scientific
Libraries → GX-TXT Perfboard Components**.

### Stationary placement surface

Placement Mode keeps the selected board fixed in the main canvas. Select Top
or Bottom to change sides, use the middle mouse button to pan, and use the
wheel to zoom. Fit Board or F resets the framing. These controls are independent
of placing, moving, rotating, or selecting components. Return to the assembly
view for full 3D geometry. The package preview stays in Components.

Insulated wires and cables with blank waypoints run along the solder side
of the board and can pass beneath top-mounted components. View the Bottom
side to inspect the route. Explicit waypoints preserve their X, Y, and Z
coordinates. A route is an electrical and geometrical connection. Clearance
still needs to be considered when routing around components on the solder side.

## Menus and board controls

Use **File → Open Netlist** for the Workspace working netlist or a Session
Netlist Dataset. Use **Open Perfboard** for bare-board and assembly Datasets.
**New**, **Save**, and **Load Demo** operate on the physical assembly.

Use **Edit → Undo** and **Redo** (Ctrl+Z and Ctrl+Y) to navigate changes to the draft, including placement, moves, rotation, wiring, and board settings. Saving a Dataset publishes the current draft. Undo and Redo act on the workbench draft.

Use **Workspace** to create, name, save, reopen, or manage a Workspace. A Workspace stores the current draft and its History, including any geometry and connections you have not published as a Dataset.

Four icons overlay the upper-left corner inside the board canvas, in order from left to right. **Top View**, **Bottom View**, and **Fit Board** control the displayed side and framing. **Placement Mode** opens the planar board editor. Its icon changes to **Back to 3D** while the planar editor is active. Each icon has its own tooltip. The overlay stays in the same canvas corner while you pan or zoom in either view.

The Components tab, its selection and its package preview stay in place
when the board switches to Placement Mode. Use **Top View** or **Bottom
View** to select the mounting face. If you switch faces during placement,
start again with the first terminal hole on the new face.
