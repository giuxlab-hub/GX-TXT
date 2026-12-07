"""Fixed Session-bound mathematical read; artifacts retain original Job custody."""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import json
import os
import re
import stat
import gxtxt


def unique(pairs):
    value={}
    for key,item in pairs:
        if key in value:raise ValueError('Duplicate function-read request field')
        value[key]=item
    return value


def main():
    context=gxtxt.gxtxt_context()
    text=context['parameters']['request']
    if type(text) is not str or not 1<=len(text.encode('utf-8'))<=65536:
        raise ValueError('Function-read request must be bounded UTF-8 JSON')
    request=json.loads(text,object_pairs_hook=unique)
    keys={'schema','request_id','dataset_id','expected_revision','expected_unit_context_sha256'}
    if type(request) is not dict or set(request)!=keys or any(type(v) is not str for v in request.values()):
        raise ValueError('Unexpected function-read request fields')
    if (request['schema']!='gxtxt.mathematical-function-read.request.v1' or
            re.fullmatch('[A-Za-z0-9_-]{1,128}',request['request_id']) is None or
            re.fullmatch('[a-f0-9]{64}',request['expected_unit_context_sha256']) is None or
            not request['expected_revision']):
        raise ValueError('Invalid function-read request identity')
    value=gxtxt.gxtxt_api_call('MATHEMATICAL_MODEL_PROVIDER_API_v1','read_dataset_function',
        [request['dataset_id']])
    receipt=value['receipt'];carrier=value['function_uint8']
    if (receipt['dataset_revision']!=request['expected_revision'] or
            receipt['unit_context_sha256']!=request['expected_unit_context_sha256'] or
            receipt['mathematical_dataset_admission'] is not True or
            receipt['registered_execution_performed'] is not False):
        raise ValueError('Function read differs from its original parent revision or Unit expectation')
    if carrier.dtype.name!='uint8' or carrier.ndim!=2 or carrier.shape[1]!=1:
        raise ValueError('Function read lost its original uint8 carrier')
    raw=carrier.tobytes(order='F')
    if (len(raw)!=receipt['carrier_byte_count'] or
            hashlib.sha256(raw).hexdigest()!=receipt['carrier_sha256']):
        raise ValueError('Actual function result bytes differ from their admitted identity')
    result=dict(schema='gxtxt.mathematical-function-read.result.v1',request_id=request['request_id'],
        run_id=context['run_id'],dataset_id=request['dataset_id'],
        dataset_revision=receipt['dataset_revision'],carrier_file='function.gxmf',
        carrier_byte_count=len(raw),carrier_sha256=receipt['carrier_sha256'],
        unit_context_sha256=receipt['unit_context_sha256'],provider_id=receipt['provider_id'],
        profile_sha256=receipt['profile_sha256'],source_definition_sha256=receipt['source_definition_sha256'],
        source_view_sha256=receipt['source_view_sha256'],source_metadata_sha256=receipt['source_metadata_sha256'],
        object_schema_id=receipt['object_schema_id'],source_projection_id=receipt['source_projection_id'],mathematical_dataset_admission=True,
        registered_execution_performed=False,parent_gui_context_checked=False)
    encoded=json.dumps(result,ensure_ascii=False,separators=(',',':')).encode('utf-8')
    if len(encoded)>65536:raise ValueError('Function-read result exceeds its fixed control budget')
    directory=os.open(context['output_dir'],os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
    try:
        if os.fstat(directory).st_uid!=os.getuid():raise ValueError('Function-read output belongs to another account')
        for name,data in [('function.gxmf',raw),('function-read-result.json',encoded)]:
            fd=os.open(name,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600,dir_fd=directory)
            try:
                if not stat.S_ISREG(os.fstat(fd).st_mode):raise ValueError('Invalid original Job artifact')
                with os.fdopen(fd,'wb',closefd=False) as stream:
                    stream.write(data);stream.flush();os.fsync(fd)
            finally:os.close(fd)
        os.fsync(directory)
    finally:os.close(directory)


main()
