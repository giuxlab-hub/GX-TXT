# P008 runtime author checks

Version scope: accepted P007 a10f5a99fdab93e251efe9c415d5ad76d14c5259
and DEV-RUNTIME's P008 candidate. HOME is never changed. All writable fixtures,
XDG/config/cache/tmp/Session/Job/Resource/installation roots stay under the
DEV-RUNTIME exclusive scratch root. No dependency installation, real credentials,
user directory chmod, scientific execution, catalog refresh or deployment.

`python3 -B validation/dev112_p008_runtime/setup_baseline.py SOURCE ZIP DEST`
creates a new shared-object baseline clone, detaches at exact accepted P007,
validates all 6381 manifest postimage hashes and restores their accepted file
modes in DEST only. It writes baseline_provenance.json beside DEST. SOURCE/ZIP
and shared Git objects are read only. DEST must be absent and under our root.

`timeout 180s xvfb-run -a python3 -B validation/dev112_p008_runtime/check.py FRAMEWORK OUTPUT [--baseline]`
opens the actual private Tk application and genuine Python editor, exercises
runtime/version and credential diagnostics, bounded Python inventory and
controlled disposable import probes, TeX subset search/targeted lookup and
Source Surface highlighting. OUTPUT must be new and under our exclusive root.
Writes JSON and screenshots there. Import probes run only authored inert or
deliberately failing local fixtures (5-second timeout), never discovered optional
dependencies. TeX fixtures simulate the existing inventory's 20000 bound without
scanning a full TeX tree; targeted actual kpsewhich is read only and bounded.
The actual installed ngspice --version diagnostic is read only. Baseline mode
records existing behavior; candidate mode asserts the corrections. Only private
configuration/Session/source/GUI/display state changes. Any fixture failure is
retained in its output directory. An explicit private runtime.magick override
may qualify a manifest/setup failure; it is never a product fix.
The checker also saves one private inert Python Project through the existing
Script Registry and invokes its genuine registered-source import-audit overlay;
the project is not executed. TeX UI controls cover invalid filename rejection,
actual not-located lookup, query-edit cancellation and lookup without inventory.
Cancelled requests remain owned by the existing managed request service.

`python3 -B validation/dev112_p008_runtime/guards.py FRAMEWORK OUTPUT`
checks exact-filename TeX query admission, missing/failed diagnostics, native
probe timeout, Windows stdlib qualification and local-module shadowing using
only bounded in-memory/mock responses and private inert files. OUTPUT must be
new under our root. No GUI, discovered dependency execution or installation.
The actual `probe` timeout uses the already configured local Python interpreter
to sleep for five seconds with a four-second owner deadline; it writes nothing.
The checker writes guards.json and exits nonzero on failed assertions.
