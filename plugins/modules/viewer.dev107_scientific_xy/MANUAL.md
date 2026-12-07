# Public scientific XY regression

This Viewer is composed by the public CORE Viewer GUI Host.
Unbound actions report not_connected and do not start scientific Jobs.
Help displays this installed module’s manual and metadata.

## Developer handlers

Edit handlers.tcl. Each declared handler receives (window, action).
Read component values with ::GX::viewerGuiDesignValues. Use the public
Source/Plot setters, Script Job and Dataset publication services for domain work.
Keep scientific operations inside explicit handlers, never at file top level.
Regeneration preserves handlers.tcl byte for byte.

## Inert Script Bridge handler metadata

`GENERATED_VIEWER_API_v1@1`, module provider
`viewer.dev107_scientific_xy`, exposes `handler_values()` to Python and Octave.
This no-argument typed adapter uses normal Module public-API activation, then
reads the original generated `handlers` owner. The result maps each original
handler ID to its full field dictionary, including exact `command` and
`enabled` Tcl-prefix lists transported as UTF8 strings. Neither prefix runs.
No Window, callback context, provider/root selector or invocation authority is
accepted or returned. `open`, `workspaceOpen`, `dispatch` and callback execution
remain host-only. This is not the restricted C++ Viewer bindings owner.

Normal cross-language proof instructions and the limited author check are in
`validation/dev112_p006_generated036/README.md`; independent runtime and Bridge
acceptance remain separate.
