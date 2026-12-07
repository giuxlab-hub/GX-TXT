<!-- SPDX-License-Identifier: GPL-3.0-only -->

# PCB Dataset Preview

In the Dataset browser, select a PCB Dataset and open its Preview. Overview shows what was recovered and unresolved. Geometry displays ordered vector layers with top and bottom views, color, adjustable transparency, pan, zoom and a dimensional scale. Enable or toggle a layer, select Solo, or enable All. Use Fit to frame the board. Fit on resize updates once the viewport settles. With Fit on resize disabled, the last frame can be clipped by the pane. Coordinates are in the exported origin and are unaffected by viewing the reverse side.

Stackup shows declared layer data and a labeled schematic sequence. Drill shows tool diameter, operation count, coordinates and plating where available. Components and Nets can locate a placement or highlight declared object members in the Geometry view. Source Files displays the original text by selection. The text display is limited to the first 1 MiB. Full source bytes remain accessible through the PCB contract.

The design uses the Dataset Preview Builder host. Asynchronous C++ workers prepare a reduced catalog and draw the selected vector layers in a bounded viewport. Pan preview uses the existing image while the pointer moves. Circular tessellation varies with zoom solely for display, and individual layers retain ordered dark and clear compositing. Component and net controls only change the viewport.

For the lifetime of a Geometry preview, one managed native worker keeps the verified vector document and compiled aperture paths in memory. It clips operations to the viewport and parses the canonical document once per worker lifetime.

The Geometry toolbar can show CAM layers, native design layers, or IPC test points independently. The Stackup tab lists nominal design values and CAM declarations with their source files. Drill records identify their representation and available test access. Components and Nets can open source and member details. Net highlighting follows stored geometry and test contact references.

For KiCad sources, Geometry uses separate patterns for zone outlines, unfilled zones and keepouts. The Stackup tab includes the declared dielectric properties and separate sources for nominal design and CAM claims. The IPC view can show the native outline when the test-point origin has been registered. Component details list assembly status, pads and registered positions with their sources.
