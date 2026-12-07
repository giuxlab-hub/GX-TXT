# P008 assigned GUI author results

Baseline: delivered P007 `a10f5a99fdab93e251efe9c415d5ad76d14c5259`.
All evidence is under `/srv/gxtxt/agents/scratch/DEV112-P008-DEV-GUI-20261112/`.
`baseline01/results.json` records every assigned observation before product edits.
`baseline04` repeats the exact P007 comparison from a pristine own Git archive,
with original permission modes restored and a genuine private Print PDF export.
Both completed with zero Tcl background errors. No owner installation/data changed.

| Original ID | Exact P007 observation | Disposition |
|---|---|---|
| 036 | Filter removes visible selection; internal Dataset remains and Add remains enabled | Fix hidden/empty source selection retirement |
| 037 | New composition has empty ordered rows and empty effective items | NOCHANGE; current Studio already rebuilds these rows |
| 038 | Paper/orientation/rows/columns match the active recipe after Session switch/New | NOCHANGE; current Studio already projects authoritative setup |
| 039 | Programmatic A3 display retains A4 committed baseline; choosing A4 leaves recipe A3 | Fix typed baseline through existing UIField commit, guarded against recipe edits |
| 041 | Genuine 7,925-byte PDF exported; after Session switch/New effective destination empty but former path label persists | Reset label with existing derived-document clearing |
| 043 | Refresh clears selection but leaves Markdown sentinel visible/copyable | Clear preview/navigation identity and Copy state |
| 044 | New Session tree retains first Session Markdown sentinel | Same existing-population identity retirement |
| 046 | Raw INI Copy copies hidden Markdown note | Route Copy to active read-only Raw INI surface; label and state follow view |
| 052 | About read succeeds; Show throws no renderable source file | Render existing generated content without a file-backed Markdown context |
| 053 | LICENSE read succeeds; Show throws Markdown-only navigation error | Display indexed plain text verbatim, retire prior navigation |
| 057 | Variables Help export enabled; callback rejects the section | Refresh existing export menu from its supported sections and active Dataset |

New helpers are private presentation functions. No public API signatures, scientific
calculation, Dataset payload, Registry, Session ownership or printing workflow was
changed. Shared UIField owner remains unchanged; Print reuses its existing commit
operation and preserves recipe representation to avoid normalization-only History.

Evidence retained for fixture/setup failures: baseline02 archive permission failure
(managed ImageMagick correctly rejected a group-writable manifest); baseline03 and
fixed02 Python pending-readiness conversion failure; fixed03 extended assertion
assumed Undo after Save returned directly to the initial paper. The latter run
completed the actual export and every assigned ID before its extended assertion.
The final check compares History controls to the actual authoritative history state.

Final candidate check: `fixed04/results.json` and `fixed04/final.json`, process
exit 0, every assigned assertion passes, zero Tcl background errors. Additional
continuity passes: exact Save/readback, no History edit during queue refresh,
Undo/Redo fields equal authoritative History state, normal file Copy, read-only
Ctrl+C, directory-selection clearing, structured-versus-Raw INI Copy routing,
Markdown traversal/context refusals, exact LICENSE bytes, and all five supported
Dataset text-export sections still enabled while Help/Preview are disabled.
`git diff --check` passes. The genuine export baseline/candidate receipts remain
in baseline04/fixed03; fixed04 intentionally does not replay the PDF worker.
Independent validator acceptance and integration/deposition belong to MAIN.
