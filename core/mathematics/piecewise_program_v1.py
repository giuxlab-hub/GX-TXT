"""Lower selected, admitted piecewise values to typed Numeric operands."""
# SPDX-License-Identifier: GPL-3.0-or-later
from bisect import bisect_left
from fractions import Fraction
import math

from domain_semantics_v1 import _Request
from finite_polynomial_program_v1 import _binary64, fail
from piecewise_partition_v1 import partition
from unit_type_semantics_v1 import check_scalar_unit_types


OPERATORS = {f'gxtxt.math.arithmetic.{op}.v1':op for op in ('add','subtract','multiply','divide','power')}
OPERATORS['gxtxt.math.arithmetic.negative.v1'] = 'negate'


def lower_value(request, root, coordinate):
    """Visit only the selected value subtree, preserving shared operands and child order."""
    program, scalars, slots = [], [], {}
    def visit(identity):
        if identity in slots:
            return slots[identity]
        request.charge()
        node = request.nodes[identity]
        op, attr = node['operator_id'], node['attributes']
        if op == 'gxtxt.math.symbol.reference.v1' and attr['symbol_id'] == coordinate:
            row = ['coordinate']
        elif op in OPERATORS:
            inputs = [visit(child) for child in node['children']]
            if len(inputs) != (1 if OPERATORS[op]=='negate' else 2):
                fail('PiecewiseExpression','An arithmetic operation has an unsupported number of operands')
            row = [OPERATORS[op],*inputs]
        else:
            if op == 'gxtxt.math.literal.scalar.v1':
                value = attr['value']
            elif op == 'gxtxt.math.parameter.reference.v1' and attr['symbol_id'] in request.parameters:
                value = request.parameters[attr['symbol_id']]
            elif op == 'gxtxt.math.constant.reference.v1':
                assignment = request.symbols[attr['symbol_id']].get('declared_assignment',{})
                if assignment.get('kind') != 'scalar':
                    fail('PiecewiseExpression','The selected constant requires an original scalar assignment')
                value = assignment['value']
            else:
                fail('PiecewiseExpression','The selected value has no registered scalar Numeric translation')
            row = ['scalar',len(scalars)]
            scalars.append(_binary64(value,request))
        slots[identity] = len(program)
        program.append(row)
        return slots[identity]
    visit(root)
    return program, scalars


def _policy_budget(source):
    policy = source['evaluation_policy']
    if (policy['default_action']!='notation_only' or policy['operations'] not in (
            ['evaluate'], ['evaluate', 'ordinary_first_derivative'], ['evaluate', 'bounded_piecewise_extrema'],
            ['evaluate', 'ordinary_first_derivative', 'bounded_piecewise_extrema'])
            or policy['precision_intent']!='binary64' or not policy['budgets']['cancellation_required']):
        fail('EvaluationPolicy','Piecewise sampling requires an explicit cancellable binary64 evaluation policy')
    budget = policy['budgets']
    if budget['max_primitive_work'] < 1 or budget['max_samples'] < 1:
        fail('EvaluationBudget', 'The piecewise policy requires a positive work and sampling allowance')
    return budget


def _source_plan(source, authority, maximum_work):
    check_scalar_unit_types(source, authority)
    profile = partition(source, authority, maximum_work=maximum_work)
    remaining = maximum_work - profile['primitive_proof_work']
    if remaining <= 0:
        fail('EvaluationBudget', 'The piecewise interval proof consumed the stored work allowance')
    request = _Request(source, authority, maximum_work=remaining)
    outputs = source['definition']['output_symbol_ids']
    if len(outputs) != 1 or authority.unit(request.symbols[outputs[0]]['type']['unit']) != '1':
        fail('PiecewiseUnit', 'This expression backend requires a dimensionless scalar output')
    if source['domains']['admitted_evaluation']['status'] != 'available':
        fail('EvaluationDomain', 'Piecewise sampling requires its original evaluation domain')
    return profile, request, outputs[0]


def check_evaluable_source(source, authority):
    """Check numerical support on reachable evaluation branches without executing any branch."""
    budget = _policy_budget(source)
    profile, request, _ = _source_plan(source, authority, min(1000000, budget['max_primitive_work']))
    roots = dict.fromkeys(row['value_node_id'] for row in profile['intervals']
                          if row['admitted_evaluation'] and row['requested_query_or_sample'] is not False)
    for root in roots:
        lower_value(request, root, profile['coordinate'])
    authority.assert_current()


def compile_queries(source, authority, coordinates):
    budget = _policy_budget(source)
    if not 1 <= len(coordinates) <= min(4096, budget['max_samples']):
        fail('EvaluationBudget', 'The piecewise query exceeds the stored sampling allowance')
    if any(type(x) is not float or not math.isfinite(x) for x in coordinates):
        fail('QueryValues', 'The piecewise source requires finite binary64 coordinates')
    profile, request, output = _source_plan(source, authority, min(1000000, budget['max_primitive_work']))
    coordinate = profile['coordinate']
    spans = profile['intervals']
    def limit(row, key, default):
        edge = row[key]
        return request.scalar(edge['value']) if edge['kind']=='finite' else default
    uppers = [(limit(row,'upper',math.inf),int(row['upper_closed'])) for row in spans]
    lowers = [limit(row,'lower',-math.inf) for row in spans]
    groups = {}
    for index, value in enumerate(coordinates):
        point = Fraction.from_float(value)
        offset = bisect_left(uppers,(point,1))
        if offset == len(spans):
            fail('EvaluationDomain','A coordinate lies outside the piecewise definition')
        row = spans[offset]
        if (point < lowers[offset] or point == lowers[offset] and not row['lower_closed']
                or row['admitted_evaluation'] is not True or row['requested_query_or_sample'] is False):
            fail('EvaluationDomain','A coordinate is outside the declared piecewise evaluation sets')
        key = row['branch_node_id']
        if key not in groups:
            program, scalars = lower_value(request,row['value_node_id'],coordinate)
            groups[key] = dict(branch_id=row['branch_id'],branch_node_id=key,value_node_id=row['value_node_id'],source_rows=[],
                               program=program,scalars=scalars,coordinates=[])
        group = groups[key]
        request.charge(len(group['program']))
        group['source_rows'].append(index)
        group['coordinates'].append(value)
    retained = 8*(4*len(coordinates)+sum(len(group['scalars']) for group in groups.values()))
    if retained > budget['max_retained_bytes']:
        fail('EvaluationBudget','The selected branch operands exceed the stored byte allowance')
    authority.assert_current()
    return dict(coordinate=coordinate,coordinate_unit=profile['coordinate_unit'],output=output,unit='1',branch_order=profile['branch_order'],
                groups=list(groups.values()),point_count=len(coordinates),source_work=request.work+profile['primitive_proof_work'])
