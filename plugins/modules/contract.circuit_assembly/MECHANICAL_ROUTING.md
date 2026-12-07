<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Mechanical integration and cable routing

Circuit Assembly v1 accepts optional mechanical objects and route properties. Older cable routes still use their original `via` list of free XYZ waypoints and default to variable length. The existing assembly publication and revision checks apply to all edits.

## Mechanical tab

**Add panel** creates a rectangular solid with a material, thickness, origin and plane. An editable panel can reference an imported enclosure Dataset as the source it replaces in the assembly display. The source Dataset stays available for inspection. Use the original dimensions and draw its existing openings if the source profile is unavailable as editable parameters. A general imported B-rep cannot be converted into an editable panel automatically.

Select a panel and use **Add opening** to place a round hole, a rectangular cutout or a slot. The center and rotation use the panel's local X and Y coordinates. An opening needs a closed contour wholly inside the panel. The workbench rejects overlapping openings and panels resized past an existing contour. Circle and slot outlines are tessellated for the 3D display. The size, position, angle and shape stay as numerical dimensions in the assembly.

Select an opening and choose **Add accessory** to place a grommet, gland, bushing or feed-through. The library also covers P-clips, saddles, ties and cradles with identifiable mounting points. Mount these supports on a panel, on an opening or in assembly coordinates according to the accessory. Mechanical parts use versioned nominal profiles and material references. The library distinguishes insulation, metal conductivity and source estimates. Instance material overrides record their origin. No contact resistance is inferred.

Accessories and cable guides use parent-local frames. Moving an opening updates its children and their anchors. A route can use the actual inside and outside contact points where a cable passes through a panel. A support can guide multiple cables. Default placement distributes them side by side at the guide. Individual guide offsets can be entered as needed. A guide reports a fit warning if the side-by-side width exceeds its nominal bore. This is a conservative bundle fit check.

## Cable Routing and Assembly 3D

Select a route and use **Edit route** to choose its endpoints, add contacts, define lengths and mechanical properties, and record a shield bond. To follow an opening or support, add its guide to the waypoint list. The editor accepts a guide from the dropdown, or `@guide name` in the waypoint list. For a local offset, enter `@guide name | X,Y,Z`. Free points use assembly XYZ in millimetres. Separate points with semicolons.

**Edit in 3D** opens waypoint handles for the selected route. Drag a cyan handle in the current camera plane. Rotate the view to change that plane. Shift-drag translates the free waypoints together. Right-click a cable to insert a waypoint and a handle to remove it. Attached guide handles are amber. Edit their opening or support to move them. The gesture uses a lightweight screen preview and submits one scientific route update when the mouse is released. Endpoint IDs, pad and terminal associations, additional contacts, and explicit shield bonds are retained.

A **variable** cable takes the computed centerline length. A **fixed** cable keeps its specified rest length and reports the required path length, installed length, slack, unplaced slack, allowed elastic extension, and any shortfall. The solver tries to place slack as a tangent-continuous bow on the longest available straight span. It reports slack that cannot fit within the bend constraint. A manually routed service loop is another way to place it.

Minimum radius comes from the cable specification or the route override. Where values are available, outer radius and bending strain limit, or bending stiffness EI and maximum moment, impose a larger minimum radius. The allowed pulling force and the effective axial stiffness of sheath and insulation limit elastic extension in a linear model. An optional pulling-strain limit further bounds extension. The model uses MPa, mm², N, and N·mm². The absence of material data leaves those contributions unavailable. This is a geometric and lumped stiffness model. It has no stress, contact force, creep or nonlinear material solver.

A shield bond identifies a cable end, a conductive accessory actually used by the route, and the conductive panel that supports it. A route with no shield or conductive path reports an unresolved bond.

## Clearance check

The Mechanical tab lists cable-to-cable and cable-to-surface candidates using the 3D path and swept radius. It also labels envelope-only comparisons for geometry that has a conservative bound. Authored panels and openings, generated hardware, and available nominal component meshes participate in the geometric checks. Imported linked CAD layers that lack a collision representation are counted separately. A computed overlap is a review candidate, and intentional adjacent wiring or compatible mating faces can require engineering review.

The scientific scene receipt exposes `cable_routes`, `mechanical_items`, `interferences`, `unchecked_geometry`, and `object_frames`. Cable routes include guide/control positions, length and bend flags, contact registrations, and shield bonds. Geometry in the assembly graph remains the authority. The native display and its interference results are cached derivatives.

Use `CIRCUIT_ASSEMBLY_API_v1` with `mechanicalCatalog`, `edit`, `save` and `scene`. The `mechanical` edit covers panel, opening and accessory objects. `remove_mechanical` protects attached connections. For cable routes, `waypoints` accepts records with `xyz`, or with `object`, `terminal` and an optional `offset` in the anchor frame. The old `via` field remains readable. The route properties `length_mode`, `length_mm`, `pull_n`, the mechanical overrides and optional `bond_a` and `bond_b` persist with each cable instance.

## Heatsink mounts

A Dataset-backed accessory can reference an `electronics.heatsink` record. Its pose is stored relative to the selected mount, using the physical footprint frame for a PCB component. A named heatsink surface mounted to a component creates an explicit `thermal_contact` association. The interface material and contact resistance may remain unknown. The scene exposes the transformed surface and fastener points. For a heatsink backed by a STEP, STL, or VTP Dataset, the source geometry must be present at the pinned revision.
