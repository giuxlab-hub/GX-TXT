# Native2D bounded text-run metrics API v1

`NATIVE2D_TEXT_ENGINE_API_v1@1`, CORE provider `native2d_text`, is discovered by
the original Script Bridge registry. Python and Octave use their normal
`gxtxt_api_require` / `gxtxt_api_call` routes. No Workspace or scene token is
required by these value-only operations.

```python
gxtxt_api_require([{'api_id':'NATIVE2D_TEXT_ENGINE_API_v1', 'api_version':1}])
metrics = gxtxt_api_call('NATIVE2D_TEXT_ENGINE_API_v1', 'measure',
                        ['Latin Modern Math', 24, '∫ x dx'])
```

```octave
gxtxt_api_require({struct('api_id','NATIVE2D_TEXT_ENGINE_API_v1','api_version',1)});
metrics = gxtxt_api_call('NATIVE2D_TEXT_ENGINE_API_v1','measure', ...
                        {'Latin Modern Math',24,'∫ x dx'});
```

These examples measure literal text; they do not integrate an expression.

| Operation | Required positional arguments | Result |
| --- | --- | --- |
| `info` | none | Actual detailed-metrics runtime capability, version and fixed bounds |
| `measure` | `family`, `pixel_size`, `text` | One measured plain-text line with baseline, ink and logical rectangles |

There are no defaults. Family and text are strings; size is a finite real
within 1..256 pixels (logical/bool is refused). Family is 1..128 UTF-8 bytes,
without controls or path separators. Text is 0..4096 UTF-8 bytes; C0/DEL,
Unicode NEL and paragraph/line separators refuse. Bounds are checked before
font shaping, with Tcl character checks before UTF-8 conversion. Empty text is
valid. Missing glyphs or unavailable native/Pango support refuse explicitly.
No fonts or runtime packages are installed automatically.

The existing Native2D owner loads its existing library and creates its original
`ShapedLayout` with the same absolute pixel size and Cairo font options as the
native plain-text painter. Input is text, never markup. New optional Pango
baseline/extents/line-count symbols require Pango 1.22+. Their absence affects
only these new commands; old `text_metrics`, `text_engine_info` and painting
retain their original behavior.

The measured result has schema `gxtxt.native2d.text_run_metrics.v1`:

- `baseline_pango` is the first line baseline measured from the layout top.
- `ink_pango` and `logical_pango` are `{x,y,width,height}` integer structs.
  Signed nonzero origins and bearings are preserved. These are different
  rectangles; neither is substituted for the other.
- Coordinates use `pango_scale=1024` units per pixel, `coordinate_origin=
  layout_top_left`, `axis_y=down`. No floating conversion or rectangle rounding
  occurs in these fields. `layout_width_pixels`/`layout_height_pixels` retain
  the original rounded layout-size observation.
- These bounded integer metadata values use the original Bridge integer-scalar
  transport: Python receives integers; Octave's existing client returns exact
  doubles for integers below `flintmax`. This API changes no transport rule.
- `requested_family`, `pixel_size`, `text_utf8_bytes`, `runtime_version`,
  `line_count=1` and `unknown_glyphs=0` bind the measurement context. The source
  text is not echoed or modified.

Fontconfig matching and a requested family do not prove the actual font used
for every glyph: `font_identity_available=false`. This endpoint does not expose
OpenType MATH constants/variants/assemblies: `math_constants_available=false`.
It does not lay out fractions, scripts, matrices, calculus or cases, or return
occurrence hit geometry. Those remain required CORE additions for Mathematics.

The Tcl commands are `::gx::native2d::text_run_metrics_info_v1` and
`::gx::native2d::text_run_metrics_v1 family pixelSize plainText`. Errors issued
by the new wrapper carry `GXTXT Native2D TextRun ...`. Direct Tcl numeric
conversion errors retain the original Tcl error, such as `TCL VALUE NUMBER`.
Registered callers pass the binding type guards first and receive existing
Bridge error handling. No public callback, variable name, renderer path, font
file, source-data code or TeX command is accepted. No Document, Dataset,
scientific History, Job publication or retained resource is created.

Primary public ABI references checked 2026-11-17:
[Pango baseline](https://docs.gtk.org/Pango/method.Layout.get_baseline.html),
[ink/logical extents](https://docs.gtk.org/Pango/method.Layout.get_extents.html),
[Rectangle](https://docs.gtk.org/Pango/struct.Rectangle.html),
[line count](https://docs.gtk.org/Pango/method.Layout.get_line_count.html).
Only public declarations are used; no private Pango structure or implementation
is copied. Source/build/registered-runtime/GUI acceptance belongs to exact
candidate evidence, not to these contract descriptions.

The P012 private build provenance is recorded in
`core/native2d/bin/BUILD_RECEIPT_P012_TEXT_METRICS01.json`. Historical P031
provenance remains preserved and describes the original shaped-text addition;
it is not a hash receipt for this new native binary.
