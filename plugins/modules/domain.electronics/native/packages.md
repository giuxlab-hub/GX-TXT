<!-- SPDX-License-Identifier: GPL-3.0-only -->

# Nominal electronic packages

The versioned catalog records representative manufacturer outlines in millimetres. Terminal widths, standoffs and body heights may vary by part, technology and revision. The editor accepts specific dimensions supplied by the user. Package aliases with an unresolved size or terminal layout require an explicit choice.

The native generator builds a VTP surface with connected coordinates in millimetres and cell arrays **Part** and **Terminal**. It uses simple body, pin, tab and marker primitives with nominal envelopes. Z=0 is the PCB mounting plane. Pin centers are package geometry and carry no inferred electrical function. Generated dimensions describe the package, while board pad dimensions and drill sizes belong to independent footprint data.

The saved recipe includes its catalog version, source, arrangement and dimensions. Library and session previews can regenerate the geometry from these values. Identical recipes share a managed preview artifact for the lifetime of the preview.

The built-in **Dayton RS150-8 Reference Monitor** uses the manufacturer's
driver envelope, cutout and bolt circle. Its sealed cabinet is a nominal
GX-TXT model with a separate baffle, driver, fasteners and binding posts.
The datum is at the woofer axis on the baffle, facing −Y.
[Dayton dimensional drawing](https://www.daytonaudio.com/images/resources/295-354--dayton-audio-rs150-8-6-inch-reference-paper-woofer-specifications.pdf)

The built-in **EI66-23 Myrra 44380** is a sectioned laminated transformer.
It has identifiable E and I plates, a bobbin, primary and secondary winding
envelopes, mounting details and numbered terminals. Its mounting plane is
Z=0 and the center limb runs along X. The winding envelopes and displayed
sheet pitch are nominal. They carry no assumed winding turns, steel grade
or electromagnetic properties. The package and Electromagnetics Studio
share the same EI window and winding fit constraints.
[Myrra dimensions and pinout](https://myrra.com/wp-content/uploads/2017/06/44373-44384-EI66-x-23-230-V-30-VA-Datasheet.pdf) ·
[Shilchar EI lamination dimensions](https://shilchar.com/upload/entproductbrochure/ei-laminations-1-1675707635.pdf)

## Built-in catalog

The Component Editor lists the built-in and installed packages. Open
**Viewers → Engineering → 3D Package Catalog** to browse the same definitions
and inspect their nominal geometry. **Configuration → Libraries → 3D Packages**
adds and maintains optional collections outside the Session inventory.

The **SOIC-14 to DIP-14 adapter** is the nominal carrier envelope used in
the three-deck Hydroponics Controller. Verify the actual adapter dimensions
for clearance or manufacturing work.

The package presets originally shipped with the five Signal Integrity
reference circuits are included in the catalog. They retain their package
identifiers, source links, and nominal geometry so saved components and
reference generators can use the same definitions across sessions.
