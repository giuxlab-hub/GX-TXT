# HTML Viewer API v1: Script Bridge metadata and inert rendering

Provider `viewer.html`, API `HTML_VIEWER_API_v1`, version `1`, exposes three
fixed projections of its original installed Tcl/native owners:

| Script method | Arguments | Original method and result |
| --- | --- | --- |
| `api_info` | none | `HTMLViewer::apiInfo`: every renderer/script/resource/zoom field and the full nested interactive metadata dictionary. |
| `interactive_info` | none | `HTMLViewer::interactiveInfo`: all installed identity, availability, reason and capability fields, including conditional fields when the owner returns them. |
| `render` | source text | `HTMLViewer::render`: the complete ordered list of `[style, text]` pairs from the original inert native renderer. |

Python uses `gxtxt_api_call("HTML_VIEWER_API_v1", "render", [source])`;
Octave uses `gxtxt_api_call('HTML_VIEWER_API_v1', 'render', {source})`.
Normal managed Script Bridge execution supplies its existing Session/context;
these methods do not create a Dataset or modify its source.

Availability describes the current worker context. It does not establish an
interactive GUI, verified rendering or media support. The original owner checks
only its fixed installed runtime/receipt and current host capabilities; callers
cannot supply paths, environment overrides, commands or native handles.

Rendering delegates to `documentRenderModel html` and the existing native owner.
It preserves Unicode, run order and original parse errors. The owner limits input
to 4 MiB, depth to 64 and traversal to 50000 nodes. Script/style/iframe/object/head
content is omitted; images become omission notices. Links are inert run metadata,
and external assets are not loaded. No second parser or browser is introduced.
The shared Python/Octave profile and generic C++ control/result transport bounds
are separate contracts: the existing C++ 48 KiB control restriction is still an
open parity issue, not a new4MiB-owner exclusion or full-domain alias claim.

The original `attach`, `load`, `navigate`, `inspect`, `detach` and `open` retain
their separately owned parent/window/instance/managed-runtime contracts. They are
not Script methods of this adapter. See the retained [host API contract](../../../../../docs/api/HTML_VIEWER_API_v1.md)
for those original interfaces and the distinction between inert and interactive
presentation. Final installed source/catalog/native qualification remains pending.
