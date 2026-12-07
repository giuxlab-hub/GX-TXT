"""Installed provider structure through original execution-owned byte buffers."""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import math
import os
from pathlib import Path
import re
import time
from gxtxt_script_bridge_server import BridgeError, NumericArray, ResourceNumericArray

API = 'MATHEMATICAL_MODEL_PROVIDER_API_v1'
_ARGUMENTS = {
    'validate_declaration': ['provider_id'],
    'prepare_text': ['provider_id', 'operation_id', 'named_json'],
    'prepare_arguments': ['provider_id', 'operation_id', 'named_json_uint8'],
    'evaluate_model': ['provider_id', 'named_json_uint8', 'query_values'],
    'construct_function': ['provider_id', 'named_json_uint8', 'domain', 'title'],
    'construct_declared_function': ['provider_id', 'named_json_uint8'],
    'construction_context': ['provider_id'],
    'publish_function': ['provider_id', 'function_uint8', 'options'],
    'read_function': ['provider_id', 'dataset_id'],
    'read_dataset_function': ['dataset_id'],
    'evaluate_dataset_function': ['dataset_id', 'query_values'],
    'evaluate_dataset_terms': ['dataset_id', 'query_values', 'selection'],
    'evaluate_dataset_function_tangent': ['dataset_id', 'query_values'],
    'evaluate_dataset_function_derivative': ['dataset_id', 'query_values'],
    'sample_surface_dataset': ['dataset_id', 'request'],
    'sample_static_triode_dataset': ['dataset_id', 'request'],
    'study_accepted_polynomial_intersections': ['left_dataset_id', 'right_dataset_id', 'request'],
    'study_accepted_polynomial': ['dataset_id', 'request'],
    'study_static_triode_parameters': ['dataset_id', 'request'],
    'inspect_dataset_function': ['dataset_id'],
    'list_algebra_operations': ['provider_id'],
    'apply_algebra_operation': ['provider_id', 'operation_id', 'operands', 'title'],
}
REGISTRATION = {
    'api_id': API, 'api_version': 1, 'provider_kind': 'core',
    'provider_id': 'mathematical_model_provider',
    'documentation_ref': 'docs/api/MATHEMATICAL_MODEL_PROVIDER_API_v1.md',
    'operations': {name: {
        'name': name, 'summary': 'Validate installed provider declaration or complete argument structure: '+name,
        'arguments': [{'name': key, 'kind': 'owned uint8 vector, at most16MiB' if key == 'named_json_uint8' else 'bounded identity or small UTF-8 JSON', 'required': True} for key in keys],
        'result_contract': 'Original declaration/argument receipts; semantic, registered-execution and mathematical admission remain false. No bulk values, path, callback or publication authority.',
        'unit_behavior': 'Exact encoded data; no Unit reinterpretation or fabricated context.',
    } for name, keys in _ARGUMENTS.items()},
}
REGISTRATION['operations']['evaluate_model'].update(
    summary='Admit an installed retained model and evaluate through its original registered Numeric owner',
    result_contract='Original Numeric result and source/backend/Unit-bound scientific execution receipt. Mathematical Dataset publication remains a separate C02/C03 gate.',
    unit_behavior='Actual original complete Unit Registry context; initial installed polynomial profile is explicitly dimensionless.')
REGISTRATION['operations']['evaluate_model']['arguments'] = [
    {'name':'provider_id','kind':'installed retained provider identity','required':True},
    {'name':'named_json_uint8','kind':'original execution-owned uint8 JSON vector, at most16MiB','required':True},
    {'name':'query_values','kind':'finite binary64 vector, one to4096 values, or original real scalar for one query','required':True},
]
REGISTRATION['operations']['construct_function'].update(
    summary='Construct a complete retained-polynomial function and faithful C03 notation',
    result_contract='Complete native mathematical uint8 carrier and checked current Parameters, domains, original Units and source correspondence. No numerical execution or Dataset commit.',
    unit_behavior='Declared dimensionless support and actual original complete Unit Registry context.')
REGISTRATION['operations']['construct_function']['arguments']=[
    {'name':'provider_id','kind':'installed retained provider identity','required':True},
    {'name':'named_json_uint8','kind':'original execution-owned uint8 state JSON, at most16MiB','required':True},
    {'name':'domain','kind':'lower/upper exact scalar-value struct for declared finite closed support','required':True},
    {'name':'title','kind':'nonempty title, at most256 Unicode scalars','required':True}]
REGISTRATION['operations']['construct_declared_function'].update(
    summary='Construct a complete declared Function through its installed C01 construction contract',
    result_contract='Original native GXMF uint8 carrier, complete current C02/C03 and exact source/Unit/recipe receipt. No numerical evaluation, convergence proof, fitting or Dataset commit.',
    unit_behavior='Actual complete original Unit context and fixed installed type/domain rule; no Numeric evaluator is activated for AST construction.')
REGISTRATION['operations']['construct_declared_function']['arguments']=[
    {'name':'provider_id','kind':'installed provider with an available fixed declared-construction contract','required':True},
    {'name':'named_json_uint8','kind':'original execution-owned uint8 named JSON containing the complete declared recipe, at most16MiB','required':True}]
REGISTRATION['operations']['construction_context'].update(
    summary='Read current inert Unit, operator and binding declarations for an installed Function constructor',
    result_contract='Source-bound original Unit context, supported operator pins, provider/binder references and recipe schema. Snapshot data grants no execution, publication or mathematical authority.',
    unit_behavior='Actual complete original Unit capture; later construction must recheck the same declarations.')
REGISTRATION['operations']['construction_context']['arguments']=[
    {'name':'provider_id','kind':'installed provider with an available fixed declared-construction contract','required':True}]
REGISTRATION['operations']['publish_function'].update(
    summary='Admit a complete current function and publish through the original Dataset transaction',
    result_contract='Original committed Dataset receipt, authentic Job producer and namespace; exact current C02/C03, Source and Unit admission. No public path, actor or prepared token.',
    unit_behavior='Actual complete original Unit context and installed retained polynomial/backend profile.')
REGISTRATION['operations']['read_function'].update(
    summary='Read a canonical complete function with automatic original managed semantic admission',
    result_contract='Original native uint8 carrier and checked source/Unit/Parameter/domain/notation receipt, bound to the first full canonical Dataset revision. No writer capability.',
    unit_behavior='Actual complete original Unit context and installed retained polynomial/backend profile.')
REGISTRATION['operations']['publish_function']['arguments']=[
    {'name':'provider_id','kind':'installed retained provider identity','required':True},
    {'name':'function_uint8','kind':'original execution-owned native GXMF uint8 vector, at most16MiB plus64-byte header','required':True},
    {'name':'options','kind':'logical Dataset ID/label/namespace and explicit owned replacement/full expected revision; no actor/path/proof','required':True}]
REGISTRATION['operations']['read_function']['arguments']=[
    {'name':'provider_id','kind':'installed retained provider identity','required':True},
    {'name':'dataset_id','kind':'canonical mathematical.function Dataset ID in the actual current Session','required':True}]
REGISTRATION['operations']['read_dataset_function'].update(
    summary='Read a canonical Function using its actual installed source owner',
    result_contract=REGISTRATION['operations']['read_function']['result_contract'],
    unit_behavior='Actual original Unit context and complete installed Function source/runtime contract; canonical body identity is lookup data only.')
REGISTRATION['operations']['read_dataset_function']['arguments']=[
    {'name':'dataset_id','kind':'canonical mathematical.function Dataset ID in the actual current Session','required':True}]
REGISTRATION['operations']['evaluate_dataset_function'].update(
    summary='Evaluate an admitted stored Function at binary64 coordinates in its input Unit',
    arguments=[*REGISTRATION['operations']['read_dataset_function']['arguments'],
               REGISTRATION['operations']['evaluate_model']['arguments'][2]],
    result_contract='Canonical Dataset identity, portable revision and scientific source digests under dataset, with the registered numerical result and execution receipt under evaluation.',
    unit_behavior='Queries use the original coordinate Unit and declared domain. The Dataset receipt reports the original input and output Units.')
REGISTRATION['operations']['evaluate_dataset_function_tangent'].update(
    summary='Evaluate a stored accepted polynomial and its analytical response tangent',
    arguments=REGISTRATION['operations']['evaluate_dataset_function']['arguments'],
    result_contract='Original fitted responses, pointwise response tangents, ordered physical coordinates and extrapolation flags with a source-bound model-query receipt.',
    unit_behavior='Tangents retain the original response unit divided by the original independent-coordinate unit, including scales and reverse fit orientation.')
REGISTRATION['operations']['evaluate_dataset_terms'].update(
    summary='Evaluate individually selected terms of an admitted finite Function',
    arguments=[
        dict(name='dataset_id',kind='canonical mathematical.function Dataset ID',required=True),
        dict(name='query_values',kind='nonempty finite binary64 coordinate vector',required=True),
        dict(name='selection',kind='ordered exact integer indices and declared coordinate_unit',required=True),
    ],
    result_contract='Exact stored Function receipt and column-major formed and output-Unit term vectors. No total or addition error bound.',
    unit_behavior='Exact original coordinate Unit is required. Formed terms and converted values retain their respective Units.')
REGISTRATION['operations']['evaluate_dataset_function_derivative'].update(
    summary='Evaluate the ordinary first derivative of an opted-in stored piecewise Function',
    arguments=REGISTRATION['operations']['evaluate_dataset_function']['arguments'],
    result_contract='Ordered per-coordinate values or a specific mathematical or availability status, with source branch, error qualification and supervised Numeric provenance.',
    unit_behavior='The derivative uses the declared output unit divided by the coordinate unit. This provider admits dimensionless polynomial branches.')
REGISTRATION['operations']['sample_surface_dataset'].update(
    summary='Sample an admitted declared physical surface',
    arguments=[
        {'name':'dataset_id','kind':'canonical physical Function Dataset ID','required':True},
        {'name':'request','kind':'Explicit coordinate_ids and coordinate_units with layout points_xy and N×2 float64 points_xy, or grid_yx and float64 x/y axes','required':True},
    ],
    result_contract='Canonical dataset and source/execution profiles, samples in ordered points or native Y-by-X grid and complete registered Numeric/source/query receipt.',
    unit_behavior='Coordinates and results use ordered original stored physical Units without implicit conversion.')
REGISTRATION['operations']['sample_static_triode_dataset'].update(
    summary='Sample a canonical static 6BX7-GT Function using the original Koren evaluator',
    arguments=[
        {'name':'dataset_id','kind':'canonical static Koren Function Dataset ID','required':True},
        {'name':'request','kind':'Ordered coordinate_ids vak,vgk and coordinate_units V,V plus N-by-2 float64 points_xy','required':True},
    ],
    result_contract='Canonical Dataset identity, fixed evaluator receipt, ordered current samples and per-row training-hull flags.',
    unit_behavior='Anode-to-cathode and grid-to-cathode input in V, plate current in mA; no implicit conversion or fit.')
REGISTRATION['operations']['study_accepted_polynomial_intersections'].update(
    summary='Find bounded intersections of two stored accepted Curve Fitter polynomials',
    arguments=[
        {'name':'left_dataset_id','kind':'left accepted Curve Fitter polynomial Dataset ID','required':True},
        {'name':'right_dataset_id','kind':'distinct right accepted Curve Fitter polynomial Dataset ID','required':True},
        {'name':'request','kind':'common physical minimum/maximum, original predictor Unit and optional tolerances or ordered revisions','required':True},
    ],
    result_contract='Two ordered canonical source and evaluation receipts, original ordinates, residuals, training flags and bounded intersection qualification.',
    unit_behavior='Original Registry-authorized proportional predictor and response scales in the left fit Units; a shared Unit context and orientation are required.')
REGISTRATION['operations']['study_accepted_polynomial'].update(
    summary='Study roots, extrema, sampled definite integrals or shape of a stored accepted Curve Fitter polynomial',
    arguments=[
        {'name':'dataset_id','kind':'eligible canonical accepted Curve Fitter polynomial Dataset ID','required':True},
        {'name':'request','kind':'roots, extrema, integral or shape with physical bounds, original predictor Unit and optional revision; tolerances for roots/extrema and explicit equal-scale Euclidean metric for shape only','required':True},
    ],
    result_contract='Exact Dataset and scientific revision, bounded original-model results with training flags and Numeric receipts. Shape returns original and second-derivative traces, qualified inflection brackets and curvature availability.',
    unit_behavior='Physical Units follow the original orientation. Shape reports response Unit per squared predictor Unit. Metric curvature requires two canonical Unit 1 axes.')
REGISTRATION['operations']['study_static_triode_parameters'].update(
    summary='Probe parameter sensitivity separately from canonical static Koren evaluation',
    arguments=[
        {'name':'dataset_id','kind':'eligible canonical static Koren Function Dataset ID','required':True},
        {'name':'request','kind':'Ordered vak,vgk and V,V, N-by-2 float64 points_xy, and a local_sensitivity or sweep study','required':True},
    ],
    result_contract='Canonical Dataset identity, ordered derived Study arrays, closed training-hull flags, and a checked Numeric receipt. The canonical Function and Dataset remain unchanged.',
    unit_behavior='Original ordered voltage coordinates in V and plate current in mA. Sensitivities are taken per unit of the named parameter.')
REGISTRATION['operations']['inspect_dataset_function'].update(
    summary='Inspect the exact logical source and current values of an admitted canonical Function',
    result_contract='Source/Unit/provider/full-revision-bound logical JSON in original owned logical_uint8, at most64MiB, plus its read receipt and digest. Exact C02/C03 fields and typed current Parameter/Constant values; no evaluation, fit, publication or editor authority.',
    unit_behavior='Original complete Unit context and exact source Unit records; no unit conversion or inferred precision.')
REGISTRATION['operations']['inspect_dataset_function']['arguments']=[
    {'name':'dataset_id','kind':'canonical mathematical.function Dataset ID in the actual current Session','required':True}]


REGISTRATION['operations']['list_algebra_operations'].update(
    summary='List installed Algebra operations available for this Function family',
    result_contract='Installed provider identity and supported operation descriptors.',
    unit_behavior='Capabilities are qualified by the fixed installed profile.')
REGISTRATION['operations']['apply_algebra_operation'].update(
    summary='Apply a declared Algebra operation to original canonical Function Dataset operands',
    result_contract='Fresh native Function with typed Parameters, faithful LaTeX, ordered source revisions and a checked operation receipt.',
    unit_behavior='Original Unit context and compatible coordinate and output units are required.')
REGISTRATION['operations']['apply_algebra_operation']['arguments'] = [
    dict(name='provider_id',kind='installed mathematical provider identity',required=True),
    dict(name='operation_id',kind='declared Algebra operation identity',required=True),
    dict(name='operands',kind='structure of exact canonical Dataset IDs keyed by operand name',required=True),
    dict(name='title',kind='nonempty result title, at most 256 Unicode scalars',required=True)]

def _invalid(message):
    raise BridgeError('GXTXT:ScriptBridge:InvalidArguments', message)


def _identity(status):
    return (status.st_dev, status.st_ino, status.st_mode, status.st_nlink,
            status.st_uid, status.st_gid, status.st_size, status.st_mtime_ns, status.st_ctime_ns)


def _receipt(host, raw):
    booleans = {'manifest_declaration_valid', 'registered_operation_authority_checked',
                'provider_admission', 'mathematical_admission', 'argument_structure_valid',
                'argument_semantics_admitted', 'execution_authorized'}
    booleans |= {'original_typed_state_checked', 'profile_state_semantics_admitted',
                 'source_backend_and_unit_authority_checked', 'registered_execution_performed',
                 'mathematical_dataset_admission'}
    integers = {'operation_count', 'worker_pid', 'process_group', 'operation_version', 'normalized_named_bytes',
                'degree', 'derived_operations'}
    result = {}
    for key, value in host.as_dict(raw).items():
        if key in ('declaration', 'arguments', 'model', 'current', 'read_contract',
                   'historical_arguments', 'historical_model'):
            result[key] = _receipt(host, value)
        elif key in booleans:
            result[key] = bool(host.tcl.getboolean(value))
        elif key in integers:
            result[key] = int(value)
        elif key in ('argument_order', 'defaults_applied'):
            result[key] = [str(item) for item in host.as_list(value)]
        else:
            result[key] = str(value)
    return result


def _run(host, command, *args, timeout_ms=None):
    options=[] if timeout_ms is None else [{'timeout_ms':timeout_ms}]
    token = str(host.call(command, *args, '', *options))
    terminal = False
    try:
        raw = host.call('::GX::MathematicalWorker::wait', token)
        terminal = True
        response = host.as_dict(raw)
        if not host.tcl.getboolean(response['ok']):
            category = str(response.get('error_type', 'Unavailable'))
            if re.fullmatch('[A-Za-z][A-Za-z0-9_]{0,63}', category) is None:
                category = 'Unavailable'
            raise BridgeError('GXTXT:MathematicalProvider:'+category, str(response.get('error', 'Provider structure unavailable')))
        return _receipt(host, response['result'])
    finally:
        if not terminal:
            host.call('::GX::MathematicalWorker::cancel', token)
            host.call('::GX::MathematicalWorker::wait', token)
        host.call('::GX::MathematicalWorker::forget', token)


def _resource_arguments(host, provider, operation, value, *, queries=None, started_at=None, function_request=None, declared_function=False):
    from gxtxt_scientific_binary_v1 import DTYPES, open_buffer, write_buffer
    if (not isinstance(value, NumericArray) or value.dtype != 'uint8' or
            not 1 <= len(value.shape) <= 2 or any(type(n) is not int or n < 0 for n in value.shape) or
            len(value.shape) == 2 and min(value.shape) > 1 or
            not 1 <= math.prod(value.shape) <= 16777216):
        _invalid('Named arguments require a nonempty uint8 vector of at most16MiB')
    scope = os.environ.get('GXTXT_BRIDGE_WORKSPACE')
    if not scope:
        raise BridgeError('GXTXT:ScriptBridge:Ownership', 'No original Bridge execution Resource owner')
    root = Path(scope)
    if isinstance(value, ResourceNumericArray):
        if value.root.resolve() != root.resolve():
            raise BridgeError('GXTXT:ScriptBridge:Ownership', 'Argument Resource belongs to another execution')
        descriptor = value.descriptor
    else:
        # The original binary owner allocates an execution-scoped buffer for
        # small inline vectors. Larger vectors retain their existing buffer.
        descriptor = write_buffer(root, value.values.reshape(value.shape, order='F'))
    fd, dtype, count = open_buffer(root, descriptor)
    try:
        before = os.fstat(fd)
        if dtype != DTYPES['uint8'] or count != math.prod(value.shape):
            _invalid('Owned argument Resource dtype or shape changed')
        digest = hashlib.sha256()
        position = 0
        while position < count:
            block = os.pread(fd, min(1048576, count-position), position)
            if not block:
                raise BridgeError('GXTXT:MathematicalProvider:SourceChanged', 'Owned argument Resource shortened')
            digest.update(block); position += len(block)
        if _identity(os.fstat(fd)) != _identity(before):
            raise BridgeError('GXTXT:MathematicalProvider:SourceChanged', 'Owned argument Resource changed while hashing')
        control = {'source_path': str(root / descriptor['resource_id']), 'source_size': count,
                   'source_sha256': digest.hexdigest(),
                   'source_version': [before.st_dev, before.st_ino, before.st_size, int(before.st_mtime), int(before.st_ctime)]}
        if queries is None and function_request is None and not declared_function:
            result = _run(host, '::GX::MathematicalWorker::_startInstalledProviderResource', provider, operation, control)
        else:
            from gxtxt_retained_model_execution_v1 import ModelExecutionContext
            if declared_function:
                from gxtxt_function_execution_v1 import function_context
                context = function_context(host,provider,started_at,declared_only=True)
            else:
                context = ModelExecutionContext(host, provider, started_at)
            try:
                result = context.prove_arguments(control)
            except BridgeError as error:
                if error.identifier=='GXTXT:MathematicalProvider:timeout':
                    raise BridgeError('GXTXT:MathematicalProvider:BudgetExceeded',
                        'Original managed state validation exceeded the declared wall-time budget') from error
                raise
            context.assert_current()
            raw = os.pread(fd, count, 0)
            if len(raw) != count or hashlib.sha256(raw).hexdigest() != digest.hexdigest():
                raise BridgeError('GXTXT:MathematicalProvider:SourceChanged', 'Original model arguments changed before evaluation')
            if declared_function:
                try:
                    result = context.construct(raw,result)
                except ValueError as error:
                    code=getattr(error,'code','FunctionSource')
                    if type(code) is not str or re.fullmatch('[A-Za-z][A-Za-z0-9_]{0,63}',code) is None:
                        code='FunctionSource'
                    raise BridgeError('GXTXT:MathematicalProvider:'+code,str(error)) from error
            elif function_request is None:
                result = context.evaluate(raw, queries, result)
            else:
                try:
                    result = context.construct(raw, *function_request, result)
                except ValueError as error:
                    code=getattr(error,'code','FunctionSource')
                    if type(code) is not str or re.fullmatch('[A-Za-z][A-Za-z0-9_]{0,63}',code) is None:
                        code='FunctionSource'
                    raise BridgeError('GXTXT:MathematicalProvider:'+code,str(error)) from error
        # A held reader is not a lock: recheck both held and named original
        # buffer identities after the managed worker has completely drained.
        check_fd, check_dtype, check_count = open_buffer(root, descriptor)
        try:
            if (check_dtype != dtype or check_count != count or
                    _identity(os.fstat(check_fd)) != _identity(before) or
                    _identity(os.fstat(fd)) != _identity(before)):
                raise BridgeError('GXTXT:MathematicalProvider:SourceChanged', 'Owned argument Resource changed before result delivery')
        finally:
            os.close(check_fd)
        return result
    finally:
        os.close(fd)


def _queries(queries):
    # Octave's original real 1x1 transport is a numeric scalar. It carries
    # no originating float dtype. Retain its actual decoded float value;
    # integer/logical armor and nonfinite values remain inadmissible.
    if type(queries) is float and math.isfinite(queries):
        queries=NumericArray([queries],[1,1])
    if (not isinstance(queries, NumericArray) or queries.dtype != 'float64' or
            not 1 <= len(queries.shape) <= 2 or
            len(queries.shape) == 2 and min(queries.shape) > 1 or
            not 1 <= math.prod(queries.shape) <= 4096 or
            any(not math.isfinite(float(v)) for v in queries.values)):
        _invalid('Model queries require one to4096 finite binary64 vector values')
    # Retain the caller's admitted query values before any managed wait.
    return NumericArray(queries.values.copy(), list(queries.shape))



def _selected_terms(selection):
    if type(selection) is not dict or set(selection) != {'indices','coordinate_unit'}:
        _invalid('Selected terms require indices and the original coordinate_unit')
    indices = selection['indices']
    if isinstance(indices,NumericArray):
        if (not 1 <= len(indices.shape) <= 2 or len(indices.shape)==2 and min(indices.shape)>1
                or not 1 <= math.prod(indices.shape) <= 64):
            _invalid('Select one to 64 ordered finite term indices')
        indices = indices.values.tolist()
    elif type(indices) in (int,float):
        indices = [indices]
    if (type(indices) not in (list,tuple) or not 1 <= len(indices) <= 64
            or any(type(i) not in (int,float) or abs(i)>2**53
                   or isinstance(i,float) and (not math.isfinite(i) or not i.is_integer()) for i in indices)
            or type(selection['coordinate_unit']) is not str):
        _invalid('Select one to 64 exact integer indices and the original coordinate Unit')
    return tuple(map(int,indices)), selection['coordinate_unit']


def invoke(host, operation, args):
    started_at=time.monotonic()
    if operation not in _ARGUMENTS or len(args) != len(_ARGUMENTS[operation]):
        _invalid('Invalid provider structure operation or argument count')
    if operation == 'evaluate_dataset_terms':
        from gxtxt_function_object_host_v1 import evaluate_dataset
        return evaluate_dataset(host, args[0], _queries(args[1]), started_at, term_selection=_selected_terms(args[2]))
    if operation == 'list_algebra_operations':
        from gxtxt_function_object_host_v1 import algebra_operations
        return algebra_operations(host, args[0], started_at)
    if operation == 'apply_algebra_operation':
        from gxtxt_function_object_host_v1 import apply_algebra
        return apply_algebra(host, *args, started_at=started_at)
    if operation == 'inspect_dataset_function':
        from gxtxt_function_object_host_v1 import inspect_dataset
        return inspect_dataset(host, args[0], started_at)
    if operation in ('evaluate_dataset_function', 'evaluate_dataset_function_tangent', 'evaluate_dataset_function_derivative'):
        from gxtxt_function_object_host_v1 import evaluate_dataset
        return evaluate_dataset(host, args[0], _queries(args[1]), started_at,
                                tangent=operation == 'evaluate_dataset_function_tangent',
                                derivative=operation == 'evaluate_dataset_function_derivative')
    if operation == 'sample_surface_dataset':
        from gxtxt_physical_surface_host_v1 import sample
        return sample(host, args[0], args[1], started_at)
    if operation == 'sample_static_triode_dataset':
        from gxtxt_koren_static_host_v1 import sample
        return sample(host,args[0],args[1],started_at)
    if operation == 'study_accepted_polynomial_intersections':
        from gxtxt_accepted_polynomial_evaluation_v1 import intersections
        return intersections(host,args[0],args[1],args[2],started_at)
    if operation == 'study_accepted_polynomial':
        from gxtxt_accepted_polynomial_evaluation_v1 import study
        return study(host,args[0],args[1],started_at)
    if operation == 'study_static_triode_parameters':
        from gxtxt_koren_static_host_v1 import study_parameters
        return study_parameters(host,args[0],args[1],started_at)
    if operation == 'read_dataset_function':
        from gxtxt_function_object_host_v1 import read
        return read(host,None,args[0],started_at)
    provider = args[0]
    if not isinstance(provider, str) or re.fullmatch('[A-Za-z][A-Za-z0-9_.-]{0,127}', provider) is None:
        _invalid('Choose an installed provider identity')
    if operation == 'validate_declaration':
        return _run(host, '::GX::MathematicalWorker::startInstalledProvider', provider)
    if operation == 'construct_declared_function':
        return _resource_arguments(host,provider,'construct_function',args[1],started_at=started_at,declared_function=True)
    if operation == 'construction_context':
        from gxtxt_function_execution_v1 import function_context
        return function_context(host,provider,started_at,declared_only=True,bridge_operation='construction_context').description()
    if operation in ('publish_function','read_function'):
        from gxtxt_function_object_host_v1 import publish, read
        if operation == 'publish_function':
            return publish(host,provider,*args[1:],started_at)
        return read(host,provider,args[1],started_at)
    if operation == 'construct_function':
        domain,title=args[2:]
        if (type(domain) is not dict or set(domain)!={'lower','upper'} or
                type(title) is not str or not 1<=len(title)<=256):
            _invalid('Function construction requires exact lower/upper support and a bounded nonempty title')
        import copy,json
        try:
            raw=json.dumps(domain,ensure_ascii=False,allow_nan=False,separators=(',',':')).encode('utf-8')
        except (TypeError,ValueError) as error:
            _invalid('Function support requires exact finite scalar-value JSON')
        if len(raw)>65536:
            _invalid('Function support exceeds the bounded scalar control')
        return _resource_arguments(host,provider,'evaluate',args[1],started_at=started_at,
                                   function_request=(copy.deepcopy(domain),title))
    if operation == 'evaluate_model':
        queries = _queries(args[2])
        return _resource_arguments(host, provider, 'evaluate', args[1], queries=queries,started_at=started_at)
    if not isinstance(args[1], str) or re.fullmatch('[A-Za-z][A-Za-z0-9_.-]{0,127}', args[1]) is None:
        _invalid('Choose an exact declared operation')
    if operation == 'prepare_text':
        if not isinstance(args[2], str) or not 1 <= len(args[2]) <= 32768 or len(args[2].encode('utf-8')) > 32768:
            _invalid('Small named JSON text exceeds32KiB; use the owned uint8 operation')
        return _run(host, '::GX::MathematicalWorker::startInstalledProviderArguments', *args)
    return _resource_arguments(host, *args)


def validate_encoded_result(host, operation, value, encoded):
    """Validate this operation's actual original wire once, after encoding."""
    if operation in ('evaluate_dataset_function', 'evaluate_dataset_function_tangent', 'evaluate_dataset_function_derivative', 'evaluate_dataset_terms'):
        from gxtxt_function_object_host_v1 import EvaluatedDatasetResult
        if type(value) is not EvaluatedDatasetResult:
            _invalid('Missing the original stored Function evaluation owner')
        value.validate_wire(encoded)
    elif operation in ('sample_surface_dataset','sample_static_triode_dataset','study_static_triode_parameters'):
        from gxtxt_physical_surface_host_v1 import SampledSurface
        if type(value) is not SampledSurface:
            _invalid('Missing the original physical surface sampling owner')
        value.validate_wire(encoded)
    elif operation == 'study_accepted_polynomial_intersections':
        from gxtxt_accepted_polynomial_evaluation_v1 import AcceptedPolynomialIntersections
        if type(value) is not AcceptedPolynomialIntersections:
            _invalid('Missing the original accepted polynomial pair Study owner')
        value.validate_wire(encoded)
    elif operation == 'study_accepted_polynomial':
        from gxtxt_accepted_polynomial_evaluation_v1 import AcceptedPolynomialStudy
        if type(value) is not AcceptedPolynomialStudy:
            _invalid('Missing the original accepted polynomial Study owner')
        value.validate_wire(encoded)
    elif operation == 'apply_algebra_operation':
        from gxtxt_function_object_host_v1 import AlgebraResult
        if type(value) is not AlgebraResult:
            raise BridgeError('GXTXT:MathematicalProvider:Protocol','Missing original Algebra result owner')
        value.validate_wire(encoded)
    elif operation == 'inspect_dataset_function':
        from gxtxt_function_object_host_v1 import LogicalFunctionResult
        if type(value) is not LogicalFunctionResult:
            raise BridgeError('GXTXT:MathematicalProvider:Protocol','Missing original logical inspection owner')
        value.validate_wire(encoded)
    elif operation == 'construction_context':
        from gxtxt_function_execution_v1 import ConstructionContextResult
        if type(value) is not ConstructionContextResult:
            raise BridgeError('GXTXT:MathematicalProvider:Protocol','Missing original construction-context owner')
        value.validate_wire(encoded)
    elif operation == 'evaluate_model':
        from gxtxt_retained_model_execution_v1 import EvaluatedModelResult
        if type(value) is not EvaluatedModelResult:
            raise BridgeError('GXTXT:MathematicalProvider:Protocol','Missing original evaluation result owner')
        value.validate_wire(encoded)
    elif operation in ('construct_function','construct_declared_function'):
        from gxtxt_retained_model_execution_v1 import ConstructedFunctionResult
        if type(value) is not ConstructedFunctionResult:
            raise BridgeError('GXTXT:MathematicalProvider:Protocol','Missing original function construction owner')
        value.validate_wire(encoded)
    elif operation in ('read_function','read_dataset_function'):
        from gxtxt_function_object_host_v1 import ReadFunctionResult
        if type(value) is not ReadFunctionResult:
            raise BridgeError('GXTXT:MathematicalProvider:Protocol','Missing original admitted read owner')
        value.validate_wire(encoded)


def cleanup(host):
    from gxtxt_function_object_host_v1 import cleanup as release
    release(host)


def finish_encoded_result(host, operation, value):
    """Release the actual read scope on encoding success AND failure."""
    if operation in ('sample_surface_dataset','sample_static_triode_dataset','study_static_triode_parameters'):
        from gxtxt_function_object_host_v1 import _end
        from gxtxt_physical_surface_host_v1 import SampledSurface
        if type(value) is SampledSurface:
            _end(host,value.admitted.token)
    elif operation == 'study_accepted_polynomial':
        from gxtxt_accepted_polynomial_evaluation_v1 import AcceptedPolynomialStudy
        from gxtxt_function_object_host_v1 import _end
        if type(value) is AcceptedPolynomialStudy:
            _end(host,value.admitted.token)
    elif operation in ('inspect_dataset_function', 'evaluate_dataset_function', 'evaluate_dataset_function_tangent', 'evaluate_dataset_function_derivative', 'evaluate_dataset_terms'):
        from gxtxt_function_object_host_v1 import EvaluatedDatasetResult, LogicalFunctionResult, _end
        if type(value) in (EvaluatedDatasetResult, LogicalFunctionResult):
            _end(host, value.admitted.token)
    elif operation in ('read_function','read_dataset_function'):
        from gxtxt_function_object_host_v1 import ReadFunctionResult, _end
        if type(value) is ReadFunctionResult:
            _end(host, value.token)
