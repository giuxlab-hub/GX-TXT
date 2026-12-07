"""Installation grants for an authenticated Compute Node connection."""
# SPDX-License-Identifier: GPL-3.0-only
from dataclasses import dataclass
import hmac
import re

SCRIPTS = frozenset({"core.remote_script.python", "core.remote_script.octave"})
INSTALLATION_ID = r"[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}"
PROVIDER_ID = r"[A-Za-z][A-Za-z0-9_.-]*"


def identities(config):
    records = config.get("installations", {})
    if not isinstance(records, dict):
        raise ValueError("Installations must map GX-TXT installation IDs to grants")
    certificates = set()
    clients = set()
    for key, record in records.items():
        if not re.fullmatch(INSTALLATION_ID, key) or not isinstance(record, dict) or set(record) != {
            "client", "certificate_sha256", "profiles", "providers",
        }:
            raise ValueError("An installation requires its GX-TXT UUID, client, certificate, profiles and providers")
        if not isinstance(record["client"], str) or record["client"] not in config["clients"] or record["client"] in clients:
            raise ValueError("Give each installation a distinct TLS client with configured Session grants")
        clients.add(record["client"])
        fingerprint = record["certificate_sha256"]
        if not isinstance(fingerprint, str) or not re.fullmatch(r"[a-f0-9]{64}", fingerprint) or fingerprint in certificates:
            raise ValueError("Use a distinct SHA-256 client certificate fingerprint for each installation")
        certificates.add(fingerprint)
        for field in ("profiles", "providers"):
            values = record[field]
            if not isinstance(values, list) or any(not isinstance(item, str) for item in values) or len(values) != len(set(values)):
                raise ValueError(f"Installation {field} must be a list of distinct IDs")
        if not record["profiles"] or set(record["profiles"]) - config.get("profiles", {}).keys():
            raise ValueError("Assign the installation one or more configured profiles")
        if any(not re.fullmatch(PROVIDER_ID, provider) for provider in record["providers"]):
            raise ValueError("Invalid compute provider ID")


@dataclass(frozen=True)
class Grant:
    installation: str
    profiles: tuple
    providers: frozenset

    def require_provider(self, provider):
        if provider not in self.providers:
            raise ValueError(f"Installation is not authorized to use provider {provider}")

    def verify_job(self, source_installation):
        if source_installation and source_installation != self.installation:
            raise ValueError("Job belongs to another installation grant")


def authorize(config, installation, client, fingerprint):
    configured = config.get("installations", {}).get(installation) if isinstance(installation, str) else None
    if not configured or configured["client"] != client or not hmac.compare_digest(configured["certificate_sha256"], fingerprint):
        raise ValueError("GX-TXT installation is not authorized for this client certificate")
    return Grant(installation, tuple(configured["profiles"]), frozenset(configured["providers"]) | SCRIPTS)
