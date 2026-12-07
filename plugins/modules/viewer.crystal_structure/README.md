# Crystal Chemistry Viewer

In **Viewers → Chemistry & Structures**, choose **Crystal Structure** for the
compact read-only crystal viewer. Choose **File → Open…** or press **Ctrl+O**
to select a CIF Dataset from the current Session. The viewer reads the original
CIF and renders its structure without publishing another Dataset. From **Scientific Libraries**,
the record action **Open in Crystal Chemistry Viewer** opens the same compact
window for a locally stored CIF and works without a Session.

Open **Crystal Chemistry** from **Viewers → Chemistry & Structures**, with or
without a Session. Select an installed library example or use **File → Open
Local CIF / CUBE…**. These sources open for inspection without creating a
Dataset. With a Session active, use **File → Open Session Dataset…** to read an
existing CIF or Gaussian CUBE Dataset. **File → Import File into Session…**
imports a local document. **File → Import Selected Source into Session**
publishes the selected standalone sources and preserves their original bytes
and available provenance.

Select a source, then choose **View → Open/Update 3D Structure**. The embedded
canvas takes the place of the source and site panels. Drag to rotate,
Shift-drag to pan or scroll to zoom. **View** also provides Fit Structure and
camera presets. Choose **View → Back to Sources** to inspect another source, edit
density settings, or measure atom sites. Opening the same source with the same
settings again reuses the loaded view and camera.

CIF sources show the expanded atom sites, bonds, cell boundaries and axes.
Select one site to inspect its coordinates and occupancy, or two to four sites
for distance, angle or dihedral. **View → Lattice Repetitions…** opens the
independent **a**, **b** and **c** extra-cell fields in Sources. Zero displays
one unit cell along that axis. For example, 2, 1, 0 displays 3 × 2 × 1 cells.
Choose **Open/Update 3D Structure** or press Enter in a repetition field to
apply the counts. The compact **Crystal Structure** viewer retains its own
lattice panel and **Update** action.

Gaussian CUBE can supply the molecule's embedded atoms, a density overlay, or
both. Set semicolon-separated signed isovalues, opacity, slice axis and
position, and contour value. The source and density retain separate identities.
The built-in decoder creates disposable VTP/VTI display geometry, and GX-TXT's
embedded C++ renderer draws it. The canonical CIF or CUBE remains authoritative.
Display complexity is subject to the configured native graphics budget.

## Real examples

* **Water RHF electron density:** the CUBE contains solver-input H2O atom
  positions and the computed molecular electron-density grid, so its source
  structure and density render together. PySCF 2.14.0, RHF/STO-3G,
  total energy -74.94588076098967 Hartree.
* **Diamond periodic RHF charge density:** COD 2101499 CIF supplies the
  conventional diamond lattice and symmetry; the CUBE contains a periodic
  Gamma-point RHF/GTH-SZV/GTH-Pade computed density using the COD lattice
  constant and aligned carbon sites. Total energy -10.137229024352761
  Hartree. Both source identities remain visible and independent.
* **Water signed difference density:** a second RHF/STO-3G water calculation
  moves one hydrogen by 0.06 Å. The perturbed density is subtracted from the
  first calculation on exactly the same 48³ grid. The resulting CUBE has real
  positive and negative lobes. Use isovalues `-0.003;0.003` to display both.
* **Halite, quartz, calcite, anatase, iron, copper, silicon, layered carbon,
  urea and additional structures:** select their COD entries from the library.

`library/index.tsv` records every original CIF/CUBE file's URL, citation,
rights and SHA-256. COD states the database is CC0; each CIF also carries its
original author and publication. GX-TXT Task 006 authors release the computed
CUBE output data under CC0-1.0. The exact PySCF input script and solver logs
are in `library/density/`; `crystal_data.py` performs CUBE Bohr-to-ångström
coordinate conversion and VTI/VTP display conversion. The original density
numbers remain in e/Bohr³.

## Limits

CIF atom sites require fractional coordinates and a valid unit cell. The
viewer handles operations in the CIF, or uses its bundled crystallographic
space-group operation table when a CIF supplies only group identity. A CUBE
with multiple orbital arrays is rejected because it is not a scalar electron
density field. VTI display artifacts are regenerable and may differ in byte
encoding from the source CUBE; original scientific values are never changed.
