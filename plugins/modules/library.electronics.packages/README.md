<!-- SPDX-License-Identifier: GPL-3.0-only -->

# 3D Package Libraries

Open **Configuration → Libraries → 3D Package Libraries** in the main window. Select **Import…** and choose a package library ZIP. To replace the installed collection, select it and choose **Update…** with a newer version of the same library. **Remove** takes the collection out of the editor’s package chooser. Saved components retain their model recipe and its library version. To adopt a newer definition for an existing component, select it in the Component Editor and save the component.

The **Standard 3D package** chooser groups definitions by family and identifies imported definitions by library and version. Automatic selection prefers existing built-in matches and uses an imported package name or alias when the match is unique.

## Authoring a collection

A collection is a versioned Scientific Library ZIP with three members.

- `library.ini` supplies the manifest shown below.
- `payload/library.gxsrl` contains UTF-8 JSON with the package definitions.
- `SHA256SUMS.txt` contains the lowercase SHA-256 digest of the payload, two spaces, and `payload/library.gxsrl`. For example, run `sha256sum payload/library.gxsrl > SHA256SUMS.txt` from the directory containing the manifest.

```ini
[library]
library_id=example.sot
library_type=electronics.packages
version=1.0.0
provider_id=library.electronics.packages
format_version=1
display_name=Example small-outline packages
description=Nominal 3D models for small-outline packages.
license=GPL-3.0-only
origin=Manufacturer package outline drawings
```

```json
{
  "schema": "gxtxt.package_library.v1",
  "package_variants": {
    "sot323": {
      "name": "SOT323 (SC-70)",
      "family": "Small-outline transistor",
      "layout": "sot23",
      "pin_count": 3,
      "aliases": ["SOT323", "SOT-323", "SC-70-3"],
      "source_url": "https://assets.nexperia.com/documents/package-information/SOT323.pdf",
      "parameters_mm": {
        "body_length": 2.0,
        "body_width": 1.25,
        "body_height": 0.90,
        "pitch": 1.30,
        "lead_span": 2.10,
        "lead_length": 0.425,
        "lead_width": 0.35,
        "lead_thickness": 0.175,
        "standoff": 0.05
      }
    }
  }
}
```

The package IDs, such as `sot323`, must stay stable across updates. A collection may provide up to 256 definitions. Valid layouts are `chip`, `opposed_smd`, `axial`, `dual_smd`, `dip`, `dual_leadless`, `quad`, `quad_leadless`, `sot23`, `single_smd`, `single_th`, `radial`, and `header`. The layout governs which lead dimensions are required. Optional dimensions include `tab_length`, `tab_width`, `exposed_length`, and `exposed_width`. A `tab_terminal` can number a tab, and `pin_numbers` can override the numbering of a single-row layout. GX-TXT validates the recipes with its native generator.

The ZIP format carries geometry recipes. Component-specific STEP files can be attached through the Component Editor. A `source_url` records provenance and is stored as text during import.

The `header` layout accepts an optional `post_height` in millimetres above the body. For this layout `lead_length` is the solder-tail length below the mounting plane.

The [small-outline example](examples/small-outline-packages.zip) contains SOT323 and SOT363. Dimensions use published nominal values or the midpoint of the outline range. The rectangular lead envelopes extend from the body edge to the nominal outer span. [Nexperia SOT323 outline](https://assets.nexperia.com/documents/package-information/SOT323.pdf), [Nexperia SOT363 outline](https://assets.nexperia.com/documents/outline-drawing/SOT363.pdf).
