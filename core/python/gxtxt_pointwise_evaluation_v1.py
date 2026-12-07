"""Evaluate a committed sum of two canonical Function Datasets with their original owners."""
# SPDX-License-Identifier: GPL-3.0-or-later
from fractions import Fraction
from hashlib import sha256
import struct

from gxtxt_finite_function_evaluation_v1 import FiniteEvaluation, NumericArray, encoded, fail, packed, typed, vector
from gxtxt_function_read_contract_v1 import qualified_finite_actor
from gxtxt_function_object_host_v1 import _end, _stage_start, evaluate_dataset, read
from gxtxt_piecewise_numeric_v1 import PiecewiseActor, RECEIPT_FIELDS


PROVIDER = 'function.quantity_pointwise_sum_v1'
NUMERIC_SOURCE = 'plugins/modules/math.numeric/api/octave/gxtxt_numeric_expression_v1.m'


class PointwiseActor(PiecewiseActor):
    provider = PROVIDER


class PointwiseEvaluation(FiniteEvaluation):
    wire_schema = 'urn:gxtxt:mathematics:pointwise-evaluation-wire:v1'
    vector_fields = ('xq', 'yq')

    def verify_operands(self):
        host = self.actor.context.host
        host.tcl.call('::GX::datasetAuthorityTransaction', host.session,
                      '::GX::FunctionObject::_checkAlgebraOperands', host.session,
                      tuple(self.entries), tuple(self.carriers))

    def validate_wire(self, wire):
        super().validate_wire(wire)
        self.verify_operands()
        self.actor.context.remaining_ms()


def _query_contract(admitted, queries):
    context = admitted.context
    source = admitted.source
    policy = source['evaluation_policy']
    if (context.provider != PROVIDER or context.bridge_operation != 'evaluate_dataset_function'
            or qualified_finite_actor(context, source) != context.evaluation_actor['sha256']
            or policy['operations'] != ['evaluate']):
        fail('EvaluationPolicy', 'The saved sum requires an explicit grant and its declared addition actor.')
    x = [float(value) for value in queries.values]
    declaration = context.declaration.declaration()
    arguments = dict(recipe=admitted.owner.recipe(source),
                     queries=[dict(kind='binary64', bits=struct.pack('>d', value).hex()) for value in x])
    context.declaration.prepare_arguments('evaluate', encoded(arguments))
    operation, = [row for row in declaration['operations'] if row['operation_id'] == 'evaluate']
    limits = policy['budgets']
    budget = {key:min(declaration['budget'][key], operation['budget'][key], limits[limit])
              for key, limit in [('max_work_units','max_primitive_work'),('max_wall_time_ms','timeout_ms'),
                                 ('max_output_bytes','max_retained_bytes')]}
    if not 1 <= len(x) <= min(limits['max_samples'], 4096) or 40 * len(x) > budget['max_output_bytes']:
        fail('EvaluationBudget', 'The pointwise samples exceed the saved numerical allowance.')
    domain = context.owners['domain_semantics_v1']._Request(source, context.unit_authority, budget['max_work_units'])
    admitted_domain = domain.domain(source['domains']['admitted_evaluation'], 'admitted_evaluation')
    domain.charge(3 * len(x))
    for index, value in enumerate(x):
        if not domain.inside(admitted_domain, {'u': Fraction.from_float(value)}):
            fail('QueryDomain', f'Coordinate {index+1} is outside the admitted common domain.')
    return x, budget


def evaluate(admitted, queries):
    x, budget = _query_contract(admitted, queries)
    if hasattr(admitted, 'pointwise_sample_inputs'):
        return _add_samples(admitted, x, budget, admitted.pointwise_sample_inputs)

    context, source = admitted.context, admitted.source
    x_unit, y_unit = [row['type']['unit']['unit_id'] for row in source['symbols']]
    host = context.host
    query_digest = sha256(packed(x)).hexdigest()
    deadline = context.started_at + min(120000, source['evaluation_policy']['budgets']['timeout_ms']) / 1000.
    original_read = admitted['receipt']
    original_bytes = admitted['function_uint8'].values.tobytes()
    original_entry = host.call('::GX::FunctionObject::_algebraOperand', admitted.token)
    _end(host, admitted.token)
    operands, entries, carriers, rows, extrapolated = [], [], [], [], []
    for node in source['definition']['nodes'][:2]:
        attrs = node['attributes']
        ref = attrs['source']
        child = evaluate_dataset(host, ref['id'], queries, _stage_start(deadline), operand_node=attrs)
        try:
            data = child['dataset']
            result = child['evaluation']['result']
            receipt = child['evaluation']['receipt']
            x_child = vector(result, 'xq', len(x))
            y_child = vector(result, 'yq', len(x))
            output_digest = sha256(packed(y_child)).hexdigest()
            if (data['input_unit'] != x_unit or data['output_unit'] != y_unit
                    or data['unit_context_sha256'] != admitted['receipt']['unit_context_sha256']
                    or packed(x_child) != packed(x) or receipt['query_values_sha256'] != query_digest
                    or receipt['result_values_sha256'] != output_digest):
                fail('EvaluationCorrespondence', 'The referenced Function returned different coordinates, units or values.')
            if data['provider_id'] == 'function.accepted_polynomial_v1':
                extrapolated = [i for i, flag in enumerate(result['is_extrapolated'].values) if flag]
            rows.append(dict(dataset_id=ref['id'], provider_id=data['provider_id'],
                             revision_sha256=sha256(ref['revision'].encode()).hexdigest(),
                             carrier_sha256=data['carrier_sha256'], definition_sha256=data['definition_sha256'],
                             output_sha256=output_digest, execution_receipt_sha256=sha256(encoded(receipt)).hexdigest()))
            entries.append(host.call('::GX::FunctionObject::_algebraOperand', child.admitted.token))
            carriers.append(child.admitted['function_uint8'].values.tobytes())
            operands.append([float(value) for value in y_child])
        finally:
            _end(host, child.admitted.token)
    if {row['provider_id'] for row in rows} != {'function.accepted_polynomial_v1', 'function.quantity_real_ast_v1'}:
        fail('OperandFamily', 'The stored pair requires the original fitted and declared physical Functions.')
    # Re-admit the identical committed sum for the final stage. Each stage owns
    # its own bounded transaction and remains within the saved composite deadline.
    fresh = read(host, None, original_read['dataset_id'], _stage_start(deadline), bridge_operation='evaluate_dataset_function')
    try:
        host.tcl.call('::GX::datasetAuthorityTransaction', host.session,
                      '::GX::FunctionObject::_checkSourceState', original_entry)
        if (fresh['function_uint8'].values.tobytes() != original_bytes
                or any(fresh['receipt'][key] != original_read[key] for key in
                       ('dataset_revision','source_definition_sha256','unit_context_sha256','profile_sha256'))):
            fail('SourceChanged', 'The saved sum changed while its referenced Functions were sampled.')
        fresh.pointwise_sample_inputs = (operands, entries, carriers, rows, extrapolated)
        final = fresh.context.evaluate_finite(fresh, queries)
        final.admitted = fresh
        return final
    except BaseException:
        _end(host, fresh.token)
        raise


def _add_samples(admitted, x, budget, inputs):
    context = admitted.context
    operands, entries, carriers, rows, extrapolated = inputs
    x_unit, y_unit = [row['type']['unit']['unit_id'] for row in admitted.source['symbols']]
    actor = PointwiseActor(context, budget, context.evaluation_actor['sha256'])
    expression = 'v0+v1'
    symbol_units = dict(v0=y_unit, v1=y_unit)
    operands_request = [typed(expression), typed(dict(v0=operands[0], v1=operands[1])), typed(symbol_units)]
    unit_contract = dict(symbol_units=symbol_units, output_unit=y_unit,
                         registry_sha256=context.unit_context['fingerprint_sha256'])
    total, process = actor.run(operands_request, options=typed(dict(output_unit=y_unit)), quantity_units=unit_contract)
    if (total.get('schema') != 'gxtxt.numeric_expression.v1' or total.get('unit') != y_unit
            or total.get('expression') != expression or total.get('numeric_owner') != 'NUMERIC_API_v1'
            or total.get('domain_policy') != 'finite_real_or_error'):
        fail('EvaluationCorrespondence', 'The registered Numeric result differs from the saved pointwise operation.')
    y = vector(total, 'values', len(x))
    result = dict(schema='gxtxt.pointwise-sum.binary64-result.v1', coordinate_unit=x_unit, unit=y_unit,
                  xq=NumericArray(x, [len(x),1]), yq=NumericArray(y, [len(x),1]))
    admission = admitted['receipt']
    addition = {field:str(process[field]) for field in RECEIPT_FIELDS}
    addition['actual_child_runtime_checked'] = True
    receipt = dict(schema='gxtxt.pointwise-sum.evaluation.v1', registered_execution_performed=True,
                   numeric_operation=actor.selector, numeric_actor_sha256=actor.backend_sha,
                   numeric_source_sha256=context.files[str(context.owner.framework/NUMERIC_SOURCE)][1],
                   source_definition_sha256=admission['source_definition_sha256'],
                   profile_sha256=admission.get('read_contract',admission)['profile_sha256'],
                   unit_context_sha256=admission['unit_context_sha256'], query_values_sha256=sha256(packed(x)).hexdigest(),
                   result_values_sha256=sha256(packed(y)).hexdigest(), operand_receipts=rows,
                   addition_execution=addition, fit_extrapolated_positions=extrapolated)
    evaluation = PointwiseEvaluation(actor, receipt, result, dict(xq=packed(x), yq=packed(y)))
    evaluation.entries, evaluation.carriers = entries, carriers
    evaluation.verify_operands()
    return evaluation
