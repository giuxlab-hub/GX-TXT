"""Node-owned storage profiles and publication of declared scientific outputs."""
# SPDX-License-Identifier: GPL-3.0-only
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import stat


def directory(path):
    if not isinstance(path, str) or not path or any(ord(char) < 32 for char in path):
        raise ValueError("A storage profile path must be an absolute directory")
    folder = Path(path)
    if not folder.is_absolute() or folder == Path("/") or ".." in folder.parts:
        raise ValueError("A storage profile path must be a dedicated absolute directory")
    if folder.resolve(strict=True) != folder or not folder.is_dir():
        raise ValueError("Storage profile directory must exist and have no symlink aliases")
    if not os.access(folder, os.R_OK | os.W_OK | os.X_OK):
        raise ValueError("Compute Node cannot write to its storage profile directory")
    return folder


def profiles(config):
    definitions = config.get("profiles", {})
    if not isinstance(definitions, dict):
        raise ValueError("Compute Node profiles must map IDs to storage definitions")
    names = set()
    for profile_id, definition in definitions.items():
        if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*", profile_id):
            raise ValueError("Invalid compute profile ID")
        if not isinstance(definition, dict) or set(definition) != {"name", "scratch", "results"}:
            raise ValueError("A compute profile requires a name, scratch and results")
        name = definition["name"]
        if not isinstance(name, str) or not name.strip() or any(ord(char) < 32 for char in name):
            raise ValueError("Invalid compute profile name")
        if name.casefold() in names:
            raise ValueError("Compute profile names must be distinct")
        names.add(name.casefold())
        scratch = directory(definition["scratch"])
        results = directory(definition["results"])
        if scratch.is_relative_to(results) or results.is_relative_to(scratch):
            raise ValueError("Scratch and results must use separate directory trees")
    return definitions


def resolve(definitions, selector):
    if selector in definitions:
        return selector
    for profile_id, definition in definitions.items():
        if definition["name"].casefold() == selector.casefold():
            return profile_id
    raise ValueError("Unknown compute profile: " + selector)


def binding(definitions, selector, state_root):
    profile_id = resolve(definitions, selector)
    definition = definitions[profile_id]
    scratch = directory(definition["scratch"])
    results = directory(definition["results"])
    key = hashlib.sha256(f"{profile_id}\0{scratch}".encode()).hexdigest()
    job_space = scratch / f".gxtxt-{key}"
    return dict(id=profile_id, scratch=str(job_space), results=str(results),
                registry=str(state_root / "profile_resources" / key),
                scratch_identity=identity(scratch), results_identity=identity(results))


def identity(path):
    observed = path.stat()
    return [observed.st_dev, observed.st_ino]


def create_scratch(profile):
    job_space = Path(profile["scratch"])
    if identity(directory(str(job_space.parent))) != profile["scratch_identity"]:
        raise ValueError("The compute scratch directory changed after Job preparation")
    job_space.mkdir(mode=0o700, exist_ok=True)
    if job_space.is_symlink() or not job_space.is_dir():
        raise ValueError("The compute scratch workspace must be an ordinary directory")
    state = job_space.stat()
    if state.st_uid != os.getuid() or state.st_mode & 0o077:
        raise ValueError("The compute scratch workspace must be private to the node account")


def publish(record):
    """Copy only provider-declared outputs, then expose the whole result directory."""
    from gxtxt_scientific_execution import safe_file
    profile = record["compute_storage_profile"]
    root = directory(profile["results"])
    if identity(root) != profile["results_identity"]:
        raise ValueError("The compute results directory changed after Job preparation")
    output = Path(record["output_dir"])
    manifest_file = safe_file(output, "scientific-outputs.json")
    with manifest_file.open(encoding="utf-8") as stream:
        manifest = json.load(stream)
    if manifest.get("schema") != "gxtxt.scientific_job_outputs.v1":
        raise ValueError("Job did not declare a scientific output manifest")

    name = record["run_id"]
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*", name):
        raise ValueError("Invalid compute Job identity")
    destination = root / name
    receipt = {"schema": "gxtxt.compute_result_delivery.v1", "job_id": name,
               "profile_id": profile["id"], "outputs": []}
    for item in manifest["outputs"]:
        relative = item["file"]
        if relative in ("scientific-outputs.json", "compute-result.json"):
            raise ValueError("Job output uses a reserved result manifest filename")
        source = safe_file(output, relative)
        if not stat.S_ISREG(source.stat().st_mode):
            raise ValueError("Job output is not an ordinary file")
        receipt["outputs"].append(relative)
    if destination.exists() or destination.is_symlink():
        previous = safe_file(destination, "compute-result.json")
        if json.loads(previous.read_text(encoding="utf-8")) != receipt:
            raise ValueError("Compute result destination already exists")
        # A recovered FINALIZING Job may have completed the atomic rename.
        return

    # Keep interrupted copies in a node-owned area so FINALIZING recovery
    # can discard exactly this Job's incomplete delivery before retrying.
    staging = root / ".gxtxt-result-staging"
    staging.mkdir(mode=0o700, exist_ok=True)
    if staging.is_symlink() or staging.stat().st_uid != os.getuid() or staging.stat().st_mode & 0o077:
        raise ValueError("Compute result staging must be private to the node account")
    stage = staging / name
    if stage.is_dir() and not stage.is_symlink():
        shutil.rmtree(stage)
    stage.mkdir(mode=0o700)
    try:
        for relative in receipt["outputs"]:
            target = stage / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(safe_file(output, relative), target)
        shutil.copyfile(manifest_file, stage / "scientific-outputs.json")
        (stage / "compute-result.json").write_text(json.dumps(receipt) + "\n", encoding="utf-8")
        stage.rename(destination)
    finally:
        if stage.exists():
            shutil.rmtree(stage)
