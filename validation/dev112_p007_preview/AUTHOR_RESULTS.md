# P007 Preview technical handoff

Author source: `8fac29ae459fb6bd1ffaa5886ed9ea954e291bc8` (latest staged companion), preceded by `ede4d3cf89b2d6112b608b9c8d9969673420a8b6`, based on delivered P006 r5 `6498d8d241e3fb8e8c48db1e9d3ce3dd0c2d393e`. MAIN integrated the preceding runtime in `6f53de5b52320d79356c0d3059002221975cce78`. This is an implementation/evidence handoff, not final independent release acceptance.

## Causes and corrections

The original managed scientific preparation already ran asynchronously. Its completion still adopted all presentation owners in one Tk callback. Realistic digitizer Quality metadata amplified repeated full metadata parsing and origin-digest verification during widget configuration. Original companion passive Configure/ThemeChanged events could validate/dispose their own widgets inside ttk traversal, producing bad-window errors. Every unchanged warm request rebuilt its widgets. Successful ordinary renders also performed a synchronous Dataset-authority metadata receipt transaction and unused compiled-editor revision/payload observations on Tk.

The correction preserves the original generation Job route and visible Preview progress/cancel controls. Exact raw-byte metadata reads remain mandatory; bounded decoded/provenance caches reuse only identical current bytes/values and complete origin records, with the shared original parser. Private GUI rendering yields only between original owners, rechecking generation, Session, scientific source and options on every resume. Public synchronous adoption remains synchronous. Reuse requires the exact source/key and complete live provider/companion composition. Trusted presentation callbacks retain full source guards before/after and event-turn expiry; scientific APIs retain their full original guards. Passive geometry/theme formatting no longer disposes widgets. Companion Plot creation/configuration still uses the original full source-admission owners.

Ordinary accepted-render receipts now use the existing fixed headless worker, original DatasetAuthority transaction and original CORE metadata writer. Workers pin Session path/dev/ino, science/options key and exact saved Preview configuration. A queued newer receipt can rebase only through the verified exact postimage of its own preceding successful receipt. External configuration changes refuse persistence. GUI callbacks require the original Session token/generation. Root closure destroys the GUI first and drains only accepted receipt work without killing an atomic commit; a held foreground Dataset lock defers that drain until lock release. The compiled editor acknowledgement path remains synchronous and unchanged in meaning.

## Modified runtime files

- `app/configuration_manifest.tcl`: reuse the original INI line parser for decoded-byte reads.
- `core/tcl/dataset_metadata_api_v1.tcl`: bounded exact-byte decoded metadata reuse, including LF/CRLF/CR translation compatibility.
- `core/tcl/dataset_metadata_origins_v1.tcl`: bounded verification reuse keyed by exact public metadata plus complete protected origin records.
- `core/tcl/dataset_preview_cache.tcl`: worker preparation timing, separate terminal callback events and Session-guarded advisory prewarm.
- `core/tcl/dataset_preview_gui_v1.tcl`: source-checked presentation batches; safe passive formatting; cancellable queued companion delivery.
- `app/gui/dataset_preview_live.tcl`: phased private adoption, complete same-key reuse, guarded catalog reconciliation and accepted receipt queue/lifecycle.
- `core/tcl/dataset_preview_worker_v1.tcl`: fixed receipt-only schema and original authority/CAS persistence.
- `plugins/modules/preview.curve_digitizer/api/preview.tcl` and its `SHA256SUMS.txt`: remove one duplicate preflight before the unchanged full-checking Plot widget owners; split existing model-label preparation and mounting into separate original host deliveries, with pending serial/ticket/after-id cancellation and exact key/context recheck.
- MAIN owns the separately validated optional exact-temp-file digest accelerator in `core/tcl/dataset_storage_policy_v1.tcl`, packaging markers/catalogs and cumulative inventory.

## Scientific fixture and checks

The reusable fixture creates one 50,000-point curve and five curves totaling 50,000 points through Publication v2. It includes deterministic calibrated coordinates, exact curve/calibration/order identities, a real linked 1000x600 raster with published canonical SHA-256, original bounded Quality v2 output (1,500 segments), and a Dataset Group. Only disposable Sessions, XDG/configuration/Resource/Job roots and owned Xvfb processes are used. No scientific algorithm or public API was changed. Independent validation verifies every original scientific row and raster bytes.

`presentation_guards.tcl`: **10 PASS**, including source changes inside callbacks, Session changes, event-loop expiry under update/idletasks, and cancelling a companion delivery after preparation but before its callback. `cache_upgrade.tcl`: **PASS**, authenticated previous-renderer cache preserves identical science but current=0, cannot satisfy a current read, and computes a replacement key. Metadata parser/freshness independent checks cover CR-only, CRLF/LF, same-size same-mtime byte edits, deletion/corruption/restore.

## Measured results and remaining qualification

The independent corrected baseline matrix found standard cold usable time 17.775/19.936s and repeated time 3.238/3.686s (single/multiple). Companion cold was 42.896/43.532s, repeated 10.349/10.762s, with worst Tk stalls 25.288/24.765s and two actual ttk bad-window errors.

The full author matrix on the preceding ede4 source completed all functional checks, source verification, row-count checks, repeated rendering, switching, real companion Load, cancellation/reopening, and mapped screenshots without background errors. Worker scientific preparation was 2.705–2.966s. Standard cold usable time was 14.153/14.811s; companion cold 15.168/16.182s. Exact-key warm repeats were 0.456/0.472s standard and 0.690/0.694s companion. Complete phased adoption was at most 2.857s. The harness's earlier `warm` label is the **first explicit render**, whose actual mapping/options key changes from the automatic default; it is not a cache-hit claim. The following `repeat` is the unchanged warm-cache case.

**The predeclared 500ms heartbeat engineering target was not fully met by the preceding ede4 author matrix.** Standard single cold/first-explicit peaks were 350/384ms, standard multiple cold/first-explicit 670/415ms. Companion cold/first-explicit peaks were 430/430ms single and 433/444ms multiple. Real companion Load peaked at 721ms single and 1002ms multiple. A selective follow-up reproduced 754ms: its delivery callback took 530ms, including model presentation 444ms, Plot widget creation 368ms and original full model source checks 253ms; actual native drawing took only 3ms. This isolated callback source-admission/event aggregation work; the staged correction below addresses that measured callback. Do not present the preceding matrix as final performance acceptance or relax the target retrospectively.

The latest staged companion actual-GUI MULTI50k profile measured Load at 2.197s with maximum heartbeat 496ms, compared with 754–1002ms before staging. Stage1 callback fell to 63ms; the second original Plot source-admission owner retains its full checks. All actual-GUI checks, cancellation/reopen/source verification passed without errors. SINGLE50k Load measured 2.138s/max 476ms; that diagnostic run subsequently exposed a harness-only same-selection teardown error after forced private Stop. The harness was corrected to explicitly activate that new lifetime. The subsequent actual-visible SINGLE Curves-pane run (profile07) passed full cancellation/reopen, verified a mapped native Plot and captured its nonblank curve surface. Maximum heartbeat was 486ms; mapping was observed at 2.283s, with a further 168ms for the diagnostic PNG capture. The focused actual-module lifecycle unit reports **7 PASS**, including cancellation between stages, host closure, old-generation replacement and changed key/context rejection. Final combined-source full-matrix acceptance remains independent work; the earlier standard multiple-curve 670ms observation remains explicitly recorded.

A focused receipt/closure run measured the foreground authority transaction at most 54ms, visible root destruction 40ms, and subsequent accepted-receipt process drain 1344ms, finishing with no active/pending receipts or errors. Process drain is separate from GUI closure.

Durable author evidence root: `/srv/gxtxt/agents/scratch/DEV112-P007-PREVIEW-20261112/`:

- `author_final01/SUMMARY.json`, `gui/events.tcldict`, mapped PNGs: full latest author matrix, including retained failures of the engineering target.
- `companion_profile04/gui/events.tcldict`: focused pre-stage callback profile above.
- `companion_profile05/gui/events.tcldict`: actual MULTI50k staged Load and complete closure PASS.
- `companion_profile06/gui/events.tcldict`: actual SINGLE50k staged Load; retained harness teardown failure, subsequently corrected.
- `companion_stages01/result.tcldict`: seven focused cancellation/context/generation checks.
- `companion_profile07/gui/events.tcldict` and `sidecar1_SINGLE_50000_companion_curves.png`: actual visible companion Plot, corrected teardown, full checks PASS.
- `async_receipt_gui03/gui/events.tcldict`: successful receipt drain and focused <500ms rendering measurements; superseded for worst-case performance by the full matrix.
- `cache_upgrade01/RESULT.tcldict`: previous-renderer cache invalidation PASS.
- `guards_extra_phase01/result.tcldict`: focused guard/cancellation checks (runner stdout reports 10 PASS).

Independent evidence is owned by `/root/validator` at `/srv/gxtxt/agents/tests/DEV112-P007-INDEPENDENT-20261112/`. Final combined-source acceptance, broader actual-painted-view readiness and receipt CAS/lifecycle adversarial tests remain the validator's responsibility. MAIN must resolve any remaining measured performance failure before final P007 acceptance.
