"""Publish one exact saved Mathematics Function through the public Script API."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
import json

from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare

gxtxt_parameter_declare('workspace_function_request', 'string', required=True)
request = json.loads(base64.b64decode(gxtxt_context()['parameters']['workspace_function_request'], validate=True))
if set(request) != {'reference', 'dataset_id'}:
    raise ValueError('The saved Function request has unexpected fields.')
gxtxt_api_call('MATHEMATICS_EXPLORER_API_v1', 'publishFunctionDataset',
               [request['reference'], request['dataset_id']])
print('Published Function Dataset: ' + request['dataset_id'], flush=True)
