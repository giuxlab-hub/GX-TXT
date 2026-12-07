<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Magnetic Field Preview

Open a magnetic field Dataset in the Dataset Preview and select **Magnetic Field**. If the tab is disabled, enable the component under **Configuration → Preview Components**. Choose **2D** or **3D**, then select **Render**. Editing controls does not rerender the view.

## Plane controls

The reference is the XY plane. Set the rotation axis to X `(1, 0, 0)`, Y `(0, 1, 0)`, Z `(0, 0, 1)`, or a custom direction such as `(1, 1, 0)`. The direction is normalized. Positive angles follow the right-hand rule and are expressed in degrees. Rotation about Z changes the in-plane basis without tilting the plane. Offset is measured in metres along the rotated plane normal. The reference origin is the model origin for planar FEM and the grid centre for a 3D grid.

- **Planar FEM** comes from the existing Electromagnetic Simulation magnetostatic cell and node Datasets. A coplanar section shows the original triangles and their stored magnetic flux density magnitudes. A tilted section shows the values along the exact line of intersection. If the line follows a shared cell edge, both adjoining cell values are shown. A parallel plane away from the mesh has no intersection. In 3D the original field remains on its XY mesh at Z = 0.
- **Regular 3D Cartesian fields** use the existing Scientific Field Dataset contract. The Dataset must declare a real magnetic scalar or one group of three real Cartesian components with the same coordinate axes. The rank-one X, Y and Z axes are identified by their names or semantic roles and can appear in any storage order. The preview reads up to 262,144 grid nodes through Canonical Dataset Access. The 2D view uses a 64 by 64 display grid and trilinear interpolation. Display cells are clipped to the source volume. For a vector field it interpolates the components before calculating the magnitude. The 3D view shows a subset of the original grid samples on dense axes and always keeps both endpoints of each axis. Its color range describes the displayed samples.

The preview is read-only. Section results and 3D display data are discarded with the preview. Rendering does not change the stored field values or rerun the solver.

For developers, `make -C native` builds the numerical helper using C++17 and Tcl 8.6 stubs. The interface uses the GX-TXT Interface Builder Preview target and the existing Native2D and Native3D renderers.
