# Internal mathematical notation, layout and Canvas owners

These CORE components generate source-derived notation, place measured glyphs
and present selectable source occurrences. They evaluate no mathematical model
and grant no Dataset, provider, theorem or source permission. They are internal
building blocks, separate from the registered value-only
[font API](NATIVE2D_MATH_FONT_API_v1.md). Public mathematical-function APIs,
complete admission and Mathematics Explorer wiring remain separate work.

## Source-derived notation

`core/mathematics/notation_compiler_v1.py` provides
`Compiler(native_json_codec, trusted_framework_root).compile(json_bytes,
object_schema_id)`. The trusted host selects the framework, codec and exact
schema identity. Source data cannot provide a code path, schema loader,
replacement implementation or executable formatter.

The compiler reuses the original native exact JSON/carrier owner, canonical
source projector, bounded definition graph and exact scalar checks. It ignores
cached source notation and generates safe LaTeX, accessible linear text, typed
nodes, tokens, qualifiers and exact source-occurrence/field anchors. The current
internal generated-plan identity is
`gxtxt.mathematics.generated-notation.proposal.v1`; it is distinct from the
historical sealed C03 design proposal.

Initial templates cover scalar expressions, finite indexed sums, formal series,
piecewise definitions and bivariate scalar expressions within their explicit
profiles. Domains, number kinds, assigned values, assumptions, source precision
and convergence qualifications retain their actual source meaning. Cartesian
domains carry explicit `cartesian_union.v1` and per-region interval counts;
within-region intersection and between-region union must remain visible.
Unsupported scalar/model/retained-state or annotation profiles refuse rather
than silently omit source content. This is not an installed Model Provider or a
complete semantic/type/Unit/binder/domain admission service.

LaTeX comes only from fixed templates and escaped source text, with declared
`amsmath`/`amssymb` dependencies. Source labels cannot name TeX macros, files or
packages. The generator never runs TeX. Clipboard LaTeX is plain text. Any actual
Article build must use the existing trusted Article owner and its permissions.

## Measured formula layout

`core/mathematics/formula_layout_v1.py` provides
`Layout(trusted_host, family='Latin Modern Math', pixel_size=24,
line_width=900).compile(fresh_plan)` and `hit(x,y)`. The host forwards only the
fixed original Native2D measurement commands. It must already have loaded the
original Native2D owner. Import the pure-data helpers from the fixed trusted
CORE mathematics directory; no Dataset-supplied module or callback is loaded.

The plan must be freshly generated from the current held source after the
required source/provider/type/Unit/binder/domain checks. The notator's actual
implementation hash is pinned. A plan's self-reported hashes are not permission
or arbitrary-plan authentication. Fixture previews must be identified as
unadmitted until the common admission owner exists.

Supported layout profiles currently include exact integers/rationals, literal
symbols, selected arithmetic/functions/relations, fractions, powers, actual
size-variant parentheses, radicals/overbars, signatures/equations and source
qualifiers/domains. Fonts supply actual MATH axis/rule/gap/shift/percentage data.
Pango text baseline and MATH axis are distinct. Missing constants, glyphs,
variants and required assemblies refuse honestly. Other number representations,
sums/series, matrices/cases, calculus and remaining families still require their
typed layout formatters. The generic Canvas has no family-specific evaluator.

The result `gxtxt.mathematics.layout.proposal.v1` carries pixel width/height,
original Native2D primitives, source identities, root ID, accessible text and
expanded occurrence records. Each occurrence retains its exact primary source,
children, depth and enclosing ink/logical bounds. `hit` chooses the deepest
containing occurrence. Domain children must match exact region/interval source
pointer order. These are internal consistency checks, not source authentication.

One Layout owns one source snapshot. A second compile invalidates prior hit
state and refuses. Returned geometry/hits are detached values. Limits include
8192 occurrences, depth64,128 children,2MiB aggregate accessible values,
2048 text measurements,4096 native calls,8 font scales,32768 primitives and
1024 math glyphs. Final margins and ceil-to-native dimensions must fit16384 per
axis and100,000,000 pixels before a result is committed. Paragraph wrapping
preserves every character and prefers source whitespace. Probes grow from a
small run; only exact native geometry-capacity refusals shorten a probe. Missing
glyph, control and runtime failures propagate.

Successful layout accounts at most64MiB of actual font hash work. One failed
unseen-font inspection may add at most40MiB before its actual-size accounting.
This staging profile is not a claim of complete managed-worker cancellation,
cross-request caching, multi-run fallback font identity or Session staleness.

## Native Canvas viewport

`core/tcl/mathematical_canvas_v1.tcl` defines the internal host namespace
`::GX::MathematicalCanvas`. It creates only standard Tk controls and the original
Native2D Surface. It does not replace the Mathematics Explorer host, original
Plot, model editor, scientific algorithms or existing Workspace formats.

| Procedure | Contract |
| --- | --- |
| `create w ?pixelSize?` | Create a native viewport with fixed footer, scrollbars and view/clipboard controls; base size8..96 pixels. |
| `setSource w identities` | Clear old scene/selection, advance the source epoch and request fresh geometry. |
| `requestInfo w` | Current opaque request token, exact source identities, desired font size and reading width. |
| `present w token layout latex` | Reject stale/source-mismatched results; accept bounded view data for native drawing. |
| `selection w` | Exact source occurrence only after the current native frame commits. |
| `select`, `pick`, `navigate` | Presentation-only source-occurrence selection and hierarchy navigation. |
| `scroll`, `zoom` | Translate/clip the viewport or request fresh measured geometry; no source evaluation or bitmap stretching. |
| `copyText`, `copyLatex` | Copy committed plain text only; never compile or execute it. |
| `presentation`, `restorePresentation` | Versioned source-bound view values, restoring by exact primary anchor rather than transient notation ID. |
| `clear`, normal widget destruction | Invalidate late work, deactivate selection and cancel owned timers. |
| `colors`, `view` | Presentation colors and transient diagnostics, with no scientific revision or History write. |

The trusted host binds `<<MathematicalCanvasLayoutRequested>>` and supplies a
fresh geometry result. This fixed host event is not a provider-supplied callback.
Selection/hidden events carry view state; they are not accepted scientific
transformations. Actual operation Preview/Apply/Cancel and History remain with
the future admitted provider/operation owner.

Native draw completion is fenced immediately when new pixels are scheduled.
An older finish cannot activate a newer failed packet. Drawing deactivates hit
and clipboard state before submission; actual native refusal leaves them
inactive. Hidden views release hidden focus. Fixed selection/status controls
remain allocated before the viewport at small window sizes; the parent/native
pair has one visual Tab stop and Control-Tab remains with the outer host.

View snapshots are value records only. Durable original-owner Workspace save,
cold reopen, managed asynchronous cancellation and real Document/Session/Unit
CAS still require integration. A widget token does not prove those lifetimes.
Full keyboard/accessibility, high-DPI and original Mathematics feature-preservation
acceptance also remain open. These internal components are not newly registered
end-user Script APIs; complete Python/Octave mathematical-function coverage and
machine policy/catalog reconciliation are still required for P012.
