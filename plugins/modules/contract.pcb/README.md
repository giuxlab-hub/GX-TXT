<!-- SPDX-License-Identifier: GPL-3.0-only -->

# PCB Dataset Contract v1

The GX-TXT resource contract is **geometry.pcb**. Its canonical representation is UTF-8 JSON with media type application/vnd.gxtxt.pcb+json. The required envelope has schema **gxtxt.pcb.v1**, integer version **1**, a board record, coordinate conventions, documents, layers, physical stackup and materials, machining, components, nets, relationships, diagnostics and summary. Arrays can be empty, and optional properties may be absent or JSON null. Readers should ignore unknown fields in version 1. A breaking change requires a new schema version. Numeric values are finite JSON numbers.

| Record | Stored information |
|---|---|
| Board | Dataset-local board ID, display and source project names, optional description, source CAD and generator metadata, geometry bounds and size basis, separately declared size, conductive layer count and thickness |
| Documents | IDs, original paths within the supplied set, format, identified function and its origin, units, byte count, SHA-256, exact bytes in base64, attributes and interpretation status |
| Layers | Layer ID, original name, document IDs, function, side and declared position, optional material and stackup IDs, ordered vector operations and aperture definitions |
| Outlines | Closed, graph-connected profile contours with traversal direction and references to exact vector primitives. Internal and external describe nesting in the declared profile |
| Stackup | Stable IDs, order, function, name, optional geometry-layer and material IDs, thickness and depth below the top when known |
| Materials | Material IDs, names and property records. Fields can include conductivity, resistivity, relative permittivity and permeability, loss tangent, roughness, thermal conductivity, density and specific heat |
| Machining | Hole, straight slot and routed arc operations in drill layers. The drill index points to these geometry IDs and stores tool, plating, declared layer span, optional plating thickness and known via usage |
| Components | Placed instance ID, reference designator, optional position, source rotation, orientation convention, side, value, package, footprint, pads, terminals, model references, and optional Electronic Component Dataset reference |
| Nets | Net IDs and names, referenced geometry, layer and source IDs, explicitly reported component and pin fields, provenance and method |
| Relationships | Optional records with relationship kind, target GX-TXT Dataset ID and, when needed, source and target object IDs. Expected relations include board-to-netlist, placed instance-to-netlist instance, PCB net-to-netlist node and placed instance-to-component dataset |

Top view uses +X right and +Y up, with the original CAM origin and Cartesian coordinates. Lower and upper bounds are stored as left, bottom, right and top. All lengths are in millimetres except aperture and macro parameters, which carry a multiplier to millimetres and retain their original format-specific number semantics. Angles are in degrees. The placement angle is stored in the source convention, identified separately. Stackup depth is positive down from the top. Viewing from the bottom mirrors X in the viewport. The canonical coordinates are unaffected.

Geometry is an ordered set of dark and clear operations per layer. Lines and arcs retain start and end, and arcs retain center and direction. Flashes retain their aperture, position, mirroring, rotation and scale. Regions retain their ordered closed contours. Repetitions retain their counts and pitches. Overlaps and holes are represented by these instructions. Plotted geometry and physical material occupancy can differ, for example when a solder mask drawing describes the openings. The image polarity field carries the Gerber image interpretation. Vector definitions are stored at source precision. Display tessellation and pointer coordinate formatting do not change them.

Physical property records use value, unit, origin and optional source ID and conditions. Unit examples are S/m, Ω·m, W/(m·K), kg/m³, J/(kg·K), µm and 1 for dimensionless ratios. Origin values include imported, measured, estimated and user supplied. Extension properties can include frequency or temperature samples, units and measurement conditions. Net membership imported from Gerber object attributes declares provenance **declared**. A later geometry-derived record must use separate **reconstructed** provenance and a method.

Object IDs are unique within the PCB. Dataset IDs are managed by GX-TXT. Consumers use IDs for references. Native import snapshots original inputs via Acquisition, and the published JSON travels with the session. Use **PCB_DATASET_API_v1**. The host can activate it with **modulePublicApiActivate contract.pcb PCB_DATASET_API_v1**. Use **::GX::PCBDataset::read datasetId ?session?** for the verified canonical structure and **::GX::PCBDataset::source pcb documentId** for verified original bytes. The preview uses a smaller native catalog and reads a source document only when requested. This version uses bounded whole-file JSON for transport. The large numerical table backend currently has no ordered PCB vector representation.

For large boards, use **::GX::PCBDataset::describe datasetId ?session?** and **::GX::PCBDataset::page datasetId collection offset count ?layerId? ?session?**. The catalog pages omit source bytes and layer operations. Request operations by layer ID, and original bytes with **::GX::PCBDataset::sourceBytes datasetId documentId ?session?**. Pages are bounded to 100 records and 4 MiB. Whole reads are additionally subject to GX-TXT's binary capture and JSON node budgets.

## Design and test extensions to version 1

Step 5 adds optional collections within geometry.pcb v1. Older PCB Datasets remain readable. Each geometry layer can name its representation as manufacturing, design or test_contacts. The same millimetre axes are used while source origins remain explicit. Test contacts have coordinates and a read-only point representation. Design polygon records carry design_boundary_only when they are an input to pouring. Their vector boundary is preserved independently of fabrication copper.

Board physical_claims records thicknesses, layer counts, dimensions, source IDs and origin per document. The implemented imports contribute nominal_design and cam_declared records. Future sources can contribute manufacturer_declared, measured, estimated or user_supplied claims without replacing a nominal source record. Board design records preserve the active stackup layout and all original design-rule names and values. Design and CAM stackup rows remain separate, with independent layer order and depths.

Footprints hold shared local package geometry and source identity. Pads and their transformed copper geometry reference the placed instance and the footprint terminal. PCB component records aggregate source_records from design, BOM and placement, and field_sources describes default displayed values. The reported pad or via dimensions can distinguish an explicit diameter from a design-rule estimate.

IPC contacts and continuation records carry fixed-width source values, units, test accessibility and layer codes. Contact associations are independently recorded with their coordinate tolerance and sources. Design and test net members retain distinct declaration records in net_declarations. Named records can be inspected together by net name while each contribution and its source are retained. The IPC contact list can be paged independently, including unconnected contacts and contacts with no confidently associated geometry.

## KiCad design and coordinate evidence

KiCad board imports use the version 1 contract. The optional **board_designs** records retain format and generator versions, original layer identifiers, and the declared auxiliary origin. **design_zones** records contain separate geometry references for zone boundaries and saved fills, along with fill state and design rules. **design_vias** records carry the original UUID, layer span and available machining dimensions. These collections are available through **page**.

Complementary documents keep their own coordinates. **coordinate_registrations** records the offsets and evidence used to align an exported view with the native board. Raw source positions and optional aligned positions remain accessible. A layer's **view_offset_mm** supports aligned display and leaves its operation coordinates intact.
