"""Check and deliver selected terms through the original bounded Numeric Actor."""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import struct

from gxtxt_finite_function_evaluation_v1 import (
    FiniteEvaluation, NumericActor, encoded, fail, packed, typed, vector,
)
from gxtxt_script_bridge_server import NumericArray


WIRE = 'urn:gxtxt:mathematics:finite-term-selection-wire:v1'
SCOPE = 'term_formation_and_output_conversion_unbounded_no_addition_performed'


class FiniteTermActor(NumericActor):
    selector = 'finite_polynomial_terms'
    individual_terms = True


class TermSelection(FiniteEvaluation):
    wire_schema = WIRE
    vector_fields = ('xq', 'indices', 'formed_terms', 'values')


def _cost(context, plan, n, count, prefix):
    if prefix:
        return 2*n*count+n, 8*(6*n*count+2*count+3*n), 0
    rows = plan['instructions']
    if context.indexed_evaluation:
        work, fixed, row = context.owners['finite_dense_program_v1'].dense_program_cost(plan,n,count)
    else:
        work = n*(count*(len(rows)+2*sum(row[0]>=6 for row in rows)+1)+1)
        fixed, row = 8*(6*len(rows)+4*count+5*n), 8*(len(rows)+count+20)
    return work, fixed+16*n*count, row


def evaluate(admitted, queries, selection, saved_actor):
    context, source = admitted.context, admitted.source
    if hasattr(context,'read_contract'):
        fail('ExecutionContract', 'Selected terms require the current declared evaluation provider')
    coordinates = [float(v) for v in queries.values]
    indices, unit = selection
    prefix = context.provider == 'function.functional_series_v1'
    arguments = encoded(dict(recipe=admitted.owner.recipe(source),
        queries=[dict(kind='binary64',bits=struct.pack('>d',x).hex()) for x in coordinates]))
    context.declaration.prepare_arguments('evaluate',arguments)
    try:
        if prefix:
            owner = context.owners['formal_series_prefix_program_v1']
            compiled = owner.compile_geometric_prefix(source,admitted.owner.authority,coordinates)
        elif context.indexed_evaluation:
            owner = context.owners['finite_dense_program_v1']
            compiled = owner.compile_dense_polynomial(source,admitted.owner.authority,coordinates)
        else:
            owner = context.owners['finite_polynomial_program_v1']
            compiled = owner.compile_finite_polynomial(source,admitted.owner.authority,coordinates)
        plan, columns, association = context.owners['finite_term_selection_v1'].select_terms(
            compiled, indices, unit, len(coordinates), prefix=prefix)
    except ValueError as error:
        fail(getattr(error,'code','FiniteProgram'),str(error))
    declaration = context.declaration.declaration()
    operation, = [row for row in declaration['operations'] if row['operation_id']=='evaluate']
    budget = {key:min(declaration['budget'][key],operation['budget'][key]) for key in
              ('max_work_units','max_wall_time_ms','max_output_bytes')}
    limits = plan['limits'] if prefix else plan
    limits['max_primitive_work'] = min(limits['max_primitive_work'],budget['max_work_units'])
    n, count = len(coordinates), len(columns)
    work, fixed, row = _cost(context,plan,n,count,prefix)
    if (work > limits['max_primitive_work'] or fixed+row > limits['max_retained_bytes']
            or 16*n*len(indices) > budget['max_output_bytes']):
        fail('EvaluationBudget', 'Selected term formation or delivery exceeds the bounded allowance')
    reserved = fixed if not row else fixed+row*min(n,(limits['max_retained_bytes']-fixed)//row)
    context.deadline = min(context.deadline,context.started_at+budget['max_wall_time_ms']/1000.)
    actor_type = FiniteTermActor
    if prefix:
        from gxtxt_geometric_prefix_evaluation_v1 import PrefixActor

        class GeometricTermActor(PrefixActor):
            selector = 'geometric_prefix_terms'
            individual_terms = True

        actor_type = GeometricTermActor
    actor = actor_type(context,budget,saved_actor)
    context.host.call('::GX::FunctionObject::_check',admitted.token)
    result, child = actor.run([typed(v) for v in (coordinates,columns,columns,plan)])
    fixed_fields = dict(schema='gxtxt.finite-polynomial.binary64-terms.v1',coordinate_unit=plan['input_unit'],
        unit=plan['output_unit'],term_unit=plan.get('term_unit',plan['output_unit']),primitive_work=work,
        reserved_numeric_bytes=reserved,error_scope=SCOPE)
    if set(result) != set(fixed_fields).union(TermSelection.vector_fields) or any(
            result[key] != value for key,value in fixed_fields.items()):
        fail('EvaluationCorrespondence','Selected term fields differ from the held source and budget')
    reported = {key:vector(result,key,size) for key,size in
                (('xq',n),('indices',count),('formed_terms',n*count),('values',n*count))}
    if (packed(reported['xq']) != packed(coordinates) or list(reported['indices']) != columns
            or packed(reported['values']) != packed(
                [float(value)*plan.get('output_scale',1.0) for value in reported['formed_terms']])):
        fail('EvaluationCorrespondence','Selected term order, coordinates or original Unit conversion changed')
    delivery = dict(xq=coordinates,indices=[float(v) for v in indices])
    for key in ('formed_terms','values'):
        delivery[key] = [reported[key][col*n+i] for col in association for i in range(n)]
    wire_result = dict(fixed_fields, coordinate_count=n, term_count=len(indices),
                       order='one_column_per_requested_index')
    wire_result.update({key:NumericArray(values,[len(values),1]) for key,values in delivery.items()})
    receipt = dict(schema='gxtxt.installed.finite-term-selection-receipt.v1',provider_id=context.provider,
        semantic_rule_id=admitted.owner.semantics.rule.identity,source_backend_and_unit_authority_checked=True,
        profile_sha256=hashlib.sha256(context.profile_bytes).hexdigest(),registered_execution_performed=True,
        query_values_sha256=hashlib.sha256(packed(coordinates)).hexdigest(),
        argument_sha256=hashlib.sha256(arguments).hexdigest(),
        program_sha256=hashlib.sha256(encoded(dict(program=plan,columns=columns,requested=list(indices)))).hexdigest(),
        unit_context_sha256=context.unit_context['fingerprint_sha256'],backend_closure_sha256=actor.backend_sha,
        child_runtime_before_sha256=str(child['before_sha256']),child_runtime_after_sha256=str(child['after_sha256']),
        child_runtime_pid=int(str(child['child_pid'])),query_count=n)
    return TermSelection(actor,receipt,wire_result,{key:packed(v) for key,v in delivery.items()})
