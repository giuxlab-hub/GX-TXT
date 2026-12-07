"""Recover one-dimensional branch intervals from a structurally admitted Function."""
# SPDX-License-Identifier: GPL-3.0-or-later
from domain_semantics_v1 import DomainSemanticError, Interval, _Request


def fail(code, message):
    raise DomainSemanticError(code, message)


def endpoint(value, infinite):
    if value is None:
        return {'kind': infinite}
    if value.denominator == 1:
        scalar = {'kind': 'integer', 'decimal': str(value.numerator)}
    else:
        scalar = {'kind': 'rational', 'numerator': str(value.numerator), 'denominator': str(value.denominator)}
    return {'kind': 'finite', 'value': scalar}


def partition(source, authority, *, maximum_work=1000000):
    """Prove each guard on the entire interval; representatives classify domain membership only."""
    request = _Request(source, authority, maximum_work)
    for symbol in source['symbols']:
        value_type = symbol['type']
        if value_type['kind'] == 'scalar' and authority.unit(value_type['unit']) != '1':
            fail('DomainProfileUnavailable', 'The exact branch-proof profile requires dimensionless scalar operands')
    definition = source['definition']
    root = request.nodes[definition['root_node_id']]
    if definition['kind'] != 'expression_ast' or root['operator_id'] != 'gxtxt.math.piecewise.v1':
        fail('PiecewiseSource', 'Branch inspection requires a piecewise expression at the root')
    policy = root['attributes']
    branches = [request.nodes[key] for key in root['children']]
    if (policy['selection_policy'] not in ('disjoint_domains', 'ordered_first_match')
            or policy['unmatched_policy'] != 'undefined' or not branches
            or any(b['operator_id'] != 'gxtxt.math.piecewise.branch.v1' or len(b['children']) != 2 for b in branches)):
        fail('PiecewisePolicy', 'The selected branches require their original checked selection policy')
    slots = ('definition', 'admitted_evaluation', 'requested_query_or_sample')
    domains = {name:request.domain(source['domains'][name],name) for name in slots}
    stated = domains['definition']
    if stated is None or len(stated['order']) != 1:
        fail('PiecewiseDomain', 'Branch inspection requires a declared one-dimensional real domain')
    variable, = stated['order']
    if stated['units'][variable] != '1':
        fail('DomainProfileUnavailable', 'The exact Cartesian interval owner requires a dimensionless coordinate')
    for domain in domains.values():
        if domain is not None:
            request.compatible(stated,domain)
    for node in request.nodes.values():
        if node['operator_id'] == 'gxtxt.math.literal.scalar.v1':
            request.cuts[variable].add(request.scalar(node['attributes']['value']))
    for value in request.parameters.values():
        request.cuts[variable].add(request.scalar(value))
    for symbol in request.symbols.values():
        assignment = symbol.get('declared_assignment',{})
        if assignment.get('kind') == 'scalar':
            request.cuts[variable].add(request.scalar(assignment['value']))
    if 2*len(request.cuts[variable])+1 > 65536:
        fail('DomainCellBudget', 'The exact branch partition exceeds the Cartesian cell limit')

    spans = []
    for cell, witness in request.atoms(variable):
        point = {variable:witness}
        if not request.inside(stated,point):
            continue
        memo = {}
        active = None
        for branch in branches:
            condition = request.infer(branch['children'][0],{variable:cell},memo)
            if type(condition) is not bool:
                fail('DomainType', 'Each branch requires a definite Boolean guard over its complete interval')
            if condition:
                if active is not None and policy['selection_policy'] == 'disjoint_domains':
                    fail('PiecewiseOverlap', 'Two declared disjoint branches include the same interval')
                if active is None:
                    active = branch
                if policy['selection_policy'] == 'ordered_first_match':
                    break
        if active is None:
            fail('PiecewiseCoverage', 'The stated definition includes an unmatched interval or endpoint')
        membership = tuple(None if domains[slot] is None else request.inside(domains[slot],point) for slot in slots[1:])
        label = (active['id'],membership)
        if spans and spans[-1][0] == label:
            previous = spans[-1][1]
            if previous.upper == cell.lower and (previous.upper_closed or cell.lower_closed):
                spans[-1] = (label,Interval(previous.lower,cell.upper,previous.lower_closed,cell.upper_closed))
                continue
        spans.append((label,cell))
    rows = []
    for (node,membership), span in spans:
        branch = request.nodes[node]
        rows.append(dict(branch_id=branch['attributes']['branch_id'],branch_node_id=node,
            predicate_node_id=branch['children'][0],value_node_id=branch['children'][1],
            lower=endpoint(span.lower,'negative_infinity'),upper=endpoint(span.upper,'positive_infinity'),
            lower_closed=span.lower_closed,upper_closed=span.upper_closed,
            admitted_evaluation=membership[0],requested_query_or_sample=membership[1]))
    authority.assert_current()
    return dict(schema='gxtxt.math.piecewise-branch-partition.v1',coordinate=variable,
        coordinate_unit=stated['units'][variable],frame_id=stated['frame'],orientation=stated['orientation'],
        selection_policy=policy['selection_policy'],unmatched_policy=policy['unmatched_policy'],
        domain_ids={slot:domain['id'] if domain else None for slot,domain in domains.items()},
        branch_order=[branch['attributes']['branch_id'] for branch in branches],intervals=rows,
        primitive_proof_work=request.work)
