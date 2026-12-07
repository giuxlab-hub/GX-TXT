# NATIVE_3D_SCIENTIFIC_FIGURE_API_v1

SPDX-License-Identifier: GPL-3.0-or-later

Additive view-owned Native3D presentation. Header:
`core/native3d/include/native_3d_scientific_figure_api_v1.h`.

- `gx3de_view_scientific_figure_set/get`: copied fixed-size specification containing
  enabled, axes/grid and colorbar flags; aspect-scaled world box; original displayed
  scientific min/max for three linear increasing axes; UTF-8 names/units/title/legend;
  scalar limits, scientific label and exact 2..256 RGB palette.
- `gx3de_view_camera_roll`: rotate native camera up about viewing direction using
  the existing native camera rotation/validation operation. No object/data transform.

The existing VTK renderer supplies camera-aware calibrated cube axes, numeric ticks,
major grids and native scalar bar/title. The label camera expands the scene frustum
with an exactly equivalent world/pixel projection, leaving complete labels outside
the plotting rectangle. It follows orthographic/perspective camera and roll. Opaque
background and adaptive physical-resolution text are part of the scientific image.
A view's figure may be disabled; all figure props/rail are then removed. Updating
calibration changes presentation while retaining source objects. Default legacy
views have no figure and retain their existing rendering and navigation cube.

Numeric tick density uses the actual projected spacing of all four parallel box
edges and the native vector-text footprint. It first chooses two or three
calibrated interior values per numeric axis. Five significant digits are
increased when needed to distinguish adjacent values; compact text may use
three or four digits only if rounding is at most one tenth of the native major
interval and every displayed value remains distinct. The internal label array preserves VTK's
complete major-interval count, leaving corner and omitted slots blank. Its
calibrated values and tick phase start at the declared axis minimum; no source
coordinates are changed. A candidate still containing duplicate strings at
round-trip precision is rejected rather than presenting misleading repeats.
Explicit axis-label arrays and their order are preserved. Resizing, orbiting or changing labels may recreate only the cube-axes
presentation prop to refresh VTK's cached tick intervals; scientific actors,
coordinates, resources, camera and source identities remain under their existing
owners. If a foreshortened axis cannot fit two interior values, it displays one
interior value instead of overprinting two. No extra scientific samples or
geometry are generated to conceal limited display space.

The automatic legend occupies the top annotation band with pixel-based spacing
below the title. An explicit `legend_y` presentation setting retains its requested
position. Automatic top/bottom plot margins reserve pixel space for the current
axis-title, title and legend fonts, including compact viewports. Explicit margin
settings remain authoritative. Native rendering, pan and both world/screen
projection directions use the same rectangle. This does not override manual
legend layout or graphics-quality policy.

The shared Tcl worker exposes `scientific_axes visible PNG`, `viewport width height PNG`,
`navigate roll delta 0 PNG` and `export_png path width height ?graphics_policy?`.
Resize uses the same native scene/objects. Export uses current effective graphics
policy and native supersampling, bounded by existing pixel/GPU/process budgets.

Only linear increasing scientific coordinate mapping is advertised. Nonlinear or
reversed axes require a future explicit calibrated mapping contract. D3D11 has no
scientific-figure/cell-RGB support and diagnoses UNSUPPORTED. Generic direct RGB/RGBA
also accepts cell-associated colors in VTK; this preserves flat surface cells. Mixing
cell RGB with a point-opacity role is currently unsupported. No scientific smoothing
or publication is performed by this renderer API.

### Independent scientific grid visibility

The existing `xgrid`, `ygrid` and `zgrid` styles hide only their respective grid
lines. Mixed masks retain the same calibrated annotated edges, ticks and titles
as the all-on figure. The native owner keeps CubeAxes grid-edge selection stable
and applies visibility through its original grid-line properties. Saved style
values and default behavior are unchanged; no Workspace migration is required.

### Axis labels at viewport edges

The original CubeAxes numeric and title followers are measured after their
native glyph layout initializes. If a rotated label extends outside the
viewport, only that follower's existing screen offset moves inward, with one
pixel of clearance. Clipped numeric labels are placed first; clipped titles use
the nearest free position that does not cover the measured labels. Already
fitting glyphs retain their positions. Scientific geometry, calibrated ranges,
camera, plot rectangle, tick marks and declared fonts remain unchanged. This
applies to both projections and to resized or recreated native targets.

When a manual major-step calibration changes the label count, VTK can replace
its axis followers. The original CubeAxes priming path now initializes their
scale after positioning and before measuring the native glyphs. Requested tick
positions and the existing density/formatting policy remain unchanged.

If the declared labels cannot fit, rendering returns `GX3DE_RANGE` with an axis
label or title diagnostic and invalidates the previous RGBA frame. The native
render lifecycle completes before the error is reported, so a fitting
declaration or larger target can render normally afterward. No saved scientific
data or view presentation is rewritten to conceal an impossible layout.

The scientific figure renderer also projects the existing native view's secondary
background colour and gradient flag. This keeps the annotation band and scientific
scene on the same native background. Flat rendering retains its existing colour
projection; toggling a gradient does not rewrite saved colours or scientific data.

When a clipped numeric label is relocated, values from different axes reserve a
gutter of two native text screen-size units. This prevents adjacent-axis values
at a compact corner from reading as one numeric run. Spacing within an axis and
around titles retains the existing policy. Already fitting labels, their strings,
calibrated tick anchors and declared fonts remain unchanged.

### Native PDF and SVG export

`gx3de_target_write_vector` exports an already completed target on its original
render thread. Supported PDF scenes contain vector scientific model primitives
and the original raster or stock-vector annotations. This is a hybrid export;
it is not described as entirely vector. Original text layout, multiline rows,
rotation, foreground ordering and transparent annotation pixels are retained.
Ordinary foreground UTF-8 labels, literal parentheses/backslashes and control
characters also use the original native text image, retaining their glyphs and
literal content without exposing them to the stock PDF text-string serializer.
Point and stroke factors are one, as requested by the native export owner.
Generic screen points retain their centres, diameter, colour and visibility;
the original native square and GL2PS round glyph silhouettes differ. This does
not grant equivalence for categorical marker shapes, geometric glyphs or
physical marker areas, which require matching geometry or classified fallback.

The visible navigation cube remains present. Hybrid export requires its original
clipped viewport to be separated from every scientific primitive footprint,
including point size, stroke joins and raster sampling margins. The actual GPU
capture is checked again before primitive emission. Overlapping or uncertain
navigation annotations, unsupported colour interpolation, transparency, textures,
active or uncertain clipping and other unsupported scene features retain the entire completed native
frame. SVG contains that complete frame as an embedded PNG.

Existing clipping planes remain enabled. Vector admission requires every original
primitive hull to be strictly inside each of at most six original planes, beyond
the arithmetic uncertainty bound. Boundary contact also retains the complete
frame. Capture checks the original shader's actual clip distances, including its
float and coordinate-shift transformations, before emitting geometry. A late
nonfinite, negative or inconsistent proof refuses atomically; it cannot publish
unclipped or partially clipped geometry as a successful vector export.

PDF annotation transparency requires one qualified private GL2PS instance shared
by the native engine and VTK. A coherent original library can export the complete
native frame when hybrid qualification is unavailable. Incoherent page-context
bindings refuse before creating a page. No system library or global loader
environment is replaced.

Export checks serialization, stream flush and close before publishing its output.
A failed export retains the previous destination and successful receipt.
`gx3de_target_export_receipt` reads the last successful export's bounded UTF-8 JSON
on the original target thread. A zero capacity queries the required byte count,
including the terminator; insufficient capacity returns `GX3DE_RANGE`. Before a
successful export it returns `GX3DE_NOT_FOUND`. The receipt records the actual
format/class, scientific geometry and annotation qualifications, fallback reason,
frame dimensions, capture counts and original frame/output hashes. It grants no
publication authority and contains no output path. Direct export keeps its
existing return contract; saved Graph bundles bind the receipt and sidecar hashes
through their original atomic publication owner.
