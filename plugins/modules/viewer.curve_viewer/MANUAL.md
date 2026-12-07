# Curve Viewer user manual

Curve Viewer builds scientific figures from canonical Datasets in the open
GX-TXT Session. Compose curves, compare sources, display uncertainty, inspect
distributions and explore genuine three-dimensional data. The original
Native2D renderer draws 2D figures. The existing modern GX3DE / Native3D engine
draws 3D figures; the deprecated Viewer is not required.

## Contents

- [The objects you work with](#the-objects-you-work-with)
- [Open the Viewer and make a first figure](#open-the-viewer-and-make-a-first-figure)
- [Navigate the window and native view](#navigate-the-window-and-native-view)
- [Choose Datasets and bind Variables](#choose-datasets-and-bind-variables)
- [Choose a 2D plot kind](#choose-a-2d-plot-kind)
- [Style, color and opacity](#style-color-and-opacity)
- [Physical axes, units and exact bounds](#physical-axes-units-and-exact-bounds)
- [Panels and annotations](#panels-and-annotations)
- [Uncertainty, bands and explicit bar bounds](#uncertainty-bands-and-explicit-bar-bounds)
- [Families, ordering and row filters](#families-ordering-and-row-filters)
- [Compare scientific sources](#compare-scientific-sources)
- [Legends and manual placement](#legends-and-manual-placement)
- [Graphics, axes and layout reference](#graphics-axes-and-layout-reference)
- [Make and explore a 3D figure](#make-and-explore-a-3d-figure)
- [Exact triangular cell fields](#exact-triangular-cell-fields)
- [History and saved Workspaces](#history-and-saved-workspaces)
- [Publish a Graph or Variant](#publish-a-graph-or-variant)
- [Export, representations, Clones and snapshots](#export-representations-clones-and-snapshots)
- [Advanced PlotSpec and older Workspaces](#advanced-plotspec-and-older-workspaces)
- [Complete command and shortcut reference](#complete-command-and-shortcut-reference)
- [Five worked scientific examples](#five-worked-scientific-examples)
- [Troubleshooting and scientific interpretation](#troubleshooting-and-scientific-interpretation)
- [Help and public API references](#help-and-public-api-references)

## The objects you work with

| Object | Meaning and lifetime |
| --- | --- |
| **Session** | The current scientific project and its canonical data, Plots and saved Workspaces. Open the intended Session before opening the Viewer. |
| **Canonical Dataset** | A published scientific data object with a stable Dataset ID, schema and source identity. A displayed filename is not a substitute for this identity. |
| **Variable** | A Dataset column or array with a stable Variable ID, numeric type, unit and shape. Friendly labels help you choose it; the binding retains its actual ID. |
| **Source / Series** | A binding from a Dataset's Variables to X, Y and optional uncertainty, family or other roles. Several series can use the same Dataset. |
| **PlotSpec** | The description of a figure: bindings, panels, axes, styles, filters and presentation. It describes how data are shown; it does not replace the measured source values. |
| **Draft** | Your current local PlotSpec and native view. Edits affect this draft until you explicitly publish. |
| **Graph** | A real item in main Plots, with its original provider and publication owner. |
| **Variant** | A separately named presentation associated with a source Graph. Creating a Variant is an explicit publication action. |
| **Workspace** | A Session-owned saved editing Document. It preserves the draft, source pins, layout and view through the original Workspace and History services. |
| **Clone** | A captured object whose supported scientific sources and resources are frozen by CORE. An image-only Clone has no editable canonical PlotSpec. |
| **Scientific snapshot** | A complete detached scientific capture directory which CORE validates and rerenders. An arbitrary copied PNG is not a scientific snapshot. |
| **Native representation** | An independently retained view of an actual published 3D Plot, with its own source status and explicit synchronization action. |

**Save Workspace** keeps an editable draft. **Publish Plot** creates or updates a
Graph or Variant. **Export** writes an image or vector file. Exporting or saving
a Workspace does not add a main Plots row.

Source bindings are pinned and checked. If a Dataset, Session or opened target
changes outside the Viewer, an operation can be refused rather than applied to
a different source. Reopen the intended object and review its current state.

## Open the Viewer and make a first figure

1. Open the intended Session. Publish or import data through its normal Dataset
   owner so that it is available in the canonical catalog.
2. Open the **Curve Viewer** tile in Viewers. Choose **New 2D Plot** for an X/Y
   figure, or **New 3D Plot** for genuine X/Y/Z data.
3. Choose **Add canonical source…**. Select the actual Dataset, then choose the
   numeric Variables in **Dataset and variables**. Confirm units and stable IDs,
   not just column positions.
4. For a 2D series, choose its label, kind, left or right Y axis and visibility.
   Apply. Select the new series in Sources to inspect or change it.
5. Use **Fit Plot**. Edit the title, axes and styles through the relevant
   Inspector sections. A successful Apply updates the draft.
6. Choose **Save Workspace** and a useful name. Publish only when you intend to
   create or update an item in the main Plots list.

![Curve Viewer with Sources, a selected series, native canvas and contextual Inspector](manual_assets/main_viewer.png)

The illustrations show actual synthetic figures. Their titles and Dataset names
are examples; choose the actual IDs published in your own Session.

## Navigate the window and native view

The **Sources** tree identifies the Plot, panels, axes, series and annotations.
Selecting a row changes the contextual **Inspector**. Select a panel before
adding a source to choose its destination. A hidden curve remains an editable
source.

Use the separate **+** button beneath Sources to add a source. **Edit** shows,
hides, moves or removes the selected element. Moving a series updates
presentation order and keeps it selected.
Removing a series or annotation removes it from this draft. Removing a panel
removes its contents; the final panel cannot be removed. These operations do not
delete the canonical Dataset. The tree scrolls horizontally for long identities.

![Compact Sources Edit menu opened from the keyboard](manual_assets/source_edit_actions.png)

| Gesture or control | Effect |
| --- | --- |
| 2D mouse wheel | Zoom the native view. |
| 2D middle-button drag | Pan the native view. |
| 2D double-click | Fit the native figure; explicit configured bounds still apply. |
| 2D click | Select a source point/series or axis where the renderer exposes a hit. |
| Drag a painted 2D series legend | Preview manual legend placement; release commits one edit. |
| 3D drag | Orbit the original native camera. |
| 3D middle-button drag / wheel | Pan / zoom the native camera. |
| **Fit Plot** | Fit through the figure's existing owner, respecting explicit presentation constraints. Both retained Fit aliases invoke the same action. |
| **Reset native view** | Invoke the native reset/fit path. Clear explicit axis bounds for an automatic range. |

**Advanced** exposes additional operations and side-panel visibility. Collapse
Sources or Inspector when you need a larger canvas; drag the sashes to resize
them. The action-row **More** overflow retains actions which do not fit the
width. It is separate from Advanced. **Show Description / History strip**
toggles the strip; **Full status / History details…** opens the complete record.

Property forms fit the current work area. Switch tabs and use the vertical
scrollbar for long sections. Tab and Shift+Tab move focus. Return applies a
Viewer property form when the focused control does not consume that key;
use the visible Apply button when in doubt. Escape closes/cancels it. The window close control
cancels the form. Apply validates all fields and can report an error without
accepting the edit. A form opened before another draft edit becomes stale:
close it and reopen the relevant Inspector.

During 3D preparation, the previous accepted frame stays visible. The pending
frame is not yet an accepted draft. **Cancel native preparation** or Escape
cancels that preparation; Close Workspace and Full status remain available.
Wait for the ready frame before publishing, exporting or editing it further.

## Choose Datasets and bind Variables

**Add canonical source…** uses the actual catalog selection. Changing the
Dataset changes the offered Variables. Choices show canonical name, unit and
stable ID. Numeric roles require compatible shapes and supported rank; an
arbitrary text column cannot serve as a coordinate.

![Actual canonical Dataset chooser](manual_assets/source_chooser.png)

![Actual series-variable binding form](manual_assets/series_variables.png)

| Binding field | Use |
| --- | --- |
| Dataset | The canonical Dataset owning this series; choose it explicitly. |
| X Variable / Y Variable | Coordinates and response for an ordinary 2D series. |
| Series label | Legend label. An explicit label takes precedence over a generated label. |
| Plot title | Draft title; changing it does not publish or rename a Graph. |
| Kind | Scientific display kind, described below. |
| Y axis | Left or right. Each resolves its own compatible units and range. |
| Visible | Hide/show without losing the binding. |
| Family Variable | Optional member/group identity for supported kinds. |
| X/Y uncertainty | Optional symmetric/asymmetric error roles. |
| Band lower/upper; bar lower/upper | Explicit bound Variables for the corresponding kind. |

**Inspect canonical Dataset** opens the original read-only Dataset Viewer. In a
2D figure select a **series**, then Inspect. Selecting only the Plot or an axis
is insufficient: the Viewer reveals Sources and asks you to select a data
series. In 3D it inspects the bound Dataset. Use schema/provenance and Variable
metadata to confirm units, numeric types, rank and shape.

Editing bindings, labels or display units does not edit source measurements.
Change data through its legitimate producer/import/editing workflow, then
deliberately reopen/rebind. A stale identity requires source review, not
suppression of validation.

## Choose a 2D plot kind

Choose **Series label and kind…** for the selected series. A kind describes a
scientific interpretation, not merely a different icon.

| Kind | Interpretation and required information |
| --- | --- |
| auto | Let the existing owner choose a supported ordinary presentation. Choose an explicit kind when representation matters. |
| line | Connect admitted X/Y samples in their chosen order; segments are not extra measurements. |
| scatter | Draw sample markers without connecting lines. |
| line_marker | Draw connecting lines and actual sample markers. |
| step | Draw steps with a pre/post/mid convention. |
| errorbar | Draw supported bound X/Y uncertainty around the coordinates. |
| band | Draw explicit lower/upper response bounds; no confidence interval is inferred from the curve. |
| bar | Draw bars at X with Y height relative to a baseline, optionally with explicit bounds. |
| histogram | Bin the selected **Y Variable's** finite observations. Its value axis uses that response's physical unit. |
| box_whisker | Show CORE quartiles, median, whiskers and optionally actual outlier samples. |

Exact cell fields use their dedicated topology form rather than an ordinary
series pretending to supply a mesh.

Changing kind can require removal of incompatible options. The confirmation
describes the change. Cancel retains the original draft; Undo restores the
previous accepted edit. Review the resulting summary instead of assuming every
uncertainty, family or distribution option carries across.

### Step, bar, histogram and box options

Select the series and open **Distribution**. Other kinds do not use this form.

| Field | Values, unit and default |
| --- | --- |
| Step mode | pre, post or mid; blank uses post. Controls where a held level changes relative to X. |
| Bar width | Positive **fraction of the smallest distinct X spacing**, default 0.8; dimensionless, not an absolute X distance. Values above one may overlap. Keep current, Custom, Automatic and Use default (unset) are distinct. Explicit bar bounds take precedence and disable width. |
| Bar baseline | Source Y units; default zero. Keep current, Custom, Automatic and Use default (unset) preserve the chosen policy. |
| Histogram bins | Automatic or Custom integer 2–512. The custom entry initially offers 10. |
| Histogram normalization | Blank/default count, probability or density. Counts total samples; probability heights sum to one; density integrates to one after multiplying by bin width and has reciprocal displayed-value units. |
| Whisker length | Positive IQR multiplier; blank is 1.5. Whiskers stop at actual samples inside the fences. |
| Show actual outlier samples | Blank defaults to yes; 1 shows, 0 hides. This changes visibility, not the collected data. |

A histogram or box is a distribution summary. Bin centers, quartiles and
whiskers are derived values, not a one-to-one list of source rows.

## Style, color and opacity

Select a series and open **Series style…**. Line, Markers and Color use the
shared GX-TXT fields. Automatic, inherited and explicit values remain distinct.

![Series style form in a compact window](manual_assets/series_style.png)

| Field | Choices or meaning |
| --- | --- |
| Line pattern | Blank, auto, inherit, solid, dashed, dotted, dashdot or none. None explicitly suppresses the line. |
| Line width | Positive custom pixels, or Keep current / Automatic / Inherit. |
| Marker | Blank, auto, inherit, none, circle, square, diamond, triangle_up, triangle_down, plus, x or star. |
| Marker size | Positive custom pixels, or Keep current / Automatic / Inherit. |
| Marker fill | Blank, auto, inherit, none or full. |
| Series color | Keep current, Custom RGB, Automatic or Unset / inherit. Choose the native chooser or a valid #RRGGBB. |
| Opacity | 0–100 percent, stored as 0–1; zero transparent, one hundred opaque. Keep current, Custom, Automatic and Inherit preserve their policies. |

Moving the opacity slider prepares the form value. Apply commits one accepted
edit, rather than a History step per motion. Appearance also depends on kind,
enabled geometry, overlapping series and scientific source color bindings.

RGB fields throughout the Viewer share a native chooser, hex entry, swatch and
setting selector. Canceling the chooser retains the prior value; a chosen color
still requires Apply in the enclosing form. The **accepted effective color**
note describes the last accepted receipt when available. A hidden legend,
disabled border or unavailable receipt may have no exposed RGB; none is inferred.

**Unset / inherit** removes an override. **Automatic** asks the owner to choose.
**None** and **Transparent**, where offered, explicitly request no opaque fill.
Annotation colors are explicit and do not offer inheritance. A named palette or
scalar binding is a scientific selector rather than an RGB text field.

![A chosen RGB value before applying the enclosing form](manual_assets/series_color.png)

## Physical axes, units and exact bounds

Select X, left Y, right Y or a 3D axis, then open **Axis**.

| Field | Meaning |
| --- | --- |
| Label | Explicit axis title; blank uses the owner's normal label. |
| Display unit | Source or a registered compatible unit, for example V to mV. Incompatible dimensions are rejected. |
| Scale | Blank/auto, linear or log. Log requires admissible values and bounds. |
| Direction | Blank/auto, normal or reverse; source values do not change. |
| Minimum / Maximum | Explicit bounds in **display coordinates/units**. Blank removes the override. |
| Major step | Valid positive spacing in display coordinates, or blank for automatic ticks. |
| Exact custom X tick positions | Semicolon-separated displayed X positions. |
| Matching custom X labels | Semicolon-separated labels, with matching count. |
| X minor grid | Blank, off or auto. |

After choosing X display unit ms, a bound of 500 means 500 ms, not 500 s.
Predicates still compare source units. Review ranges and custom ticks when
changing units.

Fit respects explicit bounds. Clear Minimum/Maximum, Apply, then Fit for an
automatic range. Requested bounds differ from an equal-aspect expanded display
rectangle; persistence retains the request without repeated widening.

Equal aspect is useful for geometric coordinates with compatible units. For
scientific X/Y of different dimensions, use the appropriate automatic aspect.
A screen slope is not a unit-free physical angle. Aspect does not alter data.

![Selected axis and its accepted range](manual_assets/axis.png)

## Panels and annotations

### Panels

Open **Panels and shared X layout**. **Panel action** edits the selected panel
or adds a panel. **Stable panel ID** must be unique. **Panel title** is its
heading. **Separate panels with shared X** enables supported multi-panel
composition. A new panel copies the first panel's explicit X-axis settings.
Bind its series deliberately and check compatibility.

Select a destination panel before Add source. Sources Edit moves/removes panels
and series. Series order controls drawing/legend order, not source-row sorting.

![Accepted panel title](manual_assets/panel.png)

### Annotations

Select a destination panel, then **Annotation**, or select an annotation to edit.

| Type | Fields used |
| --- | --- |
| reference_line | Associated axis x, left or right, plus Value. |
| reference_region | Associated axis and Minimum / Maximum. |
| text | Associated axis, X / Y positions and Text annotation content. |

Positions use the associated display units. All types offer explicit RGB,
solid/dashed/dotted/dashdot/none line style and line width. The initial form
starts with an X line at zero, region zero to one, text zero/zero, gray #555555,
dashed width one. Change these for the actual units. Only type-relevant fields
are admitted. To caption a reference line or region, add a separate text
annotation; nonempty text content on either reference type is refused.

## Uncertainty, bands and explicit bar bounds

Uncertainty is an explicit scientific binding. The Viewer does not estimate it
from residuals or assume an error bar is a standard deviation.

In **Dataset and variables / Uncertainty**, choose X/Y mode independently:
none, symmetric or asymmetric. Bind the corresponding numeric Variable(s) from
the source. Symmetric error uses a magnitude; asymmetric error uses the
supported lower/upper error roles. Units must be compatible with the coordinate.
CORE validates shape, magnitude and combination constraints.

Bind actual **Band lower/upper** response-bound Variables for a band, and
**Bar lower/upper** for explicit bar intervals. Absolute bounds differ from
uncertainty magnitudes: a standard-deviation column is not a lower bound.
Explicit bar bounds override spacing width. Incompatible kind changes do not
preserve meaningless error/band fields.

Record how uncertainty was obtained. A shaded interval is a confidence interval
only when its producer's statistical contract says so. Display conversion does
not change this interpretation.

## Families, ordering and row filters

Select a series and open **Source filters…**. Family grouping divides one
canonical Dataset into members; a secondary family can refine that division.
Auto, line, scatter, line_marker and step support the ordinary family controls.
Other distribution/topology kinds have their own restrictions.

| Field | Meaning and normal default |
| --- | --- |
| Family Variable | Blank gives an ungrouped series; a binding supplies member identity. |
| Secondary family Variable | Optional second grouping identity. |
| Family label prefix | Prefix for member labels derived from grouping values. The automatic series label preference and its character limit apply to the proposed source series label. Each member retains its grouping value. |
| Ordering Variable | Blank preserves original Dataset order; explicit ordering changes traversal only. |
| Break at original row gaps | Enabled by default; separate segments where retained original row identities are discontinuous. |
| Row predicates | All combined with AND; thresholds use source units. |
| Expert exact row ordinals | Optional zero-based original rows, e.g. 0 2 5, not screen indices or one-based spreadsheet rows. |

Open **Add row predicate…**. Choose Append, Edit selected, Replace or Clear,
then the actual Variable and operator.

| Operator | Required value |
| --- | --- |
| exact_equal, not_equal | One exact source value. |
| less_than, less_equal, greater_than, greater_equal | One source-unit threshold. |
| between_inclusive | Lower/upper source limits, both included. |
| in_set | Literal list of accepted values. |
| is_finite, is_nonfinite | No comparison value. |

When opened directly through Advanced **Add row predicate…**, Apply commits
the predicate to the draft. When opened from the Filters form's Add/Edit
controls, nested Apply updates that pending form; Apply the outer Filters form
to commit once. Closing/changing the parent invalidates a stale nested editor.
Literal lists and expert records are data, not commands.

![Guided predicate editor](manual_assets/predicate.png)

Filters do not renumber/delete source rows. Sorting/grouping changes drawing
order. Nonfinite rejection, summaries, display reduction and interpolation can
make rendered points differ from source rows. Trace measurements by original
row identity.

## Compare scientific sources

**Compare source series…** requires at least two distinct enabled, fully bound
2D canonical series. This path rejects filters/exact subsets and cell
associations it cannot faithfully represent.

Choose overlay, top_bottom, stacked, difference or ratio; normalization none
or minmax; stack offset when stacking; and denominator floor for ratios. The
floor is a numerical guard, not measurement uncertainty. CORE checks supported
units and source compatibility.

The supported comparison uses linear interpolation over the intersection on
the first source's grid. Differences, ratios, normalized and interpolated
points are derived values, not new measured rows. Keep the Workspace and
canonical sources; not every comparison has a complete detached snapshot form.

**Inspect Workbench comparison…** displays a result already computed by the
original Workbench. First open its **View → Compare** or residuals panel and
compute the intended comparison. Keep that live owner available. The Viewer
does not fabricate a missing result or treat its evaluation points as new
canonical row identities.

## Legends and manual placement

Open **Legend**. Explicit Legend fields take precedence over Graphics defaults.
Blank removes the local override.

| Field | Values / unit |
| --- | --- |
| Placement | Blank, inside, below, above, left, right, manual, none. None hides. |
| Inside anchor | Blank, northeast, northwest, southeast, southwest, north, south, east, west, center. |
| Layout | Blank, auto, row, stacked, wrapped. |
| Columns | Positive admitted count, or blank for owner layout. |
| Font size / Font unit | Size; blank/inherit, px or pt unit policy. |
| Alignment | Blank, start, center, end. |
| Margin | Pixels. |
| Manual X | 0–100% of full canvas, increasing left to right. |
| Manual Y | 0–100% of full canvas, increasing bottom to top. |
| Background | RGB, permitted None/Transparent, or Unset / inherit. |
| Border | Blank/inherit, 0/1, off/on or false/true. |
| Border color | RGB or Unset / inherit; invisible when border is disabled. |

![Legend form with manual canvas percentages](manual_assets/legend_settings.png)

For 2D, press on the **painted series legend**, drag, then release. The native
renderer previews the move and clamps the full box to a readable position.
Release stores Manual placement and accepted coordinates as **one History
edit**. Cancel restores the last accepted position. Undo restores the previous
placement; Redo reapplies it. A click without movement does not require a new
placement.

Coordinates describe the full canvas; clamping uses each panel's available
geometry. The existing setting is **shared across panels**: dragging the second
panel's legend changes that setting, not a separate per-panel coordinate. Use
Inspector percentages for keyboard entry.

![Actual painted legend during a physical drag](manual_assets/legend_drag.png)

![Two-panel figure after a shared legend move with Graphics fallback colors](manual_assets/multipanel_legend.png)

Save Workspace retains placement. Publication captures admitted presentation;
export uses the native result. A 2D drag does not pick a 3D legend. GX3DE manual
placement uses its separate existing 3D owner and admitted controls.

![Actual 3D legend with an explicit presentation](manual_assets/legend_3d.png)

For example, Graphics fill #FFF1C9 and border #123456 remain effective when
Legend overrides are Unset / inherit. Explicit Legend RGB wins until removed.
Hidden legends, disabled borders and transparency remain distinct states.

For an external placement, a technical Legend `external_margin_px` applies
when the Legend has no explicit `margin_px`. An explicit Legend margin,
including zero, takes precedence over the alias. Both precede Graphics defaults.

![Actual 3D legend after restoring Graphics fill/border inheritance](manual_assets/legend_3d_inherit.png)

## Graphics, axes and layout reference

**Renderer presentation…** opens Graphics. Inspector also exposes Graphics,
Axes and Layout presentation. Labels use spaces for the names below. Blank
removes a draft override; inherit uses the original inheritance policy where
offered. Boolean zero is explicit false, not blank. The owner validates finite
numbers, ranges and dimension-specific combinations.

In a 2D technical PlotSpec, use the panel's `axes` entries `x`, `y_left` and
`y_right` for label, display unit, scale, bounds and major step. In a 3D
technical PlotSpec, use the root `axes` entries `x`, `y` and `z`. Use the
same Axis Inspector for these settings. A 3D major step is in display units for
a linear axis and in decades for a logarithmic axis. A step larger than the
interval displays its first tick only. Blank gives automatic spacing.

The root `title` is shared by Plot title and the 3D Scene title. The expert
editor retains saved flattened Graph compatibility fields in the Workspace
and accepts their removal. Use the current axis or title owner for draft edits.
Viewer publication uses the canonical title and axes from its draft.
Numeric formats such as `z_format` remain editable in
`native_presentation.axes`. Its `enabled` switch controls this presentation
section, including numeric formats.
3D `aspect_mode` and `aspect_ratio` belong to `native_presentation.graphics`.
The 3D Scene dialog edits the root title and axis labels. Automatic labels use
the Dataset coordinates and their display units. Scene also edits
`config.plot_type`, which takes precedence over a captured
`native_presentation.plot_config.plot_type`.

For Native3D, `native_presentation.plot_config.chunk_rows` requests the number
of rows per table read or cells per grid read. The worker bounds its page
budget to 100–65,536, including for older Graphs. The final page can be
smaller. Point counts and scientific geometry follow the selected data and
reduction settings.

### Graphics fields

| Fields | Meaning and unit |
| --- | --- |
| width_px, height_px | Native2D exports PNG at these pixel dimensions and SVG with the corresponding viewport. PDF uses the same width and height in points (72 points per inch). |
| dpi | Native2D converts point-sized fonts using this setting (device size = font size × DPI / 72). Pixel fonts keep their device size. PNG pixel dimensions, the SVG viewport and PDF page dimensions come from width and height. Native2D keeps vector paths at those dimensions. This control does not set a rasterization resolution for the vector exporter. |
| font_unit | Inherit, px or pt where offered. |
| font_size, axis_label_font_size, title_font_size | General, axis-title and figure-title sizes under that unit policy. |
| line_width | General width fallback; explicit series width takes precedence. |
| grid_mode | Native3D exposes Inherit, None and Major. It draws major tick lines and honors explicit per-axis grid settings. Saved legacy Minor and Both settings retain their major-grid appearance. |
| grid_color, background | RGB; Graphics background also offers Transparent. |
| legend_placement, legend_inside_preset, legend_layout, legend_alignment | Defaults using the offered placement/anchor/layout/alignment choices; explicit Legend wins. |
| legend_columns, legend_font_unit, legend_font_size, legend_margin_px | Legend count, typography and pixel margin defaults. |
| legend_background, legend_border, legend_border_color | RGB/boolean fallback for Legend. |
| view_azimuth, view_elevation | Initial 3D view angles in degrees. When the draft retains a camera pose, use Native camera or orbit the view to change these angles. |
| projection | For a prepared Native3D view, Graphics shows the effective camera projection. Apply Orthographic, Perspective or Inherit to update the same camera without changing its pose. Inherit restores orthographic projection. |
| aspect_mode, aspect_ratio | Native aspect policy and explicit ratio; valid choices depend on 2D/3D owner. Equality is not unit conversion. |
| colormap | Named scalar palette admitted by the native owner. |
| colorbar_visible, colorbar_label, color_unit | Scalar legend visibility, label and compatible display unit. |
| color_min, color_max | Scalar display limits in the color unit; mapping changes, data do not. |

A 3D property does not create a third coordinate in a 2D draft. A palette maps
scalar values; it is not one RGB color. A colorbar requires the relevant scalar
mapping. Review the accepted native frame.

![Accepted graphics presentation](manual_assets/graphics_result.png)

### Axes presentation fields

The following fields can occur in stored Graph presentation. In the technical
editor, set units, labels, bounds, steps and scales on the canonical scientific
axes described above. Use the root title for heading edits. The Field Reference
identifies fields retained for historical Graphs.

| Fields | Meaning |
| --- | --- |
| enabled | Enable explicit axes override; zero explicitly disables it. |
| x_unit, y_unit, y2_unit, z_unit, time_unit | Historical unit fields. For an elapsed-time X axis, choose the display unit in the X-axis Inspector. |
| x_label, y_label, y2_label, z_label, title | For a 2D panel, set its right-axis label in the axis Inspector or in `axes.y_right.label`. In 3D use Scene for its title and axis labels. |
| x_min/max/step, y_min/max/step, y2_min/max/step, z_min/max/step | Display bounds and tick spacing for each named axis. |
| x_scale, y_scale, y2_scale, z_scale | Inherited or admitted linear/log scaling. |
| z_format, zgrid | Native Z formatting/grid policy. |
| xy_aspect_mode | Native XY aspect policy. |
| view_azimuth, view_elevation, projection | Use Graphics for the initial view and projection. A retained camera owns its pose. |
| aspect_mode, aspect_ratio | Historical axis fields. Set 3D aspect in Graphics. Manual ratio takes three finite positive X, Y and Z entries. |
| colormap, colorbar_visible, colorbar_label, color_unit, color_min, color_max | Set the scalar palette, limits, units and colorbar in Graphics for a 3D draft. |
| background, grid_color | Set the background in Graphics. An enabled global Axes grid color takes precedence until a new color is chosen in Graphics. Per-panel colors remain independent. |
| ygrid_source | The Y axis supplying the grid in a dual-axis figure. |
| align_ylabels, ylabel_x | Shared alignment and original layout label-position override. |
| x_level_scale, y_level_scale, y2_level_scale, z_level_scale | Structured native level-scale dictionaries; expert data using the installed render-settings schema, not commands or replacement unit conversions. |

In Technical PlotSpec, edit view_azimuth, view_elevation and projection under `native_presentation.graphics` when setting the initial view. A saved `native_presentation.camera` controls the displayed pose and projection. Use Native camera to edit that pose, or remove the camera record in the same technical edit to apply the Graphics view.

### Layout fields

| Field | Meaning |
| --- | --- |
| layout_auto | Enable the owner's automatic layout. |
| layout_margin_left/right/top/bottom | Original figure margins. |
| layout_gap | Panel separation. |
| layout_ylabel_dist | Y-label separation. |
| layout_ylabel_x | Native2D left Y-label X as a percentage of the panel plot width. Zero is the left edge, 100 the right edge. A negative value places the label to the left. A per-axis label position takes precedence. |
| layout_title_dist | Native2D clearance beneath chart and panel titles, in device pixels. A blank or negative value uses automatic spacing. |
| layout_legend_dist | Native2D clearance between an above/below legend and the panel or its axis captions, in device pixels. A blank or negative value uses automatic spacing. Inside, manual and side placements use their legend controls. |
| align_ylabels | Align panel Y labels. |
| layout_ylabel_allow_negative | Permit the original negative label-position policy. |

Layout uses original renderer layout coordinates, not source units or Legend
canvas percentages. Leave blank for automatic placement unless a documented
explicit layout is needed. Review the frame/export after changing margins or
fonts; tight margins can crowd labels.

## Make and explore a 3D figure

Choose **New 3D Plot** and bind actual numeric X/Y/Z. Rank-one tables and
admitted rank-two grids use the original Plot owner. A 2D curve does not become
genuine 3D merely by enabling an engine.

Optional **Color/Scalar C** maps an independent scalar; optional **Family**
supplies members. Shapes must match topology. Without an independent scalar,
the owner resolves its normal interpretation.

![Modern native 3D figure and Inspector](manual_assets/viewer_3d.png)

### 3D kinds and Scene fields

Open **Scene / Native 3D configuration**. Blank uses descriptor defaults.

| Field | Values and meaning |
| --- | --- |
| Title; X/Y/Z labels | Same accepted Plot/Axis fields. Blank/auto axis labels derive from Variables and units. |
| 3D plot type | line3, scatter3, surface, mesh, contour3, trisurf, heatmap; default scatter3. |
| Point order for line3 | dataset_order default, or sort_x; only enabled for line3. |
| Legend content | Auto default, none, series or family. |
| Family legend prefix | Auto means Family Variable label; enabled with family binding. |
| Line width | Inherited by default; line3/mesh/contour3. |
| Marker size | Default 5; scatter3. |
| Contour levels | Default 12; contour3. |
| 3D display reduction | Inherit default, auto, none, stride or minmax. Display selection only. |
| 3D display target points | Inherited or integer 100–8000000. |
| Additional output format | None default, svg or pdf, through supported original output owner. |

Line3 connects ordered XYZ samples; scatter3 shows points. Surface, mesh and
heatmap require admitted grid/topology, not invented surfaces through unrelated
observations. Contour3 shows supported level geometry; trisurf uses admitted
triangulation. Incomplete/inconsistent topology is refused. Choose a kind
matching how your data were acquired.

### Camera

Open Camera. Enter vectors as semicolon-separated X;Y;Z.

| Field | Meaning |
| --- | --- |
| camera_position | Eye position in native coordinates. |
| camera_target | Look-at point. |
| camera_up | Nondegenerate orientation vector, not a scientific axis binding. |
| projection | Orthographic or perspective; perspective changes apparent scale with distance. |
| orthographic_height | Positive orthographic native view height. |
| near_clip, far_clip | Valid ordered clipping distances; outside geometry can disappear. |
| vertical_fov_degrees | Valid vertical perspective field of view in degrees. |

The original validator rejects nonfinite/degenerate vectors and invalid frusta.
Scientific presentation can normalize the scene: camera vectors are in native
scene coordinates, not necessarily the raw Dataset units. Start with Fit and an
oblique orbit; inspect the current native view before entering an explicit
target. For example, a target outside a scene bounded by −0.5 to 0.5 moves that
scene off center even if those numbers resemble a physical data coordinate.
Fit centers/sizes the view while preserving its viewing direction.

**Known existing 3D limitation:** a view nearly along an axis can make its caption
unreadable in the original GX3DE renderer. This was reproduced identically on the
accepted P011 baseline and the corrective candidate, including a Z-axis title.
P011-bis does not correct this caption behavior or guarantee readable labels at
every camera angle. The canonical Dataset values and requested camera remain
unchanged. An oblique view may make the text legible, but changing the view is
not a correction of the underlying limitation.

Fit/Reset and mouse navigation use that camera owner. **Toggle 3D camera
controls** shows/hides its overlay, initially hidden for ordinary figures.
Camera changes do not transform measurements. Export captures current camera
presentation into the draft for subsequent Workspace Save.

### Modern GX3DE and retained representations

**Independent native representations…** offers Open current Plot, Open retained
representation and explicit Sync retained representation for actual published
objects. Review source status before Sync. Historical v3 representations remain
consultation-only here; they are not silently converted or synchronized as v4.

Engine 3D exposes scoped scientific layers and original view, lighting and
presentation controls. Select a layer by its displayed identity. Supported
opacity/overrides apply to it. Source-bound RGB can be protected: Base color is
then disabled and an override refused. Use legitimate scalar/palette controls
or supported lighting. Lighting RGB changes illumination, not scalar data.

The original view controls offer **Background RGB**, **Gradient bottom RGB**
and **Gradient background** enablement. A bottom color affects the view only
with the gradient enabled. **Light RGB** controls the admitted lighting color;
the separate directional-light color editor addresses an individual light.
Use their native chooser/hex/swatch controls and the original **Apply view**
action: choosing an RGB prepares a pending control value. Layer Base edits use
that layer's Apply action and remain unavailable for protected scientific RGB.
Canceling a chooser or closing a pending editor is not an accepted color change.

![Actual retained scientific surface with GX3DE lighting controls](manual_assets/retained_surface.png)

**Consult selected provider 3D Plot…** requires an actual selected provider
Graph in main Plots. It opens read-only original consultation with its existing
Left/Right/Up/Down, Roll, Fit/Reset, combined Axes / grid and Close controls. It does not
convert that provider or publish a new Plot.

## Exact triangular cell fields

First publish canonical Cells and Nodes Datasets, then use **Field**. Choose
Exact cell field or Actual centroid profile.

| Field | Required identity |
| --- | --- |
| Cells / Nodes Dataset | Actual canonical source owners. |
| Cell sample X/Y | Actual centroid/sample coordinates. |
| True integer node identity | Node-ID Variable; not inferred from floating coordinates. |
| Node X/Y | Node coordinates. |
| True integer cell identity | Cell-ID Variable. |
| Triangle node references 1/2/3 | Actual integer references to each cell's three nodes. |
| Cell scalar | Actual cell-associated numeric value. |

The exact field retains original triangular topology without interpolation.
The centroid profile shows actual centroid samples, not an interpolated nodal
field. Missing/invalid references and unsupported associations are errors.

## History and saved Workspaces

Accepted draft edits enter original scientific History. Undo/Redo edit the
current timeline. Previous/Next browse; Return to latest restores the latest
state. Browsing an old step is not permission to overwrite the latest draft.
**Restart here…** uses the original confirmation/branch workflow. Cancel keeps
the timeline; review the offered restart/backup choice.

![History restart confirmation with Cancel](manual_assets/history_branch.png)

**History timeline…** opens the timeline. **Clear draft History…** requires
editable latest state and confirmation. It does not delete Datasets or unpublish
Graphs. Full status / History details shows the complete description.

| Workspace action | Result |
| --- | --- |
| New | Separately named draft; review dirty-draft confirmation. |
| Save | Persist draft, source pins, native view and layout; a new draft asks for a name. |
| Open | Load an existing Session Workspace with source checks. |
| Duplicate | Separately named copy through original owner. |
| Rename | Rename Workspace, not source data or Graph. |
| Session Workspaces | Manager; select a row for Open/Duplicate/Rename/Delete actions. |
| Close | Original dirty-state Save/discard/cancel workflow. |
| Delete | Explicit owned Workspace deletion with confirmation and resource checks. |

![Compact Workspace Name form](manual_assets/workspace_name.png)

![Workspace manager; actions require row selection](manual_assets/workspace_manager.png)

An interrupted unsaved draft can trigger the original recovery prompt. Read its
choices; it is not a routine property form. Save the Session through the normal
main-window workflow to preserve wider Session state as well.

## Publish a Graph or Variant

Choose **Publish Plot…** after successful native rendering. Choose an action
and Plot title:

1. **Create new Graph** creates an owned main Plots item.
2. **Publish as new Variant** creates a Variant of the intended source Graph.
   Open/publish that Graph first; its graph kind must match.
3. **Update opened Graph/Variant** appears only after explicitly opening a live
   v4-owned target. It updates that exact identity.

![Original Publish form before Apply](manual_assets/publish.png)

**Open Plot / Variant…** selects the actual target for local editing. Update
checks it has not changed since opening. Reopen after external edits. Failed
publication reports its original error and any incomplete restoration; review
the message before retrying. Successful rendering precedes main Plots refresh.

3D publication uses the existing plot.dataset.xyz Variant owner and modern
GX3DE representation. A supported legacy source can open as a local v4 draft
for a new publication while preserving its original Graph/renderer; Update is
unavailable for that legacy source.

**Edit published Plot in original editor…** explicitly edits the real published
target after a warning. The local draft stays separate. Reopen that Plot here
after the external edit before trying to update it.

![Actual published base Graph](manual_assets/published_result.png)

## Export, representations, Clones and snapshots

**Export native rendering…** writes an actual accepted PNG, SVG or PDF where
supported. Choose destination/format in the normal file workflow. Native view
and camera are captured in the draft; Save Workspace afterward to retain them.
For PNG, set Graphics background to **Transparent** to export the native
figure with alpha. The canvas can be composited over another image while
retaining the plot's foreground colors and coverage.
Export publishes neither Dataset nor Graph. Vector files can contain raster
content where the original renderer requires it; they are not data sources.

**Capture scientific Clone…** captures the explicitly published Graph through
CORE. Publish the intended draft first; unsaved edits are not silently
substituted. CORE freezes supported source resources and checks ownership.
Incomplete comparison detachment is refused: preserve its Workspace and
canonical sources. Use original Plots image capture for an image-only copy and
label it accordingly.

**Open scientific snapshot…** selects a complete capture directory. CORE
validates and rerenders it. Its PNG consultation is read-only, with scrollbars
and Close; Return, Escape and window close also close it. It is not an editable
Plot or implicit publication. Missing/changed resources are reported rather
than replaced with an old image.

## Advanced PlotSpec and older Workspaces

Open **Advanced PlotSpec**. Start with **Plot summary** and **Field reference**:
dimension, renderer, bound Variables/units, series/panels, uncertainty, filters,
presentation and pending state.

![Summary-first Advanced PlotSpec with separate technical tab](manual_assets/advanced_summary.png)

**Technical PlotSpec** contains the full typed description. **Copy technical**
copies it. Expert editing is initially off. Opt in and use Validate / Apply
only after understanding the installed schema. Whole-specification validation
checks source pins and current draft. This dictionary is data, not executable
Tcl or a general Script Bridge. Unknown keys, invalid combinations and stale
forms are refused rather than partially applied.

Version-1 Workspaces open read-only with their original record/presentation.
**Convert to a new Plot Workspace** is explicit and all-or-nothing: all
bindings, styles, numeric aspect and requested bounds must be faithfully
representable. Unsupported transformations/direction-marker semantics are named.
The original Document is preserved. Image-only Clones have no editable
canonical PlotSpec to convert.

## Complete command and shortcut reference

Toolbar, Inspector, Sources Edit, Advanced, Workspace actions and More expose
these registered commands. Availability depends on selection and state.

| Group | Actions |
| --- | --- |
| New/open | New 2D Plot; New 3D Plot; Open Plot / Variant… |
| Source | Add canonical source…; Inspect canonical Dataset; Source filters…; Add row predicate… |
| Selected series | Show; Hide; Remove draft element; Series style…; Series label and kind… |
| Native view | Fit Plot (both aliases); Reset native view; Cancel native preparation; Toggle 3D camera controls |
| Presentation | Renderer presentation…; Viewer Configuration… |
| Output | Publish Plot…; Export native rendering…; Save Workspace |
| History | Undo; Redo; Previous/Next History step; Return to latest; Restart here…; History timeline…; Clear draft History… |
| Workspace | New; Open; Duplicate; Rename; Session Workspaces…; Close; Delete |
| Advanced science | Compare source series…; Independent native representations…; Capture scientific Clone…; Open scientific snapshot…; Edit published Plot in original editor…; Consult selected provider 3D Plot…; Inspect Workbench comparison… |
| Information/layout | Show Description / History strip; Full status / History details…; Advanced Capability guide… |
| Edit sections | Plot; Source; Series; Axis; Panel; Annotation; Style; Uncertainty; Distribution; Filters; Scene; Graphics; Legend; Layout; Camera; Field; Advanced |

Edit Plot changes draft title. Source/Series open the relevant binding form.
Choose an appropriate series/panel/axis and dimension for contextual edits.
A disabled operation is a guard, not permission to invoke private commands.

| Default key | Action |
| --- | --- |
| Ctrl+Z | Undo at an editable current state. |
| Ctrl+Shift+Z | Redo. |
| Ctrl+S | Save Workspace. |
| Space in focused Sources Edit control | Open its accessible menu. |
| Return in Viewer property form | Validate and Apply unless consumed by the focused control; use Apply explicitly when needed. |
| Escape in property form | Close/cancel. |
| Escape during preparation | Cancel pending native preparation. |
| Tab / Shift+Tab | Move field focus. |
| F1 | Normal module help route when Viewer owns help focus. |

**Viewer Configuration…** exposes configurable command bindings. Only Undo,
Redo and Save have those registered defaults; other commands can receive
supported bindings. Configured bindings can replace defaults. Canvas gestures
and text editing depend on focus.

Label configuration offers strategy family (default), source_name or dataset;
maximum length 8–160 (default 32); and legend visible (default enabled).
A new 2D Plot takes its initial legend visibility from these settings. Its
Legend inspector can override that choice. Existing Graphs and Workspaces
keep their saved presentation. The proposed label for a new 2D series uses
the Dataset ID for **dataset** and the Dataset display name for **source_name**. A source without a display name uses its ID. For an ordinary source series, **family** also proposes the source name. A grouped Plot labels its members with the scientific grouping values and any explicit Family label prefix. Clearing a series label saves an explicit blank. Changing a preference affects future proposals. Each proposal uses the automatic character limit. If that label is already in use, its ordinal
suffix fits within the same limit. Labels you type are preserved in full.

The Native2D X axis supports automatic minor grid lines. Native3D displays
major grid lines only, including on logarithmic axes. Use the 3D Graphics
grid control to show or hide them.

## Five worked scientific examples

Use a new practice Session with synthetic data. The accompanying
**examples/curve_viewer_demo_data.py** publishes three small canonical Datasets
through the public Dataset Publication API. Add it as a Python Script in the
normal Script workspace, retain its literal API declaration, run the managed
Job and read the actual published IDs in its output. Existing IDs are refused:
use a new practice Session rather than overwriting data.
Use the managed Python runtime with NumPy and the normal GX-TXT API bootstrap.
The three Datasets commit separately; if a later publication fails, earlier
successful publications remain. Read the original error and use a fresh practice
Session for a complete rerun.

Signals contains 21 rows with t = 0, 0.5, …, 10 seconds:

    voltage = 0.5 + 0.2*t + 0.01*sin(t)      [V]
    reference = 0.52 + 0.198*t               [V]
    current = 2 + 0.8*t                     [mA]
    sigma = 0.02                           [V]
    lower = voltage - sigma; upper = voltage + sigma

Groups contains the same 21 times for each of two members, with a 0.05 V
offset for the second. Surface contains 121 actual XYZ grid samples. These are
deterministic illustrations, not experimental observations or statistical proof
of a physical model.

### Example 1: two voltage curves with physical units

1. New 2D; Add the signals Dataset, X=time_s, Y=voltage_v, line_marker, left
   axis, label Signal.
2. Add the same Dataset, X=time_s, Y=reference_v, line, left axis, label
   Reference. Both responses are V.
3. Set X label Time, display unit s; left Y label Voltage, display unit mV.
   Apply and Fit. At 0 s, signal is 500 mV and reference 520 mV. Each has
   21 source samples; connecting segments are graphics.
4. Choose distinct styles. Drag the 2D legend or enter Manual percentages.
5. Save as Two voltages; publish a new Graph and export PNG. Check the saved
   Workspace, main Plots row and exported file separately.

![Actual native output of the two unitful example voltage series](manual_assets/example1_two_voltage_mV.png)

This captured variant uses the automatic axis labels `time s (s)` and
`voltage v (mV)`. Step 3's explicit Time/Voltage labels change that wording;
the units, source samples and physical predictions remain the same.

### Example 2: a response histogram

1. New 2D; bind signals X=time_s, Y=voltage_v; choose histogram. The binned
   observations are voltage, not time.
2. Distribution: Custom bins 5, count normalization. Counts total 21 finite
   observations.
3. Probability heights sum to one. Density integrates to one as the sum of
   height × displayed bin width, with reciprocal voltage units.
4. Save as Voltage distribution. This deterministic ramp does not demonstrate
   a Gaussian noise distribution.

![Actual five-bin native voltage density displayed in mV](manual_assets/example2_hist_mV_density.png)

This density illustration displays the value axis in mV; its density unit is
1/mV. To reproduce it after the count step, change Histogram normalization
to density, select mV as the value-axis display unit, then Apply and Fit.
The underlying five count bins contain 4, 5, 3, 4 and 5 observations.

Alternatively choose box_whisker with IQR multiplier 1.5 and compare outlier
visibility on/off. Hiding an outlier does not remove its source observation.

### Example 3: families and source-unit filtering

1. Add groups X=time_s, Y=voltage_v, line_marker; Family=family_id, prefix
   Member.
2. Filters: Ordering=time_s. Expect two separate members, 21 rows each.
3. Add a time_s between_inclusive predicate 2 to 6. Apply nested editor and
   outer Filters. Each member retains nine times, 2, 2.5, …, 6 s.
4. Display X in ms. The interval becomes 2000–6000 ms; the predicate still
   means 2–6 source seconds.
5. Save; Inspect confirms all 42 canonical rows remain.

![Actual filtered native families, with time displayed in ms](manual_assets/example3_families_filtered_ms.png)

This output uses the numeric member keys 0 and 1 as legend labels. The optional
Member prefix changes presentation labels, not group identity or row counts.

### Example 4: dual axes and supplied uncertainty

1. Make a 2D signals series X=time_s, Y=voltage_v, left axis, errorbar.
   Bind symmetric Y uncertainty sigma_v; X uncertainty none.
2. Add time_s/current_ma, line_marker, right axis. Display left in V,
   right in mA, X in s. Label both axes; do not force mA onto a V axis.
3. Check magnitude 0.02 V. This is a supplied uncertainty, not a claimed
   fitted confidence level.
4. Add an X reference_line at 5 s, content empty. Add separate text at a
   useful X/left-Y position with content Reference time.
5. Save as Voltage and current. Create a new Graph, or deliberately open a
   compatible source Graph before publishing a Variant.

![Actual native dual-axis voltage uncertainty and current example](manual_assets/example4_dual_error.png)

Independent automatic axis scales can make traces overlap visually. That does
not equate V and mA or establish a confidence level.

For a band, bind lower_v/upper_v as absolute bounds; sigma_v is a magnitude.

### Example 5: a genuine modern GX3DE surface

1. Keep the deprecated Viewer disabled. New 3D; bind surface X=x, Y=y,
   Z=z, all dimensionless unit 1; Scene type surface. The owner admits the
   complete 11×11 grid, without inventing coordinates.
2. X/Y run 0 to 2 in steps of 0.2; z = 0.2*x*x + 0.1*y*y + 0.15*x*y.
   Corner Z values are 0 at (0,0), 0.8 at (2,0), 0.4 at (0,2), 1.8 at
   (2,2). There are 121 points and 100 grid cells.
3. Wait for ready; orbit, pan, zoom and Fit in GX3DE. Use orthographic
   projection to avoid perspective foreshortening. Set scalar palette/colorbar
   through the original presentation.
4. Save, publish and open its independent native representation. Review source
   status. Preserve protected Base RGB; supported lighting changes
   illumination without rewriting scalar data.
5. Export PNG, close normally and reopen Workspace/modern representation.
   Check source, kind and camera with deprecated Viewer still disabled.

The retained-surface illustration shows actual geometry/lighting. It does not
prove an exported file contains explicit normals; appearance and provenance
are separate facts.

![Actual modern native surface publication after an oblique orbit and Fit](manual_assets/example5_surface_oblique.png)

This unedited illustrative publication uses the same 11×11 formula/grid with
synthetic labels sample_x/sample_y/sample_z and Dataset P011_450. The shipped
example uses x/y/z and cvm_surface; the binding identities differ while the
stated synthetic coordinates agree. Fit and orbit establish the readable view.

## Troubleshooting and scientific interpretation

| Observation | Check |
| --- | --- |
| Inspect asks for series selection | Select a series in Sources, not only Plot/panel/axis. |
| No canonical Dataset | Publish/import through its owner in this Session; a loose file is not automatically canonical. |
| Variable absent/binding refused | Actual Dataset, numeric dtype, rank, shape, unit and supported role. |
| Form stale | Close it, review current draft and reopen the Inspector. |
| Fit range unexpected | Explicit bounds, display units, scale, direction, aspect; clear bounds for auto. |
| Curve disappeared | Visibility, opacity, predicates, finite/log-domain values, bounds or 3D clipping. |
| Point count differs from rows | Grouping, filtering, reduction, summaries or interpolation. |
| RGB has no effect | Kind, protected scalar RGB, Legend precedence, disabled border, effective receipt. |
| 3D frame pending | Wait/cancel; visible image can be the previous accepted frame. |
| Update unavailable | Explicitly open a live owned v4 target; legacy providers retain original owners. |
| External target change | Reopen; preserve the external edit instead of overwriting from a stale draft. |
| Comparison/Clone refused | Read the named scientific limitation; a screenshot is not a replacement data object. |
| Workspace/resource conflict | Preserve error/draft; use original owner after conflict ends, never delete resource files manually. |

A successful image alone is not a numerical/provenance check. Inspect actual
Variables, units, source identities and derived-value meaning. Preserve the
source and failed messages when reporting a problem.

## Help and public API references

Use normal **F1 / Documentation Browser** for this installed manual. Contents
links navigate sections; local PNGs require no external host.
Advanced **Capability guide…** provides the module's existing capability/help
route; use it to consult the available owner contracts rather than infer a
capability from a disabled command.

The adjacent [CURVE_VIEWER_API_v2](CURVE_VIEWER_API_v2.md) describes the trusted
host contract. Use the browser's **References** menu to open installed contracts:

| Contract | Purpose |
| --- | --- |
| CURVE_VIEWER_API_v2 | Host lifecycle and drafts. |
| PLOT_DATASET_API_v4 | PlotSpec, bindings, validation, publication and modern 3D. |
| PLOT_RENDER_SETTINGS_API_v1 | Typed presentation and exact structured schemas. |
| UI_FIELD_API_v1 | Shared fields, forms, colors and keyboard behavior. |
| DATASET_PUBLICATION_API_v2 | Legitimate Script publication of example data. |
| DATASET_CATALOG_v1; DATASET_VIEWER_API_v1 | Identity, metadata and inspection. |
| SESSION_WORKSPACE_API_v1; NATIVE_WORKSPACE_API_v1 | Document persistence/ownership. |
| INTERACTIVE_DOCUMENT_API_v1; INTERACTIVE_DOCUMENT_RESOURCE_API_v1 | Scientific Document/resources. |
| NATIVE2D_API_v1 | Original native 2D owner. |
| NATIVE_3D_GUI_HOST_API_v2; NATIVE_3D_SCIENTIFIC_FIGURE_API_v1 | Modern GX3DE host/figure. |
| CURVE_SOURCE_API_v1; DATASET_SCIENTIFIC_PROFILE_API_v1 | Scientific source/profile interpretation. |
| WORKBENCH_EXTENSION_API_v1 | Original Workbench integration. |

Contracts distinguish trusted host operations from registered Script operations.
Opening a control grants no extra Script permissions, callbacks, paths or
numerical capability. Use only explicitly registered public operations in a
managed Job. The older CURVE_VIEWER_API_v1 Script datasetIds heuristic remains
its original contract; it is not the GUI's full canonical selector.

In a Native3D draft the Scene kind comes from `config.plot_type`. A historical capture can supply the kind when it is absent there. When both are absent, Native3D uses line3. Choose the additional file in **3D Scene** or edit `config.extra_format` directly. A 2D PlotSpec uses `output.extra_format` for its additional file. A retained presentation capture describes the previously rendered Graph.
