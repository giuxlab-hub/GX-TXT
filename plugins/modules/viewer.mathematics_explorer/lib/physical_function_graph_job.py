"""Publish a Graph of one selected stored physical Function through the public owner."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
import json
from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare

gxtxt_parameter_declare('physical_graph_request', 'string', required=True)
request = json.loads(base64.b64decode(gxtxt_context()['parameters']['physical_graph_request'], validate=True))
required = {'dataset', 'count', 'output_id', 'title', 'expected_dataset_revision'}
if not required <= set(request) <= required | {'window'}:
    raise ValueError('The physical Graph request has unexpected fields.')
options = {key: request[key] for key in ('output_id', 'title', 'expected_dataset_revision')}
if 'window' in request:
    options['window'] = request['window']
result = gxtxt_api_call('MATHEMATICS_EXPLORER_API_v1', 'publishPhysicalFunctionGraph',
                        [request['dataset'], request['count'], options])
result.update(dataset=request['dataset'], requested_output=request['output_id'])
raw = json.dumps(result, ensure_ascii=False, allow_nan=False, separators=(',', ':')).encode('utf-8')
if len(raw) > 131072:
    raise ValueError('The physical Graph report exceeds the Job result size.')
print('GXTXT_PHYSICAL_FUNCTION_GRAPH ' + base64.b64encode(raw).decode('ascii'), flush=True)
