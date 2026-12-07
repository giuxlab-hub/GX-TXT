"""Propose a source-referenced M22 composition under the original admitted operands.

This owner-side proof does not register a provider, construct a C02 carrier, or
authorize execution. The caller must hold and recheck both original reads.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy

from definition_graph_v1 import DefinitionGraph
from domain_semantics_v1 import Interval, _Request
from pointwise_quantity_domains_v1 import _scalar_signature
from pointwise_source_addition_v1 import REFERENCE, _operand

OPERATOR = 'gxtxt.math.source.function_composition.v1'
FITTER = 'function.accepted_polynomial_v1'
MATHEMATICS = 'function.quantity_real_ast_v1'


def _matching_interface(outer, inner, outer_unit, inner_unit):
    middle = outer_unit['unit_id']
    if (middle != inner_unit['unit_id'] or outer_unit['quantity_semantics'] != 'linear'
            or inner_unit['quantity_semantics'] != 'linear'):
        raise ValueError('The inner response Unit must equal the outer coordinate Unit.')
    # Different releases may have different full registry fingerprints.
    # Only original intrinsic entries physically authenticated by both owners
    # qualify here. There is no Unit rebinding, conversion or copied metadata.
    for source in (outer, inner):
        entries = [entry for entry in source['unit_context']['definitions'] if entry['unit_id'] == middle]
        if len(entries) != 1 or entries[0]['original_definition']['conversion_kind'] != 'intrinsic':
            raise ValueError('The interface requires an original intrinsic Unit on both producers.')
        yield entries[0]


def _interval(source, slot, coordinate, unit, proof):
    domain = source['domains'][slot]
    if (domain['status'] != 'available' or domain['coordinate_order'] != [coordinate]
            or domain['coordinates'] != [dict(role='independent', symbol_id=coordinate, unit=unit)]
            or domain['representation']['kind'] != 'cartesian_regions'):
        raise ValueError('Composition requires an original univariate Cartesian support.')
    regions = domain['representation']['regions']
    if len(regions) != 1 or regions[0]['exclusions']:
        raise ValueError('Composition requires one connected interval without exclusions.')
    intervals = regions[0]['intervals']
    if len(intervals) != 1:
        raise ValueError('Composition requires one original interval dimension.')
    interval = intervals[0]
    if (interval['symbol_id'] != coordinate or not interval['lower_closed'] or not interval['upper_closed']
            or interval['lower']['kind'] != 'finite' or interval['upper']['kind'] != 'finite'):
        raise ValueError('Composition requires finite closed support in this profile.')
    low = proof.scalar(interval['lower']['value'])
    high = proof.scalar(interval['upper']['value'])
    if low >= high:
        raise ValueError('Composition requires a nondegenerate closed interval.')
    return low, high


def _affine(definition, coordinate):
    nodes = {node['id']: node for node in definition['nodes']}
    root = nodes[definition['root_node_id']]
    if root['operator_id'] != 'gxtxt.math.arithmetic.add.v1' or len(nodes) != 5:
        raise ValueError('This nested profile requires the original fixed-parameter affine Mathematics expression.')
    product, offset = (nodes[child] for child in root['children'])
    if (product['operator_id'] != 'gxtxt.math.arithmetic.multiply.v1'
            or offset['operator_id'] != 'gxtxt.math.parameter.reference.v1'):
        raise ValueError('This nested profile requires an affine Mathematics expression.')
    gain, variable = (nodes[child] for child in product['children'])
    if (gain['operator_id'] != 'gxtxt.math.parameter.reference.v1'
            or variable['operator_id'] != 'gxtxt.math.symbol.reference.v1'
            or variable['attributes'] != {'symbol_id':coordinate} or definition['binders']):
        raise ValueError('The inner affine expression requires fixed parameters and its original coordinate.')


def prove_image(outer, inner, inner_authority):
    """Use the original exact domain owner on the two admitted definitions."""
    outer_sig, inner_sig = (_scalar_signature(source) for source in (outer,inner))
    outer_coordinate, outer_unit = outer_sig['free_input']
    coordinate, coordinate_unit = inner_sig['free_input']
    _, inner_unit = inner_sig['output']
    left, right = _matching_interface(outer, inner, outer_unit, inner_unit)
    if left != right:
        raise ValueError('The original intermediate Unit definitions disagree.')
    _affine(inner['definition'], coordinate)
    proof = _Request(inner, inner_authority)
    domains, enclosures = {}, {}
    for slot in ('definition','admitted_evaluation'):
        input_interval = _interval(inner,slot,coordinate,coordinate_unit,proof)
        outer_interval = _interval(outer,slot,outer_coordinate,outer_unit,proof)
        value, _ = proof.infer(inner['definition']['root_node_id'],
                               {coordinate:Interval(*input_interval,True,True)}, {})
        if (type(value) is not Interval or value.lower is None or value.upper is None
                or not (outer_interval[0] < value.lower <= value.upper < outer_interval[1])):
            raise ValueError('The original inner image is not strictly inside the outer support.')
        domains[slot] = deepcopy(inner['domains'][slot])
        enclosures[slot] = [str(value.lower),str(value.upper)]
    inner_authority.assert_current()
    return domains, enclosures, coordinate_unit, outer_unit, outer_sig['output'][1]


def plan(codec, inner_authority, operands, reference_sha256, operator_sha256):
    """Bind outer and inner through the original mixed owner receipt checks."""
    if len(operands) != 2:
        raise ValueError('Nested composition requires two original ordered Dataset captures.')
    rows = [_operand(codec, wire, receipt) for wire,receipt in operands]
    (outer, outer_ref), (inner, inner_ref) = rows
    if [source['provider']['provider_id'] for source,_ in rows] != [FITTER, MATHEMATICS]:
        raise ValueError('This nested profile requires the retained Fitter outer and Mathematics affine inner.')
    if outer_ref['id'] == inner_ref['id']:
        raise ValueError('The nested profile requires distinct canonical Dataset identities.')
    domains, enclosures, coordinate_unit, outer_unit, response_unit = prove_image(outer,inner,inner_authority)
    nodes = [dict(id=role,operator_id=REFERENCE,operator_schema_sha256=reference_sha256,children=[],
                 attributes=dict(source=deepcopy(ref),
                                 source_definition_sha256=receipt['source_definition_sha256'],
                                 output_symbol_id=source['definition']['output_symbol_ids'][0]))
             for role,(source,ref),(_,receipt) in zip(('outer','inner'),rows,operands,strict=True)]
    nodes.append(dict(id='composition',operator_id=OPERATOR,operator_schema_sha256=operator_sha256,
                      children=['outer','inner'], attributes={}))
    DefinitionGraph(nodes,'composition')
    return dict(definition=dict(kind='expression_ast',nodes=nodes,root_node_id='composition',
                                binders=[],output_symbol_ids=['response']),
                ordered_original_sources=[outer_ref,inner_ref], domains=domains,
                interface_unit=outer_unit['unit_id'], image_enclosures=enclosures,
                coordinate_unit=deepcopy(coordinate_unit),
                response_unit=deepcopy(response_unit))
