# P008 DEV-RUNTIME author results

Assigned gates: P007-GUI-003, 007, 008, 009, 015 and 026. Original P008
implementation is preserved on parent
`9e89001a43e3dac223b1dddce418edc7c0ad2864`.

The exclusive evidence root is
`/srv/gxtxt/agents/scratch/DEV112-P008-DEV-RUNTIME-20261112`.
`baseline_provenance.json` records the exact detached P007 commit
`a10f5a99fdab93e251efe9c415d5ad76d14c5259`, matching SHA-256 values and accepted
modes for all 6381 manifest postimage files. Shared source/objects were read only.
Baseline observations below came from that private copy, not historical P004.

| ID | Exact P007 evidence | Final disposition |
| --- | --- | --- |
| 003 | Actual `/usr/bin/ngspice --version` exits 0 and prints `ngspice-44.2` on line 2. Existing owner/UI reports only `******`. | FIXED: existing probe selects the NGspice version banner; a located executable with failed version probe is explicitly described as found/test failed. |
| 007 | Actual Credential profiles Refresh reports generic integrity failure. Private store reports `integrity_failure/unsafe_storage`; an own scratch ancestor is 0775. | FIXED presentation: explain ancestor ownership/non-writability, private directory 0700/files0600 and administrator/secure-configuration route. Existing finite public errors and private policy unchanged; generic integrity errors are not falsely asserted to be permission errors. |
| 008 | Linux inventory marks `winreg`, `msvcrt`, `winsound` MISSING without platform qualification. Existing source audit already distinguishes mandatory MISSING, OPTIONAL, conditional/dynamic UNKNOWN and static AVAILABLE. A statically available controlled module raises RuntimeError when actually imported. | FIXED presentation/qualification: existing resolver adds a private Windows-stdlib explanation only when no implementation is found on a non-Windows host. Environment table shows INAPPLICABLE; source audit visibly labels Windows-only rows while retaining actual unguarded-import MISSING. Public status vocabulary/projections, counts, branch uncertainty and runtime execution remain unchanged. |
| 009 | Existing owner reaches its 20000 limit in a controlled walk fixture. Search gives zero `article.cls` subset matches and advises narrowing search; actual `kpsewhich article.cls` finds the installed resource. No targeted GUI query exists. | FIXED: honest incomplete/scanned-subset/absence wording plus one exact-filename kpsewhich query through the same Configuration diagnostic owner. Four-second native timeout, ten-second managed deadline, 1MiB managed output limit, process-group cancellation, query-edit/generation invalidation. No inventory expansion or mutation. |
| 015 | Own ancestor0775 explains credential refusal. A nonexistent private deferred Session-root path validates; ordinary private Session creation succeeds. | ENVIRONMENT_ONLY, NOCHANGE. No OS failure or product security/storage defect established. Diagnostic explanation is covered by 007; no policy relaxation or filesystem repair. |
| 026 | Real Python checkbox OFF then Preview retains all keyword/comment/string/number/definition ranges. Genuine installed Python Script Workspace correctly clears/restores coloring on OFF/ON with exact source retained. | FIXED preview: capture highlighting with the palette in existing configure before asynchronous completion. Preview OFF clears tags, effective preference stays ON, genuine editor OFF/ON and exact source remain correct. No lexer, source mutation or public option/API changes. |

`baseline01` contains the first six-gate reproduction. `baseline02` exposes the
actual source sample in screenshots. `baseline03/results.json` adds the genuine
registered Python Project audit-overlay check and preserves the original static
summary: `AVAILABLE 2 MISSING 2 OPTIONAL 1 UNKNOWN 2 ERROR 0`.

`fixed02` passed the six checks. `fixed03` also passed the genuine registered
Project audit overlay, invalid TeX input, actual not-located query, query-edit
cancellation and lookup without inventory. The final `fixed04` run additionally
requires the visible source row `winreg (Windows only)`. All candidate output
directories retain JSON and actual Tk screenshots. `guards02/guards.json` records
literal TeX admission, missing/failed/timed-out lookup, an actual native probe
timeout, Windows-host qualification guard, local shadow-module preservation and
static syntax-error/optional/conditional distinctions. Neither inventory imports
discovered packages. Controlled runtime probes import only math and private
authored missing/failing fixtures with five-second deadlines.

Retained failure: `fixed01/results.json` failed the editor restoration assertion
because the checker accepted source-model readiness before the queued style
refresh finished. Screenshots showed the expected OFF presentation. The checker
now waits for the existing timer/request as well as source readiness; subsequent
runs pass. No product guard was relaxed. No managed ImageMagick setup failure or
private runtime override was needed in these runs.

All writes are private fixtures/configuration/Script Registry/Session/output
under the exclusive root. HOME is unchanged; runtime checks use private XDG,
cache/temp/Job/Resource/installation roots. No optional dependency installation,
real credentials, user directory chmod, scientific operation, resource-owner
change, catalog refresh, packaging or deployment was performed.

Limits: Windows qualification is exercised on Linux with an explicit host-guard
control, not a Windows GUI run. TeX truncation uses a controlled iterator through
the original capped owner; it is not a census of this machine's complete TeX tree.
Independent technical/GUI acceptance and MAIN's final catalog/hash refresh and
release remain with their assigned owners. No excluded J010/J019/J023/J040 or
Group C016 work is included.
