# SPDX-License-Identifier: GPL-3.0-only
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parents[2]/'core'/'python'))
sys.path.insert(0,str(ROOT.parent/'domain.electronics'/'api'))
import heatsink
import scientific_library_manager as manager
import scientific_library_records as records
from scientific_library_records import (activate, deactivate, entry_info, list_entries,
                                         read_entry, rollback_activate, search_entries)
from packages import validate_library

LIBRARY_TYPE = heatsink.LIBRARY_TYPE
TYPED_RECORDS = True
LIBRARY_CAPABILITIES = records.CAPABILITIES


def admits_heatsink(entry):
    if entry['record_type'] != 'electronics.component':
        return False
    if entry.get('content_contract') == heatsink.CONTRACT:
        return True
    # Older project entries describe the heatsink as a component. Retain
    # their original representation when grouping them with the catalog.
    return (entry.get('content_contract') == 'electronics.component.record'
            and not entry['fields'].get('component_kind')
            and bool(re.search(r'\bheat[ -]?sink\b', entry['fields'].get('category', ''), re.I)))


def validate(payload, manifest, framework):
    if str(manifest['format_version']) != '1':
        raise ValueError('Unsupported heatsink library format version')
    result = records.validate(payload, manifest, framework)
    models = {}
    for entry in records.load(payload)['entries'].values():
        if not admits_heatsink(entry):
            raise ValueError('Heatsink libraries only accept heatsink entries')
        if entry.get('content_contract') != heatsink.CONTRACT:
            continue
        fields = entry['fields']
        if fields['heatsink']['geometry']['kind'] == 'parametric':
            models[entry['entry_id']] = fields['package_model']
    batch = []
    for key in models:
        batch.append(key)
        if len(batch)==32:
            validate_library({identity:models[identity] for identity in batch})
            batch.clear()
    if batch:
        validate_library({identity:models[identity] for identity in batch})
    return result


def library_action(action, path='', library_id='', version=''):
    root = manager.managed_root()
    if action=='list':
        rows = [manager.public_info(row) for row in manager.load_registry(root)['libraries'].values()
                if row.get('library_type')==LIBRARY_TYPE and row['state']=='installed']
        return {'available':1,'libraries':rows}
    if action=='builtins':
        warnings = manager.install_included_libraries()
        rows = [manager.public_info(row) for row in manager.load_registry(root)['libraries'].values()
                if row.get('library_type')==LIBRARY_TYPE and row['state']=='installed']
        for row in rows:
            if row['library_id']=='gxtxt-heatsinks':
                return row
        if warnings:
            raise ValueError('; '.join(warnings))
        return manager.install_or_update('install', ROOT/'gxtxt-heatsinks-2.0.0.zip',
                                         expected_type=LIBRARY_TYPE)
    if action=='install':
        return manager.install_or_update(action,path,expected_type=LIBRARY_TYPE)
    if action in ('update','remove') and not (library_id and version):
        raise ValueError('Select an installed heatsink library')
    if action=='update':
        return manager.install_or_update(action,path,library_id,version,expected_type=LIBRARY_TYPE)
    if action=='remove':
        return manager.remove(library_id,expected_type=LIBRARY_TYPE,expected_version=version)
    raise ValueError('Unknown heatsink library action')
