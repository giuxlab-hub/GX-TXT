#!/usr/bin/env python3
"""Portable Dataset/Graph resource transport; no archive content is executed."""
# SPDX-License-Identifier: GPL-3.0-or-later
from __future__ import annotations

import argparse
import base64
import configparser
import ctypes
import errno
import hashlib
import io
import json
import mimetypes
import os
import re
import shutil
import stat
import sys
import tempfile
import unicodedata
import zipfile
from pathlib import Path, PurePosixPath, PureWindowsPath

from session_portable_v1 import safe_rel_text, sha256_file, utc_timestamp, zip_entry_is_symlink
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "services" / "annotations"))
from plot_annotation_bridge import validate_document as validate_annotations
import portable_document_assets_v1 as document_assets

MANIFEST = "gxtxt-resource-package.json"
SCHEMA = "GXTXT_PORTABLE_RESOURCE_v1"
GROUP_SCHEMA = "GXTXT_PORTABLE_RESOURCE_v2"
NAMESPACE_SCHEMA = "GXTXT_PORTABLE_RESOURCE_v3"
NAMESPACE_DESCRIPTOR = "namespace/descriptor.json"
NAMESPACE_METADATA = "_gxtxt.framework.dataset_namespace"
NAMESPACE_LOCAL_REPLACEMENT = "_gxtxt.framework.namespace_replacement_v1"
NAMESPACE_LOCAL_GENERATION = "namespace_replacement_generation"
NAMESPACE_GROUP_PROVENANCE = ("producer_module", "producer_api", "origin")
MAX_ENTRIES = 10000
MAX_UNCOMPRESSED = 4 * 1024**3
MAX_ENTRY = 2 * 1024**3
MAX_RATIO = 200
MAX_MANIFEST = 2 * 1024**2
ID = re.compile(r"^[A-Za-z0-9_.-]+$")
VARIABLE_ID = re.compile(r"^[A-Za-z][A-Za-z0-9_.-]*$")


def valid_id(value: object) -> bool:
    return isinstance(value, str) and value not in {".", ".."} and bool(ID.fullmatch(value))


def read_json_member(zf: zipfile.ZipFile, name: str, limit: int = 8 * 1024 * 1024,
                     *, strict: bool = False) -> object:
    if zf.getinfo(name).file_size > limit:
        raise ValueError(f"JSON resource exceeds size limit: {name}")
    return json.loads(zf.read(name).decode("utf-8"), object_pairs_hook=unique_json_object if strict else None)


def unique_json_object(pairs: list[tuple[str, object]]) -> dict:
    result = dict(pairs)
    if len(result) != len(pairs):
        raise ValueError("Duplicate JSON field in namespace package")
    return result


def ini_sections(path: Path) -> dict[str, dict[str, str]]:
    if not path.is_file():
        return {}
    parsed = configparser.RawConfigParser(interpolation=None, strict=False)
    parsed.optionxform = str
    parsed.read(path, encoding="utf-8")
    return {s: dict(parsed.items(s)) for s in parsed.sections()}


def within(session: Path, relative: str) -> Path:
    safe_rel_text(PurePosixPath(relative))
    root = session.resolve()
    candidate = root
    for part in PurePosixPath(relative).parts:
        candidate = candidate / part
        if candidate.is_symlink():
            raise ValueError(f"symlink resource is not portable: {relative}")
    target = candidate.resolve()
    if root not in target.parents:
        raise ValueError(f"resource path leaves Session: {relative}")
    return target


def json_bytes(value: object) -> bytes:
    return (json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")) + "\n").encode("utf-8")


def portable_presentation(payload: bytes, normalize: bool = False) -> bytes:
    parsed = configparser.RawConfigParser(interpolation=None, strict=False)
    parsed.optionxform = str
    parsed.read_string(payload.decode("utf-8"))
    if normalize:
        if not parsed.has_section("runtime"):
            parsed.add_section("runtime")
        parsed.set("runtime", "session", "private_session")
        parsed.set("runtime", "output_dir", ".")
    if parsed.get("runtime", "session", fallback="") != "private_session" or parsed.get("runtime", "output_dir", fallback="") != ".":
        raise ValueError("Graph scientific presentation has a nonportable runtime path")
    for section in parsed.sections():
        for key, value in list(parsed.items(section)):
            if re.fullmatch(r"GXTXT_(?:PLOT_.*_FILE|UNIT_REGISTRY_FILE)", key):
                if not normalize:
                    raise ValueError("Graph scientific presentation has a host file override")
                parsed.remove_option(section, key)
    variant = parsed.get("plot_variant", "variant_id", fallback="")
    if variant and not valid_id(variant):
        raise ValueError("Graph scientific presentation has an invalid Variant ID")
    output = io.StringIO()
    parsed.write(output, space_around_delimiters=False)
    return output.getvalue().encode("utf-8")


def publish_new_archive(staged: Path, destination: Path) -> None:
    """Publish a complete ZIP atomically without replacing another export."""
    if os.name == "nt":
        os.rename(staged, destination)
        return
    if sys.platform.startswith("linux"):
        # RENAME_NOREPLACE also works on filesystems without hard links.
        rename = getattr(ctypes.CDLL(None, use_errno=True), "renameat2", None)
        if rename is not None:
            rename.argtypes = (ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint)
            rename.restype = ctypes.c_int
            at_fdcwd, rename_noreplace = -100, 1
            if rename(at_fdcwd, os.fsencode(staged), at_fdcwd, os.fsencode(destination), rename_noreplace) == 0:
                return
            error = ctypes.get_errno()
            if error not in (errno.ENOSYS, errno.EOPNOTSUPP, errno.EINVAL):
                raise OSError(error, os.strerror(error), destination)
    os.link(staged, destination)


class Builder:
    def __init__(self, resource_type: str, version: str, session: Path, identity: dict, asset_plan=None):
        self.resource_type = resource_type
        self.version = version
        self.session = session
        self.identity = identity
        self.content: dict[str, bytes | Path] = {}
        self.roles: dict[str, str] = {}
        self.dependencies: list[dict] = []
        self.external_dependencies: list[dict] = []
        self.warnings: list[str] = []
        self.asset_plan = document_assets.load_plan(asset_plan)

    def add(self, path: str, role: str, payload: bytes | Path) -> None:
        safe_rel_text(PurePosixPath(path))
        if path == MANIFEST or path in self.content:
            raise ValueError(f"duplicate package entry: {path}")
        if isinstance(payload, Path) and (not payload.is_file() or payload.is_symlink()):
            raise ValueError(f"resource file is unavailable or symlinked: {payload}")
        self.content[path] = payload
        self.roles[path] = role

    def dataset(self, dataset_id: str, prefix: str = "dataset", original_group: str = "",
                registry: dict | None = None) -> dict:
        if not valid_id(dataset_id):
            raise ValueError("invalid Dataset ID")
        if registry is None:
            registry = ini_sections(self.session / "metadata" / "datasets.ini").get(f"dataset.{dataset_id}")
        if not registry:
            raise ValueError(f"Dataset is not registered: {dataset_id}")
        relative = registry.get("path", "")
        if not relative:
            raise ValueError("Dataset has no Canonical payload path")
        payload_override = None
        raw_source_name = ""
        if registry.get('source_storage_policy') == 'reference' and registry.get('external_source_root'):
            from gxtxt_scientific_io import open_scoped, signature
            fd = open_scoped(registry['external_source_root'], registry['external_source_relative'])
            try:
                before = os.fstat(fd)
                if not stat.S_ISREG(before.st_mode) or before.st_nlink != 1 or before.st_size > 64 * 1024**2:
                    raise ValueError('Reference portable snapshot requires an ordinary source of at most 64 MiB')
                parts = []
                while chunk := os.read(fd, 1024 * 1024): parts.append(chunk)
                payload_override = b''.join(parts)
                if signature(os.fstat(fd)) != signature(before):
                    raise ValueError('External reference changed during portable snapshot')
            finally: os.close(fd)
            source = Path(registry['external_source_relative'])
            actual = hashlib.sha256(payload_override).hexdigest()
        else:
            source = within(self.session, relative)
            if not source.is_file():
                raise ValueError("Canonical Dataset payload is missing")
            actual = sha256_file(source)
        expected = registry.get("canonical_sha256") or registry.get("sha256")
        if expected and expected.lower() != actual:
            raise ValueError("Canonical Dataset SHA-256 mismatch")
        portable = {k: v for k, v in registry.items() if k not in
                    {"path", "source_raw", "storage_locator", "materialized_path", "external_source_root", "external_source_relative"}}
        # A detached Dataset is published with new paths. Its source Session's
        # lock receipt and file ownership cannot authorize the destination.
        if portable.pop("dataset_user_lock", None) is not None:
            portable.pop("immutable", None)
        if payload_override is not None:
            portable["source_storage_policy"] = "copy"
            portable["reference_snapshot_sha256"] = actual
        elif registry.get("source_raw"):
            raw_value = registry["source_raw"]
            raw_path = PurePosixPath(raw_value)
            session_path = PurePosixPath(self.session.resolve())
            if raw_path.is_absolute() and raw_path.is_relative_to(session_path):
                raw_path = raw_path.relative_to(session_path)
            windows_path = PureWindowsPath(raw_value)
            # Canonical payloads can travel independently of their external acquisition sources.
            if (self.resource_type == "dataset_namespace"
                    and not raw_path.is_absolute() and not windows_path.is_absolute()):
                raw = within(self.session, raw_path.as_posix())
                if not raw.is_file() or raw.stat().st_size > MAX_ENTRY or sha256_file(raw) != registry.get("source_sha256"):
                    raise ValueError(f"RAW Dataset source is missing, oversized or changed: {dataset_id}")
                raw_source_name = "source" + raw.suffix
                self.add(f"{prefix}/raw/{raw_source_name}", "dataset_raw_source", raw)
            elif self.resource_type == "dataset_namespace":
                portable["portable_raw_source_basename"] = windows_path.name
                # The verified canonical payload is already embedded; its original
                # RAW file is provenance, not a reference storage dependency.
                portable.pop("source_storage_policy", None)
            else:
                self.external_dependencies.append({"kind": "acquisition_raw", "dataset_id": dataset_id,
                                                   "name": windows_path.name, "embedded": False})
        namespace = self.resource_type == "dataset_namespace"
        if namespace:
            portable = {key: value for key, value in portable.items()
                        if not re.fullmatch(r"var[0-9]+_source_raw", key)}
            portable.pop(NAMESPACE_LOCAL_GENERATION, None)
        portable["id"] = dataset_id
        if original_group:
            if not valid_id(original_group):
                raise ValueError("invalid original Dataset Group identity")
            portable["original_group_id"] = original_group
            portable["original_group_state"] = "DETACHED"
            self.warnings.append("Individual member only; original Dataset Group is not reconstructed")
        portable["canonical_sha256"] = actual
        portable["sha256"] = actual
        variables = []
        count = int(registry.get("var_count", "0"))
        if count < 0 or count > 100000:
            raise ValueError("invalid Variable count")
        for index in range(1, count + 1):
            marker = f"var{index}_"
            variable = {key[len(marker):]: val for key, val in registry.items() if key.startswith(marker)
                        and key != marker + "source_raw"}
            if not variable.get("variable_id"):
                raise ValueError("Dataset Variable schema has a missing stable ID")
            variables.append(variable)
        # Historical producers can retain canonical column names in these
        # references after stable Variable IDs have been assigned. Normalize
        # only the portable projection; the source registry and payload remain
        # untouched and the incoming stable-ID validator stays authoritative.
        known = {variable["variable_id"] for variable in variables}
        aliases: dict[str, set[str]] = {}
        for variable in variables:
            if variable.get("canonical"):
                aliases.setdefault(variable["canonical"], set()).add(variable["variable_id"])
        normalized_references = 0
        for index, variable in enumerate(variables, 1):
            for field in ("coordinate_variable_ids", "component_ids"):
                resolved = []
                changed = False
                for value in re.split("[;,]", variable.get(field, "")):
                    reference = value.strip()
                    if not reference:
                        continue
                    if reference not in known:
                        matches = aliases.get(reference, set())
                        if len(matches) != 1:
                            raise ValueError(f"Dataset {dataset_id} {field} has an unknown or ambiguous Variable reference: {reference}")
                        reference = next(iter(matches))
                        normalized_references += 1
                        changed = True
                    resolved.append(reference)
                if changed:
                    variable[field] = ";".join(resolved)
                    portable[f"var{index}_{field}"] = variable[field]
        if normalized_references:
            self.warnings.append(f"Dataset {dataset_id}: normalized {normalized_references} legacy coordinate/component references to existing stable Variable IDs in the portable copy; source unchanged")
        suffix = source.suffix or ".dat"
        self.add(f"{prefix}/payload/canonical{suffix}", "canonical_payload", source if payload_override is None else payload_override)
        self.add(f"{prefix}/registry.json", "dataset_registry", json_bytes(portable))
        self.add(f"{prefix}/schema.json", "variable_schema_v3", json_bytes(variables))
        metadata_rel = registry.get("structured_metadata_file") or f"metadata/datasets/{dataset_id}.ini"
        metadata_file = within(self.session, metadata_rel)
        if metadata_file.is_file():
            sections = ini_sections(metadata_file)
            if sections.get("dataset_metadata", {}).get("dataset_id") != dataset_id:
                raise ValueError("Dataset metadata identity mismatch")
            metadata = dict(sections.get("metadata", {}))
            # This revision-bound producer authorization belongs only to the
            # source Dataset/Session; it is not portable provenance or data.
            metadata.pop("_gxtxt.framework.file_edit_grant", None)
            if namespace:
                # Recovery paths and binding generations belong to the source
                # Session. Its scientific origin metadata remains portable.
                metadata.pop(NAMESPACE_LOCAL_REPLACEMENT, None)
            self.add(f"{prefix}/metadata.json", "dataset_metadata", json_bytes(metadata))
            document_assets.export(self, dataset_id, prefix, metadata, self.asset_plan)
        note_rel = f"notes/datasets/{dataset_id}.md"
        note = within(self.session, note_rel)
        if note.is_file():
            self.add(f"{prefix}/notes.md", "dataset_notes", note)
        snapshot_rel = registry.get("schema_source_snapshot", "")
        if snapshot_rel:
            snapshot = within(self.session, snapshot_rel)
            if not snapshot.is_file():
                raise ValueError("Dataset schema-source snapshot is missing")
            expected = registry.get("schema_source_snapshot_sha256", "")
            if expected and sha256_file(snapshot) != expected:
                raise ValueError("Dataset schema-source snapshot SHA-256 mismatch")
            self.add(f"{prefix}/schema_source/{snapshot.name}", "schema_source_snapshot", snapshot)
        return {"dataset_id": dataset_id, "contract": registry.get("contract", ""),
                "format": registry.get("format", ""), "storage_provider": registry.get("storage_provider", ""),
                "producer_module": registry.get("producer_module", registry.get("source_module", "")),
                "producer_version": registry.get("producer_version", ""), "canonical_sha256": actual,
                **({"raw_source": raw_source_name} if namespace else {})}

    def finish(self, archive: Path) -> dict:
        archive = archive.parent.resolve() / archive.name
        if archive.exists() or archive.is_symlink():
            raise ValueError("archive already exists")
        namespace = self.resource_type == "dataset_namespace"
        store_large_members = self.resource_type in {"dataset_namespace", "dataset"}
        if namespace and len(self.content) >= MAX_ENTRIES:
            raise ValueError("namespace archive entry count exceeds limit")
        files = []
        total = 0
        for path, payload in sorted(self.content.items()):
            size = len(payload) if isinstance(payload, bytes) else payload.stat().st_size
            total += size
            if namespace and (size > MAX_ENTRY or total > MAX_UNCOMPRESSED):
                raise ValueError("namespace archive exceeds size limit")
            if isinstance(payload, bytes):
                digest = hashlib.sha256(payload).hexdigest()
            else:
                digest = sha256_file(payload)
            files.append({"path": path, "role": self.roles[path], "size": size,
                          "sha256": digest, "media_type": mimetypes.guess_type(path)[0] or "application/octet-stream"})
        group = self.resource_type == "dataset_group"
        schema, schema_version = (NAMESPACE_SCHEMA, 3) if namespace else (GROUP_SCHEMA, 2) if group else (SCHEMA, 1)
        manifest = {"schema": schema, "schema_version": schema_version, "resource_type": self.resource_type,
                    "source_gxtxt_version": self.version, "created_at": utc_timestamp(),
                    "source_session_name": self.session.name, "resource_identity": self.identity,
                    "files": files, "dependencies": self.dependencies, "integrity_algorithm": "sha256",
                    "external_dependencies": self.external_dependencies,
                    "warnings": self.warnings, "unknown_fields": "ignore additive fields"}
        archive.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix=".gxtxt-resource-", dir=archive.parent) as temporary:
            tmp = Path(temporary) / "package.zip"
            with zipfile.ZipFile(tmp, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6,
                                 allowZip64=True) as zf:
                zf.writestr(MANIFEST, json_bytes(manifest))
                for entry in files:
                    path = entry["path"]
                    payload = self.content[path]
                    # Large highly compressible scientific data must still
                    # satisfy the same intake ratio as an external archive.
                    compression = zipfile.ZIP_STORED if store_large_members and entry["size"] > 1024 * 1024 else None
                    if isinstance(payload, bytes):
                        zf.writestr(path, payload, compress_type=compression)
                    else:
                        zf.write(payload, path, compress_type=compression)
            inspect(tmp)
            checksum = sha256_file(tmp)
            try:
                publish_new_archive(tmp, archive)
            except FileExistsError:
                raise ValueError("archive already exists") from None
        return {"archive": str(archive), "sha256": checksum, "file_count": len(files),
                "resource_type": self.resource_type}


def read_state_tsv(path: Path) -> dict:
    state: dict[str, object] = {"axis": {}, "series": []}
    series: dict[int, dict] = {}
    for raw in path.read_text(encoding="utf-8").splitlines():
        cells = raw.split("\t")
        if len(cells) != 2:
            raise ValueError("invalid graph state transport row")
        key, encoded = cells
        value = base64.b64decode(encoded, validate=True).decode("utf-8")
        if key.startswith("axis."):
            state["axis"][key[5:]] = value
        elif key.startswith("series."):
            _, number, field = key.split(".", 2)
            series.setdefault(int(number), {})[field] = value
        else:
            state[key] = value
    state["series"] = [series[i] for i in sorted(series)]
    return state


def group_plan(path: Path) -> dict:
    """Decode CORE's bounded scalar plan; never evaluate transport content."""
    if path.stat().st_size > 1024 * 1024:
        raise ValueError("Dataset Group plan exceeds limit")
    return group_from_fields(read_scalar_plan(path, 1024 * 1024))


def read_scalar_plan(path: Path, limit: int) -> dict:
    if path.stat().st_size > limit:
        raise ValueError("Portable Resource plan exceeds limit")
    fields = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        key, encoded = line.split("\t", 1)
        if key in fields:
            raise ValueError("Duplicate Portable Resource plan field")
        fields[key] = base64.b64decode(encoded, validate=True).decode("utf-8")
    return fields


def group_from_fields(fields: dict, *, namespace: bool = False) -> dict:
    group = {key: fields[key] for key in ("group_id", "display_name", "group_contract", "primary_dataset_id", "namespace")}
    group["revision"] = int(fields["revision"])
    if "created_at" in fields:
        group["created_at"] = int(fields["created_at"])
    if namespace:
        group.update({key: fields[key] for key in NAMESPACE_GROUP_PROVENANCE if key in fields})
    # Details stay an inert Tcl dictionary string. No interpreter/eval is used
    # by the portable validator; host validates its bounded dictionary shape.
    history_count = int(fields.get("history_count", "0"))
    if not 0 <= history_count <= 128:
        raise ValueError("Dataset Group history exceeds limit")
    group["history"] = [dict(action=fields[f"history.{i}.action"],
                             at=int(fields[f"history.{i}.at"]),
                             revision=int(fields[f"history.{i}.revision"]),
                             details=fields[f"history.{i}.details"])
                        for i in range(1, history_count + 1)]
    count = int(fields["member_count"])
    if not 1 <= count <= 1000:
        raise ValueError("Dataset Group requires 1..1000 members")
    group["members"] = []
    for index in range(1, count + 1):
        member = {key: fields[f"member.{index}.{key}"] for key in ("dataset_id", "role", "contract", "canonical_sha256", "source_module", "source_sha256", "source_name")}
        required = fields[f"member.{index}.required"]
        if required not in {"0", "1"}:
            raise ValueError("Dataset Group required flag must be boolean")
        member["required"] = required == "1"
        group["members"].append(member)
    return group


def validate_group_tree(zf: zipfile.ZipFile, manifest: dict) -> dict:
    group = read_json_member(zf, "group/descriptor.json", 1024 * 1024)
    def registry(dataset_id):
        return validate_dataset_tree(zf, manifest, f"datasets/{dataset_id}", dataset_id)["registry"]
    dataset_ids = validate_group_descriptor(group, registry)
    identity = manifest.get("resource_identity", {})
    if identity.get("group_id") != group["group_id"] or identity.get("group_contract") != group["group_contract"]:
        raise ValueError("Dataset Group manifest identity/contract mismatch")
    prefixes = tuple(f"datasets/{dataset_id}/" for dataset_id in dataset_ids)
    for entry in manifest["files"]:
        if entry["path"] == "group/descriptor.json" and entry["role"] == "dataset_group_descriptor":
            continue
        if not entry["path"].startswith(prefixes):
            raise ValueError("Undeclared Dataset Group resource")
    return group


def validate_group_descriptor(group: object, registry_for) -> set[str]:
    if not isinstance(group, dict) or not valid_id(group.get("group_id")):
        raise ValueError("Invalid Dataset Group identity")
    if type(group.get("revision")) is not int or group["revision"] < 1:
        raise ValueError("Invalid Dataset Group revision")
    if "created_at" in group and (type(group["created_at"]) is not int or group["created_at"] < 0):
        raise ValueError("Invalid Dataset Group creation time")
    history = group.get("history", [])
    if not isinstance(history, list) or len(history) > 128:
        raise ValueError("Invalid Dataset Group history")
    for event in history:
        if not isinstance(event, dict) or set(event) != {"action", "at", "revision", "details"}:
            raise ValueError("Invalid Dataset Group history event")
        if not isinstance(event["action"], str) or not re.fullmatch(r"[a-z][a-z0-9_.-]{0,63}", event["action"]):
            raise ValueError("Invalid Dataset Group history action")
        if any(type(event[k]) is not int or event[k] < 0 for k in ("at", "revision")) or not isinstance(event["details"], str) or len(event["details"]) > 16384 or "\x00" in event["details"]:
            raise ValueError("Invalid Dataset Group history details/counters")
    for key in ("display_name", "group_contract", "namespace", "primary_dataset_id"):
        if not isinstance(group.get(key), str) or len(group[key]) > 512 or "\x00" in group[key]:
            raise ValueError("Invalid Dataset Group declaration")
    members = group.get("members")
    if not isinstance(members, list) or not 1 <= len(members) <= 1000:
        raise ValueError("Invalid Dataset Group membership")
    seen = set()
    for member in members:
        if not isinstance(member, dict) or not valid_id(member.get("dataset_id")):
            raise ValueError("Invalid Dataset Group member")
        dataset_id = member["dataset_id"]
        if dataset_id in seen or type(member.get("required")) is not bool:
            raise ValueError("Duplicate or invalid Dataset Group member")
        if not isinstance(member.get("role"), str) or not VARIABLE_ID.fullmatch(member["role"]):
            raise ValueError("Invalid Dataset Group role")
        for key in ("contract", "canonical_sha256", "source_module", "source_sha256", "source_name"):
            if not isinstance(member.get(key), str) or len(member[key]) > 1024:
                raise ValueError("Invalid Dataset Group member provenance")
        registry = registry_for(dataset_id)
        if registry.get("canonical_sha256") != member["canonical_sha256"] or registry.get("contract", registry.get("kind", "")) != member["contract"]:
            raise ValueError("Dataset Group member fingerprint/contract mismatch")
        if registry.get("source_module", "") != member["source_module"] or registry.get("source_sha256", "") != member["source_sha256"]:
            raise ValueError("Dataset Group source identity mismatch")
        seen.add(dataset_id)
    if group["primary_dataset_id"] not in seen:
        raise ValueError("Dataset Group primary is not a member")
    return seen


def emit_group(path: Path) -> None:
    group = json.loads(path.read_text(encoding="utf-8"))
    fields = {key: str(group[key]) for key in ("group_id", "display_name", "group_contract", "primary_dataset_id", "namespace", "revision")}
    fields["member_count"] = str(len(group["members"]))
    if "created_at" in group:
        fields["created_at"] = str(group["created_at"])
    for key in NAMESPACE_GROUP_PROVENANCE:
        if isinstance(group.get(key), str):
            fields[key] = group[key]
    fields["history_count"] = str(len(group.get("history", [])))
    for index, event in enumerate(group.get("history", []), 1):
        for key, value in event.items():
            fields[f"history.{index}.{key}"] = str(value)
    for index, member in enumerate(group["members"], 1):
        for key, value in member.items():
            fields[f"member.{index}.{key}"] = str(int(value)) if isinstance(value, bool) else str(value)
    for key, value in fields.items():
        print(f"{key}\t{base64.b64encode(value.encode('utf-8')).decode('ascii')}")


def namespace_value(value: object) -> str:
    """Project legacy metadata using the same component rules as CORE."""
    if not isinstance(value, str) or len(value.strip()) > 512:
        raise ValueError("Invalid Dataset namespace")
    parts = [part for raw in value.split("/") if (part := raw.strip())]
    if not 1 <= len(parts) <= 32:
        raise ValueError("Dataset namespace requires 1..32 components")
    for part in parts:
        if not (part[0].isalpha() or part[0].isdecimal() or part[0] in "_-"):
            raise ValueError("Invalid Dataset namespace component")
        if any(not (char.isalpha() or char.isdecimal() or char in "_.-") for char in part[1:]):
            raise ValueError("Invalid Dataset namespace component")
    if parts[0] == "current":
        parts[0] = "base"
    return "/".join(parts)


def namespace_names(value: object, *, nonempty: bool) -> set[str]:
    if not isinstance(value, list) or len(value) > MAX_ENTRIES or (nonempty and not value):
        raise ValueError("Invalid Dataset namespace count")
    names = set()
    for name in value:
        if namespace_value(name) != name or name.split("/")[0] == "pending" or name in names:
            raise ValueError("Noncanonical, reserved or duplicate Dataset namespace")
        names.add(name)
    return names


def validate_namespace_descriptor(descriptor: object) -> tuple[dict, dict]:
    if not isinstance(descriptor, dict) or set(descriptor) != {"roots", "namespaces", "datasets", "groups", "external_datasets"}:
        raise ValueError("Invalid Dataset namespace descriptor")
    roots = namespace_names(descriptor["roots"], nonempty=True)
    namespaces = namespace_names(descriptor["namespaces"], nonempty=True)
    if not roots <= namespaces:
        raise ValueError("Selected Dataset namespace roots must be present")
    for namespace in namespaces:
        parent = namespace.rpartition("/")[0]
        if namespace in roots:
            while parent:
                if parent in roots:
                    raise ValueError("Selected Dataset namespace roots overlap")
                parent = parent.rpartition("/")[0]
        elif parent not in namespaces:
            raise ValueError("Undeclared Dataset namespace parent")

    identities = {}
    for collection, identity in (("datasets", "dataset_id"), ("groups", "group_id")):
        required = {identity, "namespace"}
        if collection == "datasets":
            required.add("raw_source")
        entries = descriptor[collection]
        if not isinstance(entries, list) or len(entries) > MAX_ENTRIES:
            raise ValueError(f"Invalid Dataset namespace {collection} count")
        index = {}
        for entry in entries:
            if not isinstance(entry, dict) or set(entry) != required or not valid_id(entry[identity]):
                raise ValueError(f"Invalid Dataset namespace {identity} record")
            if collection == "datasets":
                raw = entry["raw_source"]
                if not isinstance(raw, str) or (raw and not re.fullmatch(r"source(?:\.[^/]+)?", raw)):
                    raise ValueError("Invalid planned Dataset RAW source")
            location = entry["namespace"]
            if not isinstance(location, str) or location not in namespaces or entry[identity] in index:
                raise ValueError(f"Duplicate or unplanned Dataset namespace {identity} placement")
            index[entry[identity]] = location
        identities[collection] = index
    external = descriptor["external_datasets"]
    if not isinstance(external, list) or len(external) > MAX_ENTRIES:
        raise ValueError("Invalid external Dataset dependency count")
    external_ids = set()
    for record in external:
        if not isinstance(record, dict) or set(record) != {"dataset_id", "canonical_sha256"} or not valid_id(record["dataset_id"]):
            raise ValueError("Invalid external Dataset dependency record")
        dataset_id = record["dataset_id"]
        if dataset_id in external_ids or dataset_id in identities["datasets"]:
            raise ValueError("Duplicate or embedded external Dataset dependency")
        external_ids.add(dataset_id)
        digest = record["canonical_sha256"]
        if not isinstance(digest, str) or (digest and not re.fullmatch(r"[0-9a-f]{64}", digest)):
            raise ValueError("Invalid external Dataset fingerprint")
    return identities["datasets"], identities["groups"]


def dataset_dependencies(registry: dict) -> set[str]:
    return {item for item in registry.get("source_dataset_ids", "").split(";") if item}


def declared_external_datasets(source_registry: dict, embedded: set[str]) -> list[dict]:
    referenced = set()
    for dataset_id in embedded:
        referenced.update(dataset_dependencies(source_registry[f"dataset.{dataset_id}"]))
    result = []
    for dataset_id in sorted(referenced - embedded):
        record = source_registry.get(f"dataset.{dataset_id}", {})
        digest = (record.get("canonical_sha256") or record.get("sha256") or "").lower()
        if digest and not re.fullmatch(r"[0-9a-f]{64}", digest):
            raise ValueError("Invalid registered external Dataset fingerprint")
        result.append({"dataset_id": dataset_id, "canonical_sha256": digest})
    return result


def planned_count(fields: dict, key: str, minimum: int = 0) -> int:
    raw = fields.get(key, "")
    if not re.fullmatch(r"[0-9]{1,5}", raw) or not minimum <= int(raw) <= MAX_ENTRIES:
        raise ValueError(f"Invalid Dataset namespace plan count: {key}")
    return int(raw)


def export_namespace(session: Path, plan: Path, archive: Path, version: str, asset_plan) -> dict:
    fields = read_scalar_plan(plan, 16 * 1024**2)
    groups = {}
    for key, value in fields.items():
        if key.startswith("group."):
            _, ordinal, field = key.split(".", 2)
            groups.setdefault(ordinal, {})[field] = value
    count = planned_count(fields, "group_count")
    if set(groups) != {str(index) for index in range(1, count + 1)}:
        raise ValueError("Dataset namespace Group plan count mismatch")
    groups = [group_from_fields(groups[str(index)], namespace=True) for index in range(1, count + 1)]
    descriptor = {
        "roots": [fields[f"root.{i}"] for i in range(1, planned_count(fields, "root_count", 1) + 1)],
        "namespaces": [fields[f"namespace.{i}"] for i in range(1, planned_count(fields, "namespace_count", 1) + 1)],
        "datasets": [dict(dataset_id=fields[f"dataset.{i}.dataset_id"],
                          namespace=fields[f"dataset.{i}.namespace"], raw_source="")
                     for i in range(1, planned_count(fields, "dataset_count") + 1)],
        "groups": [{key: group[key] for key in ("group_id", "namespace")} for group in groups],
        "external_datasets": [],
    }
    datasets, _ = validate_namespace_descriptor(descriptor)
    builder = Builder("dataset_namespace", version, session, {"roots": descriptor["roots"]}, asset_plan)
    registry = ini_sections(within(session, "metadata/datasets.ini")) if datasets else {}
    for item in descriptor["datasets"]:
        dataset_id = item["dataset_id"]
        if f"dataset.{dataset_id}" not in registry:
            raise ValueError(f"Dataset is not registered: {dataset_id}")
        detail = builder.dataset(dataset_id, f"datasets/{dataset_id}", registry=registry[f"dataset.{dataset_id}"])
        item["raw_source"] = detail["raw_source"]
    descriptor["external_datasets"] = declared_external_datasets(registry, datasets.keys())
    validate_namespace_descriptor(descriptor)
    encoded = json_bytes(descriptor)
    if len(encoded) > MAX_MANIFEST:
        raise ValueError("Dataset namespace descriptor exceeds size limit")
    builder.add(NAMESPACE_DESCRIPTOR, "dataset_namespace_descriptor", encoded)
    for group in groups:
        builder.add(f"groups/{group['group_id']}/descriptor.json", "dataset_group_descriptor", json_bytes(group))
    return builder.finish(archive)


def namespace_zip_paths(zf: zipfile.ZipFile) -> None:
    files = set()
    directories = {}
    for info in zf.infolist():
        name = info.filename
        parts = name.split("/")
        if info.orig_filename != name or any(
            re.search(r'[\\:<>"|?*\x00-\x1f]', part) or part.endswith((" ", "."))
            or re.fullmatch(r"(?:CON|PRN|AUX|NUL|COM[1-9¹²³]|LPT[1-9¹²³])", part.split(".")[0], re.I)
            for part in parts
        ):
            raise ValueError(f"Unsafe portable namespace member path: {name}")
        mode = stat.S_IFMT(info.external_attr >> 16)
        if mode not in {0, stat.S_IFREG} or info.flag_bits & 1:
            raise ValueError("Encrypted or nonregular namespace member")
        if info.compress_type not in {zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED}:
            raise ValueError("Unsupported namespace member compression")
        path_key = unicodedata.normalize("NFC", name).casefold()
        if path_key in files or path_key in directories:
            raise ValueError(f"Colliding portable namespace member path: {name}")
        files.add(path_key)
        for count in range(1, len(parts)):
            directory = "/".join(parts[:count])
            key = unicodedata.normalize("NFC", directory).casefold()
            if key in files or directories.setdefault(key, directory) != directory:
                raise ValueError(f"Colliding portable namespace member directory: {name}")


def validate_namespace_tree(zf: zipfile.ZipFile, manifest: dict) -> dict:
    descriptor = read_json_member(zf, NAMESPACE_DESCRIPTOR, MAX_MANIFEST, strict=True)
    datasets, groups = validate_namespace_descriptor(descriptor)
    if manifest.get("resource_identity") != {"roots": descriptor["roots"]}:
        raise ValueError("Dataset namespace manifest identity mismatch")
    if any(manifest.get(key) != [] for key in ("dependencies", "external_dependencies")):
        raise ValueError("Dataset namespace cannot import undeclared dependencies")
    dataset_entries = {key: [] for key in datasets}
    group_files = set()
    for entry in manifest["files"]:
        path, role = entry["path"], entry["role"]
        if path == NAMESPACE_DESCRIPTOR and role == "dataset_namespace_descriptor":
            continue
        category, _, tail = path.partition("/")
        entity_id, _, member = tail.partition("/")
        if category == "datasets" and entity_id in datasets and member:
            dataset_entries[entity_id].append(entry)
        elif category == "groups" and entity_id in groups and member == "descriptor.json" and role == "dataset_group_descriptor":
            group_files.add(entity_id)
        else:
            raise ValueError(f"Undeclared Dataset namespace member: {path}")
    if group_files != groups.keys():
        raise ValueError("Missing Dataset namespace Group descriptor")

    registries = {}
    referenced = set()
    for item in descriptor["datasets"]:
        dataset_id = item["dataset_id"]
        prefix = f"datasets/{dataset_id}"
        declaration = {"files": dataset_entries[dataset_id]}
        payload = validate_dataset_tree(zf, declaration, prefix, dataset_id, namespace=True)
        raw = [f"{prefix}/raw/{item['raw_source']}"] if item["raw_source"] else []
        if payload["roles"].get("dataset_raw_source", []) != raw:
            raise ValueError("Dataset RAW source differs from namespace descriptor")
        if namespace_value(payload["metadata"].get(NAMESPACE_METADATA, "base")) != datasets[dataset_id]:
            raise ValueError("Dataset metadata namespace differs from placement")
        registries[dataset_id] = payload["registry"]
        referenced.update(dataset_dependencies(payload["registry"]))
    if referenced - datasets.keys() != {item["dataset_id"] for item in descriptor["external_datasets"]}:
        raise ValueError("Dataset namespace external dependency declaration is incomplete")
    grouped_ids = set()
    for group_id, location in groups.items():
        group = read_json_member(zf, f"groups/{group_id}/descriptor.json", 1024 * 1024, strict=True)
        if not isinstance(group, dict) or group.get("group_id") != group_id or group.get("namespace") != location:
            raise ValueError("Dataset Group identity or namespace differs from placement")
        for key in NAMESPACE_GROUP_PROVENANCE:
            if key not in group:
                continue
            value = group[key]
            limit = 512 * 1024 if key == "origin" else 128
            if not isinstance(value, str) or len(value.encode("utf-8")) > limit or "\0" in value:
                raise ValueError("Invalid Dataset Group portable provenance")
            if key == "origin":
                document_assets.fields(value)
            elif not re.fullmatch(r"[A-Za-z0-9_.-]+", value):
                raise ValueError("Invalid Dataset Group producer provenance")

        def registry(dataset_id):
            if datasets.get(dataset_id) != location or dataset_id in grouped_ids:
                raise ValueError("Dataset Group member is missing, already grouped or outside its namespace")
            return registries[dataset_id]

        grouped_ids.update(validate_group_descriptor(group, registry))
    return descriptor


def emit_namespace(path: Path) -> None:
    if path.stat().st_size > MAX_MANIFEST:
        raise ValueError("Dataset namespace descriptor exceeds size limit")
    descriptor = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_json_object)
    validate_namespace_descriptor(descriptor)
    for key, singular in (("roots", "root"), ("namespaces", "namespace"), ("datasets", "dataset"),
                          ("groups", "group"), ("external_datasets", "external_dataset")):
        members = descriptor[key]
        emit_field(f"{singular}_count", str(len(members)))
        for index, member in enumerate(members, 1):
            prefix = f"{singular}.{index}"
            if isinstance(member, str):
                emit_field(prefix, member)
            else:
                for field, value in member.items():
                    emit_field(f"{prefix}.{field}", value)


def emit_field(key: str, value: str) -> None:
    print(f"{key}\t{base64.b64encode(value.encode('utf-8')).decode('ascii')}")


def export_graph(session: Path, artifact: Path, state_tsv: Path, note: str, metadata: str,
                 annotation: str, render_metadata: str, scientific: str, dependencies: str,
                 archive: Path, version: str, asset_plan=None) -> dict:
    session = session.resolve()
    artifact = artifact.resolve()
    if session not in artifact.parents or not artifact.is_file():
        raise ValueError("graph artifact is not a Session PNG")
    with artifact.open("rb") as fh:
        if fh.read(8) != b"\x89PNG\r\n\x1a\n":
            raise ValueError("graph artifact is not a PNG")
    state = read_state_tsv(state_tsv)
    identity = {k: state.get(k, "") for k in ("kind", "module_id", "graph_id", "variant_id", "clone_id")}
    builder = Builder("graph", version, session, identity, asset_plan)
    builder.add("graph/graph.png", "rendered_graph", artifact)
    builder.add("graph/graph-state.json", "graph_state", json_bytes(state))
    for source, name, role in ((note, "notes.md", "graph_notes"),
                               (metadata, "metadata.json", "graph_metadata"),
                               (annotation, "annotations.json", "graph_annotations"),
                               (render_metadata, "render-metadata.ini", "render_metadata")):
        if source:
            path = Path(source)
            if name == "metadata.json":
                data = ini_sections(path).get("metadata", {})
                builder.add("graph/metadata.json", role, json_bytes(data))
            else:
                builder.add("graph/" + name, role, path)
    if scientific:
        root = Path(scientific)
        native_source = (root / "native_v4_snapshot.tcldict").is_file()
        for source in sorted(root.rglob("*")):
            if source.is_symlink():
                raise ValueError("scientific snapshot contains a symlink")
            if source.is_dir():
                continue
            rel = source.relative_to(root).as_posix()
            # Both snapshot renderers write this producer receipt beside their
            # temporary preview. Rerendering recreates it from the frozen source.
            if rel == "graph.png.presentation.json":
                continue
            if rel in {"graph.png", "graph.svg", "graph.pdf"} or (native_source and rel in {".gxtxt_plotmeta/graph.ini", ".gxtxt_plotmeta/graph.xrange.ini"}):
                # Completed render outputs are regenerated from the scientific
                # source; the selected PNG is already the separate graph preview.
                # Native axis sidecars are likewise derived, not scientific source.
                continue
            payload = portable_presentation(source.read_bytes(), normalize=True) if rel == "presentation.ini" else source
            builder.add("graph/scientific/" + rel, "scientific_snapshot", payload)
        native = "graph/scientific/native_v4_snapshot.tcldict" in builder.content
        if not native and ("graph/scientific/snapshot.h5" not in builder.content or "graph/scientific/presentation.ini" not in builder.content):
            raise ValueError("scientific snapshot is incomplete")
    for dataset_id in [d for d in dependencies.split(";") if d]:
        prefix = "datasets/" + dataset_id
        detail = builder.dataset(dataset_id, prefix)
        builder.dependencies.append({"resource_type": "dataset", "dataset_id": dataset_id,
                                     "embedded": True, "prefix": prefix, "contract": detail["contract"]})
    builder.dependencies.sort(key=lambda x: x["dataset_id"])
    builder.warnings.append("Scientific snapshot is unavailable; rendered graph is preserved") if not scientific else None
    return builder.finish(archive)


def sha256_file_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def inspect(archive: Path) -> dict:
    if not archive.is_file():
        raise ValueError("resource archive does not exist")
    with zipfile.ZipFile(archive) as zf:
        return inspect_zip(zf)


def inspect_zip(zf: zipfile.ZipFile) -> dict:
    infos = zf.infolist()
    if len(infos) > MAX_ENTRIES or not infos:
        raise ValueError("archive entry count exceeds limit")
    names = set()
    total = 0
    for item in infos:
        name = safe_rel_text(PurePosixPath(item.filename))
        if name != item.filename:
            raise ValueError(f"noncanonical archive path: {item.filename}")
        if item.is_dir() or zip_entry_is_symlink(item):
            raise ValueError(f"directory/symlink archive entry is forbidden: {name}")
        if name in names:
            raise ValueError(f"duplicate archive entry: {name}")
        names.add(name)
        if item.file_size > MAX_ENTRY:
            raise ValueError("archive member exceeds size limit")
        total += item.file_size
        if total > MAX_UNCOMPRESSED:
            raise ValueError("archive exceeds uncompressed size limit")
        if item.file_size > 1024 * 1024 and item.file_size / max(1, item.compress_size) > MAX_RATIO:
            raise ValueError("archive compression ratio exceeds limit")
    if MANIFEST not in names or zf.getinfo(MANIFEST).file_size > MAX_MANIFEST:
        raise ValueError("resource transport manifest is missing or oversized")
    manifest = read_json_member(zf, MANIFEST, MAX_MANIFEST)
    if not isinstance(manifest, dict):
        raise ValueError("invalid resource package manifest")
    resource_type = manifest.get("resource_type")
    is_group = resource_type == "dataset_group"
    is_namespace = resource_type == "dataset_namespace"
    schema, version = (NAMESPACE_SCHEMA, 3) if is_namespace else (GROUP_SCHEMA, 2) if is_group else (SCHEMA, 1)
    if manifest.get("schema") != schema or manifest.get("schema_version") != version:
        raise ValueError("unsupported resource package schema")
    if is_namespace:
        manifest = read_json_member(zf, MANIFEST, MAX_MANIFEST, strict=True)
        if type(manifest["schema_version"]) is not int:
            raise ValueError("invalid namespace resource schema version")
        for key in ("source_gxtxt_version", "source_session_name"):
            value = manifest.get(key)
            if not isinstance(value, str) or not value or re.search(r"[\0\r\n]", value):
                raise ValueError(f"Invalid namespace manifest field: {key}")
        namespace_zip_paths(zf)
    elif resource_type not in {"dataset", "graph", "workspace", "dataset_group"}:
        raise ValueError("unknown resource package type")
    if manifest.get("integrity_algorithm") != "sha256":
        raise ValueError("unsupported integrity algorithm")
    declared = manifest.get("files")
    if not isinstance(declared, list) or len(declared) != len(infos) - 1:
        raise ValueError("package file declaration count mismatch")
    checked = set()
    for entry in declared:
        if not isinstance(entry, dict) or not isinstance(entry.get("path"), str):
            raise ValueError("invalid package file declaration")
        name = safe_rel_text(PurePosixPath(entry.get("path", "")))
        if name != entry.get("path"):
            raise ValueError("noncanonical package file declaration")
        if name == MANIFEST or name in checked or name not in names:
            raise ValueError(f"undeclared or duplicate package file: {name}")
        checked.add(name)
        item = zf.getinfo(name)
        if is_namespace and (type(entry.get("size")) is not int or not isinstance(entry.get("role"), str)):
            raise ValueError("invalid namespace member size or resource role")
        if entry.get("size") != item.file_size:
            raise ValueError(f"declared byte size mismatch: {name}")
        digest = hashlib.sha256()
        with zf.open(item) as reader:
            for chunk in iter(lambda: reader.read(1024 * 1024), b""):
                digest.update(chunk)
        if entry.get("sha256") != digest.hexdigest():
            raise ValueError(f"SHA-256 mismatch: {name}")
    if checked != names - {MANIFEST}:
        raise ValueError("archive contains undeclared files")
    if manifest["resource_type"] == "dataset":
        validate_dataset_tree(zf, manifest, "dataset", manifest.get("resource_identity", {}).get("dataset_id"))
    elif manifest["resource_type"] == "graph":
        validate_graph_tree(zf, manifest)
    elif is_group:
        validate_group_tree(zf, manifest)
    elif is_namespace:
        validate_namespace_tree(zf, manifest)
    else:
        identity = read_json_member(zf, "workspace/identity.json", MAX_MANIFEST)
        if identity != manifest.get("resource_identity"):
            raise ValueError("workspace identity mismatch")
        required = {"workspace_id", "name", "provider_id", "module_id", "schema", "schema_version"}
        if not required <= identity.keys() or not all(isinstance(identity[key], str) for key in required):
            raise ValueError("invalid workspace provider metadata")
        if zf.getinfo("workspace/payload.utf8").file_size > 64 * 1024**2:
            raise ValueError("workspace payload exceeds limit")
        zf.read("workspace/payload.utf8").decode("utf-8")
        for name in checked:
            if name in {"workspace/identity.json", "workspace/payload.utf8", "workspace/notes.md"}:
                continue
            if not re.fullmatch(r"workspace/blobs/[a-f0-9]{64}\.blob", name):
                raise ValueError("unexpected workspace resource")
            if sha256_file_bytes(zf.read(name)) != Path(name).stem:
                raise ValueError("workspace blob identity mismatch")
    return manifest


def validate_dataset_tree(zf: zipfile.ZipFile, manifest: dict, prefix: str, expected_id: str | None,
                          *, namespace: bool = False) -> dict:
    records = [f for f in manifest["files"] if f["path"].startswith(prefix + "/")]
    by_role: dict[str, list[str]] = {}
    for record in records:
        by_role.setdefault(record["role"], []).append(record["path"])
    roles = {"canonical_payload", "dataset_registry", "variable_schema_v3", "dataset_metadata",
             "dataset_notes", "schema_source_snapshot", "managed_document_assets", "managed_document_asset"}
    if namespace:
        roles.add("dataset_raw_source")
    if not by_role.keys() <= roles:
        raise ValueError("Dataset package has an unsupported role")
    for role in ("canonical_payload", "dataset_registry", "variable_schema_v3"):
        if len(by_role.get(role, [])) != 1:
            raise ValueError(f"Dataset package requires one {role}")
    for role in ("dataset_metadata", "dataset_notes", "schema_source_snapshot"):
        if len(by_role.get(role, [])) > 1:
            raise ValueError(f"Dataset package has duplicate {role}")
    if by_role["dataset_registry"] != [prefix + "/registry.json"] or by_role["variable_schema_v3"] != [prefix + "/schema.json"]:
        raise ValueError("Dataset package has nonstandard authority paths")
    if len(by_role["canonical_payload"]) != 1 or not by_role["canonical_payload"][0].startswith(prefix + "/payload/"):
        raise ValueError("Dataset has a nonstandard payload path")
    for role, basename in (("dataset_metadata", "metadata.json"), ("dataset_notes", "notes.md")):
        if by_role.get(role) and by_role[role] != [prefix + "/" + basename]:
            raise ValueError("Dataset has a nonstandard resource path")
    if by_role.get("schema_source_snapshot") and not by_role["schema_source_snapshot"][0].startswith(prefix + "/schema_source/"):
        raise ValueError("Dataset has a nonstandard schema-source path")
    registry = read_json_member(zf, by_role["dataset_registry"][0], strict=namespace)
    schema = read_json_member(zf, by_role["variable_schema_v3"][0], 32 * 1024 * 1024, strict=namespace)
    if not isinstance(registry, dict) or not isinstance(schema, list):
        raise ValueError("Dataset registry/schema has invalid JSON structure")
    dataset_id = registry.get("id")
    if not valid_id(dataset_id) or dataset_id != expected_id:
        raise ValueError("Dataset identity mismatch")
    if any(not isinstance(k, str) or not isinstance(v, str) for k, v in registry.items()):
        raise ValueError("Dataset registry contains a non-text field")
    if any(not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", k) for k in registry):
        raise ValueError("Dataset registry contains an invalid field name")
    if any("\n" in v or "\r" in v for v in registry.values()):
        raise ValueError("Dataset registry contains a multiline field")
    if any(key in registry for key in ("path", "source_raw", "storage_locator", "external_source_root", "external_source_relative")):
        raise ValueError("Dataset registry contains a host-local path")
    if "dataset_user_lock" in registry:
        raise ValueError("A detached Dataset package cannot carry a Session lock")
    count = int(registry.get("var_count", "-1"))
    if count < 0 or count > 100000 or len(schema) != count:
        raise ValueError("Variable schema count mismatch")
    seen_ids = set()
    for index, variable in enumerate(schema, 1):
        if not isinstance(variable, dict) or not all(isinstance(k, str) and isinstance(v, str) for k, v in variable.items()):
            raise ValueError("Variable schema entry is not a string dictionary")
        variable_id = variable.get("variable_id", "")
        if not isinstance(variable_id, str) or not VARIABLE_ID.fullmatch(variable_id) or variable_id in seen_ids:
            raise ValueError("Variable schema has a missing/duplicate stable ID")
        seen_ids.add(variable_id)
        for key, value in variable.items():
            if "\n" in value or "\r" in value or not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", key):
                raise ValueError("Variable schema has an invalid field")
            if registry.get(f"var{index}_{key}") != value:
                raise ValueError("Registry and Variable schema disagree")
    if namespace:
        if any("\0" in val for val in registry.values()):
            raise ValueError("Namespace Dataset registry contains NUL")
        for var in schema:
            for field in ("coordinate_variable_ids", "component_ids"):
                references = {value.strip() for value in re.split("[;,]", var.get(field, "")) if value.strip()}
                if not references <= seen_ids:
                    raise ValueError(f"Dataset schema has unknown stable Variable reference: {field}")
        for key in registry:
            if variable_field := re.fullmatch(r"var([1-9][0-9]*)_(.+)", key):
                index, field = variable_field.groups()
                if len(index) > 6 or int(index) > count or field not in schema[int(index) - 1]:
                    raise ValueError("Namespace Dataset registry has an undeclared Variable field")
            if key in {"materialized_path", NAMESPACE_LOCAL_GENERATION} or re.fullmatch(r"var[0-9]+_source_raw", key):
                raise ValueError("Namespace Dataset registry contains a host-local path or authority")
        if registry.get("source_storage_policy") == "reference":
            raise ValueError("Namespace Dataset has an unresolved external reference")
        raw = by_role.get("dataset_raw_source", [])
        if raw:
            if len(raw) != 1 or not re.fullmatch(re.escape(prefix) + r"/raw/source(?:\.[^/]+)?", raw[0]):
                raise ValueError("Invalid Dataset RAW source path")
            if registry.get("source_sha256") != next(entry["sha256"] for entry in records if entry["path"] == raw[0]):
                raise ValueError("Dataset RAW source SHA-256 mismatch")
        canonical = re.escape(prefix) + r"/payload/canonical\.[^/]+"
        if not re.fullmatch(canonical, by_role["canonical_payload"][0]):
            raise ValueError("Invalid Dataset canonical payload path")
        snapshots = by_role.get("schema_source_snapshot", [])
        if snapshots and not re.fullmatch(re.escape(prefix) + r"/schema_source/[^/]+", snapshots[0]):
            raise ValueError("Invalid Dataset schema-source path")
    payload_path = by_role["canonical_payload"][0]
    payload_sha = next(f["sha256"] for f in records if f["path"] == payload_path)
    if registry.get("canonical_sha256", registry.get("sha256", "")) != payload_sha:
        raise ValueError("Canonical Dataset SHA-256 mismatch")
    if namespace and any(registry.get(key) != payload_sha for key in ("canonical_sha256", "sha256")):
        raise ValueError("Incomplete or inconsistent namespace Dataset SHA-256")
    if registry.get("storage_provider") == "hdf5" or registry.get("format") in {"hdf5", "h5"}:
        datasets = validate_hdf5_member(zf, payload_path, check_soft_links=namespace)
        for index, variable in enumerate(schema, 1):
            locator = registry.get(f"var{index}_storage_locator", "")
            if variable.get("axis_kind") == "uniform" and not locator:
                continue
            if locator not in datasets:
                raise ValueError(f"HDF5 Variable locator is unavailable: {locator}")
            declared_shape = tuple(int(s) for s in variable.get("shape", "").split(";") if s)
            if declared_shape and declared_shape != datasets[locator]:
                raise ValueError(f"HDF5 Variable shape mismatch: {locator}")
    metadata = {}
    if by_role.get("dataset_metadata"):
        metadata = read_json_member(zf, by_role["dataset_metadata"][0], strict=namespace)
        if not isinstance(metadata, dict) or not all(isinstance(k, str) and isinstance(v, str) for k, v in metadata.items()):
            raise ValueError("Dataset metadata is not a string dictionary")
    if namespace:
        if {"_gxtxt.framework.file_edit_grant", NAMESPACE_LOCAL_REPLACEMENT} & metadata.keys():
            raise ValueError("Namespace Dataset contains source-private authorization")
        if any(re.search(r"[\0\t\r\n]", key) for key in metadata):
            raise ValueError("Invalid namespace Dataset metadata field name")
    document_assets.validate(zf, manifest, prefix, metadata)
    if by_role.get("dataset_notes"):
        if zf.getinfo(by_role["dataset_notes"][0]).file_size > 16 * 1024 * 1024:
            raise ValueError("Dataset note exceeds size limit")
        zf.read(by_role["dataset_notes"][0]).decode("utf-8")
    if by_role.get("schema_source_snapshot"):
        path = by_role["schema_source_snapshot"][0]
        snapshot_sha = next(f["sha256"] for f in records if f["path"] == path)
        if registry.get("schema_source_snapshot_sha256") != snapshot_sha:
            raise ValueError("schema-source snapshot SHA-256 mismatch")
    elif registry.get("schema_source_snapshot"):
        raise ValueError("schema-source snapshot is missing")
    return {"registry": registry, "schema": schema, "roles": by_role, "metadata": metadata}


def validate_hdf5_member(zf: zipfile.ZipFile, name: str, *, check_soft_links: bool = False) -> dict:
    """Inspect a staged HDF5 without reading data or following external links."""
    try:
        import h5py
    except ImportError as exc:
        raise ValueError("HDF5 resource validation requires h5py") from exc
    with tempfile.TemporaryDirectory(prefix="gxtxt-resource-hdf5-") as temp:
        path = Path(temp) / "payload.h5"
        with zf.open(name) as source, path.open("xb") as target:
            shutil.copyfileobj(source, target, 1024 * 1024)
        datasets = {}
        seen = set()
        with h5py.File(path, "r") as file:
            snapshot = name == "graph/scientific/snapshot.h5"
            if snapshot and set(file.keys()) != {"P"}:
                raise ValueError("Graph scientific snapshot must contain only prepared P data")
            if check_soft_links:
                # Discover external links before resolving an internal soft
                # link whose target could otherwise traverse one of them.
                pending = [file]
                hard_groups = set()
                while pending:
                    group = pending.pop()
                    address = h5py.h5o.get_info(group.id).addr
                    if address in hard_groups:
                        continue
                    hard_groups.add(address)
                    for key in group:
                        link = group.get(key, getlink=True)
                        if isinstance(link, h5py.ExternalLink):
                            raise ValueError(f"HDF5 external link is not portable: {name}")
                        if isinstance(link, h5py.HardLink):
                            item = group.get(key)
                            if isinstance(item, h5py.Group):
                                pending.append(item)
            def visit(group):
                address = h5py.h5o.get_info(group.id).addr
                if address in seen:
                    return
                seen.add(address)
                for key in group.keys():
                    link = group.get(key, getlink=True)
                    if isinstance(link, h5py.ExternalLink):
                        raise ValueError(f"HDF5 external link is not portable: {name}")
                    item = group.get(key)
                    if item is None:
                        raise ValueError(f"HDF5 dangling link is not portable: {name}")
                    if isinstance(item, h5py.Group):
                        visit(item)
                    elif isinstance(item, h5py.Dataset):
                        if snapshot and key == "type":
                            if item.size != 1 or item.dtype.kind not in {"S", "O", "U"}:
                                raise ValueError("Graph snapshot has invalid Octave data type metadata")
                            value = item[()]
                            if isinstance(value, bytes):
                                value = value.decode("ascii")
                            if not isinstance(value, str) or not re.fullmatch(r"scalar struct|struct|cell|sq_string|string|bool|scalar|matrix|complex scalar|complex matrix|(?:u?int(?:8|16|32|64)|float|double|bool) (?:scalar|matrix)|range", value):
                                raise ValueError("Graph snapshot contains an executable or unsupported Octave type")
                        if item.external:
                            raise ValueError(f"HDF5 external raw storage is not portable: {name}")
                        if item.is_virtual and any(source.file_name not in {".", b"."} for source in item.virtual_sources()):
                            raise ValueError(f"HDF5 external virtual source is not portable: {name}")
                        datasets[item.name] = item.shape
            visit(file)
        return datasets


def validate_native_graph_snapshot(zf: zipfile.ZipFile, paths: list[str], state: dict) -> None:
    """Parse inert Tcl lists and inspect complete canonical Dataset archives.

    Tcl's list parser performs no command, variable or expression evaluation.
    The interpreter has no Tk/display requirement. Snapshot content is never
    sourced and a nested Graph package cannot recurse into this validator.
    """
    import tkinter
    parser = tkinter.Tcl()

    def dictionary(value: str) -> dict:
        try:
            items = parser.splitlist(value)
        except tkinter.TclError as exc:
            raise ValueError("Native snapshot contains a malformed inert dictionary") from exc
        if len(items) % 2:
            raise ValueError("Native snapshot dictionary has an odd item count")
        result = dict(zip(items[::2], items[1::2]))
        if len(result) * 2 != len(items):
            raise ValueError("Native snapshot dictionary has duplicate fields")
        return result

    name = "graph/scientific/native_v4_snapshot.tcldict"
    if zf.getinfo(name).file_size > 16 * 1024**2:
        raise ValueError("Native snapshot manifest exceeds size limit")
    try:
        outer = parser.splitlist(zf.read(name).decode("utf-8"))
    except tkinter.TclError as exc:
        raise ValueError("Native snapshot contains a malformed inert list") from exc
    if len(outer) != 1:
        raise ValueError("Native snapshot requires one inert dictionary")
    snapshot = dictionary(outer[0])
    if snapshot.get("schema") != "GXTXT_NATIVE_PLOT_SNAPSHOT_v1" or snapshot.get("renderer_owner") != "PLOT_DATASET_API_v4":
        raise ValueError("Unsupported native scientific snapshot")
    if snapshot.get("graph_id") != state["graph_id"] or not valid_id(snapshot.get("graph_id")):
        raise ValueError("Native snapshot graph identity mismatch")
    spec = dictionary(snapshot.get("spec", ""))
    if spec.get("graph_id") != snapshot["graph_id"]:
        raise ValueError("Native snapshot specification identity mismatch")
    datasets = dictionary(snapshot.get("datasets", ""))
    dependencies = {}
    def require(dataset, variable):
        if not valid_id(dataset) or not VARIABLE_ID.fullmatch(variable):
            raise ValueError('Invalid native scientific Dataset/Variable dependency')
        dependencies.setdefault(dataset, set()).add(variable)
    if snapshot['graph_id'] == 'plot.dataset.xyz':
        series = [spec]
    else:
        series = [dictionary(item) for panel in parser.splitlist(spec.get('panels', ''))
                  for item in parser.splitlist(dictionary(panel).get('series', ''))]
    for item in series:
        dataset = item.get('dataset_id', '')
        for key, variable in item.items():
            if key.endswith('_variable_id') and variable: require(dataset, variable)
        for field in ('x_error', 'y_error', 'band', 'bar_bounds'):
            if item.get(field):
                for key, variable in dictionary(item[field]).items():
                    if (key.endswith('_variable_id') or key == 'variable_id') and variable: require(dataset, variable)
        if 'cell_field' in item:
            binding = dictionary(item['cell_field'])
            keys = {'schema','nodes_dataset_id','node_id_variable_id','x_variable_id','y_variable_id',
                    'cell_id_variable_id','node_variable_ids','scalar_variable_id'}
            if set(binding) != keys or binding['schema'] != 'GXTXT_CELL_FIELD_BINDING_v1':
                raise ValueError('Invalid native exact-cell binding schema')
            node_roles = parser.splitlist(binding['node_variable_ids'])
            if len(node_roles) != 3 or len(set(node_roles)) != 3:
                raise ValueError('Exact triangles require three distinct connectivity roles')
            for key in ('node_id_variable_id','x_variable_id','y_variable_id'):
                require(binding['nodes_dataset_id'], binding[key])
            for variable in [binding['cell_id_variable_id'],binding['scalar_variable_id'],*node_roles]:
                require(dataset, variable)
    if set(dependencies) != set(datasets):
        raise ValueError('Native snapshot Dataset set does not match its actual specification')
    expected = {name}
    total_nested = 0
    for dataset_id, raw in datasets.items():
        if not valid_id(dataset_id):
            raise ValueError("Native snapshot has an invalid Dataset identity")
        resource = dictionary(raw)
        relative = resource.get("archive", "")
        if relative != f"resources/{dataset_id}.zip":
            raise ValueError("Native snapshot has an unsafe Dataset archive path")
        member = "graph/scientific/" + relative
        expected.add(member)
        if member not in paths or not re.fullmatch(r"[0-9a-f]{64}", resource.get("sha256", "")):
            raise ValueError("Native snapshot Dataset declaration is incomplete")
        with tempfile.TemporaryDirectory(prefix="gxtxt-native-snapshot-") as temp:
            archive = Path(temp) / "dataset.zip"
            digest = hashlib.sha256()
            with zf.open(member) as source, archive.open("xb") as target:
                while chunk := source.read(1024 * 1024):
                    digest.update(chunk)
                    target.write(chunk)
            if digest.hexdigest() != resource["sha256"]:
                raise ValueError("Native snapshot canonical Dataset archive SHA-256 mismatch")
            with zipfile.ZipFile(archive) as nested:
                header = read_json_member(nested, MANIFEST, MAX_MANIFEST)
                if not isinstance(header, dict) or header.get("resource_type") != "dataset":
                    raise ValueError("Native snapshot permits canonical Dataset packages only")
                total_nested += sum(item.file_size for item in nested.infolist())
                if total_nested > MAX_UNCOMPRESSED:
                    raise ValueError("Native snapshot canonical content exceeds total size limit")
            info = inspect(archive)
            if info.get("resource_type") != "dataset" or info.get("resource_identity", {}).get("dataset_id") != dataset_id:
                raise ValueError("Native snapshot canonical Dataset identity mismatch")
            with zipfile.ZipFile(archive) as nested:
                schema = validate_dataset_tree(nested, info, 'dataset', dataset_id)['schema']
                available = {variable['variable_id'] for variable in schema}
                if not dependencies[dataset_id] <= available:
                    raise ValueError('Native snapshot is missing an actual scientific Variable dependency')

    if set(paths) != expected:
        raise ValueError("Native snapshot contains undeclared or unsupported files")


def validate_graph_tree(zf: zipfile.ZipFile, manifest: dict) -> None:
    roles: dict[str, list[str]] = {}
    for record in manifest["files"]:
        roles.setdefault(record["role"], []).append(record["path"])
    graph_roles = {"rendered_graph", "graph_state", "graph_notes", "graph_metadata", "graph_annotations", "render_metadata", "scientific_snapshot"}
    if any(role not in graph_roles | {"canonical_payload", "dataset_registry", "variable_schema_v3", "dataset_metadata", "dataset_notes", "schema_source_snapshot", "managed_document_assets", "managed_document_asset"} for role in roles):
        raise ValueError("Graph package has an unsupported role")
    for role, path in (("rendered_graph", "graph/graph.png"), ("graph_state", "graph/graph-state.json")):
        if roles.get(role) != [path]:
            raise ValueError(f"Graph package requires one {role}")
    with zf.open("graph/graph.png") as image:
        if image.read(8) != b"\x89PNG\r\n\x1a\n":
            raise ValueError("Graph package has an invalid PNG")
    state = read_json_member(zf, "graph/graph-state.json")
    if not isinstance(state, dict) or not isinstance(state.get("series"), list) or not isinstance(state.get("axis"), dict):
        raise ValueError("Graph state has invalid structure")
    for field in ("kind", "module_id", "graph_id", "variant_id", "clone_id", "source_module_version", "capture_mode", "use", "title"):
        if not isinstance(state.get(field), str) or "\n" in state[field] or "\r" in state[field]:
            raise ValueError(f"Graph state has an invalid {field}")
    if state["kind"] not in {"provider", "clone"} or state["capture_mode"] not in {"rendered", "scientific"} or state["use"] not in {"0", "1"}:
        raise ValueError("Graph state has invalid kind, capture mode or USE value")
    for field in ("module_id", "graph_id", "variant_id", "clone_id"):
        if state[field] and not valid_id(state[field]):
            raise ValueError(f"Graph state has an invalid identity: {field}")
    for field in ("kind", "module_id", "graph_id", "variant_id", "clone_id"):
        if state.get(field, "") != manifest.get("resource_identity", {}).get(field, ""):
            raise ValueError("Graph identity mismatch")
    for role in ("graph_notes", "graph_metadata", "graph_annotations", "render_metadata"):
        if len(roles.get(role, [])) > 1:
            raise ValueError(f"Graph has duplicate {role}")
    for role, basename in (("graph_notes", "notes.md"), ("graph_metadata", "metadata.json"),
                           ("graph_annotations", "annotations.json"), ("render_metadata", "render-metadata.ini")):
        if roles.get(role) and roles[role] != ["graph/" + basename]:
            raise ValueError(f"Graph has a nonstandard {role} path")
    if roles.get("graph_notes"):
        if zf.getinfo(roles["graph_notes"][0]).file_size > 16 * 1024 * 1024:
            raise ValueError("Graph note exceeds size limit")
        zf.read(roles["graph_notes"][0]).decode("utf-8")
    if roles.get("graph_metadata"):
        value = read_json_member(zf, roles["graph_metadata"][0])
        if not isinstance(value, dict) or not all(isinstance(k, str) and isinstance(v, str) for k, v in value.items()):
            raise ValueError("Graph metadata is invalid")
    if roles.get("graph_annotations"):
        validate_annotations(read_json_member(zf, roles["graph_annotations"][0]))
    scientific_paths = roles.get("scientific_snapshot", [])
    if any(not name.startswith("graph/scientific/") for name in scientific_paths):
        raise ValueError("Graph scientific snapshot has a nonstandard path")
    native = "graph/scientific/native_v4_snapshot.tcldict" in scientific_paths
    if native:
        validate_native_graph_snapshot(zf, scientific_paths, state)
        metadata = read_json_member(zf, "graph/metadata.json") if roles.get("graph_metadata") else {}
        if metadata.get("renderer_owner") != "PLOT_DATASET_API_v4" or metadata.get("renderer_owner_api_version") != "1":
            raise ValueError("Native scientific snapshot requires matching Graph renderer ownership")
    for name in ([] if native else scientific_paths):
        relative = name[len("graph/scientific/"):]
        if relative not in {"snapshot.h5", "presentation.ini"} and not re.fullmatch(r"(?:\.gxtxt_plotmeta|private_session/metadata/plot\.dataset/plotspec_v2)/[A-Za-z0-9_.-]+\.ini", relative):
            raise ValueError("Graph snapshot contains an undeclared executable or unsupported resource")
    if scientific_paths and not native and ("graph/scientific/snapshot.h5" not in scientific_paths or
                             "graph/scientific/presentation.ini" not in scientific_paths):
        raise ValueError("Graph scientific snapshot is incomplete")
    for name in scientific_paths:
        if name.lower().endswith((".h5", ".hdf5")):
            validate_hdf5_member(zf, name)
    if "graph/scientific/presentation.ini" in scientific_paths:
        if zf.getinfo("graph/scientific/presentation.ini").file_size > MAX_MANIFEST:
            raise ValueError("Graph presentation INI exceeds size limit")
        portable_presentation(zf.read("graph/scientific/presentation.ini"))
    dependencies = manifest.get("dependencies", [])
    if not isinstance(dependencies, list):
        raise ValueError("Graph dependencies must be a list")
    seen_dependencies = set()
    for dep in dependencies:
        if not isinstance(dep, dict) or dep.get("resource_type") != "dataset" or not dep.get("embedded"):
            raise ValueError("Graph dependency declaration is invalid")
        dataset_id = dep.get("dataset_id", "")
        if not valid_id(dataset_id) or dataset_id in seen_dependencies or dep.get("prefix") != "datasets/" + dataset_id:
            raise ValueError("Graph Dataset dependency path is invalid")
        seen_dependencies.add(dataset_id)
        validate_dataset_tree(zf, manifest, dep["prefix"], dataset_id)
    for record in manifest["files"]:
        path, role = record["path"], record["role"]
        if path.startswith("graph/"):
            if role not in graph_roles:
                raise ValueError("Graph path has a Dataset role")
        elif not any(path.startswith("datasets/" + dataset_id + "/") for dataset_id in seen_dependencies):
            raise ValueError("Graph package has an undeclared Dataset dependency")


def extract(archive: Path, staging: Path) -> dict:
    with zipfile.ZipFile(archive) as zf:
        manifest = inspect_zip(zf)
        if staging.exists():
            raise ValueError("private staging path already exists")
        staging.mkdir(mode=0o700, parents=True)
        try:
            with (staging / MANIFEST).open("xb") as target:
                target.write(zf.read(MANIFEST))
            for entry in manifest["files"]:
                name = entry["path"]
                target = staging / Path(name)
                target.parent.mkdir(parents=True, exist_ok=True)
                with zf.open(name) as source, target.open("xb") as dest:
                    shutil.copyfileobj(source, dest, 1024 * 1024)
                if target.stat().st_size != entry["size"] or sha256_file(target) != entry["sha256"]:
                    raise ValueError(f"staged resource integrity mismatch: {name}")
            return manifest
        except Exception:
            shutil.rmtree(staging)
            raise


def emit_fields(path: Path) -> None:
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise ValueError("field document must be a JSON object")
    for key, value in sorted(data.items()):
        if not isinstance(value, str):
            raise ValueError("field document contains a non-string value")
        encoded = base64.b64encode(value.encode("utf-8")).decode("ascii")
        print(f"{key}\t{encoded}")


def emit_schema(path: Path) -> None:
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, list):
        raise ValueError("schema document must be a JSON array")
    for index, variable in enumerate(data, 1):
        if not isinstance(variable, dict):
            raise ValueError("schema entry must be a JSON object")
        for key, value in sorted(variable.items()):
            if not isinstance(value, str):
                raise ValueError("schema value must be text")
            encoded = base64.b64encode(value.encode("utf-8")).decode("ascii")
            print(f"{index}\t{key}\t{encoded}")


def emit_dependencies(path: Path) -> None:
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data.get("dependencies"), list):
        raise ValueError("missing dependency list")
    for dep in data["dependencies"]:
        if dep.get("resource_type") == "dataset" and dep.get("embedded"):
            print(dep["dataset_id"])


def emit_graph_state(path: Path) -> None:
    data = json.loads(path.read_text(encoding="utf-8"))
    for key, value in sorted(data.items()):
        if isinstance(value, str):
            print(f"{key}\t{base64.b64encode(value.encode('utf-8')).decode('ascii')}")


def result_lines(values: dict) -> None:
    for key, value in values.items():
        if isinstance(value, (str, int)):
            print(f"{key}={value}")


def main() -> None:
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="op", required=True)
    ds = sub.add_parser("export-dataset")
    for field in ("session", "dataset_id", "archive", "version"):
        ds.add_argument(field)
    ds.add_argument("--original-group", default="")
    ds.add_argument("--document-assets-plan")
    group = sub.add_parser("export-group")
    for field in ("session", "plan", "archive", "version"):
        group.add_argument(field)
    group.add_argument("--document-assets-plan")
    namespace = sub.add_parser("export-namespace")
    for field in ("session", "plan", "archive", "version"):
        namespace.add_argument(field)
    namespace.add_argument("--document-assets-plan")
    graph = sub.add_parser("export-graph")
    for field in ("session", "artifact", "state_tsv", "note", "metadata", "annotation",
                  "render_metadata", "scientific", "dependencies", "archive", "version"):
        graph.add_argument(field)
    graph.add_argument("--document-assets-plan")
    workspace = sub.add_parser("export-workspace")
    for field in ("session", "plan", "archive", "version"):
        workspace.add_argument(field)
    valid = sub.add_parser("inspect")
    valid.add_argument("archive")
    stage = sub.add_parser("extract")
    stage.add_argument("archive")
    stage.add_argument("staging")
    fields = sub.add_parser("emit-fields")
    fields.add_argument("path")
    schema = sub.add_parser("emit-schema")
    schema.add_argument("path")
    deps = sub.add_parser("emit-dependencies")
    deps.add_argument("path")
    state = sub.add_parser("emit-graph-state")
    state.add_argument("path")
    group_fields = sub.add_parser("emit-group")
    group_fields.add_argument("path")
    namespace_fields = sub.add_parser("emit-namespace")
    namespace_fields.add_argument("path")
    args = parser.parse_args()
    if args.op == "export-dataset":
        session = Path(args.session).resolve()
        builder = Builder("dataset", args.version, session, {"dataset_id": args.dataset_id}, args.document_assets_plan)
        builder.identity.update(builder.dataset(args.dataset_id, original_group=args.original_group))
        result_lines(builder.finish(Path(args.archive)))
    elif args.op == "export-group":
        group = group_plan(Path(args.plan))
        builder = Builder("dataset_group", args.version, Path(args.session).resolve(), {"group_id": group["group_id"], "group_contract": group["group_contract"]}, args.document_assets_plan)
        for member in group["members"]:
            builder.dataset(member["dataset_id"], f"datasets/{member['dataset_id']}")
        builder.add("group/descriptor.json", "dataset_group_descriptor", json_bytes(group))
        result_lines(builder.finish(Path(args.archive)))
    elif args.op == "export-namespace":
        result_lines(export_namespace(Path(args.session).resolve(), Path(args.plan),
                                      Path(args.archive).absolute(), args.version, args.document_assets_plan))
    elif args.op == "export-graph":
        result_lines(export_graph(Path(args.session), Path(args.artifact), Path(args.state_tsv),
                                  args.note, args.metadata, args.annotation, args.render_metadata,
                                  args.scientific, args.dependencies, Path(args.archive), args.version, args.document_assets_plan))
    elif args.op == "export-workspace":
        session = Path(args.session).resolve()
        fields, blobs = {}, []
        for line in Path(args.plan).read_text(encoding="utf-8").splitlines():
            key, value = line.split("\t", 1)
            if key == "blob":
                sha, encoded_owner = value.split("\t", 1)
                resource_owner = base64.b64decode(encoded_owner, validate=True).decode("ascii")
                if not re.fullmatch(r"[a-f0-9]{64}", sha) or not re.fullmatch(r"idoc_[0-9]{4,}", resource_owner):
                    raise ValueError("invalid workspace blob identity")
                blobs.append((sha, resource_owner))
            else:
                fields[key] = base64.b64decode(value, validate=True).decode("utf-8")
        payload = fields.pop("payload")
        owner = fields["workspace_id"]
        if not re.fullmatch(r"idoc_[0-9]{4,}", owner):
            raise ValueError("invalid workspace owner")
        builder = Builder("workspace", args.version, session, fields)
        builder.add("workspace/identity.json", "workspace_identity", json_bytes(fields))
        builder.add("workspace/payload.utf8", "workspace_payload", payload.encode("utf-8"))
        for sha, resource_owner in blobs:
            builder.add(f"workspace/blobs/{sha}.blob", "owned_resource",
                        within(session, f"metadata/interactive_document_resources/{resource_owner}/{sha}.blob"))
        note = within(session, f"notes/workspaces/{owner}.md")
        if note.is_file():
            builder.add("workspace/notes.md", "workspace_note", note)
        result_lines(builder.finish(Path(args.archive)))
    elif args.op == "inspect":
        with zipfile.ZipFile(args.archive) as zf:
            manifest = inspect_zip(zf)
            if manifest["resource_type"] == "dataset_namespace":
                descriptor = read_json_member(zf, NAMESPACE_DESCRIPTOR, MAX_MANIFEST, strict=True)
        identity = manifest["resource_identity"]
        dependencies = manifest.get("dependencies", [])
        group_info = {}
        # The completed native validator has already proved that these paths
        # exactly match the snapshot's Dataset identities and nested archives.
        # They remain Clone-owned resources, distinct from outer dependencies
        # that import adopts into the destination Session's Dataset registry.
        native_snapshot = manifest["resource_type"] == "graph" and any(
            entry["path"] == "graph/scientific/native_v4_snapshot.tcldict"
            for entry in manifest["files"])
        native_prefix = "graph/scientific/resources/"
        native_dataset_ids = sorted(
            entry["path"][len(native_prefix):-4] for entry in manifest["files"]
            if native_snapshot and entry["role"] == "scientific_snapshot"
            and entry["path"].startswith(native_prefix) and entry["path"].endswith(".zip"))
        if manifest["resource_type"] == "dataset":
            with zipfile.ZipFile(args.archive) as zf:
                registry = validate_dataset_tree(zf, manifest, "dataset", identity.get("dataset_id"))["registry"]
            contract = registry.get("contract", "")
            provider = registry.get("storage_provider", "")
            capture_mode = ""
            variable_ids = ";".join(registry.get(f"var{i}_variable_id", "") for i in range(1, int(registry.get("var_count", "0")) + 1))
        elif manifest["resource_type"] == "dataset_group":
            contract = identity["group_contract"]
            provider, capture_mode, variable_ids = "", "dataset_group", ""
            with zipfile.ZipFile(args.archive) as zf:
                group = read_json_member(zf, "group/descriptor.json", 1024 * 1024)
            group_info = {"group_member_ids": ";".join(m["dataset_id"] for m in group["members"]),
                          "group_member_count": len(group["members"]), "group_revision": group["revision"],
                          "group_namespace": group["namespace"]}
        elif manifest["resource_type"] == "dataset_namespace":
            contract, provider, capture_mode, variable_ids = "", "", "dataset_namespace", ""
            roots = descriptor["roots"]
            group_info = {"root_count": len(roots), "root_namespace": roots[0] if len(roots) == 1 else "",
                          "namespace_count": len(descriptor["namespaces"]),
                          "dataset_count": len(descriptor["datasets"]), "group_count": len(descriptor["groups"]),
                          "external_dataset_count": len(descriptor["external_datasets"])}
        elif manifest["resource_type"] == "workspace":
            contract = identity["schema"]
            provider = identity["provider_id"]
            capture_mode = "workspace"
            variable_ids = ""
        else:
            contract = "graph"
            provider = identity.get("module_id", "")
            with zipfile.ZipFile(args.archive) as zf:
                capture_mode = read_json_member(zf, "graph/graph-state.json").get("capture_mode", "rendered")
            variable_ids = ""
        role_hashes = {entry["role"]: entry["sha256"] for entry in manifest["files"]
                       if entry["path"].startswith("dataset/" if manifest["resource_type"] == "dataset" else "graph/")}
        result_lines({"resource_type": manifest["resource_type"],
                      "source_gxtxt_version": manifest["source_gxtxt_version"],
                      "source_session_name": manifest.get("source_session_name", ""),
                      "file_count": len(manifest["files"]), "total_bytes": sum(x["size"] for x in manifest["files"]),
                      "resource_identity": json.dumps(identity, ensure_ascii=False),
                      "dataset_id": identity.get("dataset_id", ""), "module_id": identity.get("module_id", ""),
                      "group_id": identity.get("group_id", ""),
                      **group_info,
                      "graph_id": identity.get("graph_id", ""), "variant_id": identity.get("variant_id", ""),
                      "clone_id": identity.get("clone_id", ""), "contract": contract, "provider": provider,
                      "capture_mode": capture_mode,
                      "dependency_ids": ";".join(x["dataset_id"] for x in dependencies),
                      "dependency_count": len(dependencies),
                      "native_snapshot_dataset_ids": ";".join(native_dataset_ids),
                      "native_snapshot_dataset_count": len(native_dataset_ids),
                      "variable_ids": variable_ids, "archive_sha256": sha256_file(Path(args.archive)),
                      **{role + "_sha256": digest for role, digest in role_hashes.items()},
                      "integrity": "verified"})
    elif args.op == "extract":
        manifest = extract(Path(args.archive), Path(args.staging))
        result_lines({"staging": args.staging, "resource_type": manifest["resource_type"],
                      "file_count": len(manifest["files"]), "integrity": "verified"})
    elif args.op == "emit-fields":
        emit_fields(Path(args.path))
    elif args.op == "emit-schema":
        emit_schema(Path(args.path))
    elif args.op == "emit-dependencies":
        emit_dependencies(Path(args.path))
    elif args.op == "emit-graph-state":
        emit_graph_state(Path(args.path))
    elif args.op == "emit-group":
        emit_group(Path(args.path))
    elif args.op == "emit-namespace":
        emit_namespace(Path(args.path))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, TypeError, OSError, RecursionError, zipfile.BadZipFile) as exc:
        print(f"Portable Resource error: {exc}", file=sys.stderr)
        sys.exit(1)
