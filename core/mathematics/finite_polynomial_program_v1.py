"""Compile a typed finite polynomial to a bounded binary64 Numeric request.

The caller owns Dataset admission and execution permission. This compiler
checks mathematical structure, domains, source budgets and original Unit plans
and returns inert data for the registered Numeric operation.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from fractions import Fraction
import math
import struct

from domain_semantics_v1 import _Request
from finite_sum_domain_v1 import check_finite_polynomial_domains


class FiniteProgramError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def fail(code, message):
    raise FiniteProgramError(code, message)


def _binary64(value, request):
    kind = value['kind']
    # Preserve binary signed zero as well as exact IEEE input bits.
    if kind in ('binary32','binary64'):
        fmt = '>f' if kind=='binary32' else '>d'
        number = struct.unpack(fmt,bytes.fromhex(value['bits']))[0]
    else:
        try:
            number = float(request.scalar(value))
        except OverflowError:
            fail('NumericRange', 'A declared coefficient or literal exceeds finite binary64')
    if not math.isfinite(number):
        fail('NumericRange', 'A declared coefficient or literal exceeds finite binary64')
    return number


def _limits(source, policy):
    global_limits = source['evaluation_policy']['budgets']
    local_limits = policy['work_budget']
    return dict(max_terms=min(4096,global_limits['max_terms'],local_limits['max_terms']),
        max_coordinates=min(4096,global_limits['max_samples'],local_limits['max_coordinates']),
        max_primitive_work=min(100000000,global_limits['max_primitive_work'],local_limits['max_primitive_evaluations']),
        max_retained_bytes=min(8388608,global_limits['max_retained_bytes'],local_limits['max_retained_bytes']),
        timeout_ms=min(30000,global_limits['timeout_ms']))


def compile_finite_polynomial(source, authority, coordinates):
    policy_owner = source['evaluation_policy']
    if (policy_owner['default_action'] != 'notation_only' or policy_owner['operations'] != ['evaluate'] or
            policy_owner['precision_intent'] != 'binary64'):
        fail('EvaluationPolicy', 'The stored declaration must explicitly allow binary64 evaluation')
    proof = check_finite_polynomial_domains(source,authority)
    selected = source['evaluation_policy']['finite_policies'][0]['policy']
    accumulation = dict(owner_operation_id='bounded_indexed_sum',owner_version='1',method='declared_order',
        precision='binary64',nonfinite_policy='reject',overflow_policy='reject',cancellation_policy='abort_without_result')
    if selected['accumulation'] != accumulation:
        fail('AccumulationContract', 'The finite policy must bind the installed ordered binary64 reducer')
    limits = _limits(source,selected)
    count = selected['term_count']
    n = len(coordinates)
    if not 1 <= n <= limits['max_coordinates'] or count > limits['max_terms'] or n*count > 1048576 or not limits['timeout_ms']:
        fail('EvaluationBudget', 'The declared query or term allowance is insufficient')
    request = _Request(source,authority)
    coordinate = proof['coordinate']
    domains = {name:request.domain(source['domains'][name],name) for name in
        ('definition','admitted_evaluation','requested_query_or_sample')}
    if domains['admitted_evaluation'] is None:
        fail('EvaluationDomain', 'The source must explicitly admit a query domain')
    for value in coordinates:
        if type(value) is not float or not math.isfinite(value):
            fail('QueryValues', 'Coordinates must be finite binary64 values')
        point = {coordinate:Fraction.from_float(value)}
        if any(not request.inside(domain,point) for domain in domains.values() if domain is not None):
            fail('EvaluationDomain', 'A query lies outside the declared evaluation sets')

    law = proof['binding_policy']['finite_policies'][0]['index_law']
    columns = []
    if count:
        bounds = selected['range']
        lower,step = (int(request.scalar(bounds[key])) for key in ('lower','step'))
        first = lower + step*law['first_anchor_offset']
        last = lower + step*law['last_anchor_offset']
        if max(abs(first),abs(last)) > 2**53:
            fail('IndexPrecision', 'The Numeric owner requires exactly representable binary64 indices within flintmax')
        columns = [first + offset*step for offset in range(count)]
    traversal = selected['traversal']
    visits = ([int(request.scalar(value)) for value in traversal['permutation']]
              if traversal['order_policy']=='explicit_permutation' else list(columns))
    types = proof['scalar_unit_types']
    plans = types['original_Unit_plans']
    root = source['definition']['root_node_id']
    rows, identifiers, slots = [], [], {}
    ops = {'arithmetic.positive':4, 'arithmetic.negative':5, 'arithmetic.add':6,
           'arithmetic.subtract':7, 'arithmetic.multiply':8}
    # The original graph owner rejects cycles, unreachable nodes, duplicate IDs
    # and depth above 64. Traverse actual child edges once per distinct node.
    def emit(identity):
        if identity in slots:
            return slots[identity]
        node = request.nodes[identity]
        children = [emit(child) for child in node['children']]
        op = node['operator_id'].removeprefix('gxtxt.math.').removesuffix('.v1')
        operand = 0.0
        if op == 'symbol.reference':
            opcode = 1 if node['attributes']['symbol_id']==coordinate else 2
        elif op in ('constant.reference','parameter.reference','literal.scalar'):
            opcode = 3
            if op == 'literal.scalar':
                declaration = node['attributes']['value']
            else:
                key = node['attributes']['symbol_id']
                declaration = (request.parameters[key] if op=='parameter.reference' else
                               request.symbols[key]['declared_assignment']['value'])
            operand = _binary64(declaration,request)
        else:
            opcode = ops[op]
        left,right = (children+[0,0])[:2]
        conversion = plans.get(identity,{})
        rows.append([opcode,left,right,operand,conversion.get('left_scale',1.0),conversion.get('right_scale',1.0)])
        identifiers.append(identity)
        slots[identity] = len(rows)
        return len(rows)
    body = request.nodes[root]['children'][0]
    emit(body)
    work = n*(count*(len(rows)+2*sum(row[0]>=6 for row in rows)+1)+1)
    minimum = 8*(6*len(rows)+4*count+5*n+len(rows)+count+20)
    if work>limits['max_primitive_work'] or minimum>limits['max_retained_bytes']:
        fail('EvaluationBudget', 'The numerical program exceeds the source work or storage allowance')
    body_unit = types['inferred_node_types'][body]['unit']
    output_ref = request.symbols[source['definition']['output_symbol_ids'][0]]['type']['unit']
    plan = dict(schema='gxtxt.finite-polynomial.binary64-program.v1',node_ids='\n'.join(identifiers),
        instructions=rows, input_unit=authority.unit(request.symbols[coordinate]['type']['unit']),
        term_unit=body_unit,output_unit=authority.unit(output_ref),output_scale=types['output_conversion_plan']['right_scale'],
        empty_policy=selected['empty_range_policy'],**limits)
    if 'empty_identity' in selected:
        identity = selected['empty_identity']
        authority.arithmetic('+',body_unit,authority.unit(identity['unit']))
        # The index-law owner proved exact zero. Its linear conversion is zero
        # in the summand Unit in which the original reducer operates.
        plan['empty_identity'] = dict(value=0.0,unit=body_unit)
    authority.assert_current()
    return dict(program=plan,column_indices=columns,visit_indices=visits)
