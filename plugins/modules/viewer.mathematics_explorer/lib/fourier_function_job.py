"""Publish the selected finite Fourier fit as a canonical mathematical Function."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
import json

import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare


API = 'MATHEMATICAL_MODEL_PROVIDER_API_v1'
PROVIDER = 'function.fourier_partial_sum_v1'
gxtxt_parameter_declare('study_request', 'string', required=True)
request = json.loads(base64.b64decode(gxtxt_context()['parameters']['study_request'], validate=True))
if request['action'] != 'store_function':
    raise ValueError('Choose a published Fourier Study and a retained harmonic order.')
recipe = {key:request[key] for key in ('job_id','output_dataset_id','retained_order','title')}
raw = json.dumps({'recipe':recipe}, ensure_ascii=False, allow_nan=False).encode('utf-8')
carrier = gxtxt_api_call(API, 'construct_declared_function',
                         [PROVIDER, np.frombuffer(raw, dtype=np.uint8).reshape(-1, 1)])
target = request['function_id']
gxtxt_api_call(API, 'publish_function', [PROVIDER, carrier['function_uint8'],
                                         {'dataset_id':target, 'label':recipe['title']}])
answer = dict(action='store_function', request_id=request['request_id'], dataset=recipe['output_dataset_id'],
              dataset_ids=[target], retained_order=recipe['retained_order'])
print('GXTXT_FOURIER_FUNCTION ' + base64.b64encode(json.dumps(answer).encode()).decode(), flush=True)
