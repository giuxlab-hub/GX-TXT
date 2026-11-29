#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Prepare a separate, local P012 installation with pinned Debian dependencies."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shlex
import shutil
import subprocess
import sys
import tempfile

PROVIDER = "function.scalar_real_ast_v1"
MODEL = Path("plugins/models") / PROVIDER
ARTIFACTS = Path("core/mathematics/runtime")
PYTHON = Path("/usr/bin/python3.13")
SYSTEM_PACKAGES = Path("/usr/lib/python3/dist-packages")
NATIVE = Path("core/native3d/lib/libgx3de.so")
# The two versioned ELF names changed in Debian maintenance updates.
ELF_NAMES = {"libexpat.so.1.12.3": "libexpat.so.1", "libheif.so.1.19.8": "libheif.so.1"}
REQUIRED_PACKAGES = (
    "python3-arrow", "python3-fqdn", "python3-isoduration", "python3-json-pointer",
    "python3-jsonschema", "python3-jsonschema-specifications", "python3-referencing",
    "python3-regex", "python3-rfc3339-validator", "python3-rfc3987",
    "python3-rpds-py", "python3-webcolors",
)
P012 = {
    MODEL / "backend.json": "1a8fe9391b1a59683cd388a7558d473234ee9721bed938983755fcb1cd831151",
    MODEL / "profile.json": "a4e0e0d75a187d66b93d3bc53fb26e96b11ebeb628d1368b4b1b6fe39f656cfa",
    MODEL / "provider.json": "b5d381e4c757f7096e54d284a2bd058e68734c9b1c56bc4e6cd5627d37c91e13",
    ARTIFACTS / "catalog.json": "b1cc56584250e743dc0718a0405f4d8c5c7ca39450a8f0b8b2520d3ca2c76b10",
    ARTIFACTS / "runtime.json": "ed50a507e311a65a2b0bbe51ada56e016bafb42b8187bb601ec729b6ff5e36d8",
}


def file_record(path):
    if not path.is_file() or path.resolve(strict=True) != path:
        raise ValueError(f"Expected an ordinary canonical file: {path}")
    before = path.stat()
    with path.open("rb") as stream:
        sha256 = hashlib.file_digest(stream, "sha256").hexdigest()
    after = path.stat()
    identity = lambda s: (s.st_dev, s.st_ino, s.st_size, s.st_mtime_ns, s.st_ctime_ns)
    if identity(before) != identity(after):
        raise ValueError(f"File changed while it was being read: {path}")
    return {"path": str(path), "size": after.st_size, "sha256": sha256}


def read_json(root, relative):
    return json.loads((root / relative).read_bytes())


def write_json(root, relative, value):
    path = root / relative
    data = (json.dumps(value, ensure_ascii=False, separators=(",", ":")) + "\n").encode()
    path.write_bytes(data)
    return hashlib.sha256(data).hexdigest()


def check_source(root):
    if platform.freedesktop_os_release().get("ID") != "debian" or (
        platform.freedesktop_os_release().get("VERSION_ID") != "13"
        or platform.machine() != "x86_64"
        or sys.version_info[:2] != (3, 13)
    ):
        raise ValueError("Use Debian 13 amd64 and /usr/bin/python3 to run this installer.")
    version = (root / "VERSION.txt").read_text().strip()
    patch = (root / "PATCH_LEVEL.txt").read_text().strip()
    if (version, patch) != ("0.9.8.10-dev-112", "012"):
        raise ValueError("This package requires GX-TXT DEV112 P012.")
    for relative, expected in P012.items():
        if file_record(root / relative)["sha256"] != expected:
            raise ValueError(f"Input differs from the supported P012 release: {relative}")


def installed_file(name, dependencies):
    path = Path(name)
    if path.is_file():
        return path.resolve(strict=True)
    if path.is_relative_to(SYSTEM_PACKAGES):
        return (dependencies / path.relative_to(SYSTEM_PACKAGES)).resolve(strict=True)
    if path.parent == Path("/usr/lib/x86_64-linux-gnu") and path.name in ELF_NAMES:
        return path.with_name(ELF_NAMES[path.name]).resolve(strict=True)
    raise FileNotFoundError(path)


def build_local_profiles(root, dependencies):
    check_source(root)
    backend_path = MODEL / "backend.json"
    backend = read_json(root, backend_path)
    for entry in backend["framework_files"]:
        local = file_record(root / entry["path"])
        if (local["sha256"], local["size"]) != (entry["sha256"], entry["size"]):
            raise ValueError(f"Framework dependency differs from P012: {entry['path']}")
    relocated = [item for item in backend["runtime_files"] if item["path"].endswith("/framework/" + str(NATIVE))]
    if len(relocated) != 1 or not any(item["path"] == str(NATIVE) for item in backend["framework_files"]):
        raise ValueError("P012 native library entries differ from the expected layout.")
    runtime = {}
    for item in backend["runtime_files"]:
        if item in relocated:
            continue
        record = file_record(installed_file(item["path"], dependencies))
        runtime[record["path"]] = record
    backend["runtime_files"] = sorted(runtime.values(), key=lambda item: item["path"])
    backend["environment"] = dict(LD_PRELOAD=None, LD_LIBRARY_PATH=None, PYTHONPATH=None)
    backend_sha = write_json(root, backend_path, backend)

    profile_path = MODEL / "profile.json"
    profile = read_json(root, profile_path)
    profile["backend_manifest"]["sha256"] = backend_sha
    profile_sha = write_json(root, profile_path, profile)

    provider_path = MODEL / "provider.json"
    provider = read_json(root, provider_path)
    dependency, = [item for item in provider["pinned_dependencies"]
                   if item["reference"]["id"] == "MATHEMATICAL_MODEL_PROVIDER_API_v1"]
    dependency["reference"]["content_sha256"] = backend_sha
    write_json(root, provider_path, provider)

    catalog_path = ARTIFACTS / "catalog.json"
    catalog = read_json(root, catalog_path)
    entry, = [item for item in catalog["function_profiles"] if item["provider_id"] == PROVIDER]
    entry["sha256"] = profile_sha
    write_json(root, catalog_path, catalog)

    runtime_path = ARTIFACTS / "runtime.json"
    worker = read_json(root, runtime_path)
    worker["executable_sha256"] = file_record(PYTHON)["sha256"]
    for entry in worker["files"]:
        entry.update(file_record(installed_file(entry["path"], dependencies)), symlink=False)
    write_json(root, runtime_path, worker)


def private_dependencies(destination):
    deps = destination / "debian"
    deps.mkdir()
    with tempfile.TemporaryDirectory(prefix="gxtxt-debian-") as spool:
        subprocess.run(["apt-get", "download", *REQUIRED_PACKAGES], cwd=spool, check=True)
        for archive in sorted(Path(spool).glob("*.deb")):
            subprocess.run(["dpkg-deb", "-x", str(archive), str(deps)], check=True)
    return deps / SYSTEM_PACKAGES.relative_to("/")


def create_venv(destination, dependencies):
    venv = destination / "venv"
    subprocess.run([str(PYTHON), "-m", "venv", "--without-pip", "--system-site-packages", str(venv)], check=True)
    site_packages = venv / "lib/python3.13/site-packages"
    (site_packages / "gxtxt-p012-dependencies.pth").write_text(str(dependencies) + "\n")
    subprocess.run([str(venv / "bin/python3"), "-IB", "-c", "import jsonschema, numpy"], check=True)


def write_launcher(destination):
    launcher = destination / "avvia-gxtxt-algebra"
    path = shlex.quote(str(destination))
    launcher.write_text(f"""#!/bin/sh
set -eu
root={path}
unset LD_LIBRARY_PATH LD_PRELOAD PYTHONPATH PYTHONHOME PYTHONUSERBASE
export PATH="$root/venv/bin:/usr/bin:/bin"
export PYTHONNOUSERSITE=1
export XDG_CONFIG_HOME="$root/state/config"
export XDG_CACHE_HOME="$root/state/cache"
export XDG_DATA_HOME="$root/state/data"
export XDG_STATE_HOME="$root/state/state"
export GXTXT_INSTALLATION_ROOT="$root/state/installation"
export GXTXT_JOB_ROOT="$root/state/jobs"
export GXTXT_RESOURCE_ROOT="$root/state/resources"
export GXTXT_RESOURCE_STORAGE="$root/state/resource-storage"
exec /usr/bin/wish "$root/framework/gxtxt_pipeline.tcl" "$@"
""")
    launcher.chmod(0o755)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="unmodified GX-TXT DEV112 P012 directory")
    parser.add_argument("destination", type=Path, help="new directory for the patched copy")
    args = parser.parse_args()
    source = args.source.resolve(strict=True)
    destination = args.destination.resolve()
    if destination.is_relative_to(source) or any(c in str(destination) for c in "\r\n:"):
        parser.error("Choose a new directory outside the source tree, without colons or line breaks.")
    check_source(source)
    os.umask(0o077)
    destination.mkdir()
    try:
        subprocess.run(["cp", "-a", "--reflink=auto", "--", str(source), str(destination / "framework")], check=True)
        dependencies = private_dependencies(destination)
        create_venv(destination, dependencies)
        build_local_profiles(destination / "framework", dependencies)
        write_launcher(destination)
    except BaseException:
        shutil.rmtree(destination)
        raise
    print(f"Launch GX-TXT with {destination / 'avvia-gxtxt-algebra'}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f"Installation failed: {error}")
