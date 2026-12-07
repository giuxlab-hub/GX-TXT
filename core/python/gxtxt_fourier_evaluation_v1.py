"""Sample the original retained Fourier model through the registered Numeric evaluator."""
# SPDX-License-Identifier: GPL-3.0-or-later
from hashlib import sha256

import numpy as np

from gxtxt_script_bridge_server import ROOT, NumericArray, decode_value, encode_value
from gxtxt_function_execution_v1 import fail


API = 'NUMERIC_API_v1'
OPERATION = 'curve_model_evaluate'


def packed(array):
    return array.astype('<f8', copy=False).tobytes(order='F')


def values(raw, shape):
    if type(raw) is float and shape == (1, 1):
        result = np.asarray([[raw]], dtype=np.float64)
    elif isinstance(raw, NumericArray) and raw.dtype == 'float64' and tuple(raw.shape) == shape:
        result = raw.values.reshape(shape, order='F')
    else:
        fail('EvaluationCorrespondence', 'Numeric returned a different Fourier sample shape or type.')
    if not np.isfinite(result).all():
        fail('EvaluationCorrespondence', 'The Fourier coordinates and results must be finite.')
    return result


class FourierEvaluation(dict):
    def __init__(self, context, registration, result, receipt):
        super().__init__(result=result, receipt=receipt)
        self.context = context
        self.registration = registration
        self.vectors = {key:packed(result[key].values) for key in ('xq', 'yq')}

    def validate_wire(self, wire):
        context = self.context
        context.assert_current()
        if context.host.registered_operation_snapshot(API, OPERATION) != self.registration:
            fail('RegistrationChanged', 'The Numeric Fourier evaluation owner changed during delivery.')
        fields = wire.get('fields', {})
        if (wire.get('kind') != 'struct' or set(fields) != {'receipt','result'}
                or fields['receipt'] != encode_value(self['receipt'])):
            fail('Protocol', 'The Fourier evaluation lost its verified scientific receipt.')
        result = fields['result']
        if result.get('kind') != 'struct' or set(result.get('fields', {})) != set(self['result']):
            fail('Protocol', 'The Fourier evaluation lost a result field.')
        for key, node in result['fields'].items():
            if key in self.vectors:
                if node.get('kind') != 'numeric_array' or 'binary_path' in node:
                    fail('Protocol', 'Fourier samples require typed binary64 transport.')
                original = self['result'][key]
                if packed(values(decode_value(node), tuple(original.shape))) != self.vectors[key]:
                    fail('Protocol', 'The delivered Fourier samples differ from the Numeric result.')
            elif node != encode_value(self['result'][key]):
                fail('Protocol', 'The delivered Fourier sample metadata changed.')


def evaluate(admitted, queries):
    context, source, owner = admitted.context, admitted.source, admitted.owner
    characterization, publication, retained = owner.facts(source)
    model = owner.model(source)
    count = len(queries.values)
    terms = model['order']
    budgets = source['evaluation_policy']['budgets']
    if (count * (8*terms+4) > budgets['max_primitive_work']
            or 8 * (count*(2*terms+12) + 2*terms+1) > budgets['max_retained_bytes']):
        fail('EvaluationBudget', 'The requested coordinates exceed the stored Fourier evaluation budget.')
    lower, upper = characterization['display_bounds']
    if np.any(queries.values < lower) or np.any(queries.values > upper):
        fail('QueryDomain', 'Fourier coordinates must lie inside the stored reconstruction time range.')
    x = queries.values.reshape(-1, 1)
    model['coefficients'] = NumericArray(model['coefficients'], [2*terms+1, 1])
    registration = context.host.registered_operation_snapshot(API, OPERATION)
    entry = registration['entry_source']
    backend = {r['path']:context.files[str(ROOT/r['path'])][1] for r in context.backend['framework_files']}
    if (not registration['provider_enabled'] or registration['provider_id'] != 'math.numeric'
            or backend.get(entry['relative_path']) != entry['raw_sha256']):
        fail('RegistrationChanged', 'The original registered Numeric Fourier evaluator is unavailable.')
    context.assert_current()
    context.host.call('::GX::FunctionObject::_check', admitted.token)
    raw = context.host.invoke_registered(API, OPERATION, [model, NumericArray(x, [count,1])])
    if set(raw) != {'x','y','points'}:
        fail('EvaluationCorrespondence', 'The Fourier evaluation requires the original Numeric X/Y point result.')
    result_x = values(raw['x'], (count,1))
    result_y = values(raw['y'], (count,1))
    points = values(raw['points'], (count,2))
    if (packed(x) != packed(result_x) or packed(points[:,0]) != packed(result_x)
            or packed(points[:,1]) != packed(result_y)):
        fail('EvaluationCorrespondence', 'The Numeric point pairs differ from the requested or returned coordinates.')
    result = dict(schema='gxtxt.retained-fourier.binary64-result.v1',
                  coordinate_unit=characterization['time_unit'], unit=characterization['response_unit'],
                  xq=NumericArray(result_x.copy(), [count,1]), yq=NumericArray(result_y.copy(), [count,1]))
    receipt = dict(schema='gxtxt.retained-fourier.evaluation.v1', registered_execution_performed=True,
                   numeric_operation=OPERATION, numeric_source_sha256=entry['raw_sha256'],
                   profile_sha256=admitted['receipt'].get('read_contract',admitted['receipt'])['profile_sha256'],
                   unit_context_sha256=admitted['receipt']['unit_context_sha256'],
                   review_sha256=publication['review_sha256'], retained_order=retained, fit_order=terms,
                   query_values_sha256=sha256(packed(result_x)).hexdigest(),
                   result_values_sha256=sha256(packed(result_y)).hexdigest())
    if context.host.core_service == 'mathematical-algebra':
        receipt.update(observation_bounds=characterization['observation_bounds'],
                       reconstruction_bounds=characterization['display_bounds'])
    return FourierEvaluation(context, registration, result, receipt)
