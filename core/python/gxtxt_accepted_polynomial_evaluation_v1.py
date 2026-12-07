"""Evaluate a canonical accepted fit through the original registered Numeric owner."""
# SPDX-License-Identifier: GPL-3.0-or-later
from hashlib import sha256
import math
import struct

import numpy as np

from gxtxt_function_execution_v1 import fail
from gxtxt_script_bridge_server import ROOT, NumericArray, decode_value, encode_value

API = 'NUMERIC_API_v1'
OPERATION = 'model_query'
NUMERIC_SOURCE = 'plugins/modules/math.numeric/api/octave/gxtxt_numeric_model_query_v1.m'


def _packed(array):
    return array.astype('<f8' if array.dtype != np.bool_ else '?', copy=False).tobytes(order='F')


def _array(value, shape, dtype='float64'):
    if shape == (1, 1) and type(value) is (float if dtype == 'float64' else bool):
        result = np.asarray([[value]], dtype=dtype)
    elif isinstance(value, NumericArray) and value.dtype == dtype and tuple(value.shape) == shape:
        result = value.values.reshape(shape, order='F')
    else:
        fail('EvaluationCorrespondence', 'The registered Numeric query changed an expected sample type or shape.')
    if not np.isfinite(result).all():
        fail('EvaluationCorrespondence', 'The registered Numeric query returned a nonfinite sample.')
    return result


class AcceptedPolynomialEvaluation(dict):
    def __init__(self, context, registration, result, receipt):
        super().__init__(result=result, receipt=receipt)
        self.context = context
        self.registration = registration
        self.vectors = {name: _packed(value.values) for name, value in result.items()
                        if isinstance(value, NumericArray)}

    def validate_wire(self, wire):
        self.context.assert_current()
        if self.context.host.registered_operation_snapshot(API, OPERATION) != self.registration:
            fail('RegistrationChanged', 'The original Numeric model-query registration changed during delivery.')
        fields = wire.get('fields', {})
        if (wire.get('kind') != 'struct' or set(fields) != {'result', 'receipt'} or
                fields['receipt'] != encode_value(self['receipt'])):
            fail('Protocol', 'The accepted-fit result lost its scientific receipt.')
        result = fields['result']
        if result.get('kind') != 'struct' or set(result.get('fields', {})) != self['result'].keys():
            fail('Protocol', 'The accepted-fit result lost its original fields.')
        for key, node in result['fields'].items():
            original = self['result'][key]
            if key in self.vectors:
                if node.get('kind') != 'numeric_array' or 'binary_path' in node:
                    fail('Protocol', 'Accepted-fit samples require original typed binary transport.')
                value = _array(decode_value(node), tuple(original.shape), original.dtype)
                if _packed(value) != self.vectors[key]:
                    fail('Protocol', 'The delivered accepted-fit samples differ from the registered Numeric result.')
            elif node != encode_value(original):
                fail('Protocol', 'The delivered accepted-fit metadata changed.')


def evaluate(admitted, queries, *, tangent=False):
    context, source, owner = admitted.context, admitted.source, admitted.owner
    handoff = owner._handoff(source)
    axes = handoff['axes']
    model = handoff['model']
    training = handoff['training_domain']
    lower, upper = handoff['evaluation_domain']
    x = queries.values.reshape(-1, 1)
    count = len(x)
    pchip = context.provider == 'function.accepted_pchip_v1'
    exponential = context.provider == 'function.accepted_exponential_v1'
    if pchip:
        if tangent:
            fail('OperationUnavailable', 'Model tangents require a stored accepted linear or polynomial fit.')
        retained_blocks = source['definition']['retained_model']['blocks']
        terms = next(row['shape'][1] for row in retained_blocks if row['block_id'] == 'source_x')
    elif exponential:
        terms = 3
    else:
        terms = model['degree'] + 1
    budgets = source['evaluation_policy']['budgets']
    work = 64*terms + count*(4*terms.bit_length()+32) if pchip else count*(4*terms+10)
    retained = 8*(count*24 + terms*(16 if pchip else 3))
    if tangent:
        # The model owner also differentiates scaled coefficients, evaluates them,
        # and projects tangent components and validity masks into physical axes.
        work += terms + count * (4*terms + 16)
        retained += 8 * (2*terms + 12*count)
    if (terms > budgets['max_terms'] or work > budgets['max_primitive_work']
            or retained > budgets['max_retained_bytes']):
        fail('EvaluationBudget', 'The requested samples exceed the retained accepted-fit budget.')
    if np.any(x < lower) or np.any(x > upper):
        fail('QueryDomain', 'Query coordinates must lie inside the admitted physical evaluation interval.')
    outside = (x < training[0]) | (x > training[1])
    policy = 'allow' if np.any(outside) else 'error'
    translation = [model['delta_u'], model['delta_v']]
    orientation = handoff['orientation']
    state = model['query_json'] if exponential else model['state_json']
    args = [state, NumericArray(x, [count,1]), dict(
        orientation=orientation, translation=NumericArray(translation,[2,1]),
        domain=NumericArray(training,[2,1]), extrapolation=policy, derivative=tangent)]
    registration = context.host.registered_operation_snapshot(API, OPERATION)
    entry = registration['entry_source']
    backend = {r['path']: r for r in context.backend['framework_files']}
    actor = backend.get(NUMERIC_SOURCE, {})
    if (not registration['provider_enabled'] or registration['provider_kind'] != 'module'
            or registration['provider_id'] != 'math.numeric' or registration['api_version'] != 1
            or context.files.get(str(ROOT/entry['relative_path']), (None, None))[1] != entry['raw_sha256']
            or actor.get('sha256') != owner.numeric['content_sha256']):
        fail('RegistrationChanged', 'The original registered accepted-fit Numeric actor is unavailable.')
    context._framework(NUMERIC_SOURCE, actor['size'], actor['sha256'])
    context.assert_current()
    context.host.call('::GX::FunctionObject::_check', admitted.token)
    host = context.host
    previous = getattr(host, '_accepted_polynomial_query', None)
    host._accepted_polynomial_query = args
    try:
        raw = host.invoke_registered(API, OPERATION, args)
    finally:
        host._accepted_polynomial_query = previous
    if (not isinstance(raw, dict) or raw.get('schema') != 'gxtxt.model_query.v1'
            or raw.get('orientation') != orientation or raw.get('extrapolation') != policy
            or any(raw.get(key) is not False for key in ('fit_performed','uncertainty_available','parametric'))):
        fail('EvaluationCorrespondence', 'Numeric did not return the original fixed physical model query.')
    predictor = _array(raw.get('query'), (count,1))
    response = _array(raw.get('predicted'), (count,1))
    points = _array(raw.get('points'), (count,2))
    flags = _array(raw.get('is_extrapolated'), (count,1), 'bool')
    independent_column = 0 if orientation == 'y_of_x' else 1
    if (_packed(predictor) != _packed(x) or _packed(points[:,independent_column]) != _packed(predictor)
            or _packed(points[:,1-independent_column]) != _packed(response)
            or not np.array_equal(flags,outside)
            or _packed(_array(raw.get('domain'),(2,1))) != _packed(np.asarray(training,dtype=np.float64))
            or _packed(_array(raw.get('translation'),(2,1))) != _packed(np.asarray(translation,dtype=np.float64))):
        fail('EvaluationCorrespondence', 'Numeric altered the original query, physical coordinates, domain or translation.')
    context.assert_current()
    host.call('::GX::FunctionObject::_check', admitted.token)
    profile = {'function.accepted_pchip_v1':'accepted-pchip',
               'function.accepted_exponential_v1':'accepted-exponential'}.get(context.provider,'accepted-polynomial')
    result = dict(schema=f'gxtxt.{profile}.binary64-result.v1',
                  orientation=orientation, coordinate_unit=axes[axes['independent_axis']]['unit'],
                  unit=axes[axes['response_axis']]['unit'],
                  xq=NumericArray(predictor.copy(),[count,1]), yq=NumericArray(response.copy(),[count,1]),
                  physical_points=NumericArray(points.reshape(-1,order='F').copy(),[count,2]),
                  is_extrapolated=NumericArray(flags.copy(),[count,1],dtype='bool'))
    admission = admitted['receipt']
    receipt = dict(schema=f'gxtxt.{profile}.evaluation.v1',registered_execution_performed=True,
                   numeric_operation=OPERATION,numeric_source_sha256=entry['raw_sha256'],
                   numeric_actor_sha256=actor['sha256'],fit_state_sha256=model['state_sha256'],
                   profile_sha256=admission.get('read_contract',admission)['profile_sha256'],
                   unit_context_sha256=admission['unit_context_sha256'],
                   training_domain=training,evaluation_domain=[lower,upper],
                   query_values_sha256=sha256(_packed(predictor)).hexdigest(),
                   result_values_sha256=sha256(_packed(response)).hexdigest())
    if tangent:
        field = 'derivative' if orientation == 'y_of_x' else 'inverse_derivative'
        valid = _array(raw.get(field + '_valid'), (count, 1), 'bool')
        if raw.get('derivative_method') != 'analytic_scaled_polynomial' or not valid.all():
            fail('TangentUnavailable', 'Numeric could not determine a finite analytical fitted-response tangent at every requested coordinate.')
        slopes = _array(raw.get('model_response_derivative'), (count, 1))
        if _packed(slopes) != _packed(_array(raw.get(field), (count, 1))):
            fail('EvaluationCorrespondence', 'The fitted-response tangent differs from its original physical axis projection.')
        numerator, denominator = result['unit'], result['coordinate_unit']
        units = owner.authority.arithmetic('/', numerator, denominator)
        result.update(schema='gxtxt.accepted-polynomial.tangent-result.v1',
                      model_tangents=NumericArray(slopes.copy(), [count, 1]),
                      tangent_unit=dict(numerator=numerator, denominator=denominator,
                                        dimension_key=units['dimension_key']))
        receipt.update(schema='gxtxt.accepted-polynomial.tangent-evaluation.v1',
                       tangent_method=raw['derivative_method'],
                       model_tangents_sha256=sha256(_packed(slopes)).hexdigest())
    return AcceptedPolynomialEvaluation(context,registration,result,receipt)


ANALYSIS = 'expression_analyze'
ANALYSIS_SOURCE = 'plugins/modules/math.numeric/api/octave/gxtxt_numeric_expression_v1.m'
INTEGRATE = 'integrate'
POLYNOMIAL_EVALUATE = 'polynomial_evaluate'
NUMERIC_KERNEL = 'plugins/modules/math.numeric/api/octave/gxtxt_numeric_v1.m'
NUMERIC_OWNER = 'plugins/modules/math.numeric/api/numeric_api_v1.tcl'


def _study_bounds(source, request, lower, upper):
    symbols = {row['id']: row for row in source['symbols']}
    units = tuple(symbols[key]['type']['unit']['unit_id'] for key in ('x', 'y'))
    if request['coordinate_unit'] != units[0]:
        fail('StudyUnit', 'Use the original fitted predictor Unit.')
    domain = source['domains']['admitted_evaluation']
    region, = domain['representation']['regions']
    interval, = region['intervals']
    admitted = [struct.unpack('>d', bytes.fromhex(interval[key]['value']['bits']))[0]
                for key in ('lower', 'upper')]
    if not admitted[0] <= lower < upper <= admitted[1]:
        fail('StudyDomain', 'The Study must remain inside the original admitted evaluation interval.')
    return symbols, units


def _study_request(source, request):
    def coefficient(value):
        return struct.unpack('>d', bytes.fromhex(value['bits']))[0]

    required = {'mode', 'minimum', 'maximum', 'coordinate_unit'}
    allowed = required | {'x_tolerance', 'response_tolerance', 'expected_dataset_revision'}
    if type(request) is not dict or not required <= request.keys() <= allowed:
        fail('StudyArguments', 'Choose roots or extrema, both physical bounds, and the fitted coordinate Unit.')
    mode = request['mode']
    lower, upper = request['minimum'], request['maximum']
    xtol = request.get('x_tolerance', 1e-9)
    ytol = request.get('response_tolerance', 1e-9)
    if (mode not in ('roots', 'extrema')
            or any(type(v) not in (int, float) or not math.isfinite(v) for v in (lower, upper, xtol, ytol))
            or lower >= upper or xtol <= 0 or ytol <= 0):
        fail('StudyArguments', 'Enter finite increasing bounds and positive physical tolerances.')
    symbols, units = _study_bounds(source, request, lower, upper)
    scalars = {key: coefficient(symbols[key]['declared_assignment']['value'])
               for key in (item['symbol_id'] for item in source['constants'])}
    coordinate = '((x+delta_u-center)/scale)' if 'scale' in scalars else '(x+delta_u)'
    expression = 'q0'
    for index, parameter in enumerate(source['parameters']):
        key = parameter['symbol_id']
        scalars[key] = coefficient(parameter['value']['value'])
        if index:
            expression = f'({expression}*{coordinate}+{key})'
    # Apply the stored physical magnitudes directly, including both
    # translations. Converting them as affine Units would change the fit.
    query = dict(mode=mode, expression=f'{expression}-delta_v', variable='x',
        interval=NumericArray([lower, upper], [2, 1]), symbols=scalars,
        symbol_units=dict.fromkeys(('x', *scalars), '1'))
    budgets = source['evaluation_policy']['budgets']
    term_count = len(source['parameters'])
    # Reserve enough for all reported coordinates plus endpoints to be
    # reevaluated with the original model and its analytical tangent.
    max_checks = 3 * 129
    check_work = term_count + max_checks * (8 * term_count + 26)
    bound = min(8192, budgets['max_samples'] - max_checks,
                (budgets['max_primitive_work'] - check_work) // (4 * term_count + 10))
    if bound < 129 or budgets['max_samples'] < max_checks:
        fail('EvaluationBudget', 'The stored accepted-fit budget cannot support this bounded study.')
    return query, dict(sample_count=129, max_evaluations=bound, max_iterations=128,
                       x_tolerance=xtol, response_tolerance=ytol), units


def _study_vector(value):
    values = value.values if isinstance(value, NumericArray) else value
    result = np.asarray(values, dtype=np.float64).reshape(-1)
    if not np.isfinite(result).all():
        fail('StudyCorrespondence', 'The original bounded solver returned nonfinite coordinates.')
    return result


class AcceptedPolynomialStudy(dict):
    """Keep the original fitted source and both actors held through delivery."""
    def __init__(self, admitted, registration, evaluation, result):
        super().__init__(result)
        self.admitted = admitted
        self.registration = registration
        self.evaluation = evaluation

    def validate_wire(self, encoded):
        if encoded != encode_value(dict(self)):
            fail('Protocol', 'The study changed during typed delivery.')
        self.evaluation.validate_wire(encode_value(dict(self.evaluation)))
        context = self.admitted.context
        if context.host.registered_operation_snapshot(API, self.registration['operation_id']) != self.registration:
            fail('RegistrationChanged', 'The original Numeric study operation changed during delivery.')
        context.host.call('::GX::FunctionObject::_check', self.admitted.token)
        context.remaining_ms()


def _integral_study(admitted, dataset_id, request):
    required = {'mode', 'minimum', 'maximum', 'coordinate_unit'}
    if not required <= request.keys() <= required | {'expected_dataset_revision'}:
        fail('StudyArguments', 'An integral requires finite bounds and the original predictor Unit.')
    lower, upper = request['minimum'], request['maximum']
    if (any(type(v) not in (int, float) or not math.isfinite(v) for v in (lower, upper))
            or lower >= upper or not math.isfinite(upper - lower)):
        fail('StudyArguments', 'Enter finite increasing integral bounds with a finite span.')
    context, source, owner = admitted.context, admitted.source, admitted.owner
    _, (x_unit, y_unit) = _study_bounds(source, request, lower, upper)
    unit_plan = owner.authority.arithmetic('*', y_unit, x_unit)

    host = context.host
    registration = host.registered_operation_snapshot(API, INTEGRATE)
    known = {row['path']: row for row in context.backend['framework_files']}
    entry = registration['entry_source']
    if (not registration['provider_enabled'] or registration['provider_kind'] != 'module'
            or registration['provider_id'] != 'math.numeric' or registration['api_version'] != 1
            or context.files.get(str(ROOT/entry['relative_path']), (None, None))[1] != entry['raw_sha256']):
        fail('RegistrationChanged', 'The original registered Numeric integration is unavailable.')
    for path in (NUMERIC_OWNER, NUMERIC_KERNEL):
        member = known.get(path)
        if member is None:
            fail('RegistrationChanged', 'The retained backend lacks the original Numeric integration owner.')
        context._observe_framework_member(path)

    sample_count = 513
    coarse_count = (sample_count + 1) // 2
    budgets = source['evaluation_policy']['budgets']
    terms = len(source['parameters'])
    # Retain the model-query reservation plus nested-grid trapezoids and their
    # bounded coordinate/response copies for the Original Numeric calls.
    work = sample_count * (4 * terms + 10) + 6 * (sample_count + coarse_count)
    retained = 8 * (sample_count * 24 + terms * 3 + 2 * (sample_count + coarse_count))
    if (sample_count > budgets['max_samples'] or work > budgets['max_primitive_work']
            or retained > budgets['max_retained_bytes']):
        fail('EvaluationBudget', 'The fixed integral grids exceed the retained Study budget.')
    grid = np.linspace(lower, upper, sample_count, dtype=np.float64)
    if not np.isfinite(grid).all() or not np.all(grid[1:] > grid[:-1]):
        fail('StudyResolution', 'The bounds cannot support the fixed, strictly ordered binary64 grid.')
    evaluation = evaluate(admitted, NumericArray(grid, [sample_count, 1]))
    values = evaluation['result']
    if (values['coordinate_unit'], values['unit']) != (x_unit, y_unit):
        fail('StudyCorrespondence', 'The retained evaluator disagrees with the integral Units.')
    response = values['yq'].values.reshape(-1)
    estimates = []
    for stride in (2, 1):
        xx, yy = grid[::stride], response[::stride]
        count = len(xx)
        host.call('::GX::FunctionObject::_check', admitted.token)
        context.remaining_ms()
        numeric = host.invoke_registered(API, INTEGRATE,
            [NumericArray(xx.copy(), [count, 1]), NumericArray(yy.copy(), [count, 1])])
        raw = numeric['value']
        if (numeric['method'] != 'trapezoidal' or numeric['kernel'] != 'octave.trapz'
                or numeric['n'] != count or numeric['x_min'] != lower or numeric['x_max'] != upper
                or type(raw) not in (int, float) or not math.isfinite(raw)):
            fail('StudyCorrespondence', 'The original Numeric integral did not describe the submitted samples.')
        estimate = raw * unit_plan['left_scale'] * unit_plan['right_scale']
        if not math.isfinite(estimate):
            fail('StudyResolution', 'The integral is not finite in the admitted product Unit.')
        estimates.append(dict(sample_count=count, value=estimate, original_value=raw))

    coarse, fine = estimates
    difference = abs(fine['value'] - coarse['value'])
    if not math.isfinite(difference):
        fail('StudyResolution', 'The sampling refinement difference is not finite.')
    flags = values['is_extrapolated'].values.reshape(-1)
    endpoints = [dict(x=float(grid[i]), response=float(response[i]), training_extrapolation=bool(flags[i]))
                 for i in (0, -1)]
    receipt = admitted['receipt']
    result = dict(schema='gxtxt.accepted-polynomial.study.v1', mode='integral',
        status='sampled_integral_estimate', dataset_id=dataset_id,
        dataset_revision=receipt['dataset_revision'], carrier_sha256=receipt['carrier_sha256'],
        source_definition_sha256=receipt['source_definition_sha256'], identity=source['identity'],
        provider_id=context.provider, manifest_sha256=source['provider']['manifest_sha256'],
        profile_sha256=receipt.get('read_contract', receipt)['profile_sha256'],
        unit_context_sha256=receipt['unit_context_sha256'], coordinate_unit=x_unit, response_unit=y_unit,
        interval=[lower, upper], endpoints=endpoints,
        integral=dict(value=fine['value'], unit=unit_plan['output_unit'], unit_plan=unit_plan,
            signed=True, method='trapezoidal', kernel='octave.trapz', coarse=coarse, fine=fine,
            refinement_difference=difference, qualification='observed_difference_is_not_an_error_bound',
            outside_training_sample_count=int(np.count_nonzero(flags))),
        quadrature=dict(operation=INTEGRATE, actor_sha256=known[NUMERIC_KERNEL]['sha256'],
            entry_sha256=entry['raw_sha256'], owner_sha256=known[NUMERIC_OWNER]['sha256']),
        evaluation_receipt=evaluation['receipt'])
    return AcceptedPolynomialStudy(admitted, registration, evaluation, result)


def _shape_study(admitted, dataset_id, request):
    required = {'mode', 'minimum', 'maximum', 'coordinate_unit'}
    if not required <= request.keys() <= required | {'metric', 'expected_dataset_revision'}:
        fail('StudyArguments', 'Shape requires finite bounds and the original predictor Unit.')
    lower, upper = request['minimum'], request['maximum']
    if (any(type(v) not in (int, float) or not math.isfinite(v) for v in (lower, upper))
            or lower >= upper or not math.isfinite(upper - lower)):
        fail('StudyArguments', 'Enter finite increasing shape bounds with a finite span.')
    metric = request.get('metric')
    if 'metric' in request and metric != 'equal_scale_euclidean':
        fail('StudyArguments', 'The supported shape metric is equal_scale_euclidean.')
    context, source, owner = admitted.context, admitted.source, admitted.owner
    _, (x_unit, y_unit) = _study_bounds(source, request, lower, upper)
    denominator = owner.authority.power(x_unit, 2, 1)
    unit_plan = owner.authority.arithmetic('/', y_unit, denominator['output_unit'])
    second_unit = dict(numerator=y_unit, denominator=x_unit, denominator_power=2,
                       dimension_key=unit_plan['dimension_key'])
    curvature = dict(status='unavailable', metric=metric or 'unspecified')
    if (x_unit, y_unit) != ('1', '1'):
        curvature['reason'] = 'equal_scale_euclidean_requires_two_unit_1_axes'
    elif metric is None:
        curvature['reason'] = 'explicit_equal_scale_euclidean_metric_required'
    else:
        curvature.update(status='evaluated', unit='1', method='unsigned_graph_curvature')
    has_curvature = curvature['status'] == 'evaluated'

    handoff = owner._handoff(source)
    retained_model = handoff['model']
    model = {'coefficients': retained_model['coefficients']}
    if retained_model['scaled_coefficients'] is not None:
        model.update((key, retained_model[key]) for key in ('scaled_coefficients', 'x_center', 'x_scale'))
    count = 129
    terms = retained_model['degree'] + 1
    budgets = source['evaluation_policy']['budgets']
    # Cover both polynomial queries, optional tangents and the retained trace.
    if (2 * count > budgets['max_samples'] or terms > budgets['max_terms'] or
            2 * terms + count * (16 * terms + 64) > budgets['max_primitive_work'] or
            8 * (8 * terms + 52 * count) > budgets['max_retained_bytes']):
        fail('EvaluationBudget', 'The fixed shape grid exceeds the retained Study budget.')
    grid = np.linspace(lower, upper, count, dtype=np.float64)
    with np.errstate(over='ignore', invalid='ignore'):
        shifted = grid + retained_model['delta_u']
    if (not np.isfinite(shifted).all() or not np.all(grid[1:] > grid[:-1]) or
            not np.all(shifted[1:] > shifted[:-1])):
        fail('StudyResolution', 'The interval cannot support the fixed ordered binary64 grid in the fitted coordinates.')

    host = context.host
    registration = host.registered_operation_snapshot(API, POLYNOMIAL_EVALUATE)
    entry = registration['entry_source']
    known = {row['path']: row for row in context.backend['framework_files']}
    if (not registration['provider_enabled'] or registration['provider_kind'] != 'module'
            or registration['provider_id'] != 'math.numeric' or registration['api_version'] != 1
            or context.files.get(str(ROOT/entry['relative_path']), (None, None))[1] != entry['raw_sha256']):
        fail('RegistrationChanged', 'The original registered Numeric polynomial evaluation is unavailable.')
    for path in (NUMERIC_OWNER, NUMERIC_KERNEL):
        member = known.get(path)
        if member is None:
            fail('RegistrationChanged', 'The retained backend lacks the original Numeric polynomial owner.')
        context._observe_framework_member(path)
    evaluation = evaluate(admitted, NumericArray(grid, [count, 1]), tangent=has_curvature)
    values = evaluation['result']
    if (values['coordinate_unit'], values['unit']) != (x_unit, y_unit):
        fail('StudyCorrespondence', 'The retained evaluator disagrees with the shape Units.')
    context.remaining_ms()
    raw = host.invoke_registered(API, POLYNOMIAL_EVALUATE,
        [model, NumericArray(shifted, [count, 1]), dict(derivative_order=2)])
    context.assert_current()
    host.call('::GX::FunctionObject::_check', admitted.token)
    if (not isinstance(raw, dict) or set(raw) != {'xq', 'yq', 'degree', 'derivative_order'}
            or raw['degree'] != retained_model['degree'] or raw['derivative_order'] != 2
            or _packed(_array(raw['xq'], (count, 1))) != _packed(shifted)):
        fail('StudyCorrespondence', 'The original Numeric polynomial query did not return the submitted coordinates and derivative order.')
    second = _array(raw['yq'], (count, 1)).reshape(-1)
    flags = values['is_extrapolated'].values.reshape(-1)
    significant = np.flatnonzero(second)
    brackets = [
        dict(interval=[float(grid[i]), float(grid[j])],
             second_derivative=[float(second[i]), float(second[j])],
             kind='concave_down_to_up' if second[i] < 0 else 'concave_up_to_down',
             training_extrapolation=bool(flags[i] or flags[j]))
        for i, j in zip(significant[:-1], significant[1:], strict=True)
        if (second[i] < 0) != (second[j] < 0)
    ]
    samples = dict(x=grid.tolist(), response=values['yq'].values.tolist(),
                   second_derivative=second.tolist(), training_extrapolation=flags.tolist())
    if has_curvature:
        slope = values['model_tangents'].values
        norm = np.hypot(1., slope)
        samples.update(first_derivative=slope.tolist(),
                       curvature=(np.abs(second) / norm / norm / norm).tolist())
    receipt = admitted['receipt']
    result = dict(schema='gxtxt.accepted-polynomial.study.v1', mode='shape',
        status='bounded_shape_samples', dataset_id=dataset_id,
        dataset_revision=receipt['dataset_revision'], carrier_sha256=receipt['carrier_sha256'],
        source_definition_sha256=receipt['source_definition_sha256'], identity=source['identity'],
        provider_id=context.provider, manifest_sha256=source['provider']['manifest_sha256'],
        profile_sha256=receipt.get('read_contract', receipt)['profile_sha256'],
        unit_context_sha256=receipt['unit_context_sha256'],
        coordinate_unit=x_unit, response_unit=y_unit, interval=[lower, upper],
        second_derivative_unit=second_unit, curvature=curvature, samples=samples,
        candidates=brackets, completeness='finite_sampling_is_not_a_completeness_proof',
        derivative=dict(operation=POLYNOMIAL_EVALUATE, order=2, method='analytic_retained_polynomial',
            actor_sha256=known[NUMERIC_KERNEL]['sha256'], owner_sha256=known[NUMERIC_OWNER]['sha256'],
            entry_sha256=entry['raw_sha256'], fitted_query_sha256=sha256(_packed(shifted)).hexdigest(),
            values_sha256=sha256(_packed(second)).hexdigest()),
        evaluation_receipt=evaluation['receipt'])
    return AcceptedPolynomialStudy(admitted, registration, evaluation, result)


def study(host, dataset_id, request, started_at):
    from gxtxt_function_object_host_v1 import _end, read

    admitted = read(host, None, dataset_id, started_at, bridge_operation='study_accepted_polynomial')
    try:
        context, source = admitted.context, admitted.source
        receipt = admitted['receipt']
        if context.provider != 'function.accepted_polynomial_v1' or not receipt['sample_evaluation_available']:
            fail('StudyUnavailable', 'Choose an admitted accepted Curve Fitter polynomial with original sample evaluation.')
        if type(request) is dict and 'expected_dataset_revision' in request:
            if request['expected_dataset_revision'] != receipt['dataset_revision']:
                fail('SourceChanged', 'The selected fit changed. Choose its current Dataset again.')
        context.deadline = min(context.deadline, started_at + source['evaluation_policy']['budgets']['timeout_ms']/1000.)
        if type(request) is dict and request.get('mode') == 'shape':
            return _shape_study(admitted, dataset_id, request)
        if type(request) is dict and request.get('mode') == 'integral':
            return _integral_study(admitted, dataset_id, request)
        query, options, (x_unit, y_unit) = _study_request(source, request)
        registration = host.registered_operation_snapshot(API, ANALYSIS)
        entry = registration['entry_source']
        known = {row['path']: row for row in context.backend['framework_files']}
        actor = known.get(ANALYSIS_SOURCE)
        if (not registration['provider_enabled'] or registration['provider_kind'] != 'module'
                or registration['provider_id'] != 'math.numeric' or registration['api_version'] != 1 or not actor
                or context.files.get(str(ROOT/entry['relative_path']), (None, None))[1] != entry['raw_sha256']):
            fail('RegistrationChanged', 'The original bounded expression solver is unavailable.')
        context._observe_framework_member(ANALYSIS_SOURCE)
        context.assert_current()
        solver = host.invoke_registered(API, ANALYSIS, [query, options])
        context.assert_current()
        host.call('::GX::FunctionObject::_check', admitted.token)
        bounds = query['interval'].values.reshape(-1)
        mode = query['mode']
        if (solver['schema'] != 'gxtxt.numeric_expression_analysis.v1' or solver['mode'] != mode
                or solver['expression'] != query['expression'] or solver['variable'] != 'x'
                or solver['variable_unit'] != '1' or solver['response_unit'] != '1'
                or not np.array_equal(_study_vector(solver['interval']), bounds)
                or solver['completeness'] != 'finite_sampling_is_not_a_completeness_proof'):
            fail('StudyCorrespondence', 'The original solver did not return this bounded request.')
        roots = mode == 'roots'
        candidates = _study_vector(solver['roots' if roots else 'extrema_x'])
        kinds = solver['root_kinds' if roots else 'extrema_kinds']
        if (len(candidates) != len(kinds) or len(candidates) > 385
                or np.any(candidates < bounds[0]) or np.any(candidates > bounds[1])
                or not roots and np.any((candidates == bounds[0]) | (candidates == bounds[1]))):
            fail('StudyCorrespondence', 'The original solver returned invalid or out-of-domain candidates.')
        points = np.concatenate((bounds, candidates))
        evaluation = evaluate(admitted, NumericArray(points, [len(points), 1]), tangent=not roots)
        values = evaluation['result']
        if values['coordinate_unit'] != x_unit or values['unit'] != y_unit:
            fail('StudyCorrespondence', 'The accepted model and its Study Units differ.')
        y = values['yq'].values.reshape(-1)
        flags = values['is_extrapolated'].values.reshape(-1)
        rows = []
        for i, (x, kind) in enumerate(zip(candidates, kinds, strict=True), start=2):
            row = dict(x=float(x), response=float(y[i]), kind=kind, training_extrapolation=bool(flags[i]))
            if roots:
                row['original_residual_verified'] = bool(abs(y[i]) <= options['response_tolerance'])
            else:
                row['original_tangent'] = float(values['model_tangents'].values[i])
            rows.append(row)
        result = dict(schema='gxtxt.accepted-polynomial.study.v1', dataset_id=dataset_id,
            dataset_revision=receipt['dataset_revision'], carrier_sha256=receipt['carrier_sha256'],
            source_definition_sha256=receipt['source_definition_sha256'], identity=source['identity'],
            provider_id=context.provider, manifest_sha256=source['provider']['manifest_sha256'],
            profile_sha256=receipt.get('read_contract',receipt)['profile_sha256'],
            unit_context_sha256=receipt['unit_context_sha256'],
            coordinate_unit=x_unit, response_unit=y_unit, interval=bounds.tolist(), mode=mode,
            status=solver['status'], completeness=solver['completeness'], candidates=rows,
            endpoints=[dict(x=float(x), response=float(v), training_extrapolation=bool(f))
                       for x, v, f in zip(bounds, y[:2], flags[:2], strict=True)],
            solver=dict(operation=ANALYSIS, actor_sha256=actor['sha256'], evaluations=solver['function_evaluations'],
                        failures=solver['failures'], options=options), evaluation_receipt=evaluation['receipt'])
        if not roots:
            result['tangent_unit'] = values['tangent_unit']
        return AcceptedPolynomialStudy(admitted, registration, evaluation, result)
    except BaseException:
        _end(host, admitted.token)
        raise


INTERSECTIONS = 'study_accepted_polynomial_intersections'


def _intersection_receipt(item, host):
    receipt = item['receipt']
    source = item.source
    return dict(dataset_id=receipt['dataset_id'], dataset_revision=receipt['dataset_revision'],
        carrier_sha256=receipt['carrier_sha256'], source_definition_sha256=receipt['source_definition_sha256'],
        manifest_sha256=source['provider']['manifest_sha256'],
        profile_sha256=receipt.get('read_contract',receipt)['profile_sha256'],
        scientific_identity=source['identity'], unit_context_sha256=receipt['unit_context_sha256'],
        portable_revision=item.context._text(host.call('::GX::_datasetRevisionPortableFromToken',receipt['dataset_revision'])))


class AcceptedPolynomialIntersections(dict):
    """Keep joint source and solver evidence through typed Bridge delivery."""
    def __init__(self, result, host, entries, carriers, registration, deadline):
        super().__init__(result)
        self.host = host
        self.entries = tuple(entries)
        self.carriers = tuple(carriers)
        self.registration = registration
        self.deadline = deadline

    def check_pair(self):
        import time

        if time.monotonic() >= self.deadline:
            fail('BudgetExceeded', 'The bounded pair Study exceeded its aggregate wall-time allowance.')
        self.host.tcl.call('::GX::datasetAuthorityTransaction', self.host.session,
            '::GX::FunctionObject::_checkAlgebraOperands', self.host.session, self.entries, self.carriers)
        if self.host.registered_operation_snapshot(API, ANALYSIS) != self.registration:
            fail('RegistrationChanged', 'The original bounded intersection solver changed.')
        if time.monotonic() >= self.deadline:
            fail('BudgetExceeded', 'The bounded pair Study exceeded its aggregate wall-time allowance.')

    def validate_wire(self, encoded):
        if encoded != encode_value(dict(self)):
            fail('Protocol', 'The pair Study changed during typed delivery.')
        self.check_pair()


def _pair_plan(host, source, target):
    try:
        row = host.as_dict(host.call('::GX::unitRegistryHomogeneousCoordinatePlan',source,target))
        scale = float(row['scale'])
        if (row['schema'] != 'gxtxt.homogeneous_coordinate_plan.v1' or row['source_unit'] != source
                or row['target_unit'] != target or not np.isfinite(scale) or scale <= 0
                or float(row['offset']) != 0):
            raise ValueError('Invalid original proportional Unit conversion.')
        return dict(source_unit=source,target_unit=target,dimension_key=row['dimension_key'],scale=scale)
    except Exception as error:
        fail('StudyUnit', 'The original Unit Registry requires physically compatible proportional Units.')


def intersections(host, left_id, right_id, request, started_at):
    import math
    import re
    import struct

    from gxtxt_function_object_host_v1 import _end, _stage_start, evaluate_dataset, read

    if type(left_id) is not str or type(right_id) is not str or left_id == right_id:
        fail('StudyArguments', 'Choose two distinct accepted Curve Fitter polynomial Datasets.')
    if type(request) is not dict:
        fail('StudyArguments', 'Supply an explicit physical intersection interval and predictor Unit.')
    request = dict(request)
    expected = [request.pop('expected_left_revision',None),request.pop('expected_right_revision',None)]
    if 'mode' in request or 'expected_dataset_revision' in request:
        fail('StudyArguments', 'Use the ordered left and right revision fields for an intersection.')
    request['mode'] = 'roots'
    deadline = started_at + 150.
    inputs, entries, carriers, proofs, unit_contexts, domains, orientations = [], [], [], [], [], [], []
    registration = host.registered_operation_snapshot(API, ANALYSIS)
    source_actor = None
    original_units = []
    conversion = {}
    for dataset, selected in zip((left_id,right_id),expected,strict=True):
        # Release each original read before the next stage. Later canonical
        # evaluation uses a fresh original read instead of renewing a token.
        item = read(host,None,dataset,_stage_start(deadline),bridge_operation=INTERSECTIONS)
        try:
            context = item.context
            if context.provider != 'function.accepted_polynomial_v1' or not item['receipt']['sample_evaluation_available']:
                fail('StudyUnavailable', 'Both Datasets must be admitted accepted polynomials with original evaluation.')
            proof = _intersection_receipt(item,host)
            if selected is not None and selected != proof['dataset_revision']:
                fail('SourceChanged', 'One of the selected fitted Function revisions changed.')
            symbols = {row['id']:row for row in item.source['symbols']}
            local_units = tuple(symbols[key]['type']['unit']['unit_id'] for key in ('x','y'))
            original_units.append(local_units)
            local_request = request
            if len(original_units)==2:
                left_units = original_units[0]
                if item.source['unit_context'] != unit_contexts[0]:
                    fail('StudyUnit', 'Both fits must share their captured original Unit context.')
                conversion = dict(predictor_to_right=_pair_plan(host,left_units[0],local_units[0]),
                    predictor_to_left=_pair_plan(host,local_units[0],left_units[0]),
                    response_to_left=_pair_plan(host,local_units[1],left_units[1]))
                factor = conversion['predictor_to_right']['scale']
                local_request = dict(request,coordinate_unit=local_units[0],
                    minimum=request['minimum']*factor,maximum=request['maximum']*factor)
            inputs.append(_study_request(item.source,local_request))
            domain = item.source['domains']['admitted_evaluation']
            interval, = domain['representation']['regions'][0]['intervals']
            domains.append([struct.unpack('>d',bytes.fromhex(interval[k]['value']['bits']))[0]
                            for k in ('lower','upper')])
            orientations.append(domain['orientation'])
            unit_contexts.append(item.source['unit_context'])
            entry = registration['entry_source']
            known = {row['path']: row for row in context.backend['framework_files']}
            actor = known.get(ANALYSIS_SOURCE)
            if (not registration['provider_enabled'] or registration['provider_kind'] != 'module'
                    or registration['provider_id'] != 'math.numeric' or registration['api_version'] != 1 or not actor
                    or context.files.get(str(ROOT/entry['relative_path']), (None, None))[1] != entry['raw_sha256']
                    or source_actor is not None and actor != source_actor):
                fail('RegistrationChanged', 'The two sources do not share the original bounded solver.')
            context._observe_framework_member(ANALYSIS_SOURCE)
            context.assert_current()
            source_actor = actor
            entries.append(host.call('::GX::FunctionObject::_algebraOperand',item.token))
            carriers.append(item['function_uint8'].values.tobytes())
            proofs.append(proof)
        finally:
            _end(host,item.token)

    (query, options, units),(other, other_options, other_units)=inputs
    if orientations[0] != orientations[1]:
        fail('StudyUnit', 'Intersection requires the same original predictor/response orientation.')
    x_scale = conversion['predictor_to_right']['scale']
    back_scale = conversion['predictor_to_left']['scale']
    y_scale = conversion['response_to_left']['scale']
    common=[max(domains[0][0],domains[1][0]*back_scale),min(domains[0][1],domains[1][1]*back_scale)]
    identical = (x_scale==y_scale==1 and query['expression']==other['expression'] and all(
        struct.pack('>d',value)==struct.pack('>d',other['symbols'][key])
        for key,value in query['symbols'].items()))
    prefix = {name:'right_'+name for name in other['symbols']}
    substitutions = dict(prefix,x='(x*right_predictor_scale)')
    expression2 = re.sub(r'\b[A-Za-z_][A-Za-z_0-9]*\b',
                        lambda match:substitutions.get(match[0],match[0]),other['expression'])
    expression2 = f'({expression2})*right_response_scale'
    query.update(mode='intersections',expression2=expression2)
    query['symbols'].update({prefix[key]:value for key,value in other['symbols'].items()})
    query['symbols'].update(right_predictor_scale=x_scale,right_response_scale=y_scale)
    query['symbol_units'].update(dict.fromkeys((*prefix.values(),'right_predictor_scale','right_response_scale'),'1'))
    options['max_evaluations'] = min(options['max_evaluations'],other_options['max_evaluations'])
    hold = AcceptedPolynomialIntersections({},host,entries,carriers,registration,deadline)
    hold.check_pair()
    solver = host.invoke_registered(API,ANALYSIS,[query,options])
    hold.check_pair()
    bounds=query['interval'].values.reshape(-1)
    if (solver['schema'] != 'gxtxt.numeric_expression_analysis.v1' or solver['mode'] != 'intersections'
            or solver['expression'] != query['expression'] or solver['expression2'] != expression2
            or solver['variable_unit'] != '1' or solver['response_unit'] != '1'
            or not np.array_equal(_study_vector(solver['interval']),bounds)
            or solver['completeness'] != 'finite_sampling_is_not_a_completeness_proof'):
        fail('StudyCorrespondence', 'The original intersection solver did not return this bounded request.')
    candidates=_study_vector(solver['roots'])
    kinds=solver['root_kinds']
    if (len(candidates)!=len(kinds) or len(candidates)>385 or np.any(candidates<bounds[0])
            or np.any(candidates>bounds[1])):
        fail('StudyCorrespondence', 'The original solver returned invalid intersection candidates.')
    points=np.concatenate((bounds,candidates))
    values, flags, receipts = [], [], []
    for index,proof in enumerate(proofs):
        local_points=points if index==0 else points*x_scale
        evaluation=evaluate_dataset(host,proof['dataset_id'],NumericArray(local_points,[len(points),1]),_stage_start(deadline))
        try:
            dataset=evaluation['dataset']
            if (dataset['revision'] != proof['portable_revision'] or dataset['carrier_sha256'] != proof['carrier_sha256']
                    or dataset['definition_sha256'] != proof['source_definition_sha256']
                    or dataset['manifest_sha256'] != proof['manifest_sha256']
                    or dataset['source_profile_sha256'] != proof['profile_sha256']
                    or (dataset['input_unit'],dataset['output_unit']) != original_units[index]):
                fail('SourceChanged', 'A fitted Function changed before canonical ordinate reevaluation.')
            evaluation.validate_wire(encode_value(dict(evaluation)))
            checked=evaluation['evaluation']
            values.append(checked['result']['yq'].values.reshape(-1))
            flags.append(checked['result']['is_extrapolated'].values.reshape(-1))
            receipts.append(checked['receipt'])
        finally:
            _end(host,evaluation.admitted.token)
    hold.check_pair()
    rows=[]
    for index,x in enumerate(points):
        y1,right_original=(float(column[index]) for column in values)
        y2=right_original*y_scale
        residual=y1-y2
        if not math.isfinite(residual):
            fail('StudyCorrespondence', 'The canonical ordinate difference is not finite.')
        rows.append(dict(x=float(x),left_response=y1,right_response=y2,right_original_response=right_original,residual=residual,
            original_residual_verified=abs(residual)<=options['response_tolerance'],
            left_training_extrapolation=bool(flags[0][index]),right_training_extrapolation=bool(flags[1][index]),
            kind='endpoint' if index<2 else kinds[index-2]))
    qualification = 'bounded_numeric_candidates'
    if solver['status']=='indeterminate_sampled_zero':
        qualification='identical_recorded_evaluation_basis' if identical else 'sampled_near_zero_without_coincidence_proof'
    hold.update(schema='gxtxt.accepted-polynomial.intersections.v1',sources=proofs,
        coordinate_unit=units[0],response_unit=units[1],fit_orientation=orientations[0],
        interval=bounds.tolist(),common_admitted_interval=common,
        left_units=list(units),right_units=list(other_units),unit_conversion=conversion,completeness=solver['completeness'],
        status=solver['status'],qualification=qualification,endpoints=rows[:2],candidates=rows[2:],
        solver=dict(operation=ANALYSIS,actor_sha256=source_actor['sha256'],evaluations=solver['function_evaluations'],
                    failures=solver['failures'],options=options),evaluation_receipts=receipts)
    return hold
