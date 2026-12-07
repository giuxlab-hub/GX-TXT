# P007 Library/Jobs implementation batch

Baseline: `6498d8d241e3fb8e8c48db1e9d3ce3dd0c2d393e`.

Three source files change. Script Library read-only selection now highlights its stable reference without synchronously rebuilding the entire Registry inventory. Save/import/delete/explicit refresh retain their original owner refresh paths. Registry integrity hashes reuse existing CORE native SHA-256 and sha256File engines; byte hashing uses the native text engine only for NUL-free ASCII and retains the original binary-safe Python path otherwise. No integrity verification or owner CAS check is removed.

Script Jobs real Treeview header dragging has no maximum width. The existing persisted-view validator rejects widths greater than 3000, so a genuine drag to 3319 pixels causes normal Close to show `Invalid Runner column width` and leave the window open. GUI capture now clamps stored widths to the existing 30..3000 contract without changing the live interface or public validator. Workspace and History menus and APIs are unchanged.

Evidence outside source: `/srv/gxtxt/agents/scratch/DEV112-P007-LIBRARY-JOBS-20261112/`.

- `jobs_width_before01`: real pointer drag3319, Close fails with original modal.
- `after02`: same pointer drag closes cleanly; five reopen/close cycles while an authentic Python Job is RUNNING; Workspace create/save/rename/manager/delete; original Job COMPLETED, log retained, History hide/restore pass; no background errors or error modals.
- `library_baseline_final` and `after02`: same real compiled Library Treeview selection handler, three repeated Python/Octave/multifile switches. Baseline medians1.656/1.635/1.943seconds; corrected medians0.407/0.359/0.841seconds. Maximum Tk10ms heartbeat gap improves1.956 to0.847seconds. Every baseline selection rereads the complete inventory; corrected selection has zero `scriptRegistryList` calls. First selected Python Registry read count drops19 to9; file hashes57 to28.
- `hash02`: independent hashlib byte/file equivalence, binary/Unicode/empty/1MiB cases and native-absent fallback.

**Remaining MAIN work:** the 0.847-second project selection event-loop gap is a measured improvement, not proof of continuous responsiveness. Selected-record processing still calls Describe9–10times per real native event, each project Describe invoking the existing Python project verifier; SourceNote reads and provided API inventory perform further verification/process work. MAIN should optimize this remaining path before claiming complete Bug1 acceptance. No stack trace timings were added; count traces are in selection.json.

Only source and small reusable test files are committed. No owner installation, user Session, frozen ORION/SII bytes, patch marker, TODO, package or catalog was changed. Git checkout modes were restored to0644/0755 privately so the unchanged managed runtime launcher can execute its original mode checks.

## MAIN continuation — residual selection responsiveness corrected

The first-batch responsiveness concern above is closed by the guarded managed-read continuation. Selected Project verification, source-note reads and provided-API inspection retain their existing owners and full identity checks while the existing Script Job auxiliary request channel services Tk events. The read scope is bound to the current stack, Library binding and Session; unrelated event callbacks cannot borrow it. Window disposal cancels only its own pending read requests. Public callers outside this selection retain their original synchronous behavior.

MAIN's final native event-only comparison measured Python/Octave/Project medians of 0.388/0.344/0.798 seconds, compared with 1.656/1.635/1.943 seconds on P006 r5. Maximum Tk heartbeat interval fell from 1.956 seconds to 167 ms. Independent Sol 6.1 Low measured 0.340–0.446/0.364–0.409/0.905–0.945 seconds and a 197 ms maximum interval, within MAIN's stated 600/600/1200 ms selection and 250 ms heartbeat engineering budgets. These budgets are not owner-approved numerical thresholds.

Independent source-change, Session-change and normal close tests reject stale adoption and preserve the prior draft; an actual Octave multi-file Project retains its roster, helper-file selection and static provided-API inventory. Optional native digest failure or absence retains the original binary-safe Registry Python fallback, including LF, backslash and Unicode file names. Final source/artifact identities and actual release acceptance are recorded in the delivery evidence.
