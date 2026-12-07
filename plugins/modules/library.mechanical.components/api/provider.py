# SPDX-License-Identifier: GPL-3.0-only
from pathlib import Path
import scientific_library_manager as manager
import scientific_library_records as records
from scientific_library_records import (activate, deactivate, entry_info, export_entry,
    list_entries, read_entry, rollback_activate, search_entries, library_content_policy)

ROOT = Path(__file__).resolve().parents[1]
LIBRARY_TYPE = 'mechanical.components'
TYPED_RECORDS = True
LIBRARY_CAPABILITIES = records.CAPABILITIES


def validate(payload, manifest, framework):
    if str(manifest['format_version']) != '1':
        raise ValueError('Unsupported mechanical library format version')
    if not all(entry.get('record_type') == entry.get('content_contract') == 'mechanical.component'
               for entry in records.load(payload)['entries'].values()):
        raise ValueError('This collection requires mechanical component records')
    return records.validate(payload, manifest, framework)


def library_action(action, path='', library_id='', version=''):
    if action == 'list':
        rows = [manager.public_info(row)
                for row in manager.load_registry(manager.managed_root())['libraries'].values()
                if row.get('library_type') == LIBRARY_TYPE and row['state'] == 'installed']
        return {'available': 1, 'libraries': rows}
    if action == 'builtins':
        return manager.install_or_update('install', ROOT / 'gxtxt-cable-supports-1.0.0.zip',
                                         expected_type=LIBRARY_TYPE)
    if action == 'install':
        return manager.install_or_update(action, path, expected_type=LIBRARY_TYPE)
    if action in ('update', 'remove') and not (library_id and version):
        raise ValueError('Select an installed mechanical component library')
    if action == 'update':
        return manager.install_or_update(action, path, library_id, version, expected_type=LIBRARY_TYPE)
    if action == 'remove':
        return manager.remove(library_id, expected_type=LIBRARY_TYPE, expected_version=version)
    raise ValueError('Unknown mechanical component library action')
