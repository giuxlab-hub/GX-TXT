"""Read canonical Algebra operands or apply an installed operation for Mathematics Explorer."""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import json
import os
import re

import gxtxt
from gxtxt_script_inspection import algebra_apply_operands
from gxtxt_algebra_samples_v1 import (
    MAX_RESULT_BYTES, NESTED_OPERATION, NESTED_PROVIDER, NESTED_SOURCES,
    binary_digest, check_request, checked_result,
)

API = 'MATHEMATICAL_MODEL_PROVIDER_API_v1'


def checked_request(text):
    def unique(pairs):
        result = dict(pairs)
        if len(result) != len(pairs):
            raise ValueError('Duplicate Algebra request field')
        return result

    if not isinstance(text, str) or not 1 <= len(text.encode('utf-8')) <= 65536:
        raise ValueError('Invalid Algebra request length')
    value = json.loads(text, object_pairs_hook=unique)
    if (not isinstance(value, dict) or value.get('schema') != 'gxtxt.mathematics.algebra-request.v1'
            or not all(isinstance(item, str) for item in value.values())
            or not re.fullmatch('[A-Za-z0-9_-]{1,128}', value.get('request_id', ''))):
        raise ValueError('Invalid Algebra request')
    common = {'schema', 'action', 'request_id'}
    if value.get('action') == 'operand':
        fields = {'dataset_id'}
    elif value.get('action') == 'samples':
        check_request(value)
        return value
    elif value.get('action') == 'apply':
        algebra_apply_operands(value)
        return value
    else:
        raise ValueError('Unknown Algebra action')
    if set(value) != common | fields:
        raise ValueError('Unexpected Algebra request fields')
    return value


def evaluate_samples(request):
    import numpy as np
    values = np.asarray(check_request(request), dtype=np.float64)
    tangent = request.get('sample_operation') == 'model_tangents'
    ordinary = request.get('sample_operation') == 'ordinary_first_derivative'
    operation = {'model_tangents': 'evaluate_dataset_function_tangent',
                 'ordinary_first_derivative': 'evaluate_dataset_function_derivative'}.get(
                     request.get('sample_operation'), 'evaluate_dataset_function')
    public = gxtxt.gxtxt_api_call(API, operation, [request['dataset_id'], values])
    dataset = public['dataset']
    execution = public['evaluation']['receipt']
    result = public['evaluation']['result']
    portable = hashlib.sha256(dataset['revision'].encode('utf-8')).hexdigest()
    if (dataset['mathematical_dataset_admission'] is not True or dataset['id'] != request['dataset_id']
            or dataset['definition_sha256'] != request['source_definition_sha256']
            or any(dataset[key] != request[key] for key in ('carrier_sha256','provider_id','unit_context_sha256'))
            or portable != request['portable_revision_sha256']
            or (not ordinary and execution['registered_execution_performed'] is not True)
            or execution['unit_context_sha256'] != dataset['unit_context_sha256']
            or execution['profile_sha256'] != dataset['execution_profile_sha256' if ordinary else 'source_profile_sha256']):
        raise ValueError('The registered evaluation differs from the selected Function or its Units.')
    receipt = {k:v for k,v in request.items() if k != 'query_text'}
    if ordinary:
        receipt.update(schema='gxtxt.mathematics.algebra-piecewise-derivative.v1',
                       instance_id=dataset['instance_id'], input_unit=dataset['input_unit'],
                       output_unit=dataset['output_unit'], derivative_result=result, derivative_receipt=execution)
        return receipt
    x = np.asarray(result['xq'], dtype=np.float64).ravel().tolist()
    bounded_schema = {'function.finite_sum_v1':'gxtxt.finite-polynomial.binary64-result.v1',
                      'function.functional_series_v1':'gxtxt.geometric-prefix.binary64-result.v1'}.get(dataset['provider_id'])
    finite = bounded_schema is not None
    piecewise = dataset['provider_id'] == 'function.piecewise_real_v1'
    if piecewise and (result['schema'] != 'gxtxt.piecewise.binary64-result.v1'
            or result['coordinate_unit'] != dataset['input_unit'] or result['unit'] != dataset['output_unit']):
        raise ValueError('The selected piecewise samples require their original coordinate and output Units.')
    y = np.asarray(result['values' if finite or piecewise else 'yq'], dtype=np.float64).ravel().tolist()
    receipt.update(schema='gxtxt.mathematics.algebra-samples.v1', x=x, y=y, input_unit=dataset['input_unit'],
                   output_unit=dataset['output_unit'], instance_id=dataset['instance_id'],
                   query_values_sha256=execution['query_values_sha256'], result_values_sha256=binary_digest(y))
    if dataset['provider_id'] in ('function.accepted_polynomial_v1', 'function.accepted_pchip_v1', 'function.accepted_exponential_v1'):
        flags = np.asarray(result['is_extrapolated'])
        expected_schema = ('gxtxt.accepted-polynomial.tangent-result.v1' if tangent
                           else 'gxtxt.accepted-polynomial.binary64-result.v1')
        expected_schema = {
            'function.accepted_pchip_v1':'gxtxt.accepted-pchip.binary64-result.v1',
            'function.accepted_exponential_v1':'gxtxt.accepted-exponential.binary64-result.v1',
        }.get(dataset['provider_id'],expected_schema)
        if (result['schema'] != expected_schema
                or result['unit'] != dataset['output_unit'] or result['coordinate_unit'] != dataset['input_unit']
                or execution['numeric_operation'] != 'model_query'
                or execution['query_values_sha256'] != binary_digest(x)
                or execution['result_values_sha256'] != receipt['result_values_sha256']
                or x != values.ravel().tolist() or len(y) != len(x)
                or flags.dtype != np.dtype('bool') or flags.size != len(x)):
            raise ValueError('Accepted fit samples differ from the registered Numeric result, order or physical Units.')
        receipt['is_extrapolated'] = flags.ravel(order='F').tolist()
        for key in ('numeric_source_sha256', 'numeric_actor_sha256', 'fit_state_sha256', 'training_domain', 'evaluation_domain'):
            receipt[key] = execution[key]
        if tangent:
            slopes = np.asarray(result['model_tangents'])
            unit = result['tangent_unit']
            if (execution['schema'] != 'gxtxt.accepted-polynomial.tangent-evaluation.v1' or
                    slopes.shape != (len(x), 1) or slopes.dtype != np.float64 or
                    unit['numerator'] != dataset['output_unit'] or unit['denominator'] != dataset['input_unit']):
                raise ValueError('The model tangent differs from the registered fitted-response quantity.')
            receipt.update(model_tangents=slopes[:, 0].tolist(), model_tangents_sha256=execution['model_tangents_sha256'],
                           tangent_method=execution['tangent_method'], fit_orientation=result['orientation'])
        elif request.get('sample_operation') == 'sampled_slopes':
            derivative = gxtxt.gxtxt_api_call('NUMERIC_API_v1', 'differentiate',
                                               [result['xq'], result['yq'], {}])
            coordinates = np.asarray(derivative['x'])
            slopes = np.asarray(derivative['dy_dx'])
            if (derivative['n'] != len(x) or coordinates.shape != (len(x), 1) or
                    slopes.shape != coordinates.shape or coordinates.dtype != np.float64 or
                    slopes.dtype != np.float64 or not np.isfinite(slopes).all() or
                    binary_digest(coordinates[:, 0].tolist()) != receipt['query_values_sha256'] or
                    derivative['method'] != 'centered_secant_with_endpoint_secants' or
                    derivative['kernel'] != 'octave.gradient' or result['orientation'] not in ('x_of_y', 'y_of_x')):
                raise ValueError('Numeric returned inconsistent sampled slopes for the selected fit and coordinates.')
            values = slopes[:, 0].tolist()
            receipt.update(sampled_slopes=values, sampled_slopes_sha256=binary_digest(values),
                           slope_method=derivative['method'], slope_kernel=derivative['kernel'],
                           fit_orientation=result['orientation'])
    elif dataset['provider_id'] == 'function.quantity_real_ast_v1':
        if (result['schema'] != 'gxtxt.quantity-expression.binary64-result.v1'
                or result['coordinate_unit'] != dataset['input_unit'] or result['unit'] != dataset['output_unit']
                or execution['numeric_operation'] != 'expression_evaluate'
                or execution['source_definition_sha256'] != dataset['definition_sha256']
                or execution['query_values_sha256'] != binary_digest(x)
                or execution['result_values_sha256'] != receipt['result_values_sha256']
                or x != values.ravel().tolist() or len(y) != len(x)):
            raise ValueError('Quantity Function samples differ from the registered Numeric result, order or physical Units.')
        for key in ('numeric_source_sha256', 'numeric_actor_sha256', 'profile_sha256', 'program_sha256', 'branch_executions'):
            receipt[key] = execution[key]
    elif dataset['provider_id'] == 'function.quantity_pointwise_sum_v1':
        if (result['schema'] != 'gxtxt.pointwise-sum.binary64-result.v1'
                or execution['schema'] != 'gxtxt.pointwise-sum.evaluation.v1'
                or result['coordinate_unit'] != dataset['input_unit'] or result['unit'] != dataset['output_unit']
                or execution['numeric_operation'] != 'expression_evaluate'
                or execution['source_definition_sha256'] != dataset['definition_sha256']
                or execution['query_values_sha256'] != binary_digest(x)
                or execution['result_values_sha256'] != receipt['result_values_sha256']
                or x != values.ravel().tolist() or len(y) != len(x)):
            raise ValueError('Mixed Function samples differ from the registered Numeric result, order or physical Units.')
        for key in ('numeric_source_sha256', 'numeric_actor_sha256', 'profile_sha256',
                    'operand_receipts', 'addition_execution', 'fit_extrapolated_positions'):
            receipt[key] = execution[key]
    elif dataset['provider_id'] == NESTED_PROVIDER:
        xq, yq = (np.asarray(result[key]) for key in ('xq', 'yq'))
        if (xq.shape != (len(values), 1) or yq.shape != xq.shape
                or xq.dtype != np.float64 or yq.dtype != np.float64
                or result['schema'] != 'gxtxt.nested-polynomial.binary64-result.v1'
                or execution['schema'] != 'gxtxt.nested-polynomial.evaluation.v1'
                or result['coordinate_unit'] != dataset['input_unit'] or result['unit'] != dataset['output_unit']
                or execution['source_definition_sha256'] != dataset['definition_sha256']
                or execution['query_values_sha256'] != binary_digest(values.ravel().tolist())
                or execution['query_values_sha256'] != binary_digest(x)
                or execution['result_values_sha256'] != receipt['result_values_sha256']
                or len(y) != len(x)):
            raise ValueError('Nested Function samples differ from the selected source, order or physical Units.')
        for key in ('ordered_operand_receipts', 'intermediate_unit', 'fit_extrapolated_positions'):
            receipt[key] = execution[key]
    elif dataset['provider_id'] == 'function.fourier_partial_sum_v1':
        if (execution['schema'] != 'gxtxt.retained-fourier.evaluation.v1'
                or execution['query_values_sha256'] != binary_digest(x)
                or binary_digest(x) != binary_digest(values.ravel().tolist()) or len(y) != len(x)
                or result['schema'] != 'gxtxt.retained-fourier.binary64-result.v1'
                or result['unit'] != dataset['output_unit'] or result['coordinate_unit'] != dataset['input_unit']
                or execution['numeric_operation'] != 'curve_model_evaluate'
                or execution['result_values_sha256'] != receipt['result_values_sha256']):
            raise ValueError('The Fourier samples differ from the verified Numeric result or its units.')
        from gxtxt_algebra_samples_v1 import fourier_observation_flags
        observed = execution['observation_bounds']
        reconstruction = execution['reconstruction_bounds']
        receipt.update(numeric_source_sha256=execution['numeric_source_sha256'],
                       observation_bounds=observed, reconstruction_bounds=reconstruction,
                       is_extrapolated=fourier_observation_flags(x, observed, reconstruction))
    else:
        receipt['child_runtime_pid'] = execution['child_runtime_pid']
    if finite:
        if (result['schema'] != bounded_schema
                or result['coordinate_unit'] != dataset['input_unit'] or result['unit'] != dataset['output_unit']
                or result['bound_unit'] != result['term_unit']):
            raise ValueError('The finite addition bound requires the original summand Unit.')
        bound = np.asarray(result['absolute_addition_roundoff_bound'],dtype=np.float64).ravel().tolist()
        receipt.update(bound=bound, bound_unit=result['bound_unit'], bound_scope=result['error_scope'],
                       bound_values_sha256=binary_digest(bound))
    return receipt


def result_for(request):
    if request['action'] == 'samples':
        return None, evaluate_samples(request)
    if request['action'] == 'operand':
        dataset = request['dataset_id']
        value = gxtxt.gxtxt_api_call(API, 'read_dataset_function', [dataset])
        read = value['receipt']
        if read['dataset_id'] != dataset or read['mathematical_dataset_admission'] is not True:
            raise ValueError('The operand does not match the selected Dataset')
        provider = read['provider_id']
        discovery = gxtxt.gxtxt_api_call(API, 'list_algebra_operations', [provider])
        if discovery['provider_id'] != provider:
            raise ValueError('The operation registry belongs to another provider')
        operations = list(discovery['operations'])
        if provider == 'function.piecewise_real_v1':
            flags = {'gxtxt.piecewise.pointwise-add.v1':'piecewise_addition_available',
                     'gxtxt.piecewise.pointwise-multiply.v1':'piecewise_product_scale_available',
                     'gxtxt.piecewise.scale.v1':'piecewise_product_scale_available'}
            operations = [op for op in operations if read.get(flags[op['operation_id']]) is True]
        if provider in NESTED_SOURCES:
            for mixed_provider in ('function.quantity_pointwise_sum_v1', NESTED_PROVIDER):
                try:
                    mixed = gxtxt.gxtxt_api_call(API, 'list_algebra_operations', [mixed_provider])
                except gxtxt.GXTXTBridgeError as error:
                    if error.identifier != 'GXTXT:MathematicalProvider:ProfileUnavailable':
                        raise
                    # Optional mixed families cannot withhold independently admitted operand operations.
                    continue
                if mixed['provider_id'] != mixed_provider:
                    raise ValueError('The mixed operation registry belongs to another provider')
                operations.extend(dict(operation, provider_id=mixed_provider) for operation in mixed['operations']
                                  if mixed_provider != NESTED_PROVIDER or
                                  (operation['operation_id'] == NESTED_OPERATION
                                   and operation['operands'] == ['left', 'right']))
        receipt = dict(dataset_id=dataset, provider_id=provider,
                       revision_sha256=hashlib.sha256(read['dataset_revision'].encode('utf-8')).hexdigest(),
                       unit_context_sha256=read['unit_context_sha256'], operations=operations,
                       sample_evaluation_available=read['sample_evaluation_available'])
        if read.get('ordinary_first_derivative_available') is True:
            receipt['ordinary_first_derivative_available'] = True
    else:
        provider = request['provider_id']
        slots, revisions, operands = algebra_apply_operands(request)
        args = [provider, request['operation_id'], operands, request['title']]
        value = gxtxt.gxtxt_api_call(API, 'apply_algebra_operation', args)
        read = value['receipt']
        if (read['operand_datasets'] != [request[key] for key in slots] or
                read['operand_revision_sha256'] != [request[key] for key in revisions] or
                read['unit_context_sha256'] != request['unit_context_sha256'] or
                read['provider_id'] != provider or read['operation_id'] != request['operation_id'] or
                read['dataset_published'] is not False):
            raise ValueError('The returned Function differs from the selected operand, Unit or operation revisions')
        receipt = dict(operation=read)
    raw = value['function_uint8'].tobytes(order='F')
    if (not 1 <= len(raw) <= 16777280 or len(raw) != read['carrier_byte_count'] or
            hashlib.sha256(raw).hexdigest() != read['carrier_sha256']):
        raise ValueError('The returned Function carrier differs from its public receipt')
    receipt.update(schema='gxtxt.mathematics.algebra-result.v1', action=request['action'],
                   request_id=request['request_id'], carrier_sha256=read['carrier_sha256'],
                   carrier_byte_count=len(raw), source_definition_sha256=read['source_definition_sha256'],
                   source_view_sha256=read['source_view_sha256'], source_metadata_sha256=read['source_metadata_sha256'],
                   source_projection_id=read['source_projection_id'],object_schema_id=read['object_schema_id'])
    return raw, receipt


def main():
    context = gxtxt.gxtxt_context()
    request = checked_request(context['parameters']['request'])
    raw, receipt = result_for(request)
    receipt['run_id'] = context['run_id']
    if request['action'] == 'samples':
        checked_result(request, receipt, context['run_id'])
    control = json.dumps(receipt, ensure_ascii=False, separators=(',', ':'), allow_nan=False).encode('utf-8')
    if len(control) > (MAX_RESULT_BYTES if raw is None else 65536):
        raise ValueError('Algebra result control exceeds its size limit')
    directory = os.open(context['output_dir'], os.O_DIRECTORY | os.O_RDONLY | os.O_NOFOLLOW)
    try:
        if os.fstat(directory).st_uid != os.getuid():
            raise ValueError('The Algebra Job output directory changed owner')
        artifacts = [('algebra-result.json', control)]
        if raw is not None:
            artifacts.insert(0, ('function.gxmf', raw))
        for name, data in artifacts:
            fd = os.open(name, os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_NOFOLLOW, 0o600, dir_fd=directory)
            with os.fdopen(fd, 'wb') as output:
                output.write(data)
                output.flush()
                os.fsync(output.fileno())
        os.fsync(directory)
    finally:
        os.close(directory)
    if request.get('sample_operation') == 'ordinary_first_derivative':
        # The Job guardian captures this separately from the scientific result file.
        from gxtxt_algebra_samples_v1 import derivative_artifact_receipt
        print(derivative_artifact_receipt(context['run_id'], control).decode('ascii'), end='', flush=True)
    elif request['action'] == 'samples' and request['provider_id'] == NESTED_PROVIDER:
        from gxtxt_algebra_samples_v1 import nested_artifact_receipt
        print(nested_artifact_receipt(context['run_id'], control).decode('ascii'), end='', flush=True)
    elif request['action'] == 'samples' and request['provider_id'] == 'function.fourier_partial_sum_v1':
        from gxtxt_algebra_samples_v1 import fourier_artifact_receipt
        print(fourier_artifact_receipt(context['run_id'], control).decode('ascii'), end='', flush=True)


main()
