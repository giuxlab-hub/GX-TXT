"""Sample an authenticated physical expression through the original Numeric operation."""
# SPDX-License-Identifier: GPL-3.0-or-later
from hashlib import sha256
import struct

from gxtxt_finite_function_evaluation_v1 import FiniteEvaluation, NumericArray, encoded, fail, packed, typed, vector
from gxtxt_function_read_contract_v1 import qualified_finite_actor
from gxtxt_piecewise_numeric_v1 import PiecewiseActor, RECEIPT_FIELDS

PROVIDER = 'function.quantity_real_ast_v1'
NUMERIC_SOURCE = 'plugins/modules/math.numeric/api/octave/gxtxt_numeric_expression_v1.m'


class QuantityActor(PiecewiseActor):
    provider = PROVIDER


class QuantityEvaluation(FiniteEvaluation):
    wire_schema = 'urn:gxtxt:mathematics:quantity-expression-evaluation-wire:v1'
    vector_fields = ('xq', 'yq')


def evaluate(admitted, queries):
    context, source = admitted.context, admitted.source
    selected = qualified_finite_actor(context, source)
    if (context.provider != PROVIDER or context.bridge_operation != 'evaluate_dataset_function'
            or selected != context.evaluation_actor['sha256']):
        fail('ExecutionContract', 'This stored physical Function requires its exact registered Numeric actor.')
    coordinates = [float(value) for value in queries.values]
    declaration = context.declaration.declaration()
    arguments = encoded(dict(recipe=admitted.owner.recipe(source),
                             queries=[dict(kind='binary64', bits=struct.pack('>d', x).hex()) for x in coordinates]))
    context.declaration.prepare_arguments('evaluate', arguments)
    operation, = [row for row in declaration['operations'] if row['operation_id'] == 'evaluate']
    limits = source['evaluation_policy']['budgets']
    budget = {key:min(declaration['budget'][key], operation['budget'][key])
              for key in ('max_work_units', 'max_wall_time_ms', 'max_output_bytes')}
    budget['max_work_units'] = min(budget['max_work_units'], limits['max_primitive_work'])
    budget['max_wall_time_ms'] = min(budget['max_wall_time_ms'], limits['timeout_ms'])
    budget['max_output_bytes'] = min(budget['max_output_bytes'], limits['max_retained_bytes'])
    actor = QuantityActor(context, budget, selected)
    try:
        groups = context.owners['quantity_expression_samples_v1'].stored_sample_requests(
            source, context.unit_authority, coordinates, max_work=budget['max_work_units'],
            max_bytes=budget['max_output_bytes'])
    except ValueError as error:
        fail(getattr(error, 'code', 'QuantityExpression'), str(error))
    values = [None] * len(coordinates)
    executions = []
    context.host.call('::GX::FunctionObject::_check', admitted.token)
    for group in groups:
        context.remaining_ms()
        expression = group['expression']
        output_unit = group['output_unit']
        unit_contract = dict(symbol_units=group['symbol_units'], output_unit=output_unit,
                             registry_sha256=context.unit_context['fingerprint_sha256'])
        result, child = actor.run([typed(value) for value in (expression, group['symbols'], group['symbol_units'])],
                                  options=typed({'output_unit': output_unit}), quantity_units=unit_contract)
        if (result.get('schema') != 'gxtxt.numeric_expression.v1' or result.get('unit') != output_unit
                or result.get('expression') != expression or result.get('numeric_owner') != 'NUMERIC_API_v1'
                or result.get('domain_policy') != 'finite_real_or_error'):
            fail('EvaluationCorrespondence', 'The original Numeric response differs from the admitted expression or unit.')
        positions = group['positions']
        for index, value in zip(positions, vector(result, 'values', len(positions)), strict=True):
            if values[index] is not None:
                fail('EvaluationCorrespondence', 'A coordinate received two physical results.')
            values[index] = value
        executions.append(dict({field:str(child[field]) for field in RECEIPT_FIELDS}, actual_child_runtime_checked=True))
    if not groups or any(value is None for value in values):
        fail('EvaluationCorrespondence', 'Every coordinate requires one admitted physical result.')
    context.host.call('::GX::FunctionObject::_check', admitted.token)
    coordinate_unit = source['domains']['admitted_evaluation']['coordinates'][0]['unit']['unit_id']
    reading = admitted['receipt']
    result = dict(schema='gxtxt.quantity-expression.binary64-result.v1', coordinate_unit=coordinate_unit,
                  unit=groups[0]['output_unit'], xq=NumericArray(coordinates, [len(values),1]),
                  yq=NumericArray(values, [len(values),1]))
    receipt = dict(schema='gxtxt.quantity-expression.evaluation.v1', registered_execution_performed=True,
                   numeric_operation=actor.selector, numeric_actor_sha256=actor.backend_sha,
                   numeric_source_sha256=context.files[str(context.owner.framework/NUMERIC_SOURCE)][1],
                   source_definition_sha256=reading['source_definition_sha256'],
                   profile_sha256=reading.get('read_contract',reading)['profile_sha256'],
                   unit_context_sha256=reading['unit_context_sha256'], query_values_sha256=sha256(packed(coordinates)).hexdigest(),
                   result_values_sha256=sha256(packed(values)).hexdigest(),
                   program_sha256=sha256(encoded(groups)).hexdigest(), branch_executions=executions)
    return QuantityEvaluation(actor, receipt, result, {key:packed(result[key].values) for key in QuantityEvaluation.vector_fields})
