<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Heatsink Dataset

The Dataset contract remains `electronics.heatsink`. Its canonical JSON is an electronics Library record with `fields.component_kind = heatsink` and `fields.heatsink.schema = gxtxt.electronics.heatsink.v1`. Existing Dataset and Library records use the same schema and stable identifiers. The additions below are optional on old records.

| Section | Contents and units |
|---|---|
| Dimensions | `dimensions_mm` contains length, width, and height. Linked models can leave these unknown. |
| Physical | `physical` can record mass in g, volume in mm³, area in mm², and the source of those values. |
| Materials | `materials` lists named regions and sources. Density uses kg/m³, thermal conductivity uses W/(m·K), and specific heat capacity uses J/(kg·K). Each region may have a finish, RGB color and emissivity from 0 to 1. |
| Finish | `finish` supplies overall appearance and emissivity where known. Model regions can have individual appearances. |
| Mounting | `surfaces` lists persistent IDs, local positions, unit normals and in-plane dimensions. `fixing_points` lists IDs, local positions, axes, and dimensions. `compatibility` describes packages or other mounting systems. |
| Thermal resistance | `thermal.resistance` is a list of K/W values with source, path, convection regime and conditions. Optional qualifiers include orientation, airflow direction, velocity in m/s, ambient temperature in °C, dissipation in W and value origin. A documented temperature rise divided by test power is marked as a derived value. |
| Cooling | `cooling` can identify passive, forced-air, liquid, two-phase transport or unspecified. `fan` has a separate status, inclusion flag, envelope, location, sourced characteristics, electrical connection and optional wiring. `heat_pipes` stores separately sourced external sizes, optional centerlines, wick details, bend limits and heat transport figures. |
| Geometry | Native construction parts can describe drawn cross-sections, drilled or slotted plates, pin grids, fan parts, boxes and swept round or flattened tubes. Each is bound to an identified material region. A STEP resource may be attached; STEP, STL and VTP can also be linked by Dataset ID, format and content SHA-256. |

Construction coordinates are right-handed and model-local, in millimetres. The origin and contact normals come from the mounting section. For authored profiles, X is the extrusion axis. Assembly positioning is independent of geometry definitions. Native VTP geometry preserves material colors as cell data and augments construction parts with region IDs. STEP uses the existing native CAD reader, including available part colors. STL has no standard per-part material data, so it uses the definition finish unless a richer geometry is supplied.

Libraries preserve the canonical record with its entry-hash reference. Session snapshots use the existing electronic component acquisition and owned-revision update operation. Linked models are resolved by exact content identity in the active session. A changed or missing source is reported, and can be selected again explicitly. When exchanging sessions, include the linked geometry Dataset.

The public `HEATSINK_DATASET_API_v1` provides `read`, `validate`, `save`, `prepare`, and `properties`. `read` returns the canonical record, JSON, and update token. `prepare` generates or resolves managed native geometry asynchronously for a callback. Native geometry work is performed by the existing component package worker. The Interface Builder and C++ Viewer Workspace author project is included with the viewer's source.

## Circuit Assembly Workbench

Use **Add accessory** under Mechanical and select a Heatsink Dataset. Choose what to mount it on, then set the position and rotation offsets. For an electronic component, offsets are relative to its local footprint frame or external instance frame. Enter one of the heatsink's surface IDs to record a thermal contact. Enter interface material or K/W only when known. The assembly keeps the mounting parent and a confirmed `thermal_contact` association paired with the explicit surface ID. A 3D model source is pinned by reference. Heatsink anchors follow assembly placement. Assembly records retain the inputs for a future solver, including provenance and surface identifiers. Contact areas, thermal meshes, airflow boundary conditions, and OpenFOAM case construction require separate model preparation.

## Fan geometry for rotation and meshing

A heatsink can name its fan separately in `fan.id`. Its `rotating_assembly` and `stationary_assembly` have independent IDs and local origins. The rotating assembly provides a unit `axis`. For native fans, the resolved `package_model.fan_regions` lists stable impeller and stationary IDs, the axis and origin, and the cell IDs for impeller, stationary frame, motor and supports. The impeller surface contains a joined hub, raised cap, and thick, swept, twisted blades. The separate frame has a bore and four through holes.

**File → Export Fan Surface…** exports one region as an oriented STL in heatsink-local millimetres. Use the same coordinates for all regions and apply a common millimetre-to-metre conversion for OpenFOAM. The four support shells remain separate. A CFD model also requires an air domain, interface treatment at assembly joints, a rotating-region setup, boundary conditions and a volume mesh. Catalog airflow and pressure values are source data. Blade pitch, camber, hub details, and clearances reconstructed without an engineering drawing are nominal.
