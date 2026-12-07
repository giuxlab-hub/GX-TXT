"""Bounded, lossless navigation of an actual admitted Job's logical artifact.

No mathematical interpretation, evaluation or admission occurs here. Numeric
ordinals select original dictionary/list entries; payloads choose no filenames,
code, callbacks or scientific owners. Every page requalifies the complete bytes.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import json
import os
import re
import sys
import tkinter
from itertools import islice
from pathlib import Path

MAX_DOCUMENT = 67108864
PAGE_SIZE = 64
TEXT_SIZE = 8192
MAX_RESPONSE = 262144
MAX_CONTROL = 65536


def encoded(value):
    return json.dumps(value, ensure_ascii=False, separators=(',', ':'), allow_nan=False).encode('utf-8')


def unique(pairs):
    value = {}
    for key, item in pairs:
        if key in value:
            raise ValueError('Duplicate logical artifact field')
        value[key] = item
    return value


def kind(value):
    if value is None: return 'null'
    if type(value) is bool: return 'boolean'
    if type(value) is str: return 'string'
    if type(value) is int: return 'integer'
    if type(value) is float: return 'number'
    if type(value) is list: return 'array'
    if type(value) is dict: return 'object'
    raise ValueError('Unsupported logical JSON type')


def scalar_text(value):
    return value if type(value) is str else json.dumps(value, ensure_ascii=False, allow_nan=False)


def walk(document, path):
    # The fixed control byte limit bounds navigation. Do not impose a shallower
    # depth than the admitted JSON document or emit an unreachable child path.
    if type(path) is not list or len(encoded(path)) > MAX_CONTROL-4096:
        raise ValueError('Logical path exceeds its bounded control profile')
    value, name = document, 'Logical Function'
    yield name, value
    for segment in path:
        if (type(segment) is not dict or set(segment) != {'kind', 'ordinal'}
                or type(segment['ordinal']) is not int or segment['ordinal'] < 0):
            raise ValueError('Logical path requires typed original ordinals')
        ordinal = segment['ordinal']
        if type(value) is dict and segment['kind'] == 'field':
            if ordinal >= len(value): raise ValueError('Logical field ordinal is unavailable')
            name = next(key for index, key in enumerate(value) if index == ordinal)
            value = value[name]
        elif type(value) is list and segment['kind'] == 'index':
            if ordinal >= len(value): raise ValueError('Logical element ordinal is unavailable')
            name, value = '['+str(ordinal)+']', value[ordinal]
        else:
            raise ValueError('Logical path does not match the original container type')
        yield name, value


def resolve(document, path):
    for name, value in walk(document, path):
        pass
    return name, value


def context_field(record, key):
    if key not in record:
        return dict(status='absent')
    value = record[key]
    text, complete = preview(value)
    return dict(status='present', text=text, complete=complete, value_kind=kind(value))


def resolved_unit(record, declared):
    if 'unit' in declared:
        unit = declared['unit']
    elif 'units' in declared:
        layout = declared['units']
        if not isinstance(layout, dict):
            return dict(status='unit_record_unavailable')
        if layout.get('kind') == 'uniform':
            unit = layout.get('unit')
        elif layout.get('kind') == 'per_component':
            component = record.get('component')
            ref = component.get('unit_ref') if isinstance(component, dict) else None
            units = layout.get('units_row_major')
            if not isinstance(ref, dict) or ref.get('symbol_id') != record['symbol_id']:
                return dict(status='unit_record_unavailable')
            index = ref.get('logical_flat_index')
            if type(index) is not int or not isinstance(units, list) or not 0 <= index < len(units):
                return dict(status='unit_record_unavailable')
            unit = units[index]
        else:
            return dict(status='unit_record_unavailable')
    else:
        return dict(status='absent')
    if not isinstance(unit, dict):
        return dict(status='unit_record_unavailable')
    if 'unit_id' not in unit:
        return dict(status='unit_id_absent')
    return context_field(unit, 'unit_id')


def path_context(document, path):
    """Describe exact ancestry, never infer Units from arbitrary metadata keys."""
    crumbs, owner, resolved_array = [], None, False
    for depth, (name, value) in enumerate(walk(document, path)):
        crumbs.append(dict(name=name[:128], name_complete=len(name) <= 128, name_char_count=len(name)))
        if depth == 1:
            resolved_array = name == 'resolved_values' and type(value) is list
        elif depth == 2 and resolved_array and path[1]['kind'] == 'index':
            if type(value) is not dict:
                raise ValueError('The original resolved-value record is not an object')
            declared = value.get('type')
            if type(declared) is not dict:
                raise ValueError('The original resolved-value type is unavailable')
            owner = dict(owner_kind=context_field(value, 'owner_kind'),
                         symbol_id=context_field(value, 'symbol_id'),
                         declared_kind=context_field(declared, 'kind'),
                         number_kind=context_field(declared, 'component_number_kind' if 'units' in declared else 'number_kind'),
                         precision_intent=context_field(declared, 'precision_intent'),
                         unit=resolved_unit(value, declared))
            if 'units' in declared and isinstance(value.get('component'), dict):
                owner['component_id'] = context_field(value['component'], 'component_id')
    omitted = max(0, len(crumbs)-12)
    return dict(breadcrumbs=crumbs[-12:], omitted_ancestors=omitted,
                path_depth=len(path), resolved_record=owner)


def preview(value):
    value_kind = kind(value)
    if value_kind in ('object', 'array'):
        text = str(len(value))+' '+('fields' if value_kind == 'object' else 'elements')
        # These are labels from the admitted data, not inferred capabilities.
        if value_kind == 'object':
            for key in ('symbol_id', 'id', 'label', 'status', 'kind'):
                if key in value and type(value[key]) in (str, bool, int):
                    text += '; '+key+': '+scalar_text(value[key])[:128]
                    break
        return text, False
    text = scalar_text(value)
    return text[:256], len(text) <= 256


def page(document, path, offset=0, facet='value'):
    """Return one bounded exact range; no total-document truncation exists."""
    if type(offset) is not int or offset < 0 or facet not in ('value', 'name'):
        raise ValueError('Invalid logical page range')
    name, value = resolve(document, path)
    value_kind = kind(value)
    result = dict(schema='gxtxt.function.logical_page.v1', path=path, facet=facet,
                  name=name[:256], name_char_count=len(name), name_complete=len(name) <= 256,
                  value_kind=value_kind, offset=offset, records=[], context=path_context(document, path))
    if facet == 'name' or value_kind not in ('object', 'array'):
        text = name if facet == 'name' else scalar_text(value)
        if offset > len(text): raise ValueError('Logical text offset is unavailable')
        end = min(len(text), offset+TEXT_SIZE)
        result.update(total=len(text), text=text[offset:end], next_offset=end,
                      complete=end == len(text), range_kind='characters')
    else:
        if offset > len(value): raise ValueError('Logical child offset is unavailable')
        end = min(len(value), offset+PAGE_SIZE)
        children = islice(value.items(), offset, end) if value_kind == 'object' else ((None, value[i]) for i in range(offset, end))
        budget = len(encoded(result))+1024
        accepted_end = offset
        for ordinal, (field, child) in enumerate(children, offset):
            if value_kind == 'object':
                key, segment = field, dict(kind='field', ordinal=ordinal)
            else:
                key, segment = '['+str(ordinal)+']', dict(kind='index', ordinal=ordinal)
            text, complete = preview(child)
            record = dict(name=key[:256], name_char_count=len(key), name_complete=len(key) <= 256,
                segment=segment, value_kind=kind(child), preview=text, preview_complete=complete,
                child_count=len(child) if type(child) in (dict, list) else 0)
            cost = len(encoded(record))+1
            if budget+cost > MAX_RESPONSE-4096:
                if not result['records']:
                    raise ValueError('A logical child exceeds its bounded page profile')
                break
            budget += cost
            result['records'].append(record)
            accepted_end = ordinal+1
        result.update(total=len(value), next_offset=accepted_end, complete=accepted_end == len(value), range_kind='children', text='')
    return result


def main():
    if len(sys.argv) != 1:
        raise ValueError('The fixed logical page worker takes no pathname arguments')
    raw_control = sys.stdin.buffer.read(MAX_CONTROL+1)
    if len(raw_control) > MAX_CONTROL:
        raise ValueError('Logical page control exceeds its fixed byte limit')
    control = json.loads(raw_control, object_pairs_hook=unique)
    fields = {'schema', 'request_id', 'session', 'job_id', 'logical_sha256', 'logical_byte_count',
              'dataset_id', 'dataset_revision', 'unit_context_sha256', 'path', 'offset', 'facet'}
    if (type(control) is not dict or set(control) != fields
            or control['schema'] != 'gxtxt.function.logical_page.request.v1'
            or type(control['request_id']) is not str or re.fullmatch('[A-Za-z0-9_.-]{1,160}', control['request_id']) is None
            or type(control['logical_byte_count']) is not int or not 1 <= control['logical_byte_count'] <= MAX_DOCUMENT):
        raise ValueError('Invalid fixed logical page request')
    for field in ('logical_sha256', 'unit_context_sha256'):
        if type(control[field]) is not str or re.fullmatch('[a-f0-9]{64}', control[field]) is None:
            raise ValueError('Invalid original logical page identity')
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from gxtxt_script_inspection import run_directory, run_file
    identity = lambda s: (s.st_dev, s.st_ino, s.st_mode, s.st_nlink, s.st_uid, s.st_gid,
                          s.st_size, s.st_mtime_ns, s.st_ctime_ns)
    with run_directory(control['session'], control['job_id']) as (directory, _):
        with run_file(directory, 'function-logical.json') as (stream, status):
            if status.st_size != control['logical_byte_count']:
                raise ValueError('Logical artifact byte count changed')
            raw = stream.read(MAX_DOCUMENT+1)
            if (len(raw) != status.st_size or hashlib.sha256(raw).hexdigest() != control['logical_sha256']
                    or identity(os.fstat(stream.fileno())) != identity(status)
                    or identity(os.stat('function-logical.json', dir_fd=directory, follow_symlinks=False)) != identity(status)):
                raise ValueError('Logical artifact changed during page capture')
    document = json.loads(raw, object_pairs_hook=unique)
    if (type(document) is not dict or document.get('schema') != 'gxtxt.function.logical_inspection.v1'
            or type(document.get('source_binding')) is not dict
            or any(document['source_binding'][field] != control[field]
                   for field in ('dataset_id', 'dataset_revision', 'unit_context_sha256'))):
        raise ValueError('Logical artifact differs from its admitted source binding')
    result = page(document, control['path'], control['offset'], control['facet'])
    result.update(request_id=control['request_id'], job_id=control['job_id'],
                  logical_sha256=control['logical_sha256'], logical_byte_count=len(raw))
    page_json = encoded(result)
    if len(page_json) > MAX_RESPONSE:
        raise ValueError('Logical page exceeds its bounded response profile')
    # The original managed helper channel owns a Tcl dictionary envelope. Only
    # this bounded page is JSON-decoded by Tk, never the full logical document.
    tcl = tkinter.Tcl()
    response = str(tcl.call('format', '%s', tcl.call('dict', 'create', 'ok', 1,
                       'result_json', page_json.decode('utf-8'))))
    if len(response.encode('utf-8')) > 1048576:
        raise ValueError('Logical page transport exceeds its bounded profile')
    print(response, flush=True)


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, RecursionError) as error:
        tcl = tkinter.Tcl()
        print(str(tcl.call('format', '%s', tcl.call('dict', 'create', 'ok', 0, 'error', str(error)[:2048]))), flush=True)
        sys.exit(1)
