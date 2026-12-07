<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Cable Dataset

The `electronics.cable` contract describes a reusable wire or cable definition. It persists as JSON using the framework Dataset publication service. The schema is `gxtxt.cable.v1`. The catalog is shipped with GX-TXT. A saved definition retains a snapshot of its chosen cable construction, materials and connector profiles. The Dataset identity and framework SHA-256 revision remain independent of placement.

## Definition and units

| Field | Content |
|---|---|
| `id`, `label`, `type` | Stable Dataset identifier, display name and catalog ID or `custom` |
| `specification` | Wire, twisted pair, parallel pair, multicore, flat ribbon or coaxial construction. Includes conductor count, optional shield or drain, provenance and documented dimensions |
| `cross_section` | Outer cross-section shape and dimensions in mm. Includes conductor area in mm², pitch or diameter when known |
| `materials` | Conductor, insulation, jacket and shield snapshots. Material properties carry their source and may be absent |
| `electrical`, `magnetic` | Available resistance in Ω/m, capacitance in pF/m, inductance in nH/m, impedance in Ω, relative permeability and other reported values. Capacitance basis can identify a differential pair or a shield |
| `mechanical` | Nominal length, bend radius, optional temperature limits in °C and pitch in mm |
| `connectors`, `connection_points` | End A and B connector profiles with stable contacts such as `a.1` and `b.1`. Shield and protective-earth contacts are identified when declared |
| `geometry_model` | Reproducible, versioned parametric construction sample and assembly sweep |
| `nominal_totals` | Nominal length-scaled electrical quantities when the corresponding per-metre value exists |

Unknown physical properties are omitted. User-entered overrides preserve their provenance. Connector and construction models are dimensioned envelopes. Internal details that lack source dimensions use nominal geometry in the sample. Twisted and multicore sample geometries identify the construction. Assembly views sweep the outer jacket or flat ribbon envelope along the saved route.

## Viewer and library

Open an `electronics.cable` Dataset or choose **Cable Viewer** from Circuit Assembly Workbench. **New cable** creates a stock or custom definition. **Edit cable** updates a definition using its current revision. **Connection Points**, **Catalog**, **Connectors**, **Materials** and **3D Preview** are available independently of route placement.

The catalog covers Alpha Wire, 3M, Belden and LAPP examples, plus explicitly nominal profiles. Connector records cover terminal blocks, ferrules, IDC, crimp housings, FASTON, banana, binding posts, RCA, BNC, SMA, TRS, IEC and power lugs. The source field preserves the reference or describes a nominal envelope. Connector selection checks contact count, coaxial series and impedance when documented, and IDC ribbon pitch.

**Connectors → Import connector** installs a local JSON definition into the current GX-TXT profile. Use a distinct lower-case identifier and provide the dimensional source. Supported shapes are `plug`, `coax_plug`, `jack`, `block`, `blade`, and `eyelet`. Round shapes need `diameter_mm` and `pin_diameter_mm`. Other shapes need `width_mm` and `height_mm`. All need `length_mm`. Example definition

```json
{
  "id": "test-banana-4mm",
  "label": "4 mm banana plug",
  "family": "Speaker and test",
  "interface": "wire",
  "contacts": 1,
  "source": "Measured outer dimensions",
  "geometry": {
    "shape": "plug",
    "diameter_mm": 8,
    "pin_diameter_mm": 4,
    "length_mm": 28
  }
}
```

## Assembly routes

Use **Cable Routing → Add connection point** to register an external terminal in assembly XYZ coordinates. The PCB pad positions and stock package terminals already available in the assembly are offered automatically. Use **Add route** or **Edit route** to select a Cable Dataset and its end points. Enter zero or more intermediate X,Y,Z waypoints in millimetres separated by semicolons. For additional contacts enter `2=3` to connect cable contact 2 to terminal 3 on the object selected for that end. A displayed full endpoint label can identify a contact on a different object.

A route record stores the cable resource revision, stable instance ID, end object IDs and terminal numbers. It may also store contact maps, endpoint offsets expressed in the terminal frame, assembly waypoints, a bundle label and a net name. An endpoint follows its object placement. Assembly waypoints remain in the assembly coordinate system. **Apply** updates the workbench draft. **Save** persists the assembly. If a cable definition changes, **Resources** can accept its new revision.

The native scene exposes `connection_points` and `cable_routes`. Each route receipt contains its filleted centerline, registered contact positions, length, achieved bend radius, and length-scaled DC resistance where available. Unassigned contacts and bends tighter than the cable specification have separate diagnostics. A scene is geometric input for downstream analysis. Its route definition does not by itself solve the transmission-line, electromagnetic or thermal problem.
See [Mechanical integration and cable routing](../contract.circuit_assembly/MECHANICAL_ROUTING.md) for movable panel openings, shared cable supports, material properties, fixed lengths and 3D waypoint controls.

## Public operations

Activate `contract.cable` with `CABLE_API_v1`. The namespace `::GX::Cable` provides `catalog`, `installConnector`, `normalize`, `read`, `save` and `sample`. `save` accepts the expected current revision for updates. `sample` returns the retained Native3D VTP artifact and cache descriptor. Circuit Assembly uses its existing API and edit, save and scene operations to manage placed routes.
