#!/usr/bin/env python3
# GX-TXT Portable Session package helper
# SPDX-License-Identifier: GPL-3.0-or-later
"""Safe, transactional GX-TXT Session export/import helper.

The transport archive is deliberately separate from the scientific Session
manifest.  The package manifest only describes transport/integrity metadata.
"""
from __future__ import annotations

import argparse
import hashlib
import os
import re
import shutil
import sqlite3
import stat
import sys
import tempfile
import subprocess
from scientific_history_portable_copy import history_read_locks
from project_transactions import swap_update
import time
import zipfile
from contextlib import contextmanager
from dataclasses import dataclass
from pathlib import Path, PurePosixPath
from typing import Iterable

from session_portable_transfer_v1 import (
    LineageError, RECEIPT_NAME, RECEIPT_LIMIT, STEPS, canonical_fingerprint, issue,
    lifecycle_lock, match_return, proof, read_state, require_idle_jobs, store_state,
    sync_directory, transfer_write_lock,
)

PACKAGE_MANIFEST = "gxtxt-session-package.ini"
SESSION_PREFIX = "session/"
PACKAGE_FORMAT = "1"
STANDARD_DIRS = ("raw", "metadata", "channels", "analysis", "report", "logs", "notes", "datasets")

# Only files that are unambiguously transient are omitted.  Calculated results,
# graphs, reports and normal runtime/configuration sidecars are retained.
TRANSIENT_NAME_PATTERNS = (
    re.compile(r"^\.gx-(?:install|rollback|uninstall|import|export)-"),
    re.compile(r"^\.nfs[0-9A-Fa-f]+$"),
    re.compile(r".*\.part$"),
    re.compile(r".*\.lock$"),
    re.compile(r"^workspaces\.sqlite-(?:wal|shm)$"),
    re.compile(r".*\.pid$"),
    re.compile(r".*\.tmp\.[0-9]+(?:\..*)?$"),
)


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def utc_timestamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def safe_rel_text(rel: PurePosixPath) -> str:
    text = rel.as_posix()
    if not text or text == ".":
        raise ValueError("empty package path")
    if text.startswith("/") or re.match(r"^[A-Za-z]:/", text):
        raise ValueError(f"absolute package path is not allowed: {text}")
    if any(part in ("", ".", "..") for part in rel.parts):
        raise ValueError(f"unsafe package path: {text}")
    if "\x00" in text:
        raise ValueError("NUL in package path")
    return text


def zip_entry_is_symlink(info: zipfile.ZipInfo) -> bool:
    mode = (info.external_attr >> 16) & 0xFFFF
    return stat.S_ISLNK(mode)


def is_transient(rel: PurePosixPath) -> bool:
    # Staging directories are never authoritative Session content.
    if any(part.startswith(".gx-") and part not in (".gx-session",) for part in rel.parts):
        return True
    # Graph previews are a GUI cache. Their source graph may belong to a
    # previously opened Session; export only the Session's real analysis PNGs.
    if rel.parts[:2] == ("report", "previews"):
        return True
    if rel.parts[:2] == ("cache", "dataset_previews"):
        return True
    name = rel.name
    return any(rx.fullmatch(name) for rx in TRANSIENT_NAME_PATTERNS)


def classify(rel: PurePosixPath) -> str:
    top = rel.parts[0] if rel.parts else ""
    if top == "metadata":
        return "authoritative"
    if top == "notes":
        return "authoritative"
    if top in ("raw", "channels", "datasets"):
        return "scientific_source_or_dataset"
    if top == "analysis":
        return "scientific_result_or_configuration"
    if top == "report":
        return "derived_useful_artifact"
    if top == "logs":
        return "diagnostic_artifact"
    return "session_artifact"


def simple_ini(path: Path) -> dict[str, dict[str, str]]:
    out: dict[str, dict[str, str]] = {}
    section = ""
    try:
        text = path.read_text(encoding="utf-8")
    except UnicodeDecodeError as exc:
        raise ValueError(f"invalid UTF-8 INI file: {path}") from exc
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith(";") or line.startswith("#"):
            continue
        if line.startswith("[") and line.endswith("]"):
            section = line[1:-1].strip()
            out.setdefault(section, {})
            continue
        if "=" in raw and section:
            k, v = raw.split("=", 1)
            out.setdefault(section, {})[k.strip()] = v.strip()
    return out


def split_ids(value: str) -> list[str]:
    return [x.strip() for x in re.split(r"[;,]", value or "") if x.strip()]


def module_version(framework_root: Path, module_id: str) -> str:
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", module_id):
        return "missing"
    p = framework_root / "plugins" / "modules" / module_id / "module.ini"
    if not p.is_file():
        # The canonical Dataset Transform producer is a bundled CORE service,
        # not a module descriptor. The live importer checks the exact API.
        if module_id == "core.dataset_transform" and (framework_root / "core" / "tcl" / "dataset_transform_api_v1.tcl").is_file():
            return "unknown"
        return "missing"
    d = simple_ini(p)
    return d.get("meta", {}).get("version", "unknown") or "unknown"


def discover_dependencies(session: Path, framework_root: Path) -> list[tuple[str, str]]:
    ids: set[str] = set()
    manifest = session / "metadata" / "manifest.ini"
    if manifest.is_file():
        d = simple_ini(manifest)
        for field in ("enabled", "run"):
            ids.update(split_ids(d.get("module_state", {}).get(field, "")))
        acq = d.get("acquisition", {}).get("module_id", "").strip()
        if acq:
            ids.add(acq)
    datasets = session / "metadata" / "datasets.ini"
    if datasets.is_file():
        d = simple_ini(datasets)
        for sec, vals in d.items():
            if sec.startswith("dataset."):
                sm = vals.get("source_module", "").strip()
                if sm:
                    ids.add(sm)
    idocs = session / "metadata" / "interactive_documents.ini"
    if idocs.is_file():
        d = simple_ini(idocs)
        for sec, vals in d.items():
            if sec.startswith("interactive_document."):
                mid = vals.get("module_id", "").strip()
                if mid:
                    ids.add(mid)
    return [(mid, module_version(framework_root, mid)) for mid in sorted(ids)]


@dataclass
class FileItem:
    rel: PurePosixPath
    source: Path
    size: int
    sha256: str
    classification: str
    dereferenced_symlink: bool = False


def scan_session(session: Path) -> tuple[list[PurePosixPath], list[FileItem], list[tuple[str, str]]]:
    session = session.resolve()
    if not session.is_dir():
        raise ValueError(f"Session directory does not exist: {session}")
    manifest = session / "metadata" / "manifest.ini"
    if not manifest.is_file():
        raise ValueError("Session is missing metadata/manifest.ini")
    # Reading it also verifies that the authoritative manifest is UTF-8/INI-like.
    simple_ini(manifest)

    dirs: set[PurePosixPath] = set()
    files: list[FileItem] = []
    external_dependencies: list[tuple[str, str]] = []
    seen: set[str] = set()

    for root, dirnames, filenames in os.walk(session, topdown=True, followlinks=False):
        rootp = Path(root)
        relroot = PurePosixPath(rootp.relative_to(session).as_posix()) if rootp != session else None
        # Symlinked directories are external resources, not recursively copied.
        kept_dirs: list[str] = []
        for dn in sorted(dirnames):
            dp = rootp / dn
            rel = PurePosixPath(dp.relative_to(session).as_posix())
            if dp.is_symlink():
                external_dependencies.append((rel.as_posix(), "symlink_directory"))
                continue
            if is_transient(rel):
                continue
            safe_rel_text(rel)
            dirs.add(rel)
            kept_dirs.append(dn)
        dirnames[:] = kept_dirs

        for fn in sorted(filenames):
            p = rootp / fn
            rel = PurePosixPath(p.relative_to(session).as_posix())
            if is_transient(rel):
                continue
            reltext = safe_rel_text(rel)
            if reltext in seen:
                raise ValueError(f"duplicate Session path: {reltext}")
            seen.add(reltext)
            deref = p.is_symlink()
            if deref:
                try:
                    target = p.resolve(strict=True)
                except FileNotFoundError:
                    external_dependencies.append((reltext, "broken_symlink"))
                    continue
                if not target.is_file():
                    external_dependencies.append((reltext, "unsupported_symlink_target"))
                    continue
                source = target
            else:
                if not p.is_file():
                    continue
                source = p
            files.append(FileItem(rel, source, source.stat().st_size, sha256_file(source), classify(rel), deref))

    # Ensure standard empty directories can survive the ZIP transport.
    for d in STANDARD_DIRS:
        dirs.add(PurePosixPath(d))
    return sorted(dirs, key=lambda p: p.as_posix()), sorted(files, key=lambda x: x.rel.as_posix()), external_dependencies


def find_portable_acquisition_source(session: Path, files: list[FileItem]) -> tuple[str, str]:
    """Return (packaged relative source, unresolved external source)."""
    mf = session / "metadata" / "manifest.ini"
    d = simple_ini(mf)
    value = d.get("acquisition", {}).get("input_csv", "").strip()
    if not value:
        return "", ""
    p = Path(value)
    if not p.is_absolute():
        return "", ""
    try:
        p = p.resolve(strict=True)
    except FileNotFoundError:
        return "", value
    session_res = session.resolve()
    if session_res == p or session_res in p.parents:
        return p.relative_to(session_res).as_posix(), ""
    # Prefer an already-packaged raw file resolving to the same external target.
    for item in files:
        if item.rel.parts and item.rel.parts[0] == "raw":
            try:
                if item.source.resolve() == p:
                    return item.rel.as_posix(), ""
            except OSError:
                pass
    return "", value


def write_package_manifest(
    out: Path,
    *,
    framework_version: str,
    session_name: str,
    files: list[FileItem],
    dirs: list[PurePosixPath],
    dependencies: list[tuple[str, str]],
    external_dependencies: list[tuple[str, str]],
    acquisition_source_rel: str,
    carrier_installation: str = "unknown",
    transfer=None,
    return_base=None,
) -> None:
    with out.open("w", encoding="utf-8", newline="\n") as fh:
        fh.write("; GX-TXT Portable Session package manifest\n")
        fh.write("; SPDX-License-Identifier: GPL-3.0-or-later\n")
        fh.write("[package]\n")
        fh.write(f"format_version={PACKAGE_FORMAT}\n")
        fh.write(f"source_framework_version={framework_version}\n")
        fh.write(f"session_name={session_name}\n")
        fh.write(f"export_timestamp={utc_timestamp()}\n")
        fh.write(f"carrier_installation={carrier_installation}\n")
        fh.write(f"file_count={len(files)}\n")
        fh.write(f"directory_count={len(dirs)}\n")
        fh.write(f"dependency_count={len(dependencies)}\n")
        fh.write(f"external_dependency_count={len(external_dependencies)}\n")
        fh.write(f"acquisition_source_rel={acquisition_source_rel}\n")
        for section, receipt in (("transfer", transfer), ("return_base", return_base)):
            if receipt is not None:
                fh.write(f"\n[{section}]\n")
                for key in STEPS:
                    fh.write(f"{key}={receipt[key]}\n")
        for i, d in enumerate(dirs, 1):
            fh.write(f"\n[directory.{i}]\npath={d.as_posix()}\n")
        for i, item in enumerate(files, 1):
            fh.write(f"\n[file.{i}]\n")
            fh.write(f"path={item.rel.as_posix()}\n")
            fh.write(f"size={item.size}\n")
            fh.write(f"sha256={item.sha256}\n")
            fh.write(f"classification={item.classification}\n")
            fh.write(f"dereferenced_symlink={1 if item.dereferenced_symlink else 0}\n")
        for i, (mid, ver) in enumerate(dependencies, 1):
            fh.write(f"\n[dependency.{i}]\nmodule_id={mid}\nversion={ver}\n")
        for i, (path, kind) in enumerate(external_dependencies, 1):
            fh.write(f"\n[external_dependency.{i}]\npath={path}\nkind={kind}\n")


def session_fingerprint(session: Path, files=None):
    if files is None:
        _, files, _ = scan_session(session)
    _, unresolved = find_portable_acquisition_source(session, files)
    external = Path(unresolved) if unresolved else None
    external_input = None
    if external is not None and external.is_file():
        external_input = [external.stat().st_size, sha256_file(external)]
    return canonical_fingerprint(simple_ini(session / "metadata" / "manifest.ini"), files, external_input)


def _export_session_snapshot(session: Path, archive: Path, framework_root: Path, framework_version: str, carrier_installation: str = "unknown") -> dict[str, str]:
    native_wal = session / "metadata" / "workspaces.sqlite-wal"
    if native_wal.exists() and native_wal.stat().st_size:
        raise ValueError("Native Workspace WAL is unsettled; export through SESSION_PORTABLE_API_v1 so its owning C++ worker checkpoints it first")
    session = session.resolve()
    framework_root = framework_root.resolve()
    dirs, files, external_deps = scan_session(session)
    acquisition_rel, unresolved = find_portable_acquisition_source(session, files)
    transfer_state = read_state(session)
    experiment_id = simple_ini(session / "metadata" / "manifest.ini").get("project_link", {}).get("experiment_id", "")
    transfer = issue(carrier_installation, experiment_id, session_fingerprint(session, files))
    if unresolved:
        # When the Session manifest points to a normal user scientific source
        # outside the Session tree, make the transport package self-contained
        # instead of preserving a machine-specific absolute path.  Only a
        # regular file explicitly referenced by the Session is copied; arbitrary
        # machine-global directories/resources are never traversed.
        ext_source = Path(unresolved)
        try:
            ext_source = ext_source.resolve(strict=True)
        except (FileNotFoundError, OSError):
            ext_source = None
        if ext_source is not None and ext_source.is_file():
            base = re.sub(r"[^A-Za-z0-9._-]+", "_", ext_source.name).strip("._") or "source"
            digest = sha256_file(ext_source)
            rel = PurePosixPath("raw") / "portable_source" / base
            occupied = {item.rel.as_posix() for item in files}
            if rel.as_posix() in occupied:
                stem = Path(base).stem or "source"
                suffix = Path(base).suffix
                rel = PurePosixPath("raw") / "portable_source" / f"{stem}-{digest[:12]}{suffix}"
            files.append(FileItem(rel, ext_source, ext_source.stat().st_size, digest,
                                  "scientific_source_or_dataset", True))
            files.sort(key=lambda x: x.rel.as_posix())
            dirs = sorted(set(dirs) | {PurePosixPath("raw/portable_source")},
                          key=lambda path: path.as_posix())
            acquisition_rel = rel.as_posix()
        else:
            external_deps.append((unresolved, "acquisition_source_unavailable_or_not_packaged"))
    deps = discover_dependencies(session, framework_root)

    archive = archive.resolve()
    archive.parent.mkdir(parents=True, exist_ok=True)
    tmp_archive = archive.with_name(archive.name + f".tmp-{os.getpid()}")
    if tmp_archive.exists():
        tmp_archive.unlink()
    with tempfile.TemporaryDirectory(prefix="gxtxt-session-export-") as td:
        manifest = Path(td) / PACKAGE_MANIFEST
        write_package_manifest(
            manifest,
            framework_version=framework_version,
            session_name=session.name,
            files=files,
            dirs=dirs,
            dependencies=deps,
            external_dependencies=external_deps,
            acquisition_source_rel=acquisition_rel,
            carrier_installation=carrier_installation,
            transfer=transfer,
            return_base=transfer_state["received"],
        )
        try:
            # ZIP's DOS timestamp cannot represent Unix epoch zero. A
            # portable archive must not fail on an otherwise valid file.
            # This changes only the ZIP timestamp, never the source mtime.
            with zipfile.ZipFile(tmp_archive, "w", compression=zipfile.ZIP_DEFLATED, allowZip64=True, strict_timestamps=False) as zf:
                zf.write(manifest, PACKAGE_MANIFEST)
                for d in dirs:
                    info = zipfile.ZipInfo(SESSION_PREFIX + d.as_posix().rstrip("/") + "/")
                    info.external_attr = (stat.S_IFDIR | 0o755) << 16
                    zf.writestr(info, b"")
                for item in files:
                    zf.write(item.source, SESSION_PREFIX + item.rel.as_posix())
            if transfer is not None:
                # Verify the exact archive using the original package admission
                # before publishing its corresponding local common-base proof.
                validate_archive(tmp_archive)
                with transfer_write_lock(session):
                    state = read_state(session)
                    if state["received"] != transfer_state["received"]:
                        raise LineageError("Session transfer base changed during export")
                    state["issued"] = (state["issued"] + [transfer])[-RECEIPT_LIMIT:]
                    store_state(session, state)
            os.replace(tmp_archive, archive)
        finally:
            if tmp_archive.exists():
                tmp_archive.unlink()
    return {
        "archive": str(archive),
        "sha256": sha256_file(archive),
        "file_count": str(len(files)),
        "dependency_count": str(len(deps)),
        "external_dependency_count": str(len(external_deps)),
    }


@contextmanager
def native_workspace_read_lock(session: Path, owned=()):
    database = session / "metadata" / "workspaces.sqlite"
    if not database.exists():
        yield
        return
    lock = database.with_name(database.name + ".lock")
    if database.is_symlink() or not database.is_file() or database.parent.is_symlink() or lock.is_symlink() or not lock.is_file():
        raise ValueError("Native Workspace transport requires a regular database and owner lock")
    if str(database.resolve()) in {str(Path(path).resolve()) for path in owned}:
        yield
        return
    try:
        import fcntl
    except ImportError:
        raise RuntimeError("Native Workspace transport requires operating-system owner locks") from None
    with lock.open("rb") as stream:
        try:
            fcntl.flock(stream.fileno(), fcntl.LOCK_SH | fcntl.LOCK_NB)
        except BlockingIOError:
            raise ValueError("Native Workspace has a foreign active writer; close that Session before transport") from None
        yield


def export_session(session: Path, archive: Path, framework_root: Path, framework_version: str, carrier_installation: str = "unknown", history_owned=(), workspace_owned=()) -> dict[str, str]:
    # The Tcl owner drains its known active writers before this synchronous
    # subprocess. Shared locks protect every other inactive native family.
    with lifecycle_lock(session), native_workspace_read_lock(session.resolve(), workspace_owned), \
            history_read_locks(session.resolve(), history_owned):
        return _export_session_snapshot(session, archive, framework_root, framework_version, carrier_installation)


def rescope_native_history(stage: Path, logical_destination: Path) -> int:
    root = stage / "metadata" / "history"
    if not root.exists() or not any(root.rglob("*.gxh*")):
        return 0
    framework = Path(__file__).resolve().parents[2]
    helper = framework / "core" / "tcl" / "scientific_history_portable_worker.tcl"
    runtime = shutil.which("tclsh")
    if not runtime or not helper.is_file():
        raise ValueError("Native History Session import requires its matching local CORE Tcl runtime")
    result = subprocess.run([runtime, str(helper), str(framework), str(stage), str(logical_destination)], capture_output=True, text=True, timeout=120)
    if result.returncode:
        raise ValueError("Native History ownership rebind failed: " + result.stderr.strip())
    return int(result.stdout.strip())


def parse_package_manifest_bytes(data: bytes) -> dict[str, dict[str, str]]:
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise ValueError("package manifest is not valid UTF-8") from exc
    out: dict[str, dict[str, str]] = {}
    section = ""
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith(";") or line.startswith("#"):
            continue
        if line.startswith("[") and line.endswith("]"):
            section = line[1:-1].strip()
            if section in out:
                raise ValueError(f"duplicate package manifest section: {section}")
            out[section] = {}
        elif "=" in raw and section:
            k, v = raw.split("=", 1)
            k = k.strip()
            if k in out[section]:
                raise ValueError(f"duplicate package manifest key: {section}.{k}")
            out[section][k] = v.strip()
        else:
            raise ValueError(f"malformed package manifest line: {raw}")
    return out


def validate_archive(archive: Path) -> tuple[dict[str, dict[str, str]], dict[str, zipfile.ZipInfo]]:
    archive = archive.resolve()
    if not archive.is_file():
        raise ValueError(f"portable Session archive not found: {archive}")
    try:
        zf = zipfile.ZipFile(archive, "r")
    except zipfile.BadZipFile as exc:
        raise ValueError("invalid or corrupt ZIP archive") from exc
    with zf:
        infos: dict[str, zipfile.ZipInfo] = {}
        for info in zf.infolist():
            raw = info.filename.replace("\\", "/")
            rel = PurePosixPath(raw.rstrip("/"))
            if raw != PACKAGE_MANIFEST:
                safe_rel_text(rel)
            if raw in infos:
                raise ValueError(f"duplicate ZIP path: {raw}")
            if zip_entry_is_symlink(info):
                raise ValueError(f"symbolic links are not allowed in portable Session archives: {raw}")
            infos[raw] = info
        if PACKAGE_MANIFEST not in infos:
            raise ValueError(f"missing required {PACKAGE_MANIFEST}")
        manifest = parse_package_manifest_bytes(zf.read(PACKAGE_MANIFEST))
        pkg = manifest.get("package", {})
        if pkg.get("format_version") != PACKAGE_FORMAT:
            raise ValueError(f"unsupported portable Session package version '{pkg.get('format_version', '')}'")
        for section in ("transfer", "return_base"):
            if section in manifest:
                proof(manifest[section])
        if "transfer" in manifest and manifest["transfer"]["issuer"] != pkg.get("carrier_installation"):
            raise LineageError("Package carrier does not match its Session transfer issuer")
        try:
            count = int(pkg.get("file_count", "-1"))
            dcount = int(pkg.get("directory_count", "-1"))
        except ValueError as exc:
            raise ValueError("invalid package file/directory count") from exc
        file_sections = [s for s in manifest if re.fullmatch(r"file\.\d+", s)]
        dir_sections = [s for s in manifest if re.fullmatch(r"directory\.\d+", s)]
        if len(file_sections) != count:
            raise ValueError("package file inventory count mismatch")
        if len(dir_sections) != dcount:
            raise ValueError("package directory inventory count mismatch")
        expected_paths: set[str] = set()
        for sec in sorted(file_sections, key=lambda s: int(s.split(".")[1])):
            rec = manifest[sec]
            rel = PurePosixPath(rec.get("path", ""))
            reltxt = safe_rel_text(rel)
            if reltxt.split("/", 1)[0] == RECEIPT_NAME:
                raise ValueError("Portable Session archives cannot contain local transfer receipts")
            arcname = SESSION_PREFIX + reltxt
            if arcname in expected_paths:
                raise ValueError(f"duplicate inventory path: {reltxt}")
            expected_paths.add(arcname)
            info = infos.get(arcname)
            if info is None or info.is_dir():
                raise ValueError(f"missing required Session file: {reltxt}")
            try:
                expected_size = int(rec.get("size", "-1"))
            except ValueError as exc:
                raise ValueError(f"invalid size in inventory for {reltxt}") from exc
            if info.file_size != expected_size:
                raise ValueError(f"size mismatch for {reltxt}")
            expected_sha = rec.get("sha256", "").lower()
            if not re.fullmatch(r"[0-9a-f]{64}", expected_sha):
                raise ValueError(f"invalid SHA-256 inventory entry for {reltxt}")
            h = hashlib.sha256()
            with zf.open(info, "r") as fh:
                for chunk in iter(lambda: fh.read(1024 * 1024), b""):
                    h.update(chunk)
            if h.hexdigest() != expected_sha:
                raise ValueError(f"SHA-256 mismatch for {reltxt}")
        # Unknown Session files are rejected; directory entries and package manifest are allowed.
        for name, info in infos.items():
            if name == PACKAGE_MANIFEST or info.is_dir():
                continue
            if not name.startswith(SESSION_PREFIX):
                raise ValueError(f"unexpected archive member outside Session root: {name}")
            if name not in expected_paths:
                raise ValueError(f"Session file is not declared in package inventory: {name[len(SESSION_PREFIX):]}")
        if SESSION_PREFIX + "metadata/manifest.ini" not in expected_paths:
            raise ValueError("portable Session is missing metadata/manifest.ini")
    return manifest, infos


def ini_rewrite(path: Path, updates: dict[tuple[str, str], str]) -> None:
    text = path.read_text(encoding="utf-8")
    lines = text.splitlines(keepends=True)
    section = ""
    found: set[tuple[str, str]] = set()
    out: list[str] = []
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            section = stripped[1:-1].strip()
            out.append(line)
            continue
        if "=" in line and section:
            prefix, _ = line.split("=", 1)
            key = prefix.strip()
            pair = (section, key)
            if pair in updates:
                nl = "\n" if line.endswith("\n") else ""
                out.append(f"{key}={updates[pair]}{nl}")
                found.add(pair)
                continue
        out.append(line)
    # Existing current Manifest Format 2 contains all relocation keys.  Avoid
    # inventing sections in older manifests; missing keys remain untouched.
    path.write_text("".join(out), encoding="utf-8", newline="\n")


def restore_dataset_lock_modes(stage: Path, files: dict[str, str]) -> None:
    registry = stage / "metadata" / "datasets.ini"
    if not registry.is_file():
        return
    records = simple_ini(registry)
    locked = [(name, rec) for name, rec in records.items()
              if name.startswith("dataset.") and rec.get("dataset_user_lock")]
    if not locked:
        return

    # Parse the stored Tcl dictionaries as lists, without evaluating them.
    from tkinter import Tcl
    split = Tcl().splitlist

    def fields(value: str) -> dict[str, str]:
        items = split(value)
        result = dict(zip(items[::2], items[1::2]))
        if len(result) * 2 != len(items):
            raise ValueError("Invalid locked Dataset receipt")
        return result

    def ini_value(value: str) -> str:
        escapes = {"\\\\": "\\", "\\r": "\r", "\\n": "\n"}
        return re.sub(r"\\[\\rn]", lambda match: escapes[match[0]], value)

    protected = set()
    for name, rec in locked:
        receipt = fields(ini_value(rec["dataset_user_lock"]))
        payload = fields(receipt["payload"])["relative_path"]
        paths = split(receipt["protected_paths"])
        modes = fields(receipt["modes"])
        digests = fields(receipt["digests"])
        if (receipt.get("version") != "1" or rec.get("immutable") != "1"
                or payload != ini_value(rec.get("path", "")) or not payload.startswith("datasets/")
                or len(paths) != 3 or paths[0] != payload
                or not paths[1].startswith("metadata/datasets/") or not paths[2].startswith("notes/datasets/")
                or set(paths) != digests.keys() or protected.intersection(paths)
                or set(modes) != {path for path in paths if digests[path]}
                or payload not in modes):
            raise ValueError(f"Invalid protection scope in locked Dataset receipt: {name}")
        protected.update(paths)
        for path in paths:
            relative = safe_rel_text(PurePosixPath(path))
            if relative != path or files.get(relative, "") != digests[relative]:
                raise ValueError(f"Locked Dataset receipt differs from the verified Session archive: {name}")
            if relative in modes:
                mode = modes[relative]
                if not re.fullmatch(r"[0-7]{3,5}", mode) or int(mode, 8) > 0o7777:
                    raise ValueError(f"Invalid original mode in locked Dataset receipt: {name}")
                (stage / relative).chmod(int(mode, 8) & ~0o222)


def import_session(archive: Path, destination: Path, current_worker_file: str = "", logical_destination: Path | None = None) -> dict[str, str]:
    archive_sha = sha256_file(archive)
    manifest, _ = validate_archive(archive)
    destination = destination.resolve()
    logical_destination = logical_destination.resolve() if logical_destination is not None else destination
    if destination.exists():
        raise ValueError(f"destination Session already exists: {destination}")
    parent = destination.parent
    parent.mkdir(parents=True, exist_ok=True)
    stage_root = Path(tempfile.mkdtemp(prefix=".gxtxt-import-", dir=parent))
    stage_session = stage_root / "session"
    try:
        stage_session.mkdir()
        files = {}
        with zipfile.ZipFile(archive, "r") as zf:
            # Create declared directories first.
            dirs = []
            for sec, rec in manifest.items():
                if re.fullmatch(r"directory\.\d+", sec):
                    rel = PurePosixPath(rec.get("path", ""))
                    reltxt = safe_rel_text(rel)
                    dirs.append(reltxt)
            for reltxt in sorted(dirs):
                (stage_session / Path(reltxt)).mkdir(parents=True, exist_ok=True)
            for sec, rec in manifest.items():
                if not re.fullmatch(r"file\.\d+", sec):
                    continue
                rel = PurePosixPath(rec.get("path", ""))
                reltxt = safe_rel_text(rel)
                target = stage_session / Path(reltxt)
                target.parent.mkdir(parents=True, exist_ok=True)
                with zf.open(SESSION_PREFIX + reltxt, "r") as src, target.open("wb") as dst:
                    shutil.copyfileobj(src, dst, length=1024 * 1024)
                if sha256_file(target) != rec.get("sha256", "").lower():
                    raise ValueError(f"staged file integrity mismatch: {reltxt}")
                files[reltxt] = rec["sha256"].lower()
        restore_dataset_lock_modes(stage_session, files)
        for d in STANDARD_DIRS:
            (stage_session / d).mkdir(parents=True, exist_ok=True)
        mf = stage_session / "metadata" / "manifest.ini"
        if not mf.is_file():
            raise ValueError("staged Session has no metadata/manifest.ini")
        session_info = simple_ini(mf)
        if "transfer" in manifest:
            received = manifest["transfer"]
            if received["experiment_id"] != session_info.get("project_link", {}).get("experiment_id"):
                raise LineageError("Package transfer proof does not match its source Experiment")
            store_state(stage_session, {"schema": 1, "received": received, "issued": []})

        pkg = manifest.get("package", {})
        updates: dict[tuple[str, str], str] = {
            ("acquisition", "session_root"): str(logical_destination.parent),
            ("acquisition", "session_name"): logical_destination.name,
        }
        relsrc = pkg.get("acquisition_source_rel", "").strip()
        if relsrc:
            safe_rel_text(PurePosixPath(relsrc))
            src = logical_destination / Path(relsrc)
            # Store the final destination path, not the staging path.
            updates[("acquisition", "input_csv")] = str(src)
        if current_worker_file:
            updates[("runtime", "worker_file")] = current_worker_file
        ini_rewrite(mf, updates)
        history_rebased = rescope_native_history(stage_session, logical_destination)

        # Commit is one rename on the same filesystem.  The destination was
        # checked before staging and is checked again immediately before commit.
        if destination.exists():
            raise ValueError(f"destination Session appeared during import: {destination}")
        if sha256_file(archive) != archive_sha:
            raise ValueError("Portable archive changed during staging")
        os.replace(stage_session, destination)
    except Exception:
        shutil.rmtree(stage_root, ignore_errors=True)
        raise
    shutil.rmtree(stage_root, ignore_errors=True)
    deps = []
    for sec, rec in manifest.items():
        if re.fullmatch(r"dependency\.\d+", sec):
            deps.append((rec.get("module_id", ""), rec.get("version", "")))
    external = []
    for sec, rec in manifest.items():
        if re.fullmatch(r"external_dependency\.\d+", sec):
            external.append((rec.get("path", ""), rec.get("kind", "")))
    return {
        "session": str(destination),
        "archive_sha256": archive_sha,
        "source_framework_version": manifest.get("package", {}).get("source_framework_version", ""),
        "history_rebased": str(history_rebased),
        "dependency_count": str(len(deps)),
        "external_dependency_count": str(len(external)),
    }



@contextmanager
def dataset_update_lock(session):
    import fcntl

    root = session / "metadata" / ".dataset_transactions"
    if root.is_symlink():
        raise ValueError("Dataset authority root must be a real directory")
    root.mkdir(mode=0o700, exist_ok=True)
    descriptor = os.open(root / "authority.lock", os.O_RDWR | os.O_CREAT |
                         os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
    try:
        metadata = os.fstat(descriptor)
        if (not stat.S_ISREG(metadata.st_mode) or metadata.st_nlink != 1
                or metadata.st_uid != os.getuid()):
            raise ValueError("Unsafe Dataset authority lock")
        try:
            fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as exc:
            raise ValueError("A Dataset authority transaction is active; retry after it completes") from exc
        if any(entry.name.startswith(("txn-", "stage-", "project-gate-")) for entry in root.iterdir()):
            raise ValueError("Dataset recovery is pending; recover through the original authority")
        yield
    finally:
        os.close(descriptor)


def verify_update_stage(stage, manifest):
    metadata = stage / "metadata"
    if simple_ini(metadata / "manifest.ini").get("pipeline", {}).get("format") != "2":
        raise ValueError("Session update requires the supported scientific Manifest")
    if any(re.fullmatch(r"external_dependency\.\d+", name) for name in manifest):
        raise ValueError("Session Update requires all external dependencies to be resolved in the archive")
    expected_dependencies = discover_dependencies(stage, Path(__file__).resolve().parents[2])
    if any(version in {"missing", "unknown"} for _, version in expected_dependencies):
        raise ValueError("Session Update requires known installed providers for every staged module")
    declared_dependencies = [(record["module_id"], record["version"])
                             for name, record in manifest.items()
                             if re.fullmatch(r"dependency\.\d+", name)]
    if sorted(expected_dependencies) != sorted(declared_dependencies):
        raise ValueError("Portable module dependencies do not match the staged Session and installed providers")
    pending = metadata / ".dataset_transactions"
    if pending.exists() and any(pending.iterdir()):
        raise ValueError("The archive contains pending scientific publication state")
    datasets = metadata / "datasets.ini"
    if datasets.is_file():
        for section, record in simple_ini(datasets).items():
            if not section.startswith("dataset."):
                continue
            relative = record.get("path")
            local_canonical = (record.get("canonical_access_api_version") == "2"
                               and record.get("storage_provider") != "remote")
            if local_canonical:
                if not relative:
                    raise ValueError("Canonical Dataset has no payload path: " + section)
                if not re.fullmatch(r"[0-9a-fA-F]{64}", record.get("canonical_sha256", "")):
                    raise ValueError("Canonical Dataset has no valid canonical SHA-256: " + section)
            if not relative:
                continue
            digests = [record[key] for key in ("canonical_sha256", "sha256") if key in record]
            if not digests:
                continue
            file = stage / safe_rel_text(PurePosixPath(relative))
            if not file.is_file() or file.is_symlink():
                raise ValueError("Canonical Dataset payload is absent: " + section)
            actual = sha256_file(file)
            if any(actual != declared.lower() for declared in digests):
                raise ValueError("Canonical Dataset payload fails its declared SHA-256: " + section)
    workspace = metadata / "workspaces.sqlite"
    if workspace.exists():
        if not workspace.is_file() or workspace.is_symlink() or any(
                workspace.with_name(workspace.name + suffix).exists() for suffix in ("-wal", "-shm")):
            raise ValueError("Archive Native Workspace is not a committed standalone database")
        with sqlite3.connect(workspace.as_uri() + "?mode=ro&immutable=1", uri=True) as database:
            if database.execute("PRAGMA quick_check").fetchone() != ("ok",):
                raise ValueError("Native Workspace storage integrity failed")


def preserve_local_organization(current_manifest, incoming):
    local = simple_ini(current_manifest)
    original = incoming.read_text(encoding="utf-8")
    output = []
    section = ""
    preserve = {"project_link", "origin"}
    experiment = local.get("experiment", {})
    for line in original.splitlines():
        text = line.strip()
        if text.startswith("[") and text.endswith("]"):
            section = text[1:-1].strip()
        if section in preserve:
            continue
        if section == "experiment" and "=" in line and not text.startswith(("#", ";")):
            key = line.split("=", 1)[0].strip()
            if key in ("name", "project"):
                if key in experiment:
                    output.append(key + "=" + experiment[key])
                continue
        output.append(line)
    for section in ("project_link", "origin"):
        if section in local:
            output.extend(("", "[" + section + "]"))
            output.extend(key + "=" + value for key, value in local[section].items())
    incoming.write_text("\n".join(output) + "\n", encoding="utf-8")


def flush_update_tree(stage):
    """The journal may only expose fully durable staged contents."""
    for root, directories, files in os.walk(stage, topdown=False, followlinks=False):
        for name in files:
            path = Path(root, name)
            fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
            try:
                if not stat.S_ISREG(os.fstat(fd).st_mode):
                    raise ValueError("Unsafe file in staged Session")
                os.fsync(fd)
            finally:
                os.close(fd)
        for name in directories:
            if Path(root, name).is_symlink():
                raise ValueError("Unsafe directory in staged Session")
        sync_directory(root)
    sync_directory(stage.parent)


def update_session(archive, archive_sha, journal, owner, destination, issuer, experiment, project, job_root):
    if sha256_file(archive) != archive_sha:
        raise ValueError("Portable archive changed after staging")
    manifest, _ = validate_archive(archive)
    if sha256_file(archive) != archive_sha:
        raise ValueError("Portable archive changed during update validation")
    inherited = manifest.get("return_base")
    if inherited is None:
        raise LineageError("This archive has no shared Session update base")
    destination = destination.resolve(strict=True)
    with lifecycle_lock(destination, exclusive=True), dataset_update_lock(destination), \
            native_workspace_read_lock(destination), history_read_locks(destination):
        require_idle_jobs(destination, job_root)
        local_manifest = destination / "metadata" / "manifest.ini"
        membership = simple_ini(local_manifest).get("project_link", {})
        if (membership.get("experiment_id") != experiment or membership.get("project_id") != project):
            raise ValueError("The selected local Session membership changed")
        state = read_state(destination)
        match_return(state, inherited, issuer, experiment, session_fingerprint(destination))

        def prepare(staging):
            verify_update_stage(staging, manifest)
            candidate = read_state(staging)
            if manifest.get("transfer") is None or candidate["received"] != manifest["transfer"]:
                raise LineageError("The staged archive has no matching collaborator transport proof")
            preserve_local_organization(local_manifest, staging / "metadata" / "manifest.ini")
            state["issued"] = [entry for entry in state["issued"] if entry != inherited]
            store_state(staging, state)
            flush_update_tree(staging)

        recovery, cleanup_message = swap_update(journal, owner, destination, prepare)
    result = {"session": str(destination), "recovery_path": str(recovery),
              "experiment_id": experiment, "project_id": project}
    if cleanup_message:
        result["cleanup_message"] = cleanup_message
    return result

def emit(result: dict[str, str]) -> None:
    for k, v in result.items():
        print(f"{k}={v}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="GX-TXT Portable Session helper")
    sub = parser.add_subparsers(dest="command", required=True)
    p = sub.add_parser("export")
    p.add_argument("session")
    p.add_argument("archive")
    p.add_argument("framework_root")
    p.add_argument("framework_version")
    p.add_argument("--carrier-installation", default="unknown")
    p.add_argument("--history-owned", action="append", default=[])
    p.add_argument("--workspace-owned", action="append", default=[])
    p = sub.add_parser("validate")
    p.add_argument("archive")
    p = sub.add_parser("hold-session")
    p.add_argument("session")
    p = sub.add_parser("update")
    for name in ("archive", "archive_sha", "journal", "owner", "destination", "issuer",
                 "experiment", "project", "job_root"):
        p.add_argument(name)
    p = sub.add_parser("import")
    p.add_argument("archive")
    p.add_argument("destination")
    p.add_argument("--worker-file", default="")
    p.add_argument("--logical-destination", default="")
    args = parser.parse_args(argv)
    try:
        if args.command == "export":
            emit(export_session(Path(args.session), Path(args.archive), Path(args.framework_root), args.framework_version, args.carrier_installation, args.history_owned, args.workspace_owned))
        elif args.command == "update":
            emit(update_session(Path(args.archive), args.archive_sha, Path(args.journal), int(args.owner), Path(args.destination),
                                args.issuer, args.experiment, args.project, Path(args.job_root)))
        elif args.command == "hold-session":
            import fcntl
            with lifecycle_lock(Path(args.session)) as fd:
                print("OK", flush=True)
                for command in iter(lambda: sys.stdin.buffer.read(1), b""):
                    if command == b"E":
                        try:
                            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                        except BlockingIOError:
                            # flock conversion may relinquish the prior shared lease.
                            fcntl.flock(fd, fcntl.LOCK_SH)
                            print("BUSY", flush=True)
                        else:
                            print("OK", flush=True)
                    elif command == b"S":
                        fcntl.flock(fd, fcntl.LOCK_SH)
                        print("OK", flush=True)
                    else:
                        break
        elif args.command == "validate":
            manifest, _ = validate_archive(Path(args.archive))
            pkg = manifest.get("package", {})
            result = {
                "format_version": pkg.get("format_version", ""),
                "source_framework_version": pkg.get("source_framework_version", ""),
                "session_name": pkg.get("session_name", ""),
                "carrier_installation": pkg.get("carrier_installation", "unknown"),
                "export_timestamp": pkg.get("export_timestamp", ""),
                "file_count": pkg.get("file_count", ""),
                "dependency_count": pkg.get("dependency_count", ""),
                "external_dependency_count": pkg.get("external_dependency_count", ""),
                "update_lineage": str(int("return_base" in manifest)),
            }
            for sec, rec in manifest.items():
                m = re.fullmatch(r"dependency\.(\d+)", sec)
                if m:
                    result[f"dependency.{m.group(1)}"] = rec.get("module_id", "") + "|" + rec.get("version", "")
                m = re.fullmatch(r"external_dependency\.(\d+)", sec)
                if m:
                    result[f"external_dependency.{m.group(1)}"] = rec.get("path", "") + "|" + rec.get("kind", "")
            emit(result)
        elif args.command == "import":
            emit(import_session(Path(args.archive), Path(args.destination), args.worker_file, Path(args.logical_destination) if args.logical_destination else None))
        return 0
    except LineageError as exc:
        print(f"Portable Session lineage: {exc}", file=sys.stderr)
        return 3
    except Exception as exc:
        print(f"Portable Session error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
