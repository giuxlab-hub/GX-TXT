<!-- SPDX-License-Identifier: GPL-3.0-only -->

# PCB and CAD Netlist Import

Select **PCB and CAD Netlist Import** under **Acquisition / Circuits**. **Add file** opens a single Gerber, drill or CAM ZIP. Select a coherent file set with **Add files** or use **Folder** to collect its documents. ZIP archives are offered as individual boards. Review the format, inferred layer, units, sizes, and available drill, placement and stackup documents. Use **Include / Exclude** to select a document and **Apply Layer** to override its function. Select **Add to Import Queue** and then **Import**.

The importer reads RS-274X and X2 files, Excellon (including G85 slots and routed lines and arcs), Gerber Job files, KiCad placement and Fusion Electronics placement exports. It uses and records file attributes, job metadata, headers, and path or filename evidence. Unrecognized documents can be preserved with recognized companions, and unsupported operations are reported. Legacy Excellon files without a usable declaration for fixed-point coordinates remain partial. Gerber aperture blocks and noncircular trace apertures remain partial. Negative images require a closed profile to render in the preview. Component placement records retain the source rotation convention. When placement units are omitted, normalization requires a unique scale consistent with the exported profile. Ambiguous source coordinates are retained without assigning a physical scale.

Archive members are validated without extracting paths to the filesystem. The archive and accepted originals are carried with the Session. Limits are 32 MiB per document and 128 MiB for expanded CAM input and canonical output. Standard ZIP storage or deflate is supported. Input support excludes multi-volume, encrypted and ZIP64 archives. The managed Acquisition worker provides file-level progress and cancellation. The current native importer uses one worker with bounded whole-document parsing.

Build with **make -C plugins/modules/acq.pcb_cam** from the framework directory. The native worker uses C++20, Qt 6 Core and Gui, and zlib. For headless use, call the standard GX-TXT acquisition entry points for a file or a regular-file list. After loading the acquisition module, **::GX::PCBCam::importDirectory session directory datasetId** uses the same grouped acquisition path as the GUI.

- [Ucamco Gerber Layer, Gerber Job and XNC specifications](https://www.ucamco.com/en/gerber/downloads/)
- [KiCad 9 CLI fabrication commands](https://docs.kicad.org/9.0/en/cli/cli.html)

## EAGLE, IPC and enrichment

The importer recognizes EAGLE XML board and schematic files and IPC-D-356 electrical test documents. Select one project's CAM archive and complementary documents together. The import review identifies each format, information type, destination and selection. One PCB Dataset contains the CAM, BRD and IPC records. An SCH source produces a separate Netlist Dataset. A joint import creates a Group and stores a relationship in each Dataset. Group membership records the user's joint import.

To add sources to a PCB created by this importer, select its ID under **PCB destination** in the import review. Acquisition checks the selected revision, retains the Dataset ID and canonical path, and publishes the updated document and raw-source list under the existing Dataset transaction. The native worker parses the additional files and carries previous structured records and originals forward. Duplicate documents with the same stored content are skipped on enrichment. A second native board design revision must be imported as a separate PCB Dataset.

BRD XML contributes board and footprint shapes, routes, holes, design polygon boundaries, design-rule values and the declared connections to pads. Nominal pad or via diameters inferred from annular ring rules are marked at the geometry reference. Copper pours are stored as design boundaries. CAM records contain the plotted geometry. BOM rows and placements remain separate source claims on each component, including cases where package origins and placement points differ.

IPC preserves test contacts, dimensions, access and plating, continuations, source layer codes and aliases. The importer supports fixed-width 307, 317, 327 and 367 contacts with their supported continuations and preserves other record types as diagnostics with original bytes. Contact association uses declared pin identities or via net names, coordinates and source quantization. A unique CAM drill match uses only position and diameter. Multi-image IPC records and unfamiliar extensions remain preserved in the source; no geometric transform between images is applied. Test points are displayed as locations.

Schematic imports read sheet memberships, named nets, device and library definitions, and explicit gate/pin-to-pad maps. Supply symbols are retained as schematic records instead of physical parts. Unexpanded EAGLE hierarchical module declarations remain in the original XML with an import diagnostic. Native CAD display text and 3D model references remain source information.

- [KiCad EAGLE XML format documentation](https://dev-docs.kicad.org/en/import-formats/eagle/index.html)
- [IPC-D-356A electrical test record fields](https://web.pa.msu.edu/hep/atlas/l1calo/hub/hardware/components/circuit_board/ipc_356a_net_list.pdf#page=4)

## KiCad native board and netlist exports

Select a native KiCad board, KiCad connectivity exports, or a set of complementary documents. The importer recognizes XML and S-expression connectivity by content. Both become Netlist Datasets with schematic connectivity. When selected together, two exports of the same schematic share one Dataset. The Netlist tab offers both originals. An electrical comparison diagnostic flags differences in the imported connectivity.

The native board retains KiCad identifiers, layer definitions, stackup declarations, footprints, placed components, pads, tracks, zones and drill geometry. The PCB contract uses millimetres and Y up. Native KiCad Y coordinates are reflected at import. Footprint primitives use KiCad's stored side-adjusted local coordinates and the placement rotation. Declared pad angles are board absolute.

The Geometry tab shows native design, manufacturing or IPC test geometry. Saved zone fills are shown in the layer color. Dashed light outlines surround filled zones, dashed orange outlines identify zones with unavailable fill, and pink dash-dot outlines mark exclusion regions. Footprint text, 3D model references and layer-specific padstack overrides are preserved as source information. Use manufacturing documents for plotted mask/paste geometry and fabrication clearances.

BOM properties and placement positions enrich components by reference designator. For CSV placement with no unit declaration, the importer needs independent profile or placement evidence to resolve the scale. In a coordinated project the importer checks the declared KiCad auxiliary origin against the board outline, named component references or named test contacts. The original measurements and coordinate values remain available alongside any registered positions. Design and CAM stackup claims retain their individual provenance.

The examples use KiCad 9.0.2. The KiCad CLI can regenerate CAM, Excellon, IPC-D-356, placement, BOM, and both netlist encodings from the preserved example projects.

- [KiCad 9 command-line reference](https://docs.kicad.org/9.0/en/cli/cli.html)
- [KiCad PCB S-expression format](https://dev-docs.kicad.org/en/file-formats/sexpr-pcb/)
- [KiCad 9 schematic netlist conventions](https://docs.kicad.org/9.0/en/eeschema/eeschema.html)
