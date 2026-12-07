"""Compile an admitted geometric-series prefix to operands for the installed Numeric owner."""
# SPDX-License-Identifier: GPL-3.0-or-later
from fractions import Fraction
import math

from binding_policy_semantics_v1 import check_binding_policy_relationships
from domain_semantics_v1 import _Request, check_cartesian_real_domains
from finite_index_law_v1 import _integer
from finite_polynomial_program_v1 import _limits, fail
from unit_type_semantics_v1 import check_scalar_unit_types


def geometric_prefix_declaration(source, authority):
    """Qualify the finite term, visitation policy and Units without choosing a sample."""
    evaluation = source['evaluation_policy']
    if (evaluation['operations'] != ['evaluate'] or evaluation['precision_intent'] != 'binary64'
            or evaluation['default_action'] != 'notation_only' or not evaluation['budgets']['cancellation_required']):
        fail('EvaluationPolicy', 'This prefix requires an explicit cancellable binary64 evaluation policy')
    definition = source['definition']
    nodes = {node['id']: node for node in definition['nodes']}
    root = nodes[definition['root_node_id']]
    if (root['operator_id'] != 'gxtxt.math.series.partial_sum.v1' or len(root['children']) != 1
            or len(definition['binders']) != 1 or len(evaluation['finite_policies']) != 1):
        fail('SeriesPrefix', 'Sampling requires a finite partial-sum root with its own formal series and policy')
    series = nodes[root['children'][0]]
    binder = definition['binders'][0]
    declaration = evaluation['finite_policies'][0]
    semantics = binder['semantics']
    if (series['operator_id'] != 'gxtxt.math.series.formal.v1' or len(series['children']) != 1
            or semantics['kind'] != 'formal_integer_series' or series['attributes']['binder_id'] != binder['binder_id']
            or declaration['binder_id'] != binder['binder_id'] or root['attributes']['finite_policy_id'] != declaration['policy_id']):
        fail('SeriesPrefix', 'The declared finite range must select its original formal-series binder')
    relationship = check_binding_policy_relationships(source)
    selected = declaration['policy']
    term = nodes[series['children'][0]]
    if (term['operator_id'] != 'gxtxt.math.arithmetic.power.v1' or len(term['children']) != 2
            or selected['coefficient_bindings'] or source['parameters'] or source['constants']):
        fail('PrefixTerm', 'This evaluation rule requires a coordinate raised to its bound nonnegative integer index')
    base, exponent = (nodes[key] for key in term['children'])
    if any(row['operator_id'] != 'gxtxt.math.symbol.reference.v1' for row in (base, exponent)):
        fail('PrefixTerm', 'The power operands must reference the original coordinate and lexical index')
    coordinate = base['attributes']['symbol_id']
    index = exponent['attributes']['symbol_id']
    symbols = {symbol['role']: symbol for symbol in source['symbols']}
    if (set(symbols) != {'free_input','bound_index','output'} or len(source['symbols']) != 3
            or symbols['free_input']['id'] != coordinate or symbols['bound_index']['id'] != index
            or semantics['index_symbol_id'] != index or _integer(semantics['lower_index']) < 0):
        fail('PrefixTerm', 'Sampling requires the declared coordinate and a nonnegative integer exponent')
    if selected['accumulation'] != dict(owner_operation_id='bounded_indexed_sum', owner_version='1',
            method='declared_order', precision='binary64', nonfinite_policy='reject', overflow_policy='reject',
            cancellation_policy='abort_without_result'):
        fail('AccumulationContract', 'The finite policy must bind the installed ordered binary64 reduction')

    units = {role: authority.unit(symbol['type']['unit']) for role, symbol in symbols.items()}
    if any(unit != '1' for unit in units.values()):
        fail('PrefixUnit', 'The geometric rule requires dimensionless coordinate, exponent and output')
    authority.assert_current()
    return dict(coordinate=coordinate, index=index, output=symbols['output']['id'], term=term['id'],
                declaration=declaration, binder=binder['binder_id'], convergence_claim=semantics['convergence_claim_id'],
                units=units, law=relationship['finite_policies'][0]['index_law'])


def compile_geometric_prefix(source, authority, coordinates):
    """Compile an authenticated finite Dataset for its public power and ordered-reduction actors."""
    original = geometric_prefix_declaration(source, authority)
    coordinate = original['coordinate']
    declaration = original['declaration']
    selected = declaration['policy']
    limits = _limits(source, selected)
    count = selected['term_count']
    n = len(coordinates)
    elements = n * count
    # Two power operands, delivered terms, reducer inputs, output/bound and index vectors.
    retained_bytes = 8 * (4 * elements + 2 * count + 3 * n)
    if (not 1 <= n <= limits['max_coordinates'] or count > limits['max_terms'] or elements > 1048576
            or 2 * elements + n > limits['max_primitive_work'] or retained_bytes > limits['max_retained_bytes']
            or limits['timeout_ms'] <= 0):
        fail('EvaluationBudget', 'The requested prefix exceeds its coordinate, term, work, time or storage allowance')
    check_scalar_unit_types(source, authority)
    check_cartesian_real_domains(source, authority)
    request = _Request(source, authority)
    relevant = ('definition', 'admitted_evaluation', 'requested_query_or_sample')
    domains = {key: request.domain(source['domains'][key], key) for key in relevant}
    if domains['admitted_evaluation'] is None or domains['definition']['order'] != (coordinate,):
        fail('EvaluationDomain', 'The prefix requires a declared evaluation domain for its original coordinate')
    for value in coordinates:
        if type(value) is not float or not math.isfinite(value):
            fail('QueryValues', 'Prefix coordinates must be finite binary64 values')
        point = {coordinate: Fraction.from_float(value)}
        if any(domain is not None and not request.inside(domain, point) for domain in domains.values()):
            fail('EvaluationDomain', 'A coordinate lies outside the declared prefix evaluation sets')

    law = original['law']
    columns = []
    if count:
        bounds = selected['range']
        step = _integer(bounds['step'])
        first = _integer(bounds['lower']) + law['first_anchor_offset'] * step
        last = first + (count - 1) * step
        if first < 0 or last > 2**53:
            fail('IndexPrecision', 'Prefix exponents must be exact nonnegative binary64 integers')
        columns = list(range(first, last + step, step))
    visits = ([_integer(value) for value in selected['traversal']['permutation']]
              if selected['traversal']['order_policy'] == 'explicit_permutation' else list(columns))
    plan = dict(coordinate_symbol=coordinate, index_symbol=original['index'], output_symbol=original['output'],
                input_unit=original['units']['free_input'], output_unit=original['units']['output'],
                column_indices=columns, visit_indices=visits, term_node=original['term'],
                policy_id=declaration['policy_id'], binder_id=original['binder'],
                convergence_claim_id=original['convergence_claim'], empty_policy=selected['empty_range_policy'],
                limits=limits)
    if 'empty_identity' in selected:
        unit = authority.unit(selected['empty_identity']['unit'])
        if unit != plan['output_unit']:
            fail('PrefixUnit', 'The additive identity requires the original output Unit')
        plan['empty_identity'] = dict(value=0.0, unit=unit)
    authority.assert_current()
    return plan
