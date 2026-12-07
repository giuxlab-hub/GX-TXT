<!-- SPDX-License-Identifier: GPL-3.0-only -->
# GX-TXT Heatsinks

Scientific Libraries includes a locally usable `GX-TXT Heatsinks` library. Open a record using **Open in Heatsink Workbench…**, or use **Import to session** to store it as an `electronics.heatsink` Dataset. Configuration → Libraries supports catalog ZIP installation and versioned updates.

Version 2 retains the nine original record identities. A matching unmodified, bundled 1.0.0 installation is upgraded on first catalog access. Managed versions that were changed locally, explicitly removed, or replaced by another package remain under the user's control.

## Commercial geometry sources

- Fischer Elektronik standard extrusions. Cut lengths and finish options come from catalog pages A21–A27 and A66. GX-TXT reconstructs cross sections from the dimensioned drawing and scales the model to the listed envelope. Volume and area are estimates calculated from those profiles. Optional hole patterns are separate order options. [Fischer dimensional catalog](https://www.soselectronic.com/a_info/resource/i/Fischer-heatsinks_catalogue.pdf)
- Wakefield Thermal. The 624 and 625 BGA heatsinks use the grid shown on pages 12–13. The 286 stamped heatsinks use the envelope, material options, fastener slot and thermal data on pages 66–67. The heat pipes use the stock lists in the catalog and the flattened series product pages. Internal wick, fill, end-seal geometry and any undocumented tolerances are outside these geometric reconstructions. [Wakefield Thermal catalog](https://wakefieldthermal.com/content/catalogs/2019_Catalog.pdf)
- Noctua NH-L9i. The catalog entry uses published envelope, base dimensions, materials, pipe diameters, fan specifications and mounting compatibility. Fin and fan details and routed heat-pipe centerlines are approximate. [Noctua specifications](https://www.noctua.at/en/products/nh-l9i/specifications)

Models are original numerical reconstructions with source links. No manufacturer or TraceParts CAD downloads or drawings are bundled. Several models reproduce a product envelope and documented features, with unavailable details recorded in the geometry limitations. Use the manufacturer drawings and tolerances for exact mechanical clearances. Catalog thermal ratings are tied to the reported test regime.
