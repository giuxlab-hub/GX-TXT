"""Discover and publish a declared source chart through the original public owner."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
import hashlib
import json

import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare

API = 'MATHEMATICAL_MODEL_PROVIDER_API_v1'
PROVIDER = 'thyratron.ge_2d21_formal_v1'
gxtxt_parameter_declare('chart_request', 'string', required=True)
request = json.loads(base64.b64decode(gxtxt_context()['parameters']['chart_request'], validate=True))
if not isinstance(request, dict) or request.get('action') not in ('context', 'publish'):
    raise ValueError('Invalid chart request.')
ctx = gxtxt_api_call(API, 'construction_context', [PROVIDER])
if ctx.get('schema') != 'gxtxt.formal-chart.construction-context.v1' or ctx.get('constructible_definition_kind') != 'formal_relation':
    raise ValueError('The installed provider did not return its formal-chart construction context.')
def plain(value):
    if isinstance(value, np.generic):
        return value.item()
    if isinstance(value, np.ndarray):
        if value.ndim == 2 and 1 in value.shape:
            return value.reshape(-1, order='F').tolist()
        return value.tolist()
    raise TypeError('The chart context contains an unsupported transport value.')
raw = json.dumps(ctx, sort_keys=True, ensure_ascii=False, allow_nan=False, default=plain, separators=(',', ':')).encode('utf-8')
ctx = json.loads(raw)
if len(raw) > 131072:
    raise ValueError('The construction context exceeds the chart dialog limit.')
fingerprint = hashlib.sha256(raw).hexdigest()
if request['action'] == 'context':
    if set(request) != {'action'}:
        raise ValueError('Unexpected context request field.')
    result = {'action': 'context', 'context': ctx, 'context_sha256': fingerprint}
else:
    if set(request) != {'action', 'context_sha256', 'regime', 'value', 'dataset_id', 'label'}:
        raise ValueError('Unexpected publication request field.')
    if request['context_sha256'] != fingerprint:
        raise ValueError('The provider or Units changed. Reopen the chart selection.')
    rows = [row for row in ctx['chart']['regimes'] if row['id'] == request['regime']]
    if len(rows) != 1 or request['value'] not in rows[0]['family_values']:
        raise ValueError('The selected family is not in the current chart context.')
    row = rows[0]
    recipe = {'regime': {'kind': 'enum_member', 'value_id': row['id']},
              'family': {'quantity': row['family_parameter'], 'unit': row['family_unit'], 'value': request['value']}}
    encoded = np.frombuffer(json.dumps({'recipe': recipe}, ensure_ascii=False, allow_nan=False).encode('utf-8'), dtype=np.uint8).copy()
    built = gxtxt_api_call(API, 'construct_declared_function', [PROVIDER, encoded])
    carrier = built['function_uint8'].tobytes(order='F')
    carrier_sha256 = hashlib.sha256(carrier).hexdigest()
    commit = gxtxt_api_call(API, 'publish_function', [PROVIDER, built['function_uint8'],
                            {'dataset_id': request['dataset_id'], 'label': request['label']}])
    if commit.get('dataset_id') != request['dataset_id'] or commit.get('sha256') != carrier_sha256:
        raise ValueError('The committed publication receipt does not match the requested Function.')
    inspected = gxtxt_api_call(API, 'inspect_dataset_function', [request['dataset_id']])
    logical = json.loads(inspected['logical_uint8'].tobytes(order='F'))
    source = logical['logical_source']
    if (source['definition']['nodes'][0]['attributes'] != recipe or source['evaluation_policy']['operations'] or
            logical['source_binding']['carrier_sha256'] != carrier_sha256):
        raise ValueError('The published chart does not match the selected formal relation.')
    result = {'action': 'publish', 'dataset_id': request['dataset_id'], 'label': request['label'],
              'context_sha256': fingerprint, 'recipe': recipe,
              'carrier_sha256': carrier_sha256, 'publication_receipt': commit}
report = json.dumps(result, ensure_ascii=False, allow_nan=False, separators=(',', ':')).encode('utf-8')
if len(report) > 180000:
    raise ValueError('The chart Job report exceeds its limit.')
print('GXTXT_FORMAL_CHART ' + base64.b64encode(report).decode('ascii'), flush=True)
