# Private manual PDF RGBA dependency

This is the exact original GL2PS 1.4.2 C source and header distributed by
Debian 1.4.2+dfsg1-2, with the upstream licenses retained. Debian's patches
affect build linkage and documentation; neither changes these source files.
`SOURCE.json` records the original source identity and current file hashes.

The correction preserves explicitly supplied RGBA pixels only for PDF output
in `GL2PS_NO_OPENGL_CONTEXT` mode. All other formats, context-driven behavior
and standard exported functions remain unchanged. The private capability
marker identifies revision 1. Existing PDF image and soft-mask serialization
remain the authority; no PDF byte repair or alternate text renderer is used.

The original SONAME is required: engine and VTK helper calls must share one
page context. Install the completed library only in the engine's fixed,
versioned private dependency directory. The engine verifies the actual bound
functions, marker, VTK dependency lookups and compiled digest before emitting
a hybrid PDF. A coherent unqualified original library receives a complete original
frame fallback. Split page-context bindings refuse before page creation. No system library or global environment is replaced.
