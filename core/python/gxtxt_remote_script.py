"""Run an admitted Python or Octave source snapshot without node credentials."""
# SPDX-License-Identifier: GPL-3.0-only
import hashlib
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess

TOOLS = {"python": "/usr/bin/python3", "octave": "/usr/bin/octave-cli"}
BWRAP = "/usr/bin/bwrap"


def installed_tools(language):
    return {language: os.access(TOOLS[language], os.X_OK), "bubblewrap": os.access(BWRAP, os.X_OK)}


def verify_sources(kind, language, entrypoint, files, expected):
    if kind == "script":
        name = "script.py" if language == "python" else "script.m"
        if entrypoint != name or set(files) != {name} or not 0 < len(files[name]) <= 4 * 1024 * 1024:
            raise ValueError("Remote single-file source is invalid")
        observed = hashlib.sha256(files[name]).hexdigest()
    elif kind == "project":
        from script_project import manifest
        observed = manifest(language.capitalize(), entrypoint, files)[0]["sha256"]
    else:
        raise ValueError("Unknown remote source kind")
    if observed != expected:
        raise ValueError("Remote source revision integrity check failed")


def export_files(folder, output, context):
    for source in sorted(folder.rglob("*")):
        mode = source.lstat().st_mode
        if stat.S_ISDIR(mode):
            continue
        if not stat.S_ISREG(mode):
            raise ValueError(f"Script output must be a regular file: {source.relative_to(folder)}")
        relative = source.relative_to(folder)
        target = output / "files" / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        with os.fdopen(
                os.open(source, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as stream:
            observed = os.fstat(stream.fileno())
            if not stat.S_ISREG(observed.st_mode):
                raise ValueError("Script output was replaced by a non-regular file")
            with target.open("xb") as destination:
                shutil.copyfileobj(stream, destination)
        context.publish_output(str(Path("files") / relative), str(relative), target.suffix.lstrip(".") or "binary")


def run(context):
    language = context.request["provider_id"].rsplit(".", 1)[1]
    if not all(installed_tools(language).values()):
        raise RuntimeError(f"Remote {language} needs the node runtime and Bubblewrap")
    kind = context.parameters["kind"]
    entrypoint = context.parameters["entrypoint"]
    source_identity = context.parameters["sha256"]
    verify_sources(kind, language, entrypoint, context.inputs, source_identity)
    parameters = json.loads(context.parameters["parameters"])
    arguments = json.loads(context.parameters["arguments"])
    if not isinstance(parameters, dict) or not isinstance(arguments, list) or not all(
            isinstance(item, str) and "\x00" not in item for item in arguments):
        raise ValueError("Invalid remote script parameter or argument values")

    if kind == "project":
        from script_project import write
        retained = context.output / "remote_project"
        write(retained, language.capitalize(), entrypoint, context.inputs)
        snapshot = retained / "files"
    else:
        snapshot = context.output / "remote_source"
        snapshot.mkdir(mode=0o700)
        (snapshot / entrypoint).write_bytes(context.inputs[entrypoint])
    scratch = context.scratch / "work"
    scratch.mkdir(mode=0o700)
    outputs = context.scratch / "outputs"
    outputs.mkdir(mode=0o700)
    parameter_file = context.scratch / "parameters.json"
    parameter_file.write_text(json.dumps(parameters, ensure_ascii=False), encoding="utf-8")
    command = [BWRAP, "--unshare-all", "--unshare-user", "--disable-userns",
               "--die-with-parent", "--new-session", "--cap-drop", "ALL", "--clearenv",
               "--ro-bind", "/usr", "/usr", "--symlink", "usr/bin", "/bin",
               "--symlink", "usr/lib", "/lib", "--symlink", "usr/lib64", "/lib64",
               "--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp",
               "--bind", str(scratch), "/work", "--bind", str(outputs), "/output",
               "--ro-bind", str(snapshot), "/job/source",
               "--ro-bind", str(parameter_file), "/job/parameters.json",
               "--setenv", "PATH", "/usr/bin", "--setenv", "HOME", "/work",
               "--setenv", "TMPDIR", "/tmp", "--setenv", "LANG", "C.UTF-8",
               "--setenv", "GXTXT_OUTPUT_DIR", "/output",
               "--setenv", "GXTXT_SCRATCH_DIR", "/work",
               "--setenv", "GXTXT_PROJECT_DIR", "/job/source",
               "--setenv", "GXTXT_PARAMETERS_FILE", "/job/parameters.json",
               "--chdir", "/work"]
    # Debian runtime links, including Octave's libGL, use alternatives.
    for path in ("/etc/alternatives", "/etc/ld.so.cache"):
        if Path(path).exists():
            command.extend(("--ro-bind", path, path))
    for key in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS", "NUMEXPR_NUM_THREADS"):
        if key in os.environ:
            command.extend(("--setenv", key, os.environ[key]))
    entry = "/job/source/" + entrypoint
    if language == "python":
        # Isolated Python omits the entry directory from sys.path. Add only
        # the verified project root and entry directory before executing it.
        bootstrap = ("import pathlib, runpy, sys; sys.argv.pop(0); "
                     "sys.path[:0] = [str(pathlib.Path(sys.argv[0]).parent), '/job/source']; "
                     "runpy.run_path(sys.argv[0], run_name='__main__')")
        flags = ["-I", "-B", "-c", bootstrap]
    else:
        flags = ["--no-init-file", "--no-site-file", "--quiet",
                 "--path", f"/job/source:{Path(entry).parent}"]
        framework = Path(__file__).resolve().parents[2]
        numeric = framework / "plugins/modules/math.numeric/api/octave"
        if numeric.is_dir():
            command.extend(("--ro-bind", str(numeric), "/gxtxt/numeric",
                            "--setenv", "OCTAVE_PATH", "/gxtxt/numeric"))

    subprocess.run([*command, "--", TOOLS[language], *flags, entry, *arguments],
                   stdin=subprocess.DEVNULL, check=True)
    export_files(outputs, context.output, context)
    summary = {"name": context.parameters["name"], "language": language, "kind": kind, "entrypoint": entrypoint,
               "source_sha256": source_identity, "validation": "isolated_remote_script"}
    (context.output / "remote-script.json").write_text(json.dumps(summary) + "\n", encoding="utf-8")
    context.publish_output("remote-script.json", "execution", "json")
    context.summary(summary)
