"""Fixed read-only logical inspection; actual Job artifacts retain its result."""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import json
import os
import re
import stat
import gxtxt


def unique(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError('Duplicate Function inspection field')
        result[key] = value
    return result


def main():
    context = gxtxt.gxtxt_context()
    text = context['parameters']['request']
    if type(text) is not str or not 1 <= len(text.encode('utf-8')) <= 65536:
        raise ValueError('Function inspection requires bounded UTF-8 control')
    request = json.loads(text, object_pairs_hook=unique)
    fields = {'schema', 'request_id', 'dataset_id', 'expected_revision', 'expected_unit_context_sha256'}
    if (type(request) is not dict or set(request) != fields
            or any(type(value) is not str for value in request.values())
            or request['schema'] != 'gxtxt.mathematical-function-inspect.request.v1'
            or re.fullmatch('[A-Za-z0-9_-]{1,128}', request['request_id']) is None
            or re.fullmatch('[a-f0-9]{64}', request['expected_unit_context_sha256']) is None
            or not request['expected_revision']):
        raise ValueError('Invalid original Function inspection request')
    value = gxtxt.gxtxt_api_call('MATHEMATICAL_MODEL_PROVIDER_API_v1', 'inspect_dataset_function',
                                [request['dataset_id']])
    receipt, data = value['receipt'], value['logical_uint8']
    if (receipt['dataset_id'] != request['dataset_id']
            or receipt['dataset_revision'] != request['expected_revision']
            or receipt['unit_context_sha256'] != request['expected_unit_context_sha256']
            or receipt['mathematical_dataset_admission'] is not True
            or receipt['registered_execution_performed'] is not False
            or receipt['projection_only'] is not True or receipt['evaluation_performed'] is not False
            or receipt['logical_schema'] != 'gxtxt.function.logical_inspection.v1'
            or data.dtype.name != 'uint8' or data.ndim != 2 or data.shape[1] != 1):
        raise ValueError('Logical inspection differs from its original revision, Unit or typed authority')
    raw = data.tobytes(order='F')
    if (not 1 <= len(raw) <= 67108864 or len(raw) != receipt['logical_byte_count']
            or hashlib.sha256(raw).hexdigest() != receipt['logical_sha256']):
        raise ValueError('Actual logical inspection bytes differ from their admitted identity')
    fields = ('dataset_id', 'dataset_revision', 'carrier_sha256', 'carrier_byte_count',
              'unit_context_sha256', 'provider_id', 'profile_sha256', 'object_schema_id',
              'source_projection_id', 'source_definition_sha256', 'source_metadata_sha256',
              'source_view_sha256', 'logical_schema', 'logical_byte_count', 'logical_sha256',
              'mathematical_dataset_admission', 'registered_execution_performed',
              'projection_only', 'evaluation_performed')
    result = dict({field: receipt[field] for field in fields}, schema='gxtxt.mathematical-function-inspect.result.v1',
        request_id=request['request_id'], run_id=context['run_id'],
        logical_file='function-logical.json', parent_gui_context_checked=False)
    if 'source_unit_context_sha256' in receipt:
        result['source_unit_context_sha256'] = receipt['source_unit_context_sha256']
    if 'read_contract' in receipt:
        for field in ('read_contract', 'historical_definition_contract_checked', 'current_runtime_separately_checked'):
            result[field] = receipt[field]
    encoded = json.dumps(result, ensure_ascii=False, separators=(',', ':'), allow_nan=False).encode('utf-8')
    if len(encoded) > 65536:
        raise ValueError('Logical inspection receipt exceeds its fixed control profile')
    directory = os.open(context['output_dir'], os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        if os.fstat(directory).st_uid != os.getuid():
            raise ValueError('Logical inspection output has a foreign owner')
        for name, content in [('function-logical.json', raw), ('function-inspect-result.json', encoded)]:
            fd = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=directory)
            try:
                if not stat.S_ISREG(os.fstat(fd).st_mode):
                    raise ValueError('Logical inspection artifact is not regular')
                with os.fdopen(fd, 'wb', closefd=False) as stream:
                    stream.write(content); stream.flush(); os.fsync(fd)
            finally:
                os.close(fd)
        os.fsync(directory)
    finally:
        os.close(directory)


main()
