#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Verify that a release carries the reusable engineering assets."""

import argparse
from collections import Counter
import configparser
import hashlib
import io
import json
from pathlib import Path
import subprocess
import tarfile
import zipfile


MODULES = "plugins/modules/"
PACKAGES = MODULES + "domain.electronics/native/packages.json"
BOARDS = MODULES + "library.electronics.perfboards/builtins.json"
BOARD_ARCHIVE = MODULES + "library.electronics.perfboards/gxtxt-perfboards-1.0.0.zip"
HEATSINKS = MODULES + "library.electronics.heatsinks/gxtxt-heatsinks-2.0.0.zip"
LEGACY_HEATSINKS = MODULES + "library.electronics.heatsinks/gxtxt-heatsinks-1.0.0.zip"
HEATSINK_VIEWER = "viewer.heatsink_workbench"
CABLE_SUPPORTS = MODULES + "library.mechanical.components/gxtxt-cable-supports-1.0.0.zip"
MECHANICAL_VIEWER = "viewer.mechanical_component_editor"
PERFBOARD_VIEWER = "viewer.perfboard_workbench"
LIBRARY_VIEWER = "viewer.scientific_library_workspace"
PACKAGE_VIEWER = "viewer.package_catalog"
VIEWER_DESCRIPTORS = {
    viewer: MODULES + viewer + "/module.ini"
    for viewer in (PERFBOARD_VIEWER, LIBRARY_VIEWER, PACKAGE_VIEWER, MECHANICAL_VIEWER, HEATSINK_VIEWER)
}
CORE_CONTRACT_DESCRIPTORS = {
    identity: MODULES + identity + "/module.ini"
    for identity in (
        "contract.cable", "contract.circuit_assembly", "contract.electronics_component",
        "contract.heatsink_workbench", "contract.mechanical_component", "contract.netlist",
        "contract.pcb", "contract.perfboard", "contract.scientific_measurement",
        "contract.scientific_publication", "domain.electronics",
    )
}
REGISTRY = "plugins/.registry/installed.ini"
INVENTORY = "distribution/ENGINEERING_CATALOGS.json"
# The release host supplies this ledger. A candidate cannot accept its own
# omissions by regenerating the ledger against the candidate.
INVENTORY_DATA = (Path(__file__).parent / Path(INVENTORY).name).read_bytes()
CATALOGS = json.loads(INVENTORY_DATA)
PROVIDERS = {
    identity: MODULES + f"library.{item['type']}/module.ini"
    for identity, item in CATALOGS["libraries"].items()
}
INSPECT = {
    BOARD_ARCHIVE, LEGACY_HEATSINKS, REGISTRY, BOARDS, INVENTORY, *VIEWER_DESCRIPTORS.values(),
    *CORE_CONTRACT_DESCRIPTORS.values(),
    *PROVIDERS.values(), *CATALOGS["definitions"],
    *(item["archive"] for item in CATALOGS["libraries"].values()),
}

MODULE_FILES = {
    "acq.electronics_component": ("module.ini", "runtime/acquisition_handler.tcl",
                                 "runtime/record_worker.py"),
    "acq.perfboard": ("module.ini", "runtime/acquisition_handler.tcl"),
    "contract.electronics_component": ("module.ini",),
    "contract.cable": ("module.ini", "api/cable.tcl", "runtime/cable-worker"),
    "contract.circuit_assembly": ("api/assembly.tcl",),
    "contract.netlist": ("api/netlist.tcl",),
    "contract.pcb": ("api/pcb.tcl",),
    "viewer.cable": ("module.ini", "api/viewer.tcl"),
    "library.electronics.components": ("module.ini", "api/provider.py"),
    "contract.perfboard": ("module.ini", "api/perfboard.tcl", "api/viewer_model.tcl", "runtime/perfboard",
                          "api/placement_view.tcl"),
    "domain.electronics": ("module.ini", "api/heatsink.py", "api/packages.py", "api/package_catalog_viewer.tcl",
                           "native/component-package", "schema.json"),
    "library.electronics.heatsinks": ("module.ini", "api/provider.py"),
    "library.electronics.perfboards": ("module.ini", "api/provider.py", "domain_schema.json"),
    "contract.heatsink_workbench": ("module.ini", "api/heatsink.tcl", "api/workbench.tcl", "api/contract_tool.py"),
    "preview.heatsink": ("module.ini", "api/preview.tcl", "source/model.gxtxt-viewer",
                        "source/properties.gxtxt-viewer"),
    HEATSINK_VIEWER: ("module.ini", "api/viewer.tcl", "gui/design.tcldict", "native/viewer.so",
                      "resources/icons/heatsink.png"),
    "preview.electronics_component": ("module.ini", "api/preview.tcl"),
    "preview.perfboard": ("module.ini", "api/preview.tcl"),
    "contract.mechanical_component": ("module.ini", "runtime/mechanical-model", "api/schema.py",
                                      "api/mechanical.tcl", "api/editor.tcl"),
    "acq.mechanical_component": ("module.ini", "runtime/acquisition_handler.tcl"),
    "library.mechanical.components": ("module.ini", "api/provider.py", "api/validate_definition.py",
                                      "domain_schema.json"),
    "preview.mechanical_component": ("module.ini", "api/preview.tcl", "source/design.gxtxt-viewer"),
    MECHANICAL_VIEWER: ("module.ini", "api/viewer.tcl", "gui/design.tcldict", "native/viewer.so",
                        "resources/icons/mechanical_component.png"),
    PERFBOARD_VIEWER: ("module.ini", "api/viewer.tcl", "gui/design.tcldict",
                       "native/viewer.so", "resources/icons/perfboard.png"),
    LIBRARY_VIEWER: ("module.ini", "api/viewer.tcl", "gui/design.tcldict", "native/viewer.so"),
    PACKAGE_VIEWER: ("module.ini", "api/viewer.tcl", "gui/design.tcldict", "native/viewer.so"),
}
REQUIRED = {
    *INSPECT, "app/gui/configuration_package_libraries.tcl",
    "core/tcl/scientific_library_browser_v1.tcl",
    "core/python/scientific_library_graph.py",
} | {
    f"{MODULES}{module}/{path}"
    for module, paths in MODULE_FILES.items()
    for path in paths
}
BASE_PACKAGES = {
    "DIP-8 7.62 mm", "DIP-14 7.62 mm", "DIP-16 7.62 mm", "TO-220-3 straight",
    "SOIC-14 to DIP-14 adapter",
}
BASE_BOARDS = {
    "isolated-fr4-mini", "isolated-fr4-standard", "phenolic-point-pad",
    "phenolic-stripboard", "mixed-fr4-rails", "thin-fr4",
}
BASE_HEATSINKS = {
    "aluminum.passive", "aluminum.pcb", "aluminum.to220", "aluminum.to247",
    "aluminum.to3", "copper.pin", "heatpipe.active", "heatpipe.passive",
    "wakefield.657-15abep",
}


def require_entries(label, required, present):
    missing = required.difference(present)
    if missing:
        raise ValueError(f"{label} missing {', '.join(sorted(missing))}")


def provider_descriptor(path):
    parts = Path(path).parts
    return (len(parts) >= 4 and parts[-4:-2] == ("plugins", "modules")
            and parts[-2].startswith("library.") and parts[-1] == "module.ini")


def archive_assets(members, load):
    # Match the installed paths in one framework root. This also handles a
    # portable archive's outer folder or a packaged opt/gx-txt prefix.
    anchor = MODULES + "domain.electronics/module.ini"
    roots = [
        name.removesuffix(anchor) for name, size in members
        if size and (name == anchor or name.endswith("/" + anchor))
    ]
    if len(roots) != 1:
        raise ValueError("Expected one installed GX-TXT framework in the archive")
    root = roots[0]
    paths = Counter(name.removeprefix(root) for name, size in members
                    if size and name.startswith(root))
    require_entries("Release", REQUIRED, paths)
    checked = INSPECT | {name for name in paths if provider_descriptor(name)}
    for name in REQUIRED | checked:
        if paths[name] != 1:
            raise ValueError(f"Duplicate release member {name}")
    return {name: load(root + name) for name in checked}


def read_assets(release):
    if release.is_dir():
        present = {name for name in REQUIRED if (release / name).is_file()
                   and (release / name).stat().st_size}
        require_entries("Release", REQUIRED, present)
        descriptors = {path.relative_to(release).as_posix()
                       for path in (release / MODULES).glob("library.*/module.ini")}
        return {name: (release / name).read_bytes() for name in INSPECT | descriptors}
    if zipfile.is_zipfile(release):
        with zipfile.ZipFile(release) as archive:
            members = [(entry.filename, entry.file_size) for entry in archive.infolist()
                       if not entry.is_dir()]
            return archive_assets(members, archive.read)
    if release.suffix == ".deb":
        with subprocess.Popen(["dpkg-deb", "--fsys-tarfile", release],
                              stdout=subprocess.PIPE) as package:
            try:
                assets = read_tar(fileobj=package.stdout)
            except Exception:
                package.stdout.close()
                raise
            if package.wait():
                raise ValueError(f"Unable to read the Debian package {release}")
            return assets
    return read_tar(release)


def read_tar(path=None, *, fileobj=None):
    with tarfile.open(path, "r|*", fileobj=fileobj) as archive:
        members, assets = [], {}
        suffixes = tuple("/" + path for path in INSPECT)
        for entry in archive:
            if entry.isfile():
                name = entry.name.removeprefix("./")
                members.append((name, entry.size))
                if name in INSPECT or name.endswith(suffixes) or provider_descriptor(name):
                    with archive.extractfile(entry) as stream:
                        assets[name] = stream.read()
        return archive_assets(members, assets.__getitem__)


def parse_ini(data):
    parser = configparser.ConfigParser(interpolation=None)
    parser.read_string(data.decode("utf-8"))
    return parser


def verify_viewer_registrations(assets):
    registry = parse_ini(assets[REGISTRY])
    for viewer, path in VIEWER_DESCRIPTORS.items():
        descriptor = parse_ini(assets[path])["meta"]
        section = f"plugin.{viewer}"
        if not registry.has_section(section):
            raise ValueError(f"Viewer registration missing ({section})")
        registration = registry[section]
        if (registration["id"], registration["version"]) != (viewer, descriptor["version"]):
            raise ValueError(f"Registration for {viewer} does not match the shipped viewer")


def verify_core_contract_services(assets):
    for identity, path in CORE_CONTRACT_DESCRIPTORS.items():
        meta = parse_ini(assets[path])["meta"]
        if (meta.get("id"), meta.get("kind"), meta.get("core"), meta.get("selectable")) != (
            identity, "service", "1", "0"
        ):
            raise ValueError(f"{identity} must ship as a CORE / ALWAYS service")
        dependencies = {item.strip() for item in meta.get("depends", "").replace(",", ";").split(";")}
        require_entries(f"Bundled dependencies of {identity}", dependencies - {""}, CORE_CONTRACT_DESCRIPTORS)


def included_payload(data, identity, library_type):
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        manifest = parse_ini(archive.read("library.ini"))
        library = manifest["library"]
        if (library["library_id"], library["library_type"], library["provider_id"]) != (
            identity, library_type, f"library.{library_type}"
        ):
            raise ValueError(f"Unexpected identity for the included {identity} catalog")
        payload = archive.read("payload/library.gxsrl")
        expected = f"{hashlib.sha256(payload).hexdigest()}  payload/library.gxsrl"
        if expected not in archive.read("SHA256SUMS.txt").decode("utf-8").splitlines():
            raise ValueError(f"{identity} catalog payload checksum mismatch")
        return payload


def record_hash(record):
    canonical = json.dumps(record, ensure_ascii=False, sort_keys=True,
                           separators=(",", ":"), allow_nan=False).encode("utf-8")
    return hashlib.sha256(canonical).hexdigest()


def verify_records(label, required, records):
    require_entries(label, set(required), records)
    added = set(records) - required.keys()
    if added:
        raise ValueError(f"{label} has new records to register in the release ledger: {', '.join(sorted(added))}")
    changed = [key for key, sha in required.items() if record_hash(records[key]) != sha]
    if changed:
        raise ValueError(f"{label} changed without updating the release ledger: {', '.join(sorted(changed))}")


def verify_catalog_ledger(assets):
    if assets[INVENTORY] != INVENTORY_DATA:
        raise ValueError("The candidate engineering catalog ledger differs from the release source")
    for path in assets:
        if not provider_descriptor(path):
            continue
        provider = parse_ini(assets[path])
        if not provider.has_section("library_type_provider"):
            continue
        declared = dict(provider.items("included_libraries")) if provider.has_section("included_libraries") else {}
        primary = provider["library_type_provider"]
        if primary.get("included_library_id"):
            declared[primary["included_library_id"]] = primary["included_package"]
        for identity in declared:
            if path != PROVIDERS.get(identity):
                raise ValueError(f"Register included catalog {identity} from {path} in the release ledger")
    for identity, item in CATALOGS["libraries"].items():
        name = item["archive"]
        descriptor = parse_ini(assets[PROVIDERS[identity]])
        primary = descriptor["library_type_provider"]
        stock = (primary.get("included_package") if primary.get("included_library_id") == identity
                 else descriptor.get("included_libraries", identity, fallback=""))
        if primary.get("library_type") != item["type"] or stock != Path(name).name:
            raise ValueError(f"{identity} is present but its provider does not select it by default")
        payload = json.loads(included_payload(assets[name], identity, item["type"]))
        if identity == "gxtxt-perfboards":
            rows = {board["id"]: board for board in payload["boards"]}
        else:
            rows = payload["entries"]
        verify_records(identity, item["records"], rows)
    for path, groups in CATALOGS["definitions"].items():
        catalog = json.loads(assets[path])
        for group, required in groups.items():
            verify_records(f"{path} / {group}", required, catalog[group])


def verify_heatsink_archive(data):
    entries = json.loads(included_payload(data, "gxtxt-heatsinks", "electronics.heatsinks"))["entries"]
    require_entries("Heatsink catalog", BASE_HEATSINKS, entries)
    commercial = [entry for key, entry in entries.items() if key not in BASE_HEATSINKS]
    if len(commercial) < 60 or len({(entry["fields"].get("manufacturer"),entry["fields"].get("mpn"))
                                   for entry in commercial}) != len(commercial):
        raise ValueError("Heatsink catalog requires at least 60 unique commercial additions")
    for entry in commercial:
        if not (entry["fields"].get("manufacturer") and entry["fields"].get("mpn")
                and entry["provenance"].get("source_url")):
            raise ValueError("Commercial heatsink is missing manufacturer, part number, or provenance")
    for key in entries:
        if entries[key]["content_contract"] != "electronics.heatsink":
            raise ValueError(f"Unexpected contract for heatsink {key}")
        if not entries[key]["fields"]["package_model"]:
            raise ValueError(f"Missing 3D model recipe for heatsink {key}")
    return len(entries)


def verify_cable_supports_archive(data):
    entries = json.loads(included_payload(data, "gxtxt-cable-supports", "mechanical.components"))["entries"]
    categories = set()
    for entry in entries.values():
        if entry["content_contract"] != "mechanical.component":
            raise ValueError(f"Unexpected contract for support {entry['entry_id']}")
        definition = entry["fields"]["definition"]
        if not definition["geometry"]["parts"] or not definition["attachments"]:
            raise ValueError(f"Missing support geometry or cable attachment for {entry['entry_id']}")
        categories.add(entry["fields"]["category"])
    require_entries("Cable Supports families", {
        "Grommets", "Cable glands", "Bushings", "Pass-through fittings", "Clips", "Clamps",
        "Saddles", "Retaining brackets", "Cable ties", "Cable tie anchors", "Protective sleeves",
        "Edge protectors",
    }, categories)
    return len(entries)


def verify_release(path):
    assets = read_assets(path)
    verify_core_contract_services(assets)
    verify_viewer_registrations(assets)
    verify_catalog_ledger(assets)
    packages = json.loads(assets[PACKAGES])["package_variants"]
    boards = json.loads(assets[BOARDS])["boards"]
    require_entries("3D package catalog", BASE_PACKAGES, packages)
    require_entries("Bare perfboard catalog", BASE_BOARDS, (board["id"] for board in boards))
    if json.loads(included_payload(assets[BOARD_ARCHIVE], "gxtxt-perfboards",
                                   "electronics.perfboards")) != json.loads(assets[BOARDS]):
        raise ValueError("The included bare perfboard catalog differs from the Workbench catalog")
    heatsinks = verify_heatsink_archive(assets[HEATSINKS])
    supports = verify_cable_supports_archive(assets[CABLE_SUPPORTS])
    reference = CATALOGS["libraries"]["signal-reference-components"]
    components = json.loads(included_payload(assets[reference["archive"]],
                                              "signal-reference-components", reference["type"]))["entries"]
    cable_data = json.loads(assets[MODULES + "contract.cable/catalog.json"])
    print(f"{path}: {len(packages)} package definitions, {len(boards)} bare perfboards, "
          f"{heatsinks} heatsinks, {supports} cable supports, {len(components)} reference components, "
          f"{len(cable_data['cables'])} cables, {len(cable_data['connectors'])} connectors, "
          f"and {len(cable_data['materials'])} cable materials.")
    return assets


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("release", nargs="?", type=Path,
                        help="installed framework directory, ZIP, tar archive or Debian package")
    parser.add_argument("--publication", nargs=2, type=Path, metavar=("PORTABLE", "DEB"),
                        help="require the final portable and Debian artifacts to carry matching catalogs")
    args = parser.parse_args()
    if bool(args.release) == bool(args.publication):
        parser.error("Pass one candidate or the --publication pair")
    try:
        if args.publication:
            portable, deb = args.publication
            if not (portable.is_file() and deb.is_file() and portable.suffix != ".deb" and deb.suffix == ".deb"):
                parser.error("--publication requires a portable archive and a Debian package")
            left, right = verify_release(portable), verify_release(deb)
            for path in (*CORE_CONTRACT_DESCRIPTORS.values(), *CATALOGS["definitions"],
                         *(item["archive"] for item in CATALOGS["libraries"].values())):
                if left[path] != right[path]:
                    raise ValueError(f"Final release artifacts disagree on {path}")
            print("Both final artifacts carry identical engineering catalogs.")
        else:
            verify_release(args.release)
    except (OSError, ValueError, KeyError, TypeError, configparser.Error,
            tarfile.TarError, zipfile.BadZipFile) as error:
        parser.exit(1, f"Engineering assets check failed: {error}\n")


if __name__ == "__main__":
    main()
