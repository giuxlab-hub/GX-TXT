"""Exact domain and dimensional proof for a finite sum of real polynomial terms.

The schema and provider owners authenticate the source. This component checks
the mathematical fragment, its lexical bindings, original Unit plans and
Cartesian sets. It never rounds or evaluates a term.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from binding_policy_semantics_v1 import check_binding_policy_relationships
from domain_semantics_v1 import DomainSemanticError, _Request
from unit_type_semantics_v1 import check_scalar_unit_types


SUM = 'gxtxt.math.sum.finite.v1'
ARITY = {
    'gxtxt.math.literal.scalar.v1': 0,
    'gxtxt.math.symbol.reference.v1': 0,
    'gxtxt.math.constant.reference.v1': 0,
    'gxtxt.math.parameter.reference.v1': 0,
    'gxtxt.math.arithmetic.positive.v1': 1,
    'gxtxt.math.arithmetic.negative.v1': 1,
    'gxtxt.math.arithmetic.add.v1': 2,
    'gxtxt.math.arithmetic.subtract.v1': 2,
    'gxtxt.math.arithmetic.multiply.v1': 2,
}


def refuse(code, message):
    raise DomainSemanticError(code, message)


def _finite_source(request):
    source = request.source
    definition = source['definition']
    root = request.nodes[definition['root_node_id']]
    if (definition['kind'] != 'expression_ast' or root['operator_id'] != SUM or
            len(root['children']) != 1 or len(definition['binders']) != 1 or
            len(source['evaluation_policy']['finite_policies']) != 1):
        refuse('FinitePolynomialProfile', 'A finite polynomial sum requires a single root binder and policy')
    binder = definition['binders'][0]
    if binder['semantics']['kind'] != 'finite_integer_range':
        refuse('FinitePolynomialProfile', 'The sum must bind an exact finite integer range')
    policy = source['evaluation_policy']['finite_policies'][0]['policy']
    if policy['coefficient_bindings']:
        refuse('CoefficientProfileUnavailable', 'Dense coefficients require an indexed value and notation owner')
    bindings = check_binding_policy_relationships(source)
    coordinate_ids = []
    roles = {key: set() for key in ('free_input', 'output', 'bound_index', 'constant', 'parameter')}
    for symbol in source['symbols']:
        role = symbol['role']
        typ = symbol['type']
        if (role not in roles or typ['kind'] != 'scalar' or
                typ['number_kind'] not in ('integer', 'real')):
            refuse('FinitePolynomialSymbol', 'The finite polynomial requires scalar real or integer declarations')
        roles[role].add(symbol['id'])
        if role == 'free_input':
            coordinate_ids.append(symbol['id'])
        if role == 'constant':
            assignment = symbol.get('declared_assignment', {})
            if assignment.get('kind') != 'scalar':
                refuse('FinitePolynomialConstant', 'A coefficient Constant requires its original scalar value')
            request.scalar(assignment['value'])
        elif 'declared_assignment' in symbol:
            refuse('FinitePolynomialAssignment', 'Only coefficient Constants may own a declared assignment')
    constants = [row['symbol_id'] for row in source['constants']]
    if set(constants) != roles['constant'] or len(constants) != len(roles['constant']):
        refuse('FinitePolynomialConstant', 'Each Constant requires one matching declaration')
    if (len(coordinate_ids) != 1 or roles['bound_index'] != {binder['semantics']['index_symbol_id']} or
            len(roles['output']) != 1 or set(definition['output_symbol_ids']) != roles['output'] or
            roles['parameter'] != set(request.parameters)):
        refuse('FinitePolynomialSignature', 'The finite sum must retain its coordinate, index, output and Parameters')
    for value in request.parameters.values():
        request.scalar(value)
    for node in request.nodes.values():
        request.charge()
        if node is root:
            continue
        op = node['operator_id']
        if ARITY.get(op) != len(node['children']):
            refuse('FinitePolynomialOperator', 'The term requires an operator outside the total real polynomial fragment')
        if op == 'gxtxt.math.literal.scalar.v1':
            request.scalar(node['attributes']['value'])
        if op == 'gxtxt.math.symbol.reference.v1':
            if node['attributes']['symbol_id'] not in roles['free_input'] | roles['bound_index']:
                refuse('FinitePolynomialReference', 'Term Symbols must resolve their coordinate or lexical index')
    types = check_scalar_unit_types(source, request.authority)
    if 'empty_identity' in policy:
        identity_unit = request.authority.unit(policy['empty_identity']['unit'])
        body_unit = types['inferred_node_types'][root['children'][0]]['unit']
        request.authority.arithmetic('+', body_unit, identity_unit)
    return coordinate_ids[0], bindings, types


def check_finite_polynomial_domains(source, authority, *, maximum_work=1000000):
    """Prove totality and exact inclusion without enumerating indices or sampling a function."""
    request = _Request(source, authority, maximum_work)
    coordinate, bindings, types = _finite_source(request)
    domains = {key: request.domain(row, key) for key, row in source['domains'].items()}
    stated = domains['definition']
    if stated is None or stated['order'] != (coordinate,):
        refuse('FinitePolynomialCoordinate', 'The definition requires its exact free coordinate')
    active = [domain for domain in domains.values() if domain is not None]
    if len({domain['id'] for domain in active}) != len(active):
        refuse('DomainIdentity', 'Available domain slots require distinct identities')
    for domain in active:
        request.compatible(stated, domain)
    # Endpoints and the open intervals between them partition every rectangle
    # and exclusion. Membership is constant on each atom in the same Unit.
    if 2 * len(request.cuts[coordinate]) + 1 > min(65536, maximum_work):
        refuse('DomainCellBudget', 'The exact Cartesian partition exceeds its work allowance')
    admitted = domains['admitted_evaluation']
    query = domains['requested_query_or_sample']
    for _, representative in request.atoms(coordinate):
        values = {coordinate: representative}
        inside = request.inside(stated, values)
        can_evaluate = admitted is not None and request.inside(admitted, values)
        if can_evaluate and not inside:
            refuse('DomainInclusion', 'The admitted evaluation set extends outside the definition')
        if query is not None and request.inside(query, values) and not can_evaluate:
            refuse('DomainInclusion', 'A requested coordinate lies outside the admitted evaluation set')
        request.membership_cells += 1
        request.cells += int(inside)
    authority.assert_current()
    return dict(schema='gxtxt.math.finite-polynomial-domain.v1', coordinate=coordinate,
        domain_relationships_valid=True, total_real_polynomial=True, binding_policy=bindings,
        scalar_unit_types=types, membership_cells_classified=request.membership_cells,
        definition_cells_proved=request.cells, primitive_proof_work=request.work,
        ordered_scalars=request.order.receipt(), derived_arithmetic=request.arithmetic.receipt(),
        numeric_samples_evaluated=0, finite_binary64_result_checked=False,
        execution_authorized=False, mathematical_admission=False)
