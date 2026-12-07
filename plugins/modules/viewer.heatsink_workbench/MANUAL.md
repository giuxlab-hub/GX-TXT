# Heatsink Workbench

Open a heatsink from the Dataset Browser, from the Scientific Libraries context menu, or from **File → Open…**. The left pane uses GX-TXT’s native 3D viewport. Drag to rotate and use the mouse wheel to zoom. The navigation cube changes the viewing direction.

**File → New** starts a parametric definition. **File → New from Geometry…** uses an existing STEP, STL, or VTP geometry dataset. The heatsink records that dataset’s identifier and content revision. Keep both datasets in the session.

Enter dimensions in millimetres, mass in grams, and surface area in square millimetres. Materials use SI units. Thermal resistance is in K/W and can have several entries with distinct sources, test orientations, dissipation levels, and airflow conditions. The Materials, Thermal, Mounting, and Geometry tabs show the complete editable structured data for each section.

Use **Update Model** to validate the edited definition and display its geometry. **Save as Dataset…** creates a session dataset. **Update Dataset** commits changes to an existing session dataset. **Export Definition…** writes its structured definition as JSON.

Published thermal ratings apply under their recorded conditions. A linked or reconstructed 3D model can be used to inspect fit and mounting. Thermal contacts and boundary conditions are specified separately when building an assembly.

**File → Export Fan Surface…** exports one native fan region as an STL. Choose the rotating impeller, stationary frame, motor, or supports. The single rotating part includes the hub, cap and blades, and is centered on the axis recorded in the definition. Exported STL uses heatsink-local millimetres. Scale to metres when preparing a CFD case. The stock fan models are documented external reconstructions.

## File actions

Use **Open…** to select a Heatsink Dataset in the active session. Use **Import…** to load an external definition JSON or Heatsink Dataset ZIP into the workbench, with or without a session. **Save as Dataset…** publishes a draft in the session. **Update Dataset** updates the open session dataset. **Save to Library…** creates a record in the selected managed Scientific Library.
