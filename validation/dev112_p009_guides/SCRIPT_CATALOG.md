# P009 Guides validation

Scope: accepted P008 f691b0f6 + isolated P009 Guides changes.

- `xvfb-run -a python3 -I -B validation/dev112_p009_guides/check.py FRAMEWORK NEW_OUTPUT [--gui]`: create synthetic data-only guide ZIPs and fresh private framework runtime/configuration; invoke original Plugin Install/Documentation owners for install/update/remove, rollback, integrity/path/executable negatives, multipart order and version advisories. Writes only new private fixtures/runtime/evidence. No original Sessions, production or release changes.
The optional `--gui` launches the normal Tk application in that new private runtime, observes Configuration/Help/HTML and saves screenshots. All mutations stay in the copied framework and new private XDG/storage roots.

- `xvfb-run -a python3 -I -B validation/dev112_p009_guides/render_probe.py OWNED_CHECK_ROOT NEW_OUTPUT`: read the already isolated fixture/runtime, reuse only its private XDG/storage, open the normal main Help shared HTML host, record native window mapped state, managed renderer receipt and pixels, then close. Diagnostic only; no source edits, native injection, production or original Session access.

`render_probe.py` may be run with `LIBGL_ALWAYS_SOFTWARE=1 QT_OPENGL=software` for a bounded private-display comparison of the same normal native HTML service. These environment hints do not disable Chromium sandboxing or alter the browser protocol. Diagnostic pixels/map-state only; no product or original-data changes.

GUI checks clear inherited LIBGL_ALWAYS_INDIRECT and select Mesa software rendering, as the original native HTML acceptance did. No sandbox override. The renderer probe may use ordinary pointer and Ctrl+A/Ctrl+C to witness visible/native DOM readback in its owned host, recording copied text and screenshot.
