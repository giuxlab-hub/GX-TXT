# SPDX-License-Identifier: GPL-3.0-only
"""Admit data-only package collections into the Scientific Library registry."""
import json
import re

LIBRARY_TYPE = 'electronics.packages'
LIBRARY_CAPABILITIES = {'list_entries': False}
PAYLOAD_LIMIT = 512 * 1024
SCHEMA = 'gxtxt.package_library.v1'
DIMENSIONS = {
    'body_length', 'body_width', 'body_height', 'pitch', 'lead_span',
    'lead_length', 'lead_width', 'lead_thickness', 'standoff', 'tab_length',
    'tab_width', 'exposed_length', 'exposed_width', 'post_height',
}
LAYOUT_DIMENSIONS = {
    'audio_monitor': {
        'driver_height', 'driver_diameter', 'baffle_cutout', 'driver_depth',
        'flange_thickness', 'cabinet_bevel', 'cabinet_wall', 'bolt_circle', 'bolt_diameter',
    },
    'laminated_ei': {
        'center_limb', 'outer_limb', 'window_width', 'window_length', 'yoke', 'stack',
        'mating_gap', 'primary_length', 'primary_build', 'secondary_length',
        'secondary_build', 'secondary_partition', 'coil_separation', 'clearance',
        'bobbin_wall', 'base_height', 'cover_wall', 'lamination_pitch',
        'terminal_row_spacing', 'mount_spacing', 'mount_diameter',
    },
}
REQUIRED = {'name', 'family', 'layout', 'pin_count', 'source_url', 'parameters_mm'}
OPTIONAL = {'aliases', 'pin_numbers', 'tab_terminal'}
SINGLE_ROW = {'single_smd', 'single_th', 'radial', 'header'}


def unique_fields(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f'Duplicate package library field: {key}')
        result[key] = value
    return result


def label(value, limit=120):
    return (isinstance(value, str) and 0 < len(value) <= limit
            and value == value.strip() and value.isprintable())


def definitions(raw):
    if len(raw) > PAYLOAD_LIMIT:
        raise ValueError('Package library payload exceeds 512 KiB')
    data = json.loads(raw.decode('utf-8'), object_pairs_hook=unique_fields)
    if (not isinstance(data, dict) or set(data) != {'schema', 'package_variants'}
            or data['schema'] != SCHEMA):
        raise ValueError(f'Package library payload must use {SCHEMA}')
    rows = data['package_variants']
    if not isinstance(rows, dict) or not 1 <= len(rows) <= 256:
        raise ValueError('A package library requires 1–256 definitions')
    names = set()
    for key, row in rows.items():
        if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9._-]{0,63}', key):
            raise ValueError(f'Invalid package definition identifier: {key!r}')
        if not isinstance(row, dict) or not REQUIRED <= set(row) <= REQUIRED | OPTIONAL:
            raise ValueError(f'{key}: missing or unknown package definition fields')
        if not all(label(row[field]) for field in ('name', 'family', 'layout')):
            raise ValueError(f'{key}: package name, family and layout must be single-line text')
        if not label(row['source_url'], 2048) or not row['source_url'].startswith(('https://', 'http://')):
            raise ValueError(f'{key}: supply a dimensional specification URL')
        identity = (row['family'].casefold(), row['name'].casefold())
        if identity in names:
            raise ValueError(f'{key}: package name duplicates another definition in this family')
        names.add(identity)
        if type(row['pin_count']) is not int or not 2 <= row['pin_count'] <= 128:
            raise ValueError(f'{key}: supply a pin count from 2 to 128')
        aliases = row.get('aliases', [])
        if not isinstance(aliases, list) or len(aliases) > 24 or not all(label(alias) for alias in aliases):
            raise ValueError(f'{key}: aliases must be a list of up to 24 labels')
        dim = row['parameters_mm']
        if (not isinstance(dim, dict) or not set(dim) <= DIMENSIONS | LAYOUT_DIMENSIONS.get(row['layout'], set())
                or any(type(value) not in (int, float) or not 0 <= value <= 250 for value in dim.values())):
            raise ValueError(f'{key}: dimensions must be supported fields between 0 and 250 mm')
        if 'pin_numbers' in row:
            pins = row['pin_numbers']
            if (row['layout'] not in SINGLE_ROW or not isinstance(pins, list) or len(pins) != row['pin_count']
                    or any(type(pin) is not int or not 1 <= pin <= 999 for pin in pins)
                    or len(set(pins)) != len(pins)):
                raise ValueError(f'{key}: custom pin numbering requires distinct numbers for every single-row pin')
        if 'tab_terminal' in row:
            pin = row['tab_terminal']
            if type(pin) is not int or not 1 <= pin <= 999 or not dim.get('tab_length') or not dim.get('tab_width'):
                raise ValueError(f'{key}: a numbered tab requires a terminal number and positive tab dimensions')
    return rows


def installed_definitions(root, record):
    import scientific_library_manager as manager
    path = manager.storage_path(root, record)
    with path.open('rb') as stream:
        raw = stream.read(PAYLOAD_LIMIT + 1)
    if manager.digest(raw) != record['payload_sha256']:
        raise ValueError('Installed package library payload checksum mismatch')
    return definitions(raw)


def validate(payload, manifest, framework):
    from scientific_library_graph import _electronics_packages

    if str(manifest['format_version']) != '1':
        raise ValueError('Unsupported 3D package library format version')
    with payload.open('rb') as stream:
        rows = definitions(stream.read(PAYLOAD_LIMIT + 1))
    _electronics_packages().validate_library(rows)
    return {'entry_ids': sorted(rows)}


# The manager makes the collection visible by committing the active registry
# record. There is no separate activation state to maintain or roll back.
def activate(target, previous, library_id):
    pass


def rollback_activate(previous, library_id):
    pass


def deactivate(target, library_id):
    pass
