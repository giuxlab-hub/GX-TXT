<!-- SPDX-License-Identifier: GPL-3.0-only -->

# Engineering assets in GX-TXT releases

Ship the stock 3D package catalog, bare perfboard, heatsink and Cable Supports archives,
their native renderers and importers, Perfboard Workbench, Heatsink Workbench, and Mechanical Component Editor in each new release.
Include these files in the portable archive and in the main installed package
so they are available offline in a fresh installation.
Seed the Scientific Libraries, Perfboard Workbench, 3D Package Catalog and
Heatsink Workbench and Mechanical Component Editor registrations through the Plugin Install API during release preparation.

Ship the Dataset contract services and their electronics schema dependency
as expanded CORE / ALWAYS modules. These services load from the framework
descriptors and stay available in existing and new Sessions. The release
gate checks their descriptors and required implementation files.

- **Viewers → Engineering → 3D Package Catalog** browses stock and installed
  3D package definitions, with a read-only model preview. **Configuration →
  Libraries → 3D Packages** manages additional collections. The Component
  Editor uses both stock and installed definitions.
  Perfboard Workbench also draws generic bodies, leads, fasteners, solder,
  and wiring directly from the saved design dimensions and connections.
- **Scientific Libraries → Records → Library** lists **GX-TXT Bare Perfboards**
  and **GX-TXT Heatsinks**. The first opening registers both bundled catalogs
  offline in a fresh profile. Select a record and choose **Import to Session…**
  to create its Dataset. The heatsink catalog includes the original nine
  definitions and commercial reconstructions. The Heatsink Workbench and
  dedicated Dataset Browser tabs use the native 3D engine. The original
  heatsink package remains available for a byte-verified stock upgrade.
- **Scientific Libraries → Records → Cable Supports** includes the default
  mechanical fittings. Use **Edit Mechanical Component…** to open a draft
  or **Import to Session…** to create a reusable Dataset. **Configuration →
  Libraries → Mechanical Components** manages other collections of this
  type. Imported Datasets appear in the assembly accessory form.
- **GX-TXT Perfboard Components** is a bundled Scientific Library of generic
  through-hole components and SMD-to-DIP adapters. The Perfboard Workbench
  palette queries it through the electronics provider. Electronic Component
  Editor opens and edits these ordinary electronics entries. The provider
  declares the additional archive in `[included_libraries]`.
- **Configuration → Libraries** retains ZIP import, update, and removal. Reinstall
  a catalog that was deliberately removed with **Install included catalog**.
- The Hydroponics Controller session owns its three-deck layout, populated
  boards, wiring, and generated assembly snapshots.

## Release gate

`ENGINEERING_CATALOGS.json` is the release-source ledger for all bundled engineering
library entries and native definitions. It covers the stock 3D packages, bare
perfboards, heatsinks, Cable Supports, GX-TXT Reference Components, GX-TXT
Perfboard Components, and the native cable, connector and material catalogs. The reference component catalog
includes the three original project heatsink records. Existing installations
that already own the reference library keep their complete version.

Promote new catalogs by adding their approved package to the framework, setting
the provider's primary `included_library_id` and `included_package` or its
additional `[included_libraries]` entries, and recording every stable ID and canonical record hash in the ledger. A catalog found only in a
runtime scientific-library profile is still working data. Retain the original
project ZIP in the owner archive before preparing a distributable variant.
The distributable reference component catalog contains structured definitions
and public source references. Vendor files and local-only libraries are kept
in the separately verified owner backup.

Check the staged framework once. From the trusted release source, then verify
the actual two files to be published in a single invocation.

```sh
python3 framework/distribution/verify_engineering_assets.py /path/to/staged/framework
python3 framework/distribution/verify_engineering_assets.py --publication \
  /path/to/final-portable.tar.gz /path/to/final-gxtxt.deb
```

The check reads both final archives without installing them. It fails on
missing or unexpected catalog records, edits to pinned records, missing
default provider registrations, and differences between the two packages.
A legitimate catalog change requires a reviewed update to the source ledger
alongside its package. Keep the final successful check with the release
checksums. Publish only after it passes.
