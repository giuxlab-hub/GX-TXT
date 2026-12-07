# P008 scoped development and validation

Version scope: exact accepted P007 baseline and P008 candidates only.
All outputs are new private scratch directories. Scripts isolate XDG/config/cache/temp/Session/Job/Resource state; HOME remains unchanged. No owner installation, real data, historical source, or requirement writes.
Commands are registered here before first execution.

- `xvfb-run -a -s "-screen 0 1280x900x24" python3 -B check_main.py FRAMEWORK NEW_OUTPUT [--baseline]`: sources exact framework into actual Tk, isolates XDG/cache/config/temp/Session/Job/Resource state and checks assigned P008 GUI behaviors using disposable fixtures. Saves per-issue outcomes and errors. Baseline mode records without claiming fixes; candidate mode verifies outcomes. No owner/other agent writes.

- Standalone provenance check: `octave-cli --quiet --no-gui --eval EXPRESSION` adds candidate core/octave/io and plot.dataset/runtime, invokes only pd_write_summary with inert diagnostic metadata and no prepared graphs into a fresh scratch text file. Reports installed descriptor version; no calculation/data changes. Normal managed runtime already provides CORE I/O; focused fixture must include that path.
