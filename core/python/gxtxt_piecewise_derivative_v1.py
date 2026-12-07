"""Evaluate source-authorized ordinary first derivatives with the registered polynomial runtime."""
# SPDX-License-Identifier: GPL-3.0-or-later
from hashlib import sha256
import json
import os
from pathlib import Path
import struct

from gxtxt_finite_function_evaluation_v1 import encoded, fail, packed
from gxtxt_script_bridge_server import ROOT, NumericArray, encode_value
from gxtxt_mathematical_worker_v1 import framework_file, identity

API = 'NUMERIC_API_v1'
OPERATION = 'polynomial_evaluate'
POLYNOMIAL = 'polynomial.scaled_binary64_v1'
PROGRAM = 'plugins/modules/math.numeric/api/octave/gxtxt_numeric_v1.m'
WIRE = 'urn:gxtxt:mathematics:piecewise-ordinary-first-derivative-wire:v1'


def _vector(value, count):
    if count == 1 and type(value) is float:
        return [value]
    if (isinstance(value, NumericArray) and value.dtype == 'float64'
            and value.shape in ([count], [count, 1]) and len(value.values) == count):
        return [float(v) for v in value.values]
    fail('EvaluationCorrespondence', 'The registered polynomial result changed the shape of a derivative operand.')


class DerivativeEvaluation(dict):
    def __init__(self, context, registration, maximum, result, receipt):
        super().__init__(result=result, receipt=receipt)
        self.context, self.registration, self.maximum = context, registration, maximum

    def validate_wire(self, wire):
        context = self.context
        context.assert_current(full_digest=True)
        if context.host.registered_operation_snapshot(API, OPERATION) != self.registration:
            fail('RegistrationChanged', 'The registered polynomial evaluator changed during delivery.')
        payload = encoded(wire)
        if len(payload) > self.maximum:
            fail('EvaluationBudget', 'The derivative result exceeds its declared output allowance.')
        context.catalog.validate_document(payload, WIRE, context.owner.rows[WIRE]['sha256'])
        if wire != encode_value(self):
            fail('EvaluationCorrespondence', 'The derivative result or its scientific qualifications changed in transit.')


def _run(context, token, model, coordinates, backend_sha):
    host = context.host
    arguments = [dict(coefficients=NumericArray(model['coefficients'])), NumericArray(coordinates),
                 dict(derivative_order=0)]
    original = getattr(host, '_ordinary_derivative_query', None)
    host.call('::GX::FunctionObject::_check', token)
    scope = context._text(host.call('::GX::NumericAPIv1::_retainedGuardBegin', POLYNOMIAL, backend_sha, context.remaining_ms()))
    try:
        host._ordinary_derivative_query = arguments
        host.call('::GX::NumericAPIv1::_retainedGuardBudget', scope, context.remaining_ms())
        raw = host.invoke_registered(API, OPERATION, arguments)
        child = host.as_dict(host.call('::GX::NumericAPIv1::_retainedGuardReceipt', scope))
        if (str(child['schema']) != 'gxtxt.numeric.retained-runtime-receipt.v1' or str(child['backend_sha256']) != backend_sha
                or not host.tcl.getboolean(child['actual_child_runtime_checked'])):
            fail('RuntimeUnavailable', 'The derivative did not receive its supervised polynomial runtime receipt.')
    finally:
        host._ordinary_derivative_query = original
        host.call('::GX::NumericAPIv1::_retainedGuardEnd', scope)
    context.remaining_ms()
    host.call('::GX::FunctionObject::_check', token)
    proof = {k: str(child[k]) for k in ('schema', 'backend_sha256', 'before_sha256', 'after_sha256')}
    for k in ('child_pid', 'executed_source_count', 'loaded_library_count'):
        proof[k] = int(float(child[k]))
    return dict(degree=raw['degree'], derivative_order=raw['derivative_order'],
                xq=_vector(raw['xq'], len(coordinates)), yq=_vector(raw['yq'], len(coordinates))), proof


def evaluate(admitted, queries):
    context, source = admitted.context, admitted.source
    if (context.provider != 'function.piecewise_real_v1' or context.bridge_operation != 'evaluate_dataset_function_derivative'
            or not admitted.owner.semantics.derivative_declared
            or 'ordinary_first_derivative' not in source['evaluation_policy']['operations']):
        fail('OperationUnavailable', 'The canonical piecewise source must explicitly authorize ordinary differentiation.')
    coordinates = [float(x) for x in queries.values]
    arguments = encoded(dict(recipe=admitted.owner.recipe(source),
                             queries=[dict(kind='binary64', bits=struct.pack('>d', x).hex()) for x in coordinates]))
    declaration = admitted.owner.declaration
    declaration.prepare_arguments('ordinary_first_derivative', arguments)
    manifest = declaration.declaration()
    operation, = [op for op in manifest['operations'] if op['operation_id'] == 'ordinary_first_derivative']
    backend = context.derivative_backend
    digest = backend['sha256']
    actor, = [r for r in source['provider']['dependencies'] if r['id'] == POLYNOMIAL]
    saved_digest = actor['content_sha256']
    read_contract = getattr(context, 'read_contract', {})
    transition = read_contract.get('piecewise_derivative_runtime_transition')
    if (actor['revision'] != 'installed.backend.v1' or (saved_digest != digest and transition
            != dict(previous_sha256=saved_digest, current_sha256=digest))):
        fail('ExecutionContract', 'The derivative source and active polynomial runtime have different identities.')
    closure = json.loads(context._framework(backend['path'], 1048576, digest))
    if closure['schema'] != 'gxtxt.numeric.original-backend-closure.v1':
        fail('ExecutionContract', 'The derivative requires the original supervised polynomial backend closure.')
    host = context.host
    if not host.tcl.getboolean(host.call('::GX::moduleIsEnabled', 'math.numeric')):
        fail('OperationUnavailable', 'The source-authorized Numeric provider is disabled.')
    for row in closure['framework_files'] + closure['runtime_files']:
        path = Path(row['path'])
        if not path.is_absolute():
            path = framework_file(row['path'])
        elif path.resolve() != path:
            fail('BackendUnavailable', 'The polynomial runtime requires exact installed source paths.')
        held = context.files.get(str(path))
        if path.is_relative_to(ROOT):
            context._observe_framework_member(path.relative_to(ROOT).as_posix())
        elif held is None:
            context._file(path, row['size'], row['sha256'])
        elif (held[1] != row['sha256'] or path.stat(follow_symlinks=False).st_size != row['size']
                or identity(path.stat(follow_symlinks=False)) != held[0]):
            fail('SourceChanged', 'A held source differs from the supervised polynomial runtime.')
    host.call('::GX::pluginVerifyInstalledInventory', str(ROOT/'plugins/modules/math.numeric'))
    host.call('::GX::modulePublicApiActivate', 'math.numeric', API)
    registration = host.registered_operation_snapshot(API, OPERATION)
    entry = registration['entry_source']
    entries = {r['path']: r for r in closure['framework_files']}
    if (registration['provider_kind'] != 'module' or registration['provider_id'] != 'math.numeric'
            or not registration['provider_enabled'] or registration['api_version'] != 1
            or context.files[str(ROOT/entry['relative_path'])][1] != entry['raw_sha256']
            or entries[PROGRAM]['sha256'] != operation['authority']['implementation_sha256']):
        fail('RegistrationChanged', 'The source-authorized Numeric polynomial evaluator is unavailable.')
    context._observe_framework_member(entry['relative_path'])
    # The program itself is explicitly named in the scientific operation
    # contract; this is not the generic framework inventory.
    context._framework(PROGRAM, entries[PROGRAM]['size'], entries[PROGRAM]['sha256'])
    if (any(os.environ.get(k) != v for k, v in closure['environment'].items())
            or any(p.exists() or p.is_symlink() for p in (Path.home()/'.octaverc', Path.cwd()/'.octaverc'))):
        fail('ExecutionContract', 'The polynomial runtime environment differs from its admitted closure.')
    budgets = source['evaluation_policy']['budgets']
    # C02 bounds retained scientific operands in the compiler. C01 independently bounds the
    # complete public response, including signed coordinates and scientific provenance.
    maximum = min(manifest['budget']['max_output_bytes'], operation['budget']['max_output_bytes'])
    work = min(budgets['max_primitive_work'], manifest['budget']['max_work_units'], operation['budget']['max_work_units'])
    deadline = min(budgets['timeout_ms'], manifest['budget']['max_wall_time_ms'], operation['budget']['max_wall_time_ms'])
    context.deadline = min(context.deadline, context.started_at + deadline/1000.)
    context.remaining_ms()
    program = context.owners['piecewise_derivative_program_v1']
    try:
        plan = program.compile_ordinary_derivatives(source, admitted.owner.authority, coordinates)
    except ValueError as exc:
        fail(getattr(exc, 'code', 'PiecewiseDerivative'), str(exc))
    groups = {key: [] for key in plan['models']}
    for row in plan['rows']:
        if row['status'] == 'ready':
            groups[row['numeric_model_node_id']].append(row['coordinate'])
    source_work = plan['source_work']
    numeric_work = sum((2 * len(plan['models'][key]['coefficients']) + 3) * len(xs) for key, xs in groups.items())
    if source_work + numeric_work > work:
        fail('EvaluationBudget', 'The derivative proof and polynomial evaluations exceed the source work allowance.')
    replies, runs = {}, []
    for key, xs in groups.items():
        model = plan['models'][key]
        reply, child = _run(context, admitted.token, model, xs, digest)
        replies[key] = reply
        runs.append(dict(model_node_id=key, coordinate_count=len(xs), degree=len(model['coefficients'])-1,
                         coefficient_sha256=sha256(packed(model['coefficients'])).hexdigest(),
                         rounded_coefficient_indices=model['rounded_coefficient_indices'],
                         zeroed_coefficient_indices=model['zeroed_coefficient_indices'],
                         output_scale_exponent=model['output_scale_exponent'], runtime=child))
    try:
        rows = program.qualify_derivative_samples(plan, replies)
    except ValueError as exc:
        fail(getattr(exc, 'code', 'EvaluationCorrespondence'), str(exc))
    coordinate_unit = plan['coordinate_unit']
    response_unit = next(s['type']['unit'] for s in source['symbols'] if s['id'] == plan['output'])
    response_unit = admitted.owner.authority.unit(response_unit)
    quotient = admitted.owner.authority.arithmetic('/', response_unit, coordinate_unit)
    if response_unit != '1' or coordinate_unit != '1':
        fail('UnitDomain', 'This piecewise polynomial derivative requires a dimensionless coordinate and response.')
    result = dict(schema='gxtxt.piecewise.ordinary-first-derivative-result.v1', coordinate_unit=coordinate_unit,
                  unit='1', numerator_unit=response_unit, denominator_unit=coordinate_unit,
                  dimension_key=quotient['dimension_key'], rows=rows)
    receipt = dict(schema='gxtxt.piecewise.ordinary-first-derivative-receipt.v1',
                   profile_sha256=sha256(context.profile_bytes).hexdigest(), unit_context_sha256=context.unit_context['fingerprint_sha256'],
                   source_unit_context_sha256=source['unit_context']['fingerprint_sha256'],
                   argument_sha256=sha256(arguments).hexdigest(), numeric_source_sha256=entries[PROGRAM]['sha256'],
                   backend_closure_sha256=digest, query_count=len(rows), query_values_sha256=sha256(packed(coordinates)).hexdigest(),
                   result_rows_sha256=sha256(json.dumps(encode_value(rows), ensure_ascii=False, allow_nan=False,
                       sort_keys=True, separators=(',', ':')).encode('utf-8')).hexdigest(),
                   registered_execution_performed=bool(runs), source_proof_work=source_work,
                   numeric_work_bound=numeric_work, branch_executions=runs)
    return DerivativeEvaluation(context, registration, maximum, result, receipt)
