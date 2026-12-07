"""Compile lexical coefficient lookups and polynomial terms for the registered finite Numeric operation."""
# SPDX-License-Identifier: GPL-3.0-or-later
from fractions import Fraction
import math

from finite_dense_coefficients_v1 import OPERATOR
from finite_dense_domain_v1 import DensePolynomialDomain
from finite_index_law_v1 import _integer
from finite_polynomial_program_v1 import _binary64, _limits, fail


SCHEMA = 'gxtxt.finite-polynomial.binary64-program.v2'
CODES = {'arithmetic.positive':4,'arithmetic.negative':5,'arithmetic.add':6,
         'arithmetic.subtract':7,'arithmetic.multiply':8}


def dense_program_cost(plan, coordinates, count):
    rows = plan['instructions']
    entries = len(plan['coefficient_values'])
    tables = len(plan['coefficient_origins'])
    binaries = sum(row[0] in (6,7,8) for row in rows)
    lookups = sum(row[0] == 9 for row in rows)
    work = entries + coordinates*(count*(len(rows)+2*binaries+lookups+1)+1)
    fixed = 8*(6*len(rows)+4*count+5*coordinates+entries+3*tables)
    return work, fixed, 8*(len(rows)+count+20)


def compile_dense_polynomial(source, authority, coordinates):
    policy = source['evaluation_policy']
    if (policy['operations'] != ['evaluate'] or policy['precision_intent'] != 'binary64'
            or policy['default_action'] != 'notation_only'):
        fail('EvaluationPolicy','The stored declaration must explicitly authorize binary64 sampling')
    request = DensePolynomialDomain(source,authority)
    selected = request.policy
    if selected['accumulation'] != dict(owner_operation_id='bounded_indexed_sum',owner_version='1',
            method='declared_order',precision='binary64',nonfinite_policy='reject',overflow_policy='reject',
            cancellation_policy='abort_without_result'):
        fail('AccumulationContract','The source requires a different reduction operation')
    limits = _limits(source,selected)
    n, count = len(coordinates), selected['term_count']
    if not 1 <= n <= limits['max_coordinates'] or count > limits['max_terms'] or n*count > 1048576 or not limits['timeout_ms']:
        fail('EvaluationBudget','The dense sampling request exceeds its coordinate or term allowance')
    admitted = request.domains['admitted_evaluation']
    if admitted is None:
        fail('EvaluationDomain','The source must explicitly admit a query domain')
    for x in coordinates:
        if type(x) is not float or not math.isfinite(x):
            fail('QueryValues','Coordinates must be finite binary64 values')
        point = {request.coordinate:Fraction.from_float(x)}
        if any(row is not None and not request.inside(row,point) for row in
               (request.domains['definition'],admitted,request.domains['requested_query_or_sample'])):
            fail('EvaluationDomain','A query lies outside the declared evaluation sets')
    law = request.relationships['finite_policies'][0]['index_law']
    bounds = selected['range']
    columns = []
    if count:
        step = _integer(bounds['step'])
        first = _integer(bounds['lower']) + law['first_anchor_offset']*step
        if max(abs(first),abs(first+(count-1)*step)) > 2**53:
            fail('IndexPrecision','The requested finite indices exceed exact binary64 integers')
        columns = [first+i*step for i in range(count)]
    traversal = selected['traversal']
    visits = ([_integer(v) for v in traversal['permutation']]
              if traversal['order_policy'] == 'explicit_permutation' else list(columns))
    table_slots, origins, lengths, values, source_components = {}, [], [], [], {}
    elements = sum(len(t.values) for t in request.tables.values())
    if elements > limits['max_primitive_work'] or 8*elements > limits['max_retained_bytes']:
        fail('EvaluationBudget','The coefficient values exceed the declared work or storage allowance')
    for symbol, table in request.tables.items():
        if max(abs(table.origin),abs(table.origin+len(table.values)-1)) > 2**53:
            fail('IndexPrecision','The coefficient axis exceeds exact binary64 integers')
        table_slots[symbol] = len(origins)+1
        origins.append(table.origin)
        lengths.append(len(table.values))
        values.extend(_binary64(v,request) for v in table.values)
        source_components[symbol] = dict(index_symbol=table.index_symbol_id,origin=table.origin,unit=table.unit,
                                          component_ids=list(table.component_ids))
    slots, rows = {}, []
    for identity in request.node_types:
        if identity == request.root:
            continue
        node = request.nodes[identity]
        key = node['operator_id'].removeprefix('gxtxt.math.').removesuffix('.v1')
        children = [slots[child] for child in node['children']]
        name = node['attributes'].get('symbol_id')
        operand = 0.0
        if node['operator_id'] == OPERATOR:
            opcode, operand = 9,table_slots[name]
        elif key == 'symbol.reference':
            opcode = 1 if name == request.coordinate else 2
        elif key in ('literal.scalar','constant.reference','parameter.reference'):
            opcode = 3
            if key == 'literal.scalar':
                original = node['attributes']['value']
            elif key == 'constant.reference':
                original = request.symbols[name]['declared_assignment']['value']
            else:
                original = request.parameters[name]
            operand = _binary64(original,request)
        else:
            opcode = CODES[key]
        left,right = (children+[0,0])[:2]
        scales = request.plans.get(identity,{})
        rows.append([opcode,left,right,operand,scales.get('left_scale',1.0),scales.get('right_scale',1.0)])
        slots[identity] = len(rows)
    body_unit = request.node_types[request.body]['unit']
    plan = dict(schema=SCHEMA,node_ids='\n'.join(slots),instructions=rows,
        coefficient_origins=origins,coefficient_lengths=lengths,coefficient_values=values,
        input_unit=authority.unit(request.symbols[request.coordinate]['type']['unit']),
        term_unit=body_unit,output_unit=authority.unit(request.symbols[request.output]['type']['unit']),
        output_scale=request.output_plan['right_scale'],empty_policy=selected['empty_range_policy'],**limits)
    if 'empty_identity' in selected:
        plan['empty_identity'] = dict(value=0.0,unit=body_unit)
    work, fixed, per_row = dense_program_cost(plan,n,count)
    if work > limits['max_primitive_work'] or fixed+per_row > limits['max_retained_bytes']:
        fail('EvaluationBudget','The dense polynomial exceeds its work or storage allowance')
    authority.assert_current()
    return dict(program=plan,column_indices=columns,visit_indices=visits,coefficient_components=source_components)
