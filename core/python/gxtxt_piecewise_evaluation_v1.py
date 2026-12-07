"""Return stored piecewise Function samples in query order with their original branch identities."""
# SPDX-License-Identifier: GPL-3.0-or-later
from hashlib import sha256
import struct

from gxtxt_finite_function_evaluation_v1 import FiniteEvaluation, NumericArray, encoded, fail, packed
from gxtxt_function_read_contract_v1 import qualified_finite_actor
from gxtxt_piecewise_numeric_v1 import PROVIDER, PiecewiseActor


class PiecewiseEvaluation(FiniteEvaluation):
    wire_schema = 'urn:gxtxt:mathematics:piecewise-evaluation-wire:v2'
    vector_fields = ('xq', 'values', 'branch_indices')


def evaluate(admitted, queries):
    context, source = admitted.context, admitted.source
    if context.bridge_operation != 'evaluate_dataset_function' or context.provider != PROVIDER:
        fail('ExecutionContract', 'Piecewise evaluation requires its canonical Function Dataset')
    saved = qualified_finite_actor(context, source)
    if saved is None or saved != context.finite_backend_sha256:
        fail('ExecutionContract', 'The saved Function requires a different expression actor')
    coordinates = [float(value) for value in queries.values]
    arguments = encoded(dict(recipe=admitted.owner.recipe(source),
                             queries=[dict(kind='binary64', bits=struct.pack('>d', x).hex()) for x in coordinates]))
    context.declaration.prepare_arguments('evaluate', arguments)
    declaration = context.declaration.declaration()
    operation, = [row for row in declaration['operations'] if row['operation_id'] == 'evaluate']
    limits = source['evaluation_policy']['budgets']
    budget = {key:min(declaration['budget'][key], operation['budget'][key])
              for key in ('max_work_units','max_wall_time_ms','max_output_bytes')}
    budget['max_work_units'] = min(budget['max_work_units'],limits['max_primitive_work'])
    budget['max_wall_time_ms'] = min(budget['max_wall_time_ms'],limits['timeout_ms'])
    context.deadline = min(context.deadline, context.started_at + budget['max_wall_time_ms']/1000.)
    context.remaining_ms()
    try:
        plan = context.owners['piecewise_program_v1'].compile_queries(source, admitted.owner.authority, coordinates)
    except ValueError as error:
        fail(getattr(error, 'code', 'PiecewiseExpression'), str(error))
    budget['max_work_units'] -= plan['source_work']
    if budget['max_work_units'] <= 0:
        fail('EvaluationBudget', 'The interval and expression proof consumed the available work')
    actor = PiecewiseActor(context, budget, saved)
    context.host.call('::GX::FunctionObject::_check', admitted.token)
    groups = plan['groups']
    runs = actor.run_branches([{k:group[k] for k in ('program','scalars','coordinates')} for group in groups])
    count = len(coordinates)
    definition = source['definition']
    root = next(node for node in definition['nodes'] if node['id'] == definition['root_node_id'])
    # Distinct branches may share a display label. Repeated edges in an
    # ordered first-match declaration select the first occurrence.
    branch_slots = {}
    for position, node_id in enumerate(root['children']):
        branch_slots.setdefault(node_id, position)
    values = [None] * count
    indices = [None] * count
    children = []
    for group, (delivered, child) in zip(groups, runs, strict=True):
        branch = group['branch_id']
        for index, coordinate, value in zip(group['source_rows'],group['coordinates'],delivered,strict=True):
            if not 0 <= index < count or values[index] is not None or packed([coordinate]) != packed([coordinates[index]]):
                fail('EvaluationCorrespondence', 'The selected branch differs from the original query order')
            values[index] = value
            indices[index] = branch_slots[group['branch_node_id']]
        children.append(dict(branch_id=branch, branch_node_id=group['branch_node_id'],
                             value_node_id=group['value_node_id'], coordinate_count=len(delivered),
                             runtime=child))
    if any(value is None for value in values):
        fail('EvaluationCorrespondence', 'The selected expressions did not return every requested coordinate')
    result = dict(schema='gxtxt.piecewise.binary64-result.v1', coordinate_unit=plan['coordinate_unit'],
                  unit=plan['unit'], branch_order=plan['branch_order'], xq=NumericArray(coordinates),
                  values=NumericArray(values), branch_indices=NumericArray(indices))
    receipt = dict(schema='gxtxt.installed.piecewise-evaluation-receipt.v1', provider_id=PROVIDER,
                   semantic_rule_id=admitted.owner.semantics.rule.identity,
                   profile_sha256=(context.read_contract['reference']['profile_sha256'] if hasattr(context,'read_contract')
                                   else sha256(context.profile_bytes).hexdigest()),
                   query_values_sha256=sha256(packed(coordinates)).hexdigest(),
                   program_sha256=sha256(encoded(plan)).hexdigest(), argument_sha256=sha256(arguments).hexdigest(),
                   unit_context_sha256=context.unit_context['fingerprint_sha256'], backend_closure_sha256=actor.backend_sha,
                   child_runtime_pid=int(children[0]['runtime']['child_pid']), branch_executions=children,
                   source_backend_and_unit_authority_checked=True, registered_execution_performed=True, query_count=count)
    if 'source_unit_context_sha256' in admitted['receipt']:
        receipt['source_unit_context_sha256'] = admitted['receipt']['source_unit_context_sha256']
    return PiecewiseEvaluation(actor, receipt, result, {key:packed(result[key].values) for key in PiecewiseEvaluation.vector_fields})
