# MCP integration scripts

Scope: exact DEV112-P009 base fc1635d plus role-owned delta. All runs use private
configuration, Sessions, output, ports and processes. No system installation,
root service, production files, original Sessions, release deposit or activation.

- `framework/integrations/mcp/packaging/build_deb.py FRAMEWORK WHEELHOUSE OUTPUT`:
  verify pinned lock hashes, build a fresh independent Debian adapter containing
  only adapter source and pinned offline Python dependencies; no framework copy.
- `framework/validation/dev112_p009_mcp/check.py FRAMEWORK OUTPUT`:
  focused real SDK authenticated stdio/HTTP, boundary, configuration and lifecycle
  checks. Creates only fresh private test roots and owned child processes.
- Dependency preparation: selected development venv `python -m pip download
  --only-binary=:all: --dest PRIVATE_WHEELHOUSE -r requirements.txt`; downloads
  exact subsequently locked versions into private scratch, no system install.
- Private extracted package: `dpkg-deb -x PACKAGE PRIVATE_OUTPUT`; test launcher
  with private `GXTXT_MCP_HOME`, normal non-root user. Removal deletes only that
  fresh extracted root after stop; user configuration is retained deliberately.
- `gui_check.py FRAMEWORK OUTPUT [EXTRACTED_LAUNCHER]`: starts its own Xvfb and
  normal wish GUI via `gui.tcl`, inspects normal MCP navigation and absent or
  present component controls with actual keyboard events, captures screenshots,
  and closes only its own GUI/display. Private XDG/config/cache/Job roots only.
