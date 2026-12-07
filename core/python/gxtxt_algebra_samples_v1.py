"""Ordered binary64 samples for a canonical Algebra operand."""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import json
import math
import re
import struct


SAMPLE_PINS = ('carrier_sha256', 'source_definition_sha256', 'unit_context_sha256',
               'revision_sha256', 'portable_revision_sha256')
DECIMAL = re.compile(r'[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?')
MAX_RESULT_BYTES = 524288
NESTED_PROVIDER = 'function.quantity_nested_polynomial_v1'
NESTED_OPERATION = 'gxtxt.quantity.compose-fitted-polynomial.v1'
NESTED_SOURCES = ('function.accepted_polynomial_v1', 'function.quantity_real_ast_v1')


def derivative_artifact_receipt(run_id, control):
    """Identify one complete ordinary-derivative result in the guardian's captured stdout."""
    digest = hashlib.sha256(control).hexdigest()
    return f'GXTXT_ALGEBRA_DERIVATIVE_RESULT_V1 {run_id} {digest}\n'.encode('ascii')


def query_values(text):
    """Accept decimal values separated by commas or whitespace, in the original order."""
    groups = text.strip().split(',')
    if not all(group.strip() for group in groups):
        raise ValueError('A sample coordinate is missing.')
    tokens = [word for group in groups for word in group.split()]
    if not 1 <= len(tokens) <= 4096 or not all(DECIMAL.fullmatch(word) for word in tokens):
        raise ValueError('Enter between 1 and 4096 decimal coordinates.')
    values = [float(token) for token in tokens]
    if not all(map(math.isfinite, values)):
        raise ValueError('Sample coordinates must be finite binary64 values.')
    return values


def binary_digest(values):
    return hashlib.sha256(struct.pack(f'<{len(values)}d', *values)).hexdigest()


def check_request(request):
    fields = {'schema', 'action', 'request_id', 'dataset_id', 'provider_id', 'query_text', *SAMPLE_PINS}
    if 'sample_operation' in request:
        fields.add('sample_operation')
        if request['sample_operation'] == 'ordinary_first_derivative':
            if request.get('provider_id') != 'function.piecewise_real_v1':
                raise ValueError('An ordinary piecewise derivative requires a stored piecewise Function.')
        elif (request['sample_operation'] not in ('sampled_slopes', 'model_tangents') or
                request.get('provider_id') != 'function.accepted_polynomial_v1'):
            raise ValueError('Fit slopes and tangents require a stored accepted linear or polynomial Function.')
    if (set(request) != fields
            or request['schema'] != 'gxtxt.mathematics.algebra-request.v1' or request['action'] != 'samples'
            or not re.fullmatch('[A-Za-z0-9_-]{1,128}', request['request_id'])
            or not all(re.fullmatch('[0-9a-f]{64}', request[key]) for key in SAMPLE_PINS)):
        raise ValueError('The samples require the selected Function, Dataset revision and Units.')
    values = query_values(request['query_text'])
    if request.get('sample_operation') == 'sampled_slopes' and (len(values) < 2 or
            any(right <= left for left, right in zip(values, values[1:]))):
        raise ValueError('Enter at least two distinct, strictly increasing coordinates for sampled slopes.')
    return values


def checked_piecewise_derivative(request, result, run_id, coordinates):
    """Bind the original per-coordinate qualifications and Numeric branch runs to this GUI Job."""
    from collections import Counter
    from gxtxt import _pack

    identity = {'action', 'request_id', 'dataset_id', 'provider_id', 'sample_operation', *SAMPLE_PINS}
    if (set(result) != identity | {'schema', 'run_id', 'instance_id', 'input_unit', 'output_unit',
                                   'derivative_result', 'derivative_receipt'}
            or result['schema'] != 'gxtxt.mathematics.algebra-piecewise-derivative.v1'
            or any(result[k] != request[k] for k in identity) or result['run_id'] != run_id
            or not isinstance(result['instance_id'], str)
            or not re.fullmatch(r'[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}', result['instance_id'])):
        raise ValueError('The derivative result differs from the selected Function or its Job.')
    public = result['derivative_result']
    proof = result['derivative_receipt']
    if (set(public) != {'schema', 'coordinate_unit', 'unit', 'numerator_unit', 'denominator_unit', 'dimension_key', 'rows'}
            or public['schema'] != 'gxtxt.piecewise.ordinary-first-derivative-result.v1'
            or public['coordinate_unit'] != result['input_unit'] or public['denominator_unit'] != result['input_unit']
            or public['numerator_unit'] != result['output_unit']
            or any(public[k] != '1' for k in ('unit', 'dimension_key', 'numerator_unit', 'denominator_unit'))):
        raise ValueError('The ordinary derivative requires its registered quotient and original dimensionless Units.')
    hashes = {'profile_sha256', 'unit_context_sha256', 'source_unit_context_sha256', 'argument_sha256',
              'numeric_source_sha256', 'backend_closure_sha256', 'query_values_sha256', 'result_rows_sha256'}
    if (set(proof) != hashes | {'schema', 'query_count', 'registered_execution_performed',
                                 'source_proof_work', 'numeric_work_bound', 'branch_executions'}
            or proof['schema'] != 'gxtxt.piecewise.ordinary-first-derivative-receipt.v1'
            or any(not isinstance(proof[k], str) or not re.fullmatch('[a-f0-9]{64}', proof[k]) for k in hashes)
            or proof['unit_context_sha256'] != result['unit_context_sha256']
            or type(proof['query_count']) is not int or proof['query_count'] != len(coordinates)
            or proof['query_values_sha256'] != binary_digest(coordinates)
            or type(proof['source_proof_work']) is not int or proof['source_proof_work'] < len(coordinates)):
        raise ValueError('The derivative receipt differs from the requested coordinates, source, or Units.')
    rows = public['rows']
    if not isinstance(rows, list) or len(rows) != len(coordinates):
        raise ValueError('The derivative returned a different number of coordinates.')
    models = Counter()
    for x, row in zip(coordinates, rows, strict=True):
        if (type(row) is not dict or type(row.get('coordinate')) is not float
                or row['coordinate'].hex() != x.hex()):
            raise ValueError('The derivative changed a coordinate or its position.')
        model = checked_derivative_row(row)
        if model is not None:
            models[model] += 1
    packed = json.dumps(_pack(rows, []), ensure_ascii=False, allow_nan=False,
                        sort_keys=True, separators=(',', ':')).encode('utf-8')
    if hashlib.sha256(packed).hexdigest() != proof['result_rows_sha256']:
        raise ValueError('The derivative rows differ from the registered scientific result.')
    runs = proof['branch_executions']
    if (not isinstance(runs, list) or len(runs) != len(models)
            or proof['registered_execution_performed'] is not bool(models)):
        raise ValueError('The branch execution receipts differ from the derivative rows.')
    work = 0
    for branch in runs:
        if (type(branch) is not dict or set(branch) != {'model_node_id', 'coordinate_count', 'degree',
                'coefficient_sha256', 'rounded_coefficient_indices', 'zeroed_coefficient_indices',
                'output_scale_exponent', 'runtime'}):
            raise ValueError('The derivative branch receipt is incomplete or contains unknown fields.')
        node = branch['model_node_id']
        count, degree = branch['coordinate_count'], branch['degree']
        if (node not in models or type(count) is not int or count != models.pop(node)
                or type(degree) is not int or degree < 0 or not re.fullmatch('[a-f0-9]{64}', branch['coefficient_sha256'])):
            raise ValueError('The registered derivative model differs from its branch coordinates.')
        for key in ('rounded_coefficient_indices', 'zeroed_coefficient_indices'):
            indices = branch[key]
            if (not isinstance(indices, list) or any(type(i) is not int or not 0 <= i <= degree for i in indices)
                    or sorted(set(indices)) != indices):
                raise ValueError('Invalid coefficient indices in the derivative branch receipt.')
        if (type(branch['output_scale_exponent']) is not int or
                not set(branch['zeroed_coefficient_indices']).issubset(branch['rounded_coefficient_indices'])):
            raise ValueError('Invalid coefficient normalization in the derivative branch receipt.')
        runtime = branch['runtime']
        if (type(runtime) is not dict or set(runtime) != {'schema', 'backend_sha256', 'before_sha256',
                'after_sha256', 'child_pid', 'executed_source_count', 'loaded_library_count'}
                or runtime['schema'] != 'gxtxt.numeric.retained-runtime-receipt.v1'
                or runtime['backend_sha256'] != proof['backend_closure_sha256']
                or any(type(runtime[k]) is not int or runtime[k] <= 0
                       for k in ('child_pid', 'executed_source_count', 'loaded_library_count'))
                or any(not re.fullmatch('[a-f0-9]{64}', runtime[k]) for k in ('before_sha256', 'after_sha256'))):
            raise ValueError('A derivative branch lacks its registered Numeric runtime.')
        work += (2 * (degree + 1) + 3) * count
    if type(proof['numeric_work_bound']) is not int or proof['numeric_work_bound'] != work:
        raise ValueError('The derivative work bound differs from its registered branch executions.')
    return result


def checked_derivative_row(row):
    """Validate display roles without assigning a numerical value to an undefined derivative."""
    status = row.get('status')
    fields = {'coordinate', 'status'}
    if status != 'outside_definition':
        fields.update(('branch_node_id', 'branch_id', 'branch_ordinal', 'predicate_node_id', 'value_node_id'))
        if type(row.get('branch_ordinal')) is not int or row['branch_ordinal'] < 0:
            raise ValueError('The derivative lacks its selected source branch.')
    if status not in ('outside_definition', 'outside_evaluation_or_query', 'no_two_sided_definition_neighborhood'):
        fields.update(('left_branch_node_id', 'right_branch_node_id'))
    if status in ('evaluated', 'unavailable'):
        if status == 'evaluated' or 'basis' in row:
            fields.add('basis')
            if row.get('basis') not in ('exact_value_and_slope_match', 'polynomial_in_definition_neighborhood'):
                raise ValueError('Unknown derivative neighborhood qualification.')
        if status == 'evaluated' or row.get('reason') == 'nonfinite_numeric_result':
            fields.add('numeric_model_node_id')
        if status == 'evaluated':
            fields.update(('value', 'rounded_reference_match', 'error_bound_status'))
            if (type(row.get('value')) is not float or not math.isfinite(row['value'])
                    or type(row.get('rounded_reference_match')) is not bool):
                raise ValueError('The evaluated derivative requires a finite value and its rounding qualification.')
            if row.get('error_bound_status') == 'bounded':
                fields.add('absolute_error_bound')
                error = row.get('absolute_error_bound')
                if type(error) is not float or not math.isfinite(error) or error < 0:
                    raise ValueError('The derivative error bound must be finite and nonnegative.')
            elif row.get('error_bound_status') != 'outside_binary64_range':
                raise ValueError('Unknown derivative error bound qualification.')
        else:
            fields.add('reason')
    elif status not in ('outside_definition', 'outside_evaluation_or_query', 'no_two_sided_definition_neighborhood',
                        'discontinuous', 'unequal_one_sided_slopes'):
        raise ValueError('Unknown ordinary derivative status.')
    text_fields = fields - {'coordinate', 'branch_ordinal', 'value', 'rounded_reference_match', 'absolute_error_bound'}
    if set(row) != fields or any(not isinstance(row[k], str) or not row[k] for k in text_fields):
        raise ValueError('The derivative row fields differ from its source qualification.')
    return row.get('numeric_model_node_id')


def fourier_observation_flags(x, observed, reconstruction):
    """Classify model samples in the coordinate Unit of the retained fit."""
    for bounds in (observed, reconstruction):
        if (type(bounds) is not list or len(bounds) != 2 or
                any(type(v) not in (float, int) or not math.isfinite(v) for v in bounds) or
                bounds[0] >= bounds[1]):
            raise ValueError('Fourier samples require the original finite physical intervals.')
    if observed[0] != reconstruction[0] or any(not reconstruction[0] <= v <= reconstruction[1] for v in x):
        raise ValueError('Fourier samples disagree with the retained reconstruction interval or origin.')
    return [v < observed[0] or v > observed[1] for v in x]


def fourier_artifact_receipt(run_id, control):
    digest = hashlib.sha256(control).hexdigest()
    return f'GXTXT_ALGEBRA_FOURIER_RESULT_V1 {run_id} {digest}\n'.encode('ascii')


def nested_artifact_receipt(run_id, control):
    digest = hashlib.sha256(control).hexdigest()
    return f'GXTXT_ALGEBRA_NESTED_RESULT_V1 {run_id} {digest}\n'.encode('ascii')


def checked_nested_stages(result, count):
    """Check the stored operand order and the inner-to-outer binary64 handoff."""
    operands = result.get('ordered_operand_receipts')
    digests = {'carrier_sha256', 'definition_sha256', 'source_profile_sha256',
               'execution_profile_sha256', 'unit_context_sha256', 'revision_sha256',
               'values_sha256', 'query_sha256', 'original_receipt_sha256'}
    if (type(operands) is not list or len(operands) != len(NESTED_SOURCES)
            or any(type(item) is not dict or set(item) != digests | {'dataset_id', 'provider_id'}
                   for item in operands)):
        raise ValueError('Nested samples require two complete original operand receipts.')
    for item, provider in zip(operands, NESTED_SOURCES):
        if (item['provider_id'] != provider or type(item['dataset_id']) is not str
                or not item['dataset_id']
                or any(type(item[key]) is not str or not re.fullmatch('[0-9a-f]{64}', item[key])
                       for key in digests)):
            raise ValueError('Nested sample operand order or identity is invalid.')
    outer, inner = operands
    if (outer['dataset_id'] == inner['dataset_id']
            or inner['query_sha256'] != result['query_values_sha256']
            or inner['values_sha256'] != outer['query_sha256']
            or outer['values_sha256'] != result['result_values_sha256']):
        raise ValueError('The original nested stages differ from the admitted queries or result.')
    unit = result.get('intermediate_unit')
    positions = result.get('fit_extrapolated_positions')
    if (type(unit) is not str or not unit or len(unit.encode('utf-8')) > 256
            or type(positions) is not list or any(type(i) is not int or not 0 <= i < count for i in positions)
            or positions != sorted(set(positions))):
        raise ValueError('Nested samples require an original intermediate Unit and valid fitted flags.')


def checked_result(request, result, run_id, *, legacy_fourier=False):
    x = check_request(request)
    if request.get('sample_operation') == 'ordinary_first_derivative':
        return checked_piecewise_derivative(request, result, run_id, x)
    fields = {'schema', 'action', 'request_id', 'dataset_id', 'provider_id', *SAMPLE_PINS,
              'run_id', 'instance_id', 'input_unit', 'output_unit', 'x', 'y',
              'query_values_sha256', 'result_values_sha256'}
    if request['provider_id'] in ('function.accepted_polynomial_v1', 'function.accepted_pchip_v1', 'function.accepted_exponential_v1'):
        fields.update(('numeric_source_sha256','numeric_actor_sha256','fit_state_sha256',
                       'training_domain','evaluation_domain','is_extrapolated'))
        for key in ('numeric_source_sha256','numeric_actor_sha256','fit_state_sha256'):
            if not re.fullmatch('[0-9a-f]{64}', result.get(key, '')):
                raise ValueError('Accepted fit samples require the original Numeric and fit identities.')
        for key in ('training_domain','evaluation_domain'):
            domain = result.get(key)
            if (type(domain) is not list or len(domain) != 2 or
                    any(type(v) not in (float, int) or not math.isfinite(v) for v in domain) or domain[0] >= domain[1]):
                raise ValueError('Accepted fit samples require the original finite domains.')
        flags = result.get('is_extrapolated')
        if (type(flags) is not list or len(flags) != len(x) or any(type(flag) is not bool for flag in flags)
                or flags != [value < result['training_domain'][0] or value > result['training_domain'][1] for value in x]
                or any(value < result['evaluation_domain'][0] or value > result['evaluation_domain'][1] for value in x)):
            raise ValueError('Accepted fit sample flags differ from the original physical domains.')
    elif request['provider_id'] == 'function.quantity_real_ast_v1':
        fields.update(('numeric_source_sha256', 'numeric_actor_sha256', 'profile_sha256', 'program_sha256', 'branch_executions'))
        for key in ('numeric_source_sha256', 'numeric_actor_sha256', 'profile_sha256', 'program_sha256'):
            if not re.fullmatch('[0-9a-f]{64}', result.get(key, '')):
                raise ValueError('Quantity Function samples require their registered Numeric and source profile identities.')
        branches = result.get('branch_executions')
        branch_fields = {'schema', 'backend_sha256', 'before_sha256', 'after_sha256', 'child_pid',
                         'executed_source_count', 'loaded_library_count', 'actual_child_runtime_checked'}
        if type(branches) is not list or not 1 <= len(branches) <= len(x):
            raise ValueError('Quantity samples require bounded original Numeric branch receipts.')
        for branch in branches:
            if (type(branch) is not dict or set(branch) != branch_fields or
                    branch['schema'] != 'gxtxt.numeric.retained-runtime-receipt.v1' or
                    branch['backend_sha256'] != result['numeric_actor_sha256'] or
                    branch['actual_child_runtime_checked'] is not True or
                    any(not isinstance(branch[k], str) or not re.fullmatch('[0-9a-f]{64}', branch[k])
                        for k in ('backend_sha256', 'before_sha256', 'after_sha256'))):
                raise ValueError('Quantity samples require the checked original Numeric branch identity.')
            for key, maximum in (('child_pid', 2147483647), ('executed_source_count', 4096), ('loaded_library_count', 4096)):
                try:
                    number = float(branch[key]) if type(branch[key]) is str else float('nan')
                except ValueError:
                    number = float('nan')
                if not math.isfinite(number) or number != int(number) or not 1 <= number <= maximum:
                    raise ValueError('Quantity sample branch runtime proof exceeds its bounded contract.')
    elif request['provider_id'] == 'function.quantity_pointwise_sum_v1':
        fields.update(('numeric_source_sha256', 'numeric_actor_sha256', 'profile_sha256',
                       'operand_receipts', 'addition_execution', 'fit_extrapolated_positions'))
        for key in ('numeric_source_sha256', 'numeric_actor_sha256', 'profile_sha256'):
            if not isinstance(result.get(key), str) or not re.fullmatch('[0-9a-f]{64}', result[key]):
                raise ValueError('Mixed samples require the registered Numeric and source identities.')
        operands = result.get('operand_receipts')
        operand_fields = {'dataset_id', 'provider_id', 'revision_sha256', 'carrier_sha256',
                          'definition_sha256', 'output_sha256', 'execution_receipt_sha256'}
        if (type(operands) is not list or len(operands) != 2 or
                any(type(item) is not dict or set(item) != operand_fields for item in operands)):
            raise ValueError('Mixed samples require two ordered original operand receipts.')
        if ({item['provider_id'] for item in operands} != {'function.accepted_polynomial_v1', 'function.quantity_real_ast_v1'} or
                any(not isinstance(item['dataset_id'], str) or not item['dataset_id'] for item in operands)):
            raise ValueError('Mixed samples require the two registered source producers.')
        for item in operands:
            if any(not isinstance(item[key], str) or not re.fullmatch('[0-9a-f]{64}', item[key])
                   for key in ('revision_sha256', 'carrier_sha256', 'definition_sha256', 'output_sha256', 'execution_receipt_sha256')):
                raise ValueError('Mixed sample operand identities are invalid.')
        child = result.get('addition_execution')
        child_fields = {'schema', 'backend_sha256', 'before_sha256', 'after_sha256', 'child_pid',
                        'executed_source_count', 'loaded_library_count', 'actual_child_runtime_checked'}
        if (type(child) is not dict or set(child) != child_fields or
                child['schema'] != 'gxtxt.numeric.retained-runtime-receipt.v1' or
                child['backend_sha256'] != result['numeric_actor_sha256'] or
                child['actual_child_runtime_checked'] is not True or
                any(not isinstance(child[k], str) or not re.fullmatch('[0-9a-f]{64}', child[k])
                    for k in ('backend_sha256', 'before_sha256', 'after_sha256'))):
            raise ValueError('Mixed samples require the checked original Numeric addition child.')
        for key, maximum in (('child_pid', 2147483647), ('executed_source_count', 4096), ('loaded_library_count', 4096)):
            try:
                number = float(child[key]) if type(child[key]) is str else float('nan')
            except ValueError:
                number = float('nan')
            if not math.isfinite(number) or number != int(number) or not 1 <= number <= maximum:
                raise ValueError('Mixed sample addition child exceeds its bounded runtime contract.')
        positions = result.get('fit_extrapolated_positions')
        if (type(positions) is not list or any(type(i) is not int or i < 0 or i >= len(x) for i in positions)
                or positions != sorted(set(positions))):
            raise ValueError('Mixed sample fitted-source training flags are invalid.')
    elif request['provider_id'] == NESTED_PROVIDER:
        fields.update(('ordered_operand_receipts', 'intermediate_unit', 'fit_extrapolated_positions'))
        checked_nested_stages(result, len(x))
    elif request['provider_id'] == 'function.fourier_partial_sum_v1':
        fields.add('numeric_source_sha256')
        if not re.fullmatch('[0-9a-f]{64}', result.get('numeric_source_sha256', '')):
            raise ValueError('The Fourier samples require the registered Numeric owner identity.')
        if not legacy_fourier:
            fields.update(('observation_bounds', 'reconstruction_bounds', 'is_extrapolated'))
            flags = result.get('is_extrapolated')
            expected = fourier_observation_flags(x, result.get('observation_bounds'), result.get('reconstruction_bounds'))
            if type(flags) is not list or any(type(v) is not bool for v in flags) or flags != expected:
                raise ValueError('Fourier observation flags differ from the retained intervals and query order.')
    else:
        fields.add('child_runtime_pid')
        if type(result.get('child_runtime_pid')) is not int or result['child_runtime_pid'] <= 0:
            raise ValueError('The samples require the original numerical process identity.')
    vectors = [('x','query_values_sha256'), ('y','result_values_sha256')]
    if request.get('sample_operation') == 'sampled_slopes':
        fields.update(('sample_operation', 'sampled_slopes', 'sampled_slopes_sha256',
                       'slope_method', 'slope_kernel', 'fit_orientation'))
        if (result.get('sample_operation') != request['sample_operation'] or
                result.get('slope_method') != 'centered_secant_with_endpoint_secants' or
                result.get('slope_kernel') != 'octave.gradient' or
                result.get('fit_orientation') not in ('x_of_y', 'y_of_x')):
            raise ValueError('The sampled slopes require the original Numeric method and fitted-axis orientation.')
        vectors.append(('sampled_slopes', 'sampled_slopes_sha256'))
    elif request.get('sample_operation') == 'model_tangents':
        fields.update(('sample_operation', 'model_tangents', 'model_tangents_sha256',
                       'tangent_method', 'fit_orientation'))
        if (result.get('sample_operation') != 'model_tangents' or
                result.get('tangent_method') != 'analytic_scaled_polynomial' or
                result.get('fit_orientation') not in ('x_of_y', 'y_of_x')):
            raise ValueError('Model tangents require the registered analytical method and fitted-axis orientation.')
        vectors.append(('model_tangents', 'model_tangents_sha256'))
    if request['provider_id'] in ('function.finite_sum_v1','function.functional_series_v1'):
        fields.update(('bound','bound_unit','bound_scope','bound_values_sha256'))
        vectors.append(('bound','bound_values_sha256'))
        if (result.get('bound_scope') != 'ordered_additions_of_delivered_terms_before_output_conversion'
                or not isinstance(result.get('bound_unit'),str) or not result['bound_unit']):
            raise ValueError('The finite samples require the original addition bound and its Unit.')
    if (set(result) != fields or result['schema'] != 'gxtxt.mathematics.algebra-samples.v1'
            or result['run_id'] != run_id or
            any(result[key] != request[key] for key in ('action','request_id','dataset_id','provider_id',*SAMPLE_PINS))
            or not all(isinstance(result[k], str) and result[k] for k in ('instance_id','input_unit','output_unit'))):
        raise ValueError('The samples differ from the selected Function or its Job.')
    for key, digest in vectors:
        values = result[key]
        if (type(values) is not list or len(values) != len(x)
                or not all(type(v) is float and math.isfinite(v) for v in values)
                or (key == 'bound' and any(v < 0 for v in values))
                or binary_digest(values) != result[digest]):
            raise ValueError('The numerical sample values differ from their receipt.')
    if binary_digest(x) != result['query_values_sha256']:
        raise ValueError('The sample coordinates differ from the requested values.')
    return result
