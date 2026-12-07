<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Bare Perfboard Libraries

Open **Scientific Libraries → Records** and choose **GX-TXT Bare Perfboards**
from the **Library** filter. Select a board to inspect its specifications.
Choose **Import to Session…** to create a standalone `electronics.perfboard.board`
Dataset with the selected definition. The catalog is registered offline the
first time Scientific Libraries opens in a new profile.

To customize a board before saving, open the **Bare Boards** tab in Perfboard
Workbench. Choose a built-in or installed board and select **Load board**.
Change the material name, color, copper pattern, hole
dimensions, pitch or thickness and select **Preview bare board**. Use **Save bare
Dataset** to import the current board definition into the active Session. A
different Dataset ID saves a variant. **Use in layout** copies the geometry
settings to the assembly editor. Set the destination board ID and choose
**Apply board** when the dimensions are ready.

Built-in stock covers isolated FR-4, isolated phenolic, stripboard and mixed copper
layouts, with several grid sizes and thicknesses. These are nominal definitions
of common construction types. Check a supplier's dimensions for a specific board.

## Optional collections

Use **Import**, **Update** and **Remove** under **Configuration → Libraries →
Perfboards** to manage ZIP collections. **Browse bare boards…** opens the
included catalog in Scientific Libraries. **Install included catalog** restores
it after deliberate removal. Update requires the same library ID and a higher
version. Saved Datasets are complete snapshots and reopen independently of the
library collection.

A package follows the existing Scientific Library ZIP format:

| Archive path | Content |
| --- | --- |
| `library.ini` | `[library]` with `library_id`, `library_type=electronics.perfboards`, `provider_id=library.electronics.perfboards`, `format_version=1`, `version`, `display_name`, `description`, `license`, `origin` |
| `payload/library.gxsrl` | UTF-8 JSON with `schema=gxtxt.perfboard.board_library.v1` and a `boards` list |
| `SHA256SUMS.txt` | SHA-256 of the payload followed by two spaces and `payload/library.gxsrl` |

Each list entry is a complete bare board definition as described in the
[Perfboard Dataset guide](../contract.perfboard/README.md). Use a stable ID for
each board in a collection. The Scientific Library Manager validates the package
and the native Perfboard service validates the board dimensions.
