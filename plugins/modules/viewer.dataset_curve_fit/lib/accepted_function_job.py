"""Publish one committed accepted fit as a mathematical Function Dataset."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
import json

import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare

API = 'MATHEMATICAL_MODEL_PROVIDER_API_v1'
gxtxt_parameter_declare('fit_request', 'string', required=True)
request = json.loads(base64.b64decode(gxtxt_context()['parameters']['fit_request'], validate=True))
required = {'reference', 'title', 'dataset_id'}
if set(request) not in (required, required | {'provider'}):
    raise ValueError('The accepted Function request has unexpected fields.')
provider = request.get('provider', 'function.accepted_polynomial_v1')
if provider not in ('function.accepted_polynomial_v1', 'function.accepted_pchip_v1',
                    'function.accepted_exponential_v1', 'function.accepted_callback_descriptor_v1'):
    raise ValueError('The accepted Function provider is unsupported.')
recipe = {'reference': request['reference'], 'title': request['title']}
raw = json.dumps({'recipe': recipe}, ensure_ascii=False, allow_nan=False).encode('utf-8')
carrier = gxtxt_api_call(API, 'construct_declared_function',
                         [provider, np.frombuffer(raw, dtype=np.uint8).reshape(-1, 1)])
gxtxt_api_call(API, 'publish_function', [provider, carrier['function_uint8'],
                                         {'dataset_id': request['dataset_id'], 'label': request['title']}])
print('GXTXT_ACCEPTED_FUNCTION ' + base64.b64encode(json.dumps(
    {'dataset_id': request['dataset_id']}, ensure_ascii=False).encode('utf-8')).decode('ascii'), flush=True)
