# SPDX-License-Identifier: GPL-3.0-only
"""Validate bare board libraries using the native Perfboard Dataset owner."""
import json
from pathlib import Path
import subprocess
import tempfile
import scientific_library_records as records

LIBRARY_TYPE = 'electronics.perfboards'
LIBRARY_CAPABILITIES = {'list_entries': True, 'entry_info': True}
ROOT = Path(__file__).resolve().parents[1]
PAYLOAD_LIMIT = 1024 * 1024
TYPED_RECORDS = True
BUILTIN_ID = 'gxtxt-perfboards'
CONTRACT = 'electronics.perfboard.board'
library_content_policy = records.library_content_policy


def definitions(path):
    if path.stat().st_size > PAYLOAD_LIMIT:
        raise ValueError('Perfboard library payload exceeds 1 MiB')
    executable = ROOT.parent / 'contract.perfboard/runtime/perfboard'
    with tempfile.TemporaryDirectory(prefix='gxtxt-bare-boards-') as directory:
        output = Path(directory) / 'validated.json'
        try:
            subprocess.run([executable, 'board_library', path, output],
                           capture_output=True, check=True, timeout=15)
        except subprocess.CalledProcessError as error:
            raise ValueError(error.stderr.decode('utf-8', 'replace').strip()
                             or 'Invalid Perfboard library') from None
        except (OSError, subprocess.TimeoutExpired):
            raise ValueError('Native Perfboard validation is unavailable') from None
        return json.loads(output.read_text(encoding='utf-8'))['boards']


def validate(payload, manifest, framework):
    if str(manifest['format_version']) != '1':
        raise ValueError('Unsupported Perfboard library format version')
    return {'entry_ids': sorted(board['id'] for board in definitions(payload))}


def load_typed_records(path, record):
    """Expose verified v1 stock definitions without migrating existing packages."""
    entries = {}
    for row in definitions(path):
        board = row['board']
        fields = {key: board[key] for key in (
            'substrate', 'pattern', 'rows', 'columns', 'pitch_mm', 'thickness_mm',
            'hole_mm', 'pad_mm', 'copper_mm', 'color')}
        fields['definition'] = row
        entry = dict(entry_id=row['id'], revision=record['version'], record_type=CONTRACT,
                     content_contract=CONTRACT, label=row['title'], fields=fields,
                     provenance=dict(source_id=record['library_id'], retrieved_at='not_recorded',
                                     payload_sha256=record['payload_sha256']),
                     resources=[], relations=[], read_only=True)
        entry['content_sha256'] = records.entry_hash(entry)
        entries[row['id']] = entry
    return {'entries': entries}


def _managed_records(record):
    import scientific_library_manager as manager
    return load_typed_records(manager.storage_path(manager.managed_root(), record), record)


def list_entries(record, parameters, framework):
    return records.list_entries(record, parameters, framework, payload=_managed_records(record))


def entry_info(record, parameters, framework):
    return records.entry_info(record, parameters, framework, payload=_managed_records(record))


def activate(target, previous, library_id):
    # The committed Scientific Library registry is the sole active catalog.
    pass


def rollback_activate(previous, library_id):
    pass


def deactivate(target, library_id):
    pass


def library_action(action, path='', library_id='', version=''):
    import scientific_library_manager as manager

    root = manager.managed_root()
    if action in ('catalog', 'list'):
        records = [row for row in manager.load_registry(root)['libraries'].values()
                   if row.get('library_type') == LIBRARY_TYPE and row['state'] == 'installed']
        result = {'libraries': [manager.public_info(record) for record in records],
                  'available': 1}
        if action == 'list':
            return result
        entries = []
        warnings = []
        stock_available = False
        for record in records:
            identity = record['library_id']
            try:
                payload = manager.storage_path(root, record)
                if payload.stat().st_size > PAYLOAD_LIMIT or manager.digest(payload.read_bytes()) != record['payload_sha256']:
                    raise ValueError('Stored board definitions failed their checksum')
                rows = definitions(payload)
            except (OSError, ValueError) as error:
                warnings.append(f"{record['display_name']}: {error}")
                continue
            stock_available |= identity == BUILTIN_ID
            for row in rows:
                provenance = dict(row.get('source', {}), library_id=identity,
                                  library_version=record['version'], entry_id=row['id'],
                                  payload_sha256=record['payload_sha256'])
                entries.append(dict(key=f"{identity}:{row['id']}", library=record['display_name'],
                                    definition=dict(row, source=provenance)))
        if not stock_available:
            entries[:0] = [dict(key=f"builtin:{row['id']}", library='Built in', definition=row)
                           for row in definitions(ROOT / 'builtins.json')]
        result.update(boards_json=json.dumps(entries, ensure_ascii=False, allow_nan=False),
                      warnings=warnings)
        return result
    if action == 'builtins':
        return manager.install_or_update('install', ROOT / 'gxtxt-perfboards-1.0.0.zip',
                                         expected_type=LIBRARY_TYPE, size_limit=2 * PAYLOAD_LIMIT)
    if action == 'install':
        return manager.install_or_update(action, path, expected_type=LIBRARY_TYPE, size_limit=2 * PAYLOAD_LIMIT)
    if action in ('update', 'remove') and not (library_id and version):
        raise ValueError('Select an installed Perfboard library')
    if action == 'update':
        return manager.install_or_update(action, path, library_id, version,
                                         expected_type=LIBRARY_TYPE, size_limit=2 * PAYLOAD_LIMIT)
    if action == 'remove':
        return manager.remove(library_id, expected_type=LIBRARY_TYPE, expected_version=version)
    raise ValueError('Unknown Perfboard library action')
