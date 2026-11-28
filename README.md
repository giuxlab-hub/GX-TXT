# GX-TXT — public validation sources

This **independent Git branch** contains curated, reproducible validation scripts for [GX-TXT](https://github.com/giuxlab-hub/GX-TXT). It is deliberately separate from both the scientific source distribution on `main` and the presentation site on `gh-pages`.

The initial scope is **0.9.8.10-dev-102**. The scripts are copied **byte-for-byte** from the accepted official Debian release (SHA-256 and path provenance in [source-manifest.json](source-manifest.json)). They are not rewritten to invent success or retrofit later APIs into earlier tests.

## Included

- **19** original Tcl scientific/GUI validation cases in `validation/official_dev102/`.
- **3** original shared, dependency-providing Tcl helpers under `validation/official_dev099/` and `validation/official_dev100/`. These retain their original relative import locations.
- [TEST_MATRIX.md](TEST_MATRIX.md) describing expected inputs, runtime requirements and safe usage.
- `tools/validate_suite.py`, a local read-only hash check/list tool and an explicitly opt-in isolated runner for a small supported subset.

The scientific framework itself, modules, Session generator implementations and native libraries are **not duplicated** here. See [main source](https://github.com/giuxlab-hub/GX-TXT/tree/main) and its [three Session Generator libraries](https://github.com/giuxlab-hub/GX-TXT/tree/main/session_generator_libraries).

## Explicit exclusions

This branch does **not** contain any privately supplied document-extraction test generator, the two non-redistributable PDF fixtures, dependent test data, private scientific Sessions, acceptance receipts, development-work evidence, whole release bundles, user files or credentials. It does not include historical release deposit/installer/rollback scripts such as `release.py`; those are not safe public scientific test runners.

The official full dev-102 archive has many more internal validation files. This branch is a **selected public-source suite**, not a mirror of the archive. In particular, an upstream Debian acceptance report is not reproduced here as a new, independently verified result.

## Safe starting point

On any machine with Python 3, the following commands **inspect the public test source without executing GX-TXT, scientific Jobs, or writing Session data**:

```bash
python3 tools/validate_suite.py verify
python3 tools/validate_suite.py list
```

To actually execute an included **CLI-safe, synthetic-data case**, use an **isolated Debian test copy** of GX-TXT dev-102 and explicitly opt in:

```bash
python3 tools/validate_suite.py run core_contracts \
  --framework /path/to/immutable/gxtxt_pipeline_v09810dev_102 \
  --execute
```

This creates a fresh run directory under the operating system's temporary directory and redirects XDG, resource, Job and HOME directories into it. The test may invoke real Tcl/Python/Octave scientific services and create test Datasets there. The test directory is retained for inspection. **This is not an operating-system sandbox**: run only against a trusted, separate test framework installation. Do not use a live or mutable scientific Session or an active server deployment.

GUI, external fixture, native ABI, performance and multi-stage tests are shipped as historical **source-only** validation cases: their actual arguments, required Debian X11 dependencies (`xdotool`, ImageMagick `import`, suitable native builds) and prior controlled outputs must be prepared independently. They are **not** executed automatically by the runner. See [TEST_MATRIX.md](TEST_MATRIX.md).

## Versioning and interpretation

- Framework release: **0.9.8.10-dev-102**.
- Immutable public source commit: [`93d326af356ce1bc9237e93d0ebff8c0f87f75ee`](https://github.com/giuxlab-hub/GX-TXT/commit/93d326af356ce1bc9237e93d0ebff8c0f87f75ee).
- Official deposited archive SHA-256: `48630fae9171721ee164d390a0139b5dbaabc1a70dcb059b0a0338c690abdded`.
- License: **GNU GPL-3.0-or-later** (see [LICENSE](LICENSE)).

An older test intentionally bound to a particular release is not a general-purpose compatibility test. Generators should instead use applicable *public framework APIs*, not require one exact internal module implementation merely for generating a Session.

Scientific runtime testing on Windows, remote X11 and different GPU/ABI combinations has **not** been performed as part of publishing this branch. The original Debian test receipts remain outside this repository. Results and claims belong to the exact tested platform, input, version and scientific assumptions.

## Contributing future cases

Add new versions under their own `validation/official_devNNN/` directory; avoid changing previously published source files. Supply small redistributable synthetic fixtures and expected results with documented units, tolerances, provenance and science limitations. Review hard-coded paths, resource ownership, subprocesses, write/delete actions, credentials, license terms and private data before any publication. Update the source SHA-256 inventory and tests before committing to this branch. Keep the published `main` and `gh-pages` branches unchanged.

## Second suite: GX-TXT dev-103 (source-only)

The framework source commit [`e07376e0a62e0eecf1737da33c87bbbb41273f4b`](https://github.com/giuxlab-hub/GX-TXT/commit/e07376e0a62e0eecf1737da33c87bbbb41273f4b) adds remote scientific compute-node services, asynchronous Dataset Preview, a disposable verified Preview cache and Viewer catalog improvements. A **separate selection of 11 original source files** is now published at `validation/official_dev103/`; all 11 are SHA-256-identical to the officially accepted Debian archive. Consult [source-manifest-dev103.json](source-manifest-dev103.json) and the separate dev-103 section of [TEST_MATRIX.md](TEST_MATRIX.md).

Run `python3 tools/validate_suite.py verify` for a read-only consistency check of **both** dev-102 and dev-103 source manifests. The `list` and `run` subcommands remain intentionally limited to the original **dev-102** vetted CLI cases. The dev-103 cases are published as **source-only/manual**: they are not automatically executed by this branch and are not new proof of Debian/Windows/platform acceptance. The upstream dev-103 acceptance took place on Linux and includes a localhost mTLS compute-node campaign; no separate physical remote machine is asserted here.

Dev-103 materials deliberately exclude the private copied 2D21 scientific Session, remote-node certificates or account configuration, developer-source reviews, release activation/deposit/rollback and evidence scripts, and any privately supplied teaching-document PDFs/generators. Tests using remote/TLS dependencies require a separately provisioned isolated test node and synthetic inputs; never point them at a live computing service.

## GX-TXT dev-104 validation sources (NOT RERUN)

The [dev-104 source commit](https://github.com/giuxlab-hub/GX-TXT/commit/d99268348aa55b62f3a1e21ec3672f04504a740d) introduces Viewer Interface Builder, grouped Projects and scientific Print/PDF. We publish **16 original Tcl/Python validation cases and helpers**, SHA-256 identical to the official Debian archive, in `validation/official_dev104/` with [source-manifest-dev104.json](source-manifest-dev104.json).

These are **source-only**, not automatically run. `python3 tools/validate_suite.py verify` checks all three release inventories (dev-102, dev-103, dev-104). The explicit `run` command remains restricted to the seven previously reviewed dev-102 CLI cases. Dev-104 GUI tests require local X11; PDF checks require Poppler/qpdf; CUPS tests require a disposable fake backend. Their inclusion is not new runtime evidence or physical printer acceptance. See [TEST_MATRIX.md](TEST_MATRIX.md).

The branch contains no real user Session, private printer settings, credentials, confidential teaching PDFs, document-extraction test generator or scripts that deposit/activate the official framework.

## GX-TXT dev-106 validation sources (NOT RERUN)

The dev-106 public source commit (db10ef525670944f031bcb33b8d9968d6bcac312) follows dev-104 directly; dev-105 was skipped. This branch now includes 14 original Tcl/Python source-only tests and helpers from the official archive directory validation/integrated_dev106/, copied without modification to validation/official_dev106/. Original paths and SHA-256 hashes are in source-manifest-dev106.json.

The selected material covers document/source and XML contracts, managed debugger services, native document interfaces, Signal and Statistical APIs and GUI inspection workflows. Some tests require a prepared Debian/X11 workspace, compatible native libraries and synthetic scientific fixtures. **No dev-106 cases are executed automatically**; the opt-in runner remains restricted to reviewed dev-102 CLI cases. Source verification covers all published release manifests.

No private scientific Sessions, confidential test PDFs, dependent document-extraction generators, deployment scripts, internal acceptance evidence, credentials or original test outputs are included.

## GX-TXT dev-107 validation sources (NOT RERUN)

GX-TXT dev-107 (source commit 2e404977430906f6bc711239d5d934b72f0a6080) adds restricted C++ Viewer authoring, independent native display components and shared Script Workspace GUI controls. This branch includes 11 selected original source-only cases and helpers under validation/official_dev107/, copied byte-identically from the official validation/unified_dev107/ release directory. Their source identities and SHA-256 are in source-manifest-dev107.json.

These tests were not rerun during publication. The CLI runner still allows only the original reviewed dev-102 cases. GUI tests require prepared Debian X11 and native components. C++ policy tests and debugger interactions must be invoked only in controlled disposable environments.

The WordPress debugger guide package and its supporting tutorial directory are intentionally withheld, together with original acceptance evidence, private Sessions, developer files, sensitive teaching PDFs and any dependent generators.

## GX-TXT dev-108 validation sources (NOT RERUN)

The accepted dev-108 public source commit 6371001a219a4e611ce89c8b396c62294e6b979c adds Circuit Workbench and extends Numeric, Plot Dataset, native Viewer components, restricted C++ debugging and the shared Viewer GUI API. The validation branch includes **15 selected Tcl/Python source-only cases** under validation/official_dev108/, copied byte-identically from the official validation/dev108/ tree. Original source paths and SHA-256 checksums are in source-manifest-dev108.json.

These cases were not executed as part of public-source publication. GUI and numerical checks require dedicated Debian test installations, C++/Octave dependencies and synthetic fixtures. The opt-in runner remains limited to the originally reviewed dev-102 CLI cases.

Internal acceptance evidence, private Sessions, confidential PDFs and dependent generators, credentials and the separately withheld WordPress debugger package are not included.

## GX-TXT dev-109 scientific validation sources (NOT RERUN)

These 15 selected original Tcl cases are copied byte-for-byte from the official dev-109 archive, with source SHA-256 recorded in source-manifest-dev109.json. They cover grouped Modules, Session Generator registration, Dataset Preview and Curve Workbench coordinate/geometry behaviors. Scientific main source reference: 940b94c4cd3cbe4200f23f3eb5a04c9d836bd3f0.

**Publication does not execute these cases.** Their actual Debian display, scientific inputs and temporary Session fixtures are external prerequisites; previous validation suites and the original dev-102 opt-in runner remain unchanged. Internal developer/acceptance records, teaching PDFs, private Session data, version-specific dev-108 hotfix and credentials are excluded.

## GX-TXT dev-110 intermediate TASK210 source cases

The deposited dev-110 source is explicitly an intermediate TASK210 snapshot, not a final all-feature acceptance. Seven selected original Tcl/Python scientific-source cases are copied byte-identically into validation/official_dev110/, with exact SHA-256 and original archive paths in source-manifest-dev110.json. These cover bounded acquisition lifecycle, Print syntax, source-quality inspection, ScriptJob duplex and Session creation control contracts.

**Not executed:** this public branch does not assert Debian GUI/Clang/Octave runtime acceptance; no official_dev110 package ZIP series exists in the deposited source, and historical dev-108 hotfixes are incompatible by policy. The existing dev-102 controlled CLI runner remains unchanged.

## GX-TXT dev-111 (r3) — selected original validation sources

Seven source-only Tcl/Python cases copied byte-for-byte from the official deposited r3 revision. They concern document source capture, the shared icon catalog, paired-source readback, scientific video error handling, typed Script Bridge values and managed Job worker behavior. Exact original file paths and SHA-256 hashes are in source-manifest-dev111.json.

**No new tests were run by GitHub source publication.** Controlled scientific and native GUI fixtures remain necessary; case inclusion is not full Linux/Windows acceptance. Neither the historically version-bound dev-108 hotfix nor private user Sessions or confidential test generators are included.

## DEV111 r3 maintenance patch validation — P001 to P005

The branch includes seven exact-byte author Tcl test files for P001, P002, P003 and P004, under validation/official_dev111_patches, and a new independent validator for all five patches including corrected P005.

The original test cases have exact provenance and SHA-256 in patch-manifest-dev111.json. Their code is archived as SOURCE ONLY, without importing internal development evidence, installed Sessions or testing claims.

Read-only commands:

~~~sh
python3 tools/validate_suite.py verify
python3 tools/validate_dev111_patches.py
python3 tools/validate_dev111_patches.py --repository /path/to/GX-TXT-maintenance-checkout
python3 tools/validate_dev111_patches.py --installed-final /path/to/gxtxt
~~~

--repository requires an independent Git checkout with annotated dev111 P001/P002/P001-r2/P003/P004/P005 tags and the public patch ZIPs. It checks source history, predecessor commits, exact changed files, ZIP contents, correct native ELF64 Linux x86_64 binary, P005 CMake target and worker bootstrap, CORE fallback, and seven native scientific sources preserved across P005.

--installed-final only reads an existing final cumulative patched source and compares SHA-256; it does not launch a GUI, activate a provider, or write to the installation. Never confuse this with a new functional test.

The regular tools/validate_suite.py run command remains limited to the existing dev102 opt-in scientific fixture runner. The archived patch Tcl helpers require separate deliberate execution in suitable isolated Linux/Tcl/Tk environments. P005 did not deposit an independent portable end-to-end Tcl GUI test; its native functional test requires an admitted Preview provider and a controlled disposable scientific Session.

Two P003 SHA256SUMS.txt inventories differ from the author manifest because the public main source had already withheld internal documentation; the precise two SHA-256 reconciliations are declared in the patch manifest. No scientific source/binary changes are exempted.

The user-reported functional testing is separate from independent publication-source checks. No original private test receipts or credentials have been redistributed.

## DEV111-P006 — Optional Preview GUI API source checks

The latest dev111-r3 patch extends Preview with opt-in guiMount/guiDispose, shared UI Field icons and Plot v4 viewport chrome. The public validation manifest now contains six ordered version-specific patches. The independent read-only checker covers 16 P006 file entries, six precisely documented differences from the previously cleaned public source, five public output document/checksum reconciliations and P006 GUI API wiring, while preserving P005 binary/worker checks.

This owner deposit contains a focused GUI test result description, but no portable independent P006 GUI test script. Therefore tools/validate_dev111_patches.py verifies public source, tags, hashes, API wiring and unchanged native ABI without fabricating a new test execution. Real P006 interaction requires a compatible isolated Tcl/Tk/X11 workspace and controlled synthetic Session.

## DEV111 P007–P017 — cumulative scientific validation sources

The independent validation branch now archives 31 additional exact-byte owner-deposited Tcl/Python sources: two from P016 and 29 from P017. These are source-only fixtures, not newly executed scientific tests. Source SHA-256 identities, original ZIP member names and the 11 version-bound patch release/checksum/commit identities are in patch-manifest-dev111-p007-p017.json.

The new tools/validate_dev111_p007_p017.py verifies the cumulative P007–P017 published patch ZIP and Git chain, exact public source preimages/postimages and original author-file hashes (where not already sanitized for publication), exact compiled Linux native library architecture and the P015 sprite/P016 CAD/P017 History ownership sources. It is read-only and never starts GX-TXT.

~~~sh
python3 tools/validate_suite.py verify
python3 tools/validate_dev111_p007_p017.py
python3 tools/validate_dev111_p007_p017.py --repository /path/to/GX-TXT-maintenance-dev111
python3 tools/validate_dev111_p007_p017.py --installed-final /path/to/gxtxt
~~~

The original dev102 opt-in runner is unchanged. The P016/P017 fixtures are not invoked automatically because their real Tcl/Tk, native and scientific Session prerequisites differ and some original fixtures contain environment-specific paths deliberately omitted from public distribution.

P017 is **one of several milestones**, not the final milestone. Its native CORE History engine, Curve Workbench integration, and other scientific consumers can be tested further in isolated Debian Sessions. The original author’s performance and real GUI receipts remain distinct from this independent source-only publication; the static verifier does not invent a new runtime test result.

P017 original SCRIPT_CATALOG, internal acceptance logs, private host details and unsuitable fixture files were not copied. The curated 31 files have reproducible exact SHA-256 hashes and are not registered as Session Generators. Scientific validators and generators remain independent deliverables.

## DEV111-P018 — CAD Canvas Host validation sources

The validation branch now preserves thirteen additional exact-byte source-only Tcl/Python cases from owner-deposited DEV111-P018 under validation/official_dev111_patches/p018/. The cases include Canvas GUI interactions, common tools, heterogeneous coordinates, navigation, performance helpers, independent consumers and responsibility review.

The new patch-manifest-dev111-p018.json binds the P018 owner/public archives, tag, P017 prerequisite and 26 public framework files. The read-only tools/validate_dev111_p018.py checks source preimages/postimages, public ZIP integrity and unchanged native CAD/History components.

Read-only commands:

    python3 tools/validate_suite.py verify
    python3 tools/validate_dev111_p018.py --repository /path/to/maintenance-dev111-checkout
    python3 tools/validate_dev111_p018.py --installed-final /path/to/GX-TXT

The original dev102 test runner is unchanged. The thirteen P018 scripts are not automatically executed: an independently controlled compatible X11/Tcl/Tk/native runtime and disposable scientific Session are required. No independent GUI test is inferred from source-only publication.

## DEV111-P019 — Shared advanced CAD tools validation

The independent validation branch now archives 29 additional exact-byte owner-deposited Tcl/Python source tests for shared native CAD tools and Curve Workbench. The original files live under validation/official_dev111_patches/p019/; original archive paths and SHA256 digests are pinned in patch-manifest-dev111-p019.json.

The new read-only tools/validate_dev111_p019.py verifies the P018-to-P019 Git ancestry, exact ZIP, all 28 public product source paths, shared advanced CAD API declarations and unchanged C/C++ Native2D and History owners. It does not start GUI events or modify scientific Session data.

Example commands:

    python3 tools/validate_suite.py verify
    python3 tools/validate_dev111_p019.py --repository /path/to/maintenance-dev111
    python3 tools/validate_dev111_p019.py --installed-final /path/to/gxtxt

Twenty-nine original portable source scripts are distributed as source-only material. Private test receipts, unfinished host-specific runners and author workstation paths remain excluded. They do not execute automatically and do not constitute new independent runtime acceptance results.

## DEV111-P020 — Managed CAD Sketch and STDERR Diagnostics

Original Tcl/Python validation sources are preserved at $targetRel/ with per-file SHA-256 and archive paths in $manifestName.

Release: https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p020

## DEV111-P021 — Native CAD in the 3D viewport

Original Tcl/Python validation sources are preserved at $targetRel/ with per-file SHA-256 and archive paths in $manifestName.

Release: https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p021

## DEV111-P022 — Native3D rendering and Sketch lifecycle

Original Tcl/Python validation sources are preserved at $targetRel/ with per-file SHA-256 and archive paths in $manifestName.

Release: https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p022

## DEV111-P023-EXP01 — Native resident 3D Sketches

Original Tcl/Python validation sources are preserved at $targetRel/ with per-file SHA-256 and archive paths in $manifestName.

Release: https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p023-exp01

## GX-TXT DEV111 P023–P027 — cumulative patch archive identities

The following official DEV111 patches are archived independently from the prior P023-EXP01 experiment:

- **DEV111-P023**: [Native 3D Sketch Residency and Document Cache](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p023) — `patch-manifest-dev111-p023.json`.
- **DEV111-P024**: [Native Workspace and Scientific Session Integration](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p024) — `patch-manifest-dev111-p024.json`.
- **DEV111-P025**: [API Catalog and Scientific Libraries](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p025) — `patch-manifest-dev111-p025.json`.
- **DEV111-P025-r2**: [API Catalog and Scientific Libraries — Revision 2](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p025-r2) — `patch-manifest-dev111-p025-r2.json`.
- **DEV111-P026**: [Framework Maintenance, API Catalog and Curve Workbench](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p026) — `patch-manifest-dev111-p026.json`.
- **DEV111-P027**: [Multifile C++ Viewers, Preview Builder and Typed Script Runner](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p027) — `patch-manifest-dev111-p027.json`.

P025 and P025-r2 are preserved as distinct releases. P025-r2 requires exact P024 rather than original P025; P026 requires P025-r2.

The archive/manifests checker is read-only and checks the exact public ZIP SHA-256 and each declared changed-file SHA-256:

```sh
python3 tools/validate_dev111_p023_p027.py --repository /path/to/maintenance-dev111
```

The original delivered patch ZIPs do not contain standalone source-test suites for these milestones. Historical P023-EXP01 validation sources remain independently available under their original identity. No release-deployment helper, private Session or original developer evidence is copied to this branch.

## GX-TXT DEV111 P028 and P028-r2 — cumulative patch archive identities

The following official DEV111 patches are archived independently from the prior P028 original and alternative revision:

- **DEV111-P028**: [Scientific Libraries, Dataset Groups and Script Projects](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p028) — `patch-manifest-dev111-p028.json`.
- **DEV111-P028-r2**: [Scientific Libraries, Group Workflows and Script Projects — Revision 2](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p028-r2) — `patch-manifest-dev111-p028-r2.json`.

P028 and P028-r2 are separate alternative releases. Both require the exact P027 predecessor; P028-r2 must not be overlaid on P028.

The archive/manifests checker is read-only and checks the exact public ZIP SHA-256 and each declared changed-file SHA-256:

```sh
python3 tools/validate_dev111_p028.py --repository /path/to/maintenance-dev111
```

The original delivered patch ZIPs do not contain standalone source-test suites for these milestones. Historical P023-EXP01 validation sources remain independently available under their original identity. No release-deployment helper, private Session or original developer evidence is copied to this branch.

## GX-TXT DEV111 P029 — patch archive and Module identities

The following official patch extends the P028-r2 predecessor:

- **DEV111-P029**: [Python and Octave Script Editor Menus and Source Tabs](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p029) — `patch-manifest-dev111-p029.json`.

P029 are separate alternative releases. Both require the exact P027 predecessor; P028-r2 must not be overlaid on P028.

The archive/manifests checker is read-only and checks the exact public ZIP SHA-256 and each declared changed-file SHA-256:

```sh
python3 tools/validate_dev111_p029.py --repository /path/to/maintenance-dev111
```

The original delivered patch ZIP contains no standalone Tcl/Python validation source suite. Public manifest checks include the original patch and two independent Module packages; they do not rerun the author's GUI or scientific workflows. No release-deployment helper, private Session or operator evidence is copied to this branch.

## GX-TXT DEV111 P030 — patch archive and Module identities

The following official patch extends the P029 predecessor:

- **DEV111-P030**: [Markdown Documents, Contract Visualizers and Dataset Group Producers](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p030) — `patch-manifest-dev111-p030.json`.

DEV111-P030 requires exact DEV111-P029. Its original archive and seven companion packages are preserved unchanged.

The archive/manifests checker is read-only and checks the exact public ZIP SHA-256 and each declared changed-file SHA-256:

```sh
python3 tools/validate_dev111_p030.py --repository /path/to/maintenance-dev111
```

The original delivered P030 patch and seven companion Module packages are listed with their byte identities. Curve Digitizer 2.0.20 is distributed without changes from the author's original package; archive SHA-256: acbc81a77ed1625bde3030e871ec88513a28f08b1317780f8e95b3e2b10ff152. No release-deployment helper, private Session or operator evidence is copied to this branch.

## GX-TXT DEV111 P031–P035 — complete archived distributions

All five official sequential patches and all associated delivered Module/Generator/Teaching ZIPs are preserved.
The release archives are incremental and require their exact predecessor; publish-only checksum checks do not install GX-TXT.
P035 delivers CORE and separate managed external Module components as parts of the same GX-TXT release.

- **DEV111-P031**: [UML, Custom Plot Axes, Preview and Markdown Navigation](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p031) — `patch-manifest-dev111-p031.json`.
- **DEV111-P032**: [Extensible Acquisition Builder and Native Numeric Clients](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p032) — `patch-manifest-dev111-p032.json`.
- **DEV111-P033**: [Scientific Acquisition, Native Previews and Script Projects](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p033) — `patch-manifest-dev111-p033.json`.
- **DEV111-P034**: [Reusable Comparison Plot and Plot v4 Integration](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p034) — `patch-manifest-dev111-p034.json`.
- **DEV111-P035**: [IR Spectroscopy Viewer, Teaching Labs and CORE Cache Bridge 022](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-111-p035) — `patch-manifest-dev111-p035.json`.

Read-only complete distribution check:

```bash
python3 tools/validate_dev111_p031_p035.py --repository /path/to/maintenance-dev111
```

This checks archive and file identities; no CORE or third-party module installation, source rewriting, or scientific results are claimed by the publication workflow.

## GX-TXT DEV112-r2 P001–P004 — archive identities

The four official DEV112-r2 patches and their original installable Viewer ZIPs are archived on the [maintenance/dev112](https://github.com/giuxlab-hub/GX-TXT/tree/maintenance/dev112/patches/dev112) branch with SHA-256 manifests and patch installation instructions.

| Patch | Release | Applicability |
| --- | --- | --- |
| P001 | [Viewer Catalog](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-112-r2-p001) | Original DEV112-r2 |
| P002 | [Unified Documents](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-112-r2-p002) | Exact P001 |
| P003 | [Multilayer Canvas](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-112-r2-p003) | Exact corrected P002 |
| P004 | [Cumulative Unified Documents](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-112-r2-p004) | Clean DEV112-r2 or exact post-P003 |

Read-only integrity validation of all original patch ZIPs, declared product postimages and distributed companion ZIPs:

```sh
python3 tools/validate_dev112_r2_p001_p004.py --repository /path/to/maintenance-dev112
```

P004 is cumulative: the supported direct route from clean DEV112-r2 does not require separately applying P001–P003. The original P004 standalone apply script and its route-specific rollback are supplied with the release.

## GX-TXT DEV112-r2 P005–P007 — cumulative patch archives

The following original patch archives and their distributed Viewer packages are available on the [maintenance/dev112](https://github.com/giuxlab-hub/GX-TXT/tree/maintenance/dev112/patches/dev112) branch:

| Patch | Release | Supported baselines |
| --- | --- | --- |
| P005 | [Quantitative Raster / Unified Documents 1.2.0](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-112-r2-p005) | Original DEV112-r2 or exact post-P004 |
| P006 | [C++ Script Bridge / Scientific Slides](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-112-r2-p006) | Original DEV112-r2 or exact post-P005 |
| P007 | [Script Library / Dataset Preview](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-112-r2-p007) | Original DEV112-r2, exact post-P005 or delivered P006-r5 |

P006 corresponds to the **r5 package dated 12 November 2026**. P007 is a cumulative patch and can be installed directly on clean DEV112-r2 using the supplied guarded installer, as documented in its installation guide.

The following validator checks the published original patch ZIPs, declared managed file SHA-256 identities and companion package archives, without modifying the framework:

```sh
python3 tools/validate_dev112_r2_p005_p007.py --repository /path/to/maintenance-dev112
```

## GX-TXT DEV112-r2 P008 — cumulative GUI and workflow update

Release: [GX-TXT DEV112-r2 P008](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-112-r2-p008). The original cumulative patch, complete delivery bundle, installer helper, source bundle and checksums are published unchanged on the [maintenance/dev112](https://github.com/giuxlab-hub/GX-TXT/tree/maintenance/dev112/patches/dev112/DEV112-P008) branch.

The cumulative installer admits the exact original DEV112-r2, post-P005, post-P006-r5 and post-P007 baselines and produces patch level **008**. The delivery includes an acceptance matrix for 52 requirements.

Read-only validation of original product file postimages, archive integrity and package SHA-256:

```sh
python3 tools/validate_dev112_r2_p008.py --repository /path/to/maintenance-dev112
```



## GX-TXT DEV112-r2 P009 — scientific integrations

The [DEV112-r2 P009 release](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-112-r2-p009) includes the cumulative framework patch, installation instructions, full distribution, public source archive, and optional MCP Server Debian component. Original integrity metadata is preserved on [maintenance/dev112](https://github.com/giuxlab-hub/GX-TXT/tree/maintenance/dev112/patches/dev112/DEV112-P009).

The cumulative installer accepts exact DEV112-r2, post-P005, post-P006-r5, post-P007 or post-P008 baselines. Its managed inventory and application/rollback semantics are recorded in the original delivery.

Read-only check of the patch archive and declared output identities:

```sh
python3 tools/validate_dev112_r2_p009.py --repository /path/to/maintenance-dev112
```


## GX-TXT DEV112-r2 P010 — Mathematics, Plot and Sketch DXF

The original [P010 release](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-112-r2-p010) contains the incremental overlay, full framework source archive, graphical/mathematical distribution components, a synthetic reference example and installation instructions. Original package identities are preserved on [maintenance/dev112](https://github.com/giuxlab-hub/GX-TXT/tree/maintenance/dev112/patches/dev112/DEV112-P010).

Unlike P009, the P010 installer admits **only the exact post-P009 framework state**. The original installation and rollback procedures require matching source identities and an external receipt.

Read-only verification of original patch files, final inventory metadata and component SHA-256:

```sh
python3 tools/validate_dev112_r2_p010.py --repository /path/to/maintenance-dev112
```


## GX-TXT DEV112-r2 P011 — Run, Curve Viewer and Curve Fitter

The original [P011 release](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-112-r2-p011) includes its reversible overlay, original complete delivery and framework source, separately installable MCP Server 0.2.0 Debian package, matching source and exact dependency lock information. The original bytes and manifests are published on [maintenance/dev112](https://github.com/giuxlab-hub/GX-TXT/tree/maintenance/dev112/patches/dev112/DEV112-P011).

P011 requires the exact post-P010 source. It is not cumulative from the original DEV112-r2 base. The original installer supports a receipt-bound rollback to post-P010.

Read-only verification of original patch postimages, full source inventory records and distribution identities:

```sh
python3 tools/validate_dev112_r2_p011.py --repository /path/to/maintenance-dev112
```


## GX-TXT DEV112-r2 P011-bis — exact P011 corrective release

The original [P011-bis corrective release](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-112-r2-p011-bis) requires the **exact accepted DEV112-P011 source** and supplies the complete atomic installer, original P011 preimages, corrected source, acceptance evidence, and rollback instructions. Its package manifest and installation guide are available in [maintenance/dev112](https://github.com/giuxlab-hub/GX-TXT/tree/maintenance/dev112/patches/dev112/DEV112-P011-bis).

Accepted scope: 222 changed source files, 6,612 final source inventory entries, GUI/TECH/SCI acceptance. The complete release TAR.GZ is the installable asset; the detached script copy in Git is only for review and **must not** be used without its matching payload/preimages. An inherited Native3D near-end-on axis-caption presentation limitation remains documented.

Read-only metadata and exact-source installer pin verification:

```sh
python3 tools/validate_dev112_r2_p011_bis.py --repository /path/to/maintenance-dev112
```

## GX-TXT DEV112-r2 P012 — Mathematics and Scientific Workspaces

The [P012 release](https://github.com/giuxlab-hub/GX-TXT/releases/tag/v0.9.8.10-dev-112-r2-p012) requires an **exact accepted P011-bis source**. It includes a fully accepted source packet and reversible atomic installer; source postimage inventory 18,939 files (618 changed, 12,327 new), original complete archive 2,485,892,368 bytes.

The original packet exceeds the GitHub single-asset size cap. Download the three numbered binary parts and both checksum files; concatenate in order and verify SHA256SUMS.complete before following the original installation guide. The full accepted archive includes the source and its pinned historical read contracts, and the release does not duplicate them as an extra source-only asset. Do not remove authenticated runtime contracts from the installer packet without a new independently verified release. The original deposit, scientific Sessions and installed frameworks are unchanged by publication.

Read-only validator for the published metadata and optional locally downloaded parts:

```sh
python3 tools/validate_dev112_r2_p012.py --repository /path/to/maintenance-dev112 --assets /path/to/downloads
```
