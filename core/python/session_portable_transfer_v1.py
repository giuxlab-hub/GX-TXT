# SPDX-License-Identifier: GPL-3.0-or-later
"""Portable Session common-base receipts kept separately from scientific data."""
from __future__ import annotations
from contextlib import contextmanager

import hashlib
import json
import os
from pathlib import Path
import re
import stat
import tempfile
import uuid

RECEIPT_NAME = ".gx-session-transfer-v1.json"
IDENTIFIER = re.compile(r"[A-Za-z0-9_.-]{1,160}")
HEX256 = re.compile(r"[a-f0-9]{64}")
TOKEN = re.compile(r"[a-f0-9]{32}")
RECEIPT_LIMIT = 64
RECEIPT_BYTES = 65536
STEPS = ("transfer_id", "issuer", "experiment_id", "base_sha256")


class LineageError(ValueError):
    """An archive is suitable only for independent import."""


class SessionLifecycleBusy(BlockingIOError):
    """A cooperating Session owner already holds the namespace."""


def proof(values):
    if (not isinstance(values, dict) or set(values) != set(STEPS)
            or any(not isinstance(value, str) for value in values.values())
            or not TOKEN.fullmatch(values["transfer_id"])
            or not HEX256.fullmatch(values["base_sha256"])
            or not IDENTIFIER.fullmatch(values["issuer"])
            or not IDENTIFIER.fullmatch(values["experiment_id"])):
        raise LineageError("Malformed Session transfer proof")
    return values


def read_state(session: Path):
    path = session / RECEIPT_NAME
    try:
        descriptor = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError:
        return {"schema": 1, "received": None, "issued": []}
    with os.fdopen(descriptor, "rb") as stream:
        metadata = os.fstat(stream.fileno())
        if (not stat.S_ISREG(metadata.st_mode) or metadata.st_size > RECEIPT_BYTES
                or metadata.st_mode & 0o022 or metadata.st_uid != os.getuid()):
            raise LineageError("Session transfer receipt has unsafe ownership or size")
        try:
            value = json.loads(stream.read(RECEIPT_BYTES + 1))
            if (not isinstance(value, dict) or set(value) != {"schema", "received", "issued"}
                    or value["schema"] != 1 or not isinstance(value["issued"], list)
                    or len(value["issued"]) > RECEIPT_LIMIT):
                raise LineageError("Unsupported Session transfer receipt")
            if value["received"] is not None:
                proof(value["received"])
            for entry in value["issued"]:
                proof(entry)
            if len({entry["transfer_id"] for entry in value["issued"]}) != len(value["issued"]):
                raise LineageError("Duplicate issued Session transfer proof")
            return value
        except (ValueError, UnicodeError) as exc:
            raise LineageError("Invalid Session transfer receipt") from exc


def sync_directory(path):
    descriptor = os.open(path, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(descriptor)
    finally:
        os.close(descriptor)


def store_state(session: Path, value):
    path = session / RECEIPT_NAME
    data = json.dumps(value, sort_keys=True, separators=(",", ":")).encode() + b"\n"
    if len(data) > RECEIPT_BYTES:
        raise LineageError("Session transfer receipt exceeds its bound")
    fd, name = tempfile.mkstemp(prefix=".gx-transfer-", dir=session)
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(name, path)
        sync_directory(session)
    finally:
        Path(name).unlink(missing_ok=True)


def issue(issuer, experiment_id, base_sha256):
    if not issuer or issuer == "unknown" or not experiment_id:
        return None
    return proof(dict(transfer_id=uuid.uuid4().hex, issuer=issuer,
                      experiment_id=experiment_id, base_sha256=base_sha256))


def canonical_fingerprint(manifest, files, external_input=None):
    """Include scientific and local content while excluding Project membership."""
    normalized = {section: values.copy() for section, values in manifest.items()
                  if section != "project_link"}
    if "experiment" in normalized:
        for key in ("name", "project"):
            normalized["experiment"].pop(key, None)
    # The original Project INI writer omits empty sections.
    normalized = {section: values for section, values in normalized.items() if values}
    encoded = json.dumps(normalized, ensure_ascii=False, sort_keys=True,
                         separators=(",", ":")).encode()
    members = [[item.rel.as_posix(), item.size, item.sha256] for item in files
               if item.rel.as_posix() != "metadata/manifest.ini"]
    if external_input:
        members.append(["external_acquisition_input", *external_input])
    return hashlib.sha256(json.dumps([encoded.hex(), members], separators=(",", ":")).encode()).hexdigest()


def match_return(local, inherited, installation, experiment, observed):
    if inherited is None:
        raise LineageError("This archive has no shared Session update base")
    if (inherited["issuer"] != installation or inherited["experiment_id"] != experiment
            or inherited not in local["issued"]):
        raise LineageError("This archive does not return a transfer issued by this Session")
    if inherited["base_sha256"] != observed:
        raise LineageError("Local Session content changed after export; import the archive separately")
    return inherited



def lifecycle_path(session, suffix):
    session = session.resolve()
    name = hashlib.sha256(os.fsencode(session)).hexdigest()
    return session.parent / (".gxtxt-session-" + name + suffix)


def replacement_owner(session):
    """Read the short, private reservation created before a Session replacement."""
    marker = lifecycle_path(session, ".replacement")
    try:
        fd = os.open(marker, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError:
        return None
    try:
        info = os.fstat(fd)
        if (not stat.S_ISREG(info.st_mode) or info.st_nlink not in (1, 2)
                or info.st_uid != os.getuid() or info.st_mode & 0o077 or info.st_size != 32):
            raise ValueError("Invalid Session replacement reservation. Preserve the original Project journal for recovery.")
        token = os.read(fd, 33).decode("ascii")
        if not TOKEN.fullmatch(token):
            raise ValueError("Invalid Session replacement identity. Preserve the original Project journal for recovery.")
        return token
    finally:
        os.close(fd)


def check_replacement(session, recovery_token=None):
    """Ordinary clients must see only a committed or fully restored Session."""
    owner = replacement_owner(session)
    if owner is None:
        return False
    if owner == recovery_token:
        return True
    raise SessionLifecycleBusy("Session replacement is pending. Recover it in its original Project profile before reopening or saving this Session.")


@contextmanager
def lifecycle_lock(session: Path, *, exclusive=False, recovery_token=None):
    """Stable namespace lock shared across a Session directory replacement."""
    import fcntl

    path = lifecycle_path(session, ".lock")
    descriptor = os.open(path, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
    try:
        metadata = os.fstat(descriptor)
        if (not stat.S_ISREG(metadata.st_mode) or metadata.st_nlink != 1
                or metadata.st_uid != os.getuid() or metadata.st_mode & 0o022):
            raise ValueError("Unsafe Session lifecycle lock")
        operation = fcntl.LOCK_EX if exclusive else fcntl.LOCK_SH
        try:
            fcntl.flock(descriptor, operation | fcntl.LOCK_NB)
        except BlockingIOError as exc:
            raise SessionLifecycleBusy("Session is open or another lifecycle operation is active; close it before retrying") from exc
        check_replacement(session, recovery_token)
        yield descriptor
    finally:
        os.close(descriptor)


@contextmanager
def transfer_write_lock(session: Path):
    import fcntl

    fd = os.open(session / ".gx-session-transfer-v1.lock",
                 os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
    try:
        metadata = os.fstat(fd)
        if (not stat.S_ISREG(metadata.st_mode) or metadata.st_nlink != 1
                or metadata.st_uid != os.getuid() or metadata.st_mode & 0o022):
            raise ValueError("Unsafe Session transfer lock")
        fcntl.flock(fd, fcntl.LOCK_EX)
        yield
    finally:
        os.close(fd)


def _job_root_receipts(session):
    signature = hashlib.sha256(os.fsencode(session.resolve())).hexdigest()
    return session.parent / (".gxtxt-session-jobs-" + signature)


def _file_identity(path):
    metadata = path.lstat()
    if not stat.S_ISREG(metadata.st_mode) or metadata.st_nlink != 1 or metadata.st_uid != os.getuid():
        raise ValueError("Unsafe Session Job authority file")
    return [metadata.st_dev, metadata.st_ino]


def remember_job_root(session, root):
    """Observe an original Job ledger while it is under shared admission."""
    directory = _job_root_receipts(session)
    directory.mkdir(mode=0o700, exist_ok=True)
    metadata = directory.lstat()
    if not stat.S_ISDIR(metadata.st_mode) or metadata.st_uid != os.getuid() or metadata.st_mode & 0o077:
        raise ValueError("Unsafe Session Job authority receipts")
    database = root.resolve() / "jobs.sqlite"
    data = dict(path=str(database), identity=_file_identity(database))
    name = hashlib.sha256(os.fsencode(database)).hexdigest()
    path = directory / (name + ".json")
    if path.exists() or path.is_symlink():
        if read_job_receipt(path) != data:
            raise ValueError("Original Session Job ledger replaced; recover its identity first")
        return
    fd, temporary = tempfile.mkstemp(prefix=".receipt-", dir=directory)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            json.dump(data, stream, sort_keys=True)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
        sync_directory(directory)
        sync_directory(directory.parent)
    finally:
        Path(temporary).unlink(missing_ok=True)


def read_job_receipt(path):
    _file_identity(path)
    if path.stat().st_size > 16384:
        raise ValueError("Oversize Session Job authority receipt")
    value = json.loads(path.read_bytes())
    if not isinstance(value, dict) or set(value) != {"path", "identity"}:
        raise ValueError("Invalid Session Job authority receipt")
    return value


def require_idle_jobs(session, configured_root):
    """Inspect all original recorded Job stores without initializing any."""
    import sqlite3

    directory = _job_root_receipts(session)
    observed = {}
    if directory.exists():
        metadata = directory.lstat()
        if not stat.S_ISDIR(metadata.st_mode) or metadata.st_uid != os.getuid() or metadata.st_mode & 0o077:
            raise ValueError("Unsafe Session Job authority receipts")
        for path in sorted(directory.glob("*.json")):
            data = read_job_receipt(path)
            database = Path(data["path"])
            if (_file_identity(database) != data["identity"] or not database.is_absolute()
                    or database.resolve() != database):
                raise ValueError("Unable to authenticate an original Session Job ledger")
            observed[database] = data["identity"]
    configured = configured_root.resolve() / "jobs.sqlite"
    if configured.exists():
        observed[configured] = _file_identity(configured)
    for path, identity in observed.items():
        with sqlite3.connect(path.as_uri() + "?mode=ro", uri=True, timeout=1.0) as database:
            if _file_identity(path) != identity:
                raise ValueError("Session Job ledger changed during update admission")
            database.execute("BEGIN")
            found = database.execute(
                """SELECT id FROM jobs
                WHERE json_extract(record,'$.session')=?
                  AND (coalesce(state,'') NOT IN ('COMPLETED','FAILED','CANCELLED','INTERRUPTED')
                  OR coalesce(json_extract(record,'$.recovery_pending'),'')!='')
                LIMIT 1""", (str(session),)).fetchone()
            if found:
                raise ValueError("Session has active or unreconciled Jobs; wait for the original Job owner")
            tracked = database.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='job_admissions'").fetchone()
            if tracked:
                outstanding = database.execute(
                    """SELECT submission_id FROM job_admissions
                    WHERE json_extract(binding,'$.session')=?
                      AND (state='OPEN' OR (state='ACCEPTED' AND handled=0))
                    LIMIT 1""", (str(session),)).fetchone()
                if outstanding:
                    raise ValueError("Session has unresolved tracked Job admissions; recover through the original owner")
