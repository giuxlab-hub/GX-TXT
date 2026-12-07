# Native2D actual MATH-font API v1

CORE provider `native2d_math_font` registers
`NATIVE2D_MATH_FONT_API_v1@1` through the original Script Bridge. Python and
Octave use normal require/call operations. No Workspace or scene is required.

| Operation | Required positional arguments | Result |
| --- | --- | --- |
| `info` | none | Optional installed Pango/HarfBuzz/OpenSSL support and fixed limits |
| `inspect` | family, pixel_size, unicode_scalar | Actual single-scalar shaped font, face context, MATH constants, horizontal/vertical variants and raw assembly parts |
| `glyph` | family, pixel_size, unicode_scalar, variant_index, direction, expected_context | Actual nominal/size-variant glyph ID and Cairo baseline-relative bounds, after captured-context verification |

No defaults exist. Family is 1..128 UTF-8 bytes with no control, separator or
font-path syntax. Pixel size is finite 1..256. Unicode scalar is an exact
integral value within32..0x10ffff, excluding DEL, NEL, Unicode line/paragraph
separators and surrogates. Logical/bool values refuse. A glyph index is never a
caller argument: `variant_index=-1` chooses the actual nominal Unicode glyph;
0..127 selects an existing MATH size variant. Direction is `horizontal` or
`vertical`. No missing variant is silently replaced by the nominal glyph.

The owner reuses original `ShapedLayout` and Cairo font options, then reads the
actual public Pango run font and its immutable borrowed HarfBuzz font. It does
not substitute a fontconfig path match. Actual face-blob SHA256, face index,
HarfBuzz x/y scale, ppem, normalized variation coordinates and Pango/HarfBuzz/
Cairo runtime versions form `gxtxt.native2d.math_font_context.v1`. Caller
contexts are value observations, not source/scientific authority or a public
font registry. The renderer verifies them against its actual loaded font.

Limits:32MiB actual face blob,8MiB MATH table,65535 glyphs,32 variation
coordinates,128 variants and128 assembly parts per direction. Oversized or
incomplete returned tables refuse; source font data is never clamped. Actual
face and MATH bytes are hashed through fixed standard SHA256 runtime calls.
No font file/path/pointer, callback, macro, library name or character map is
accepted from a caller. Missing runtime support affects this optional new
capability; existing Native2D text/geometry remains unchanged.

`math_table_present=false` differs from a present table with zero-valued
fields. Absent-table constants are an empty struct. A present MATH table does
not prove a complete font or usable operators: DejaVu Sans in the tested host
has zero shifts and no radical size variants. Unsupported layout features must
refuse honestly rather than synthesize font data.

The56 constant records explicitly carry `value` and `unit`. IDs0,1,55
(script/script-script scale and radical degree raise) are integer `percent`;
all other values use `pango_units`,1024per pixel in this fixed absolute-size
profile. Actual HarfBuzz scale must match the quantized requested Pango size.
Reported ppem may be zero and is never inferred from requested pixel size.
No manual scaling/rounding replaces the original HarfBuzz results.

Variants expose real glyph IDs and advances. Assembly parts expose actual
connector lengths, full advances and flags; these are data, not an assembled
operator or a proof of valid assembly layout. A connector can exceed a part's
advance in a real font. The owner only checks bounded values and known flags;
it does not normalize these relationships. Assembly layout belongs to the
separate source-occurrence formatter, not to this metadata API.

`glyph` returns Cairo `x_bearing,y_bearing,width,height,x_advance,y_advance`
in pixels relative to the glyph baseline, y down. These are distinct from
layout-top-left Pango rectangles. `variant_advance_available` distinguishes
the separate MATH variant advance from a nominal glyph's measured bounds.

The original Native2D display-list painter accepts additive `type math_glyph`
primitives with `coords {baselineX baselineY}`, `anchor baseline`, angle0,
`font_family`, `font_size`, `unicode_scalar`, `math_variant_index`,
`math_direction`, and `font_context`, plus existing color/opacity/clip styles.
No private Viewer renderer is introduced. Each frame retains its Pango
layouts and borrowed fonts until that pass ends; no pointer escapes.
Each validation pass and each painting pass owns a separate frame admitting
8captures,1024MATH glyphs and64MiB aggregate font hash work. A successful
render can therefore hash up to128MiB across its two passes; captures are
reused within each pass, not shared between validation and painting. Direct
glyph measurement owns one frame. Each live Surface redraw owns a new paint
frame. Baseline positions are bounded to1,000,000pixels. Existing render/export
paths retain their trusted host ownership; this API adds no public path output.

The Function formatter can request an actual assembly part through the private
Tcl command `math_glyph_part_metrics_v1 family pixelSize unicodeScalar partIndex
direction expectedFontContext`. The original painter accepts the corresponding
optional `math_assembly_part_index` only with `math_variant_index=-1`. The index
selects a part of the actual character's MATH assembly, never an arbitrary glyph
ID. Missing parts, changed font contexts, mixed part/variant selection and
unbounded inputs refuse. Existing public `info`, `inspect` and `glyph` operations
and ordinary variant primitives retain their contracts.

The typed Function formatter builds bounded vertical assemblies from those
parts in the specified bottom-to-top order. Adjacent connectors overlap by at
least the font's declared minimum and at most their available connector lengths;
only actual extender parts repeat. The original Cairo painter measures and
draws each selected part without stretching a glyph. See the
[OpenType MATH specification](https://learn.microsoft.com/en-us/typography/opentype/spec/math).

This service reports `mathematical_layout=false`. It does not parse a formula,
evaluate a scientific model, admit a Dataset/provider/theorem, create History,
publish data, or provide selectable occurrence geometry. The separate Function
layout and Canvas owners retain their own source, occurrence and lifecycle
checks; their independent acceptance has a separate scope. This addition does
not establish general formula-layout or accessibility acceptance. Original
scientific algorithms and old default painters are not replaced.

Primary public declarations:
[Pango GlyphItem](https://docs.gtk.org/Pango/struct.GlyphItem.html),
[Item](https://docs.gtk.org/Pango/struct.Item.html),
[Analysis](https://docs.gtk.org/Pango/struct.Analysis.html),
[immutable HarfBuzz font](https://docs.gtk.org/Pango/method.Font.get_hb_font.html),
[borrowed Cairo font](https://docs.gtk.org/PangoCairo/method.Font.get_scaled_font.html),
[HarfBuzz MATH](https://harfbuzz.github.io/harfbuzz-hb-ot-math.html).
Exact source/build/runtime and independent acceptance receipts govern tested
scope; these descriptions do not establish broad layout or release acceptance.
