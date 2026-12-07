"""Bind dense finite-sum coefficient values to their source component and lexical index."""
# SPDX-License-Identifier: GPL-3.0-or-later
from dataclasses import dataclass
from typing import Any

from binding_policy_semantics_v1 import check_binding_policy_relationships
from finite_index_law_v1 import _integer
from scalar_semantics_v1 import check_scalar
from unit_type_semantics_v1 import OriginalUnitAuthority


OPERATOR = 'gxtxt.math.parameter.indexed.v1'


class CoefficientError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


@dataclass(frozen=True)
class DenseCoefficient:
    symbol_id: str
    index_symbol_id: str
    origin: int
    unit: str
    number_kind: str
    component_ids: tuple[str, ...]
    values: tuple[dict[str, Any], ...]

    def component(self, index):
        if type(index) is not int or not self.origin <= index < self.origin + len(self.values):
            raise CoefficientError('CoefficientIndexCoverage', 'No declared coefficient at the requested integer index')
        position = index - self.origin
        return self.component_ids[position], self.values[position]


def _fixed_table(symbol, parameter, binding, index_symbol, authority):
    symbol_id = symbol['id']
    typ = symbol['type']
    value = parameter['value']
    if (symbol['role'] != 'parameter' or 'declared_assignment' in symbol or typ['kind'] != 'vector'
            or parameter['declaration_role'] != 'fixed' or parameter['constraint_node_ids']
            or value['kind'] != 'indexed_dense' or value['logical_order'] != 'row_major'
            or value['missing_index_policy'] != 'unavailable' or typ['units']['kind'] != 'uniform'
            or value['storage']['kind'] != 'inline_exact_values'):
        raise CoefficientError('CoefficientDeclaration', 'Indexed access requires a fixed, uniformly dimensioned inline dense vector')
    kind = value['element_number_kind']
    if kind not in ('integer','real') or kind != typ['component_number_kind']:
        raise CoefficientError('CoefficientType', 'The coefficient elements must agree with the declared real or integer vector type')
    length = binding['length']
    if (binding['association'] != 'dense_consecutive' or type(length) is not int or not 1 <= length <= 65536
            or len(value['axes']) != 1 or value['shape'] != [length] or typ['shape'] != [length]
            or len(value['components_row_major']) != length or len(value['storage']['values_row_major']) != length):
        raise CoefficientError('CoefficientShape', 'The declared vector, axis and stored components must have the same length')
    axis = value['axes'][0]
    origin = _integer(binding['index_origin'])
    if (axis['index_symbol_id'] != index_symbol or axis['length'] != length
            or _integer(axis['origin']) != origin or _integer(axis['step']) != 1):
        raise CoefficientError('CoefficientAxis', 'The value axis differs from its finite policy or lexical index')
    unit = authority.unit(typ['units']['unit'])
    component_ids = []
    values = value['storage']['values_row_major']
    for position, (component, scalar) in enumerate(zip(value['components_row_major'], values, strict=True)):
        indices = component['indices']
        if (len(indices) != 1 or _integer(indices[0]) != origin + position
                or component['unit_ref'] != {'symbol_id':symbol_id,'logical_flat_index':position}
                or component['fit_role'] != 'fixed' or component['covariance_binding']['kind'] != 'not_applicable'):
            raise CoefficientError('CoefficientComponent', 'A component differs from its index, Unit reference or fixed declaration')
        scalar_kind = check_scalar(scalar)['kind']
        if (scalar_kind not in ('integer','rational','decimal','binary32','binary64')
                or (kind == 'integer' and scalar_kind != 'integer')):
            raise CoefficientError('CoefficientType', 'A stored value cannot be used with the declared coefficient type')
        component_ids.append(component['component_id'])
    if len(set(component_ids)) != length:
        raise CoefficientError('CoefficientIdentity', 'Component identities must be unique within their Parameter')
    return DenseCoefficient(symbol_id, index_symbol, origin, unit, kind, tuple(component_ids), tuple(values))


def bind_dense_coefficients(source, authority, *, maximum_work):
    """Resolve checked C02 declarations for a single finite binder, without evaluating a term."""
    if type(authority) is not OriginalUnitAuthority:
        raise CoefficientError('UnitAuthority', 'Coefficient binding requires the original Unit Registry')
    authority.check_source_context(source['unit_context'])
    definition = source['definition']
    nodes = {node['id']:node for node in definition['nodes']}
    root = nodes[definition['root_node_id']]
    policies = source['evaluation_policy']['finite_policies']
    if (len(definition['binders']) != 1 or len(policies) != 1 or root['operator_id'] != 'gxtxt.math.sum.finite.v1'):
        raise CoefficientError('CoefficientBinder', 'The indexed finite source requires a single root finite sum')
    relationships = check_binding_policy_relationships(source)
    binder = definition['binders'][0]
    index_symbol = binder['semantics']['index_symbol_id']
    bindings = policies[0]['policy']['coefficient_bindings']
    symbols = {s['id']:s for s in source['symbols']}
    parameters = {p['symbol_id']:p for p in source['parameters']}
    if len(parameters) != len(source['parameters']):
        raise CoefficientError('CoefficientIdentity', 'A Parameter must have one authoritative value')
    if type(maximum_work) is not int or maximum_work < 1:
        raise CoefficientError('CoefficientBudget', 'Coefficient validation needs a positive work allowance')
    cost = len(nodes) + sum(b['length'] for b in bindings)
    if cost > maximum_work:
        raise CoefficientError('CoefficientBudget', 'The coefficient declaration exceeds its validation allowance')
    tables = {}
    for binding in bindings:
        identity = binding['symbol_id']
        if identity not in parameters:
            raise CoefficientError('CoefficientDeclaration', 'A bound coefficient must name a declared Parameter')
        tables[identity] = _fixed_table(symbols[identity], parameters[identity], binding, index_symbol, authority)
    declared = {p['symbol_id'] for p in source['parameters'] if p['value']['kind'] == 'indexed_dense'}
    if declared != set(tables):
        raise CoefficientError('CoefficientBinding', 'Each indexed Parameter must have its own finite-policy axis')
    used = set()
    for node in nodes.values():
        if node['operator_id'] != OPERATOR:
            continue
        symbol = node['attributes']['symbol_id']
        if symbol not in tables or len(node['children']) != 1:
            raise CoefficientError('CoefficientLookup', 'Indexed lookup must name its bound vector and one lexical index')
        child = nodes[node['children'][0]]
        if child['operator_id'] != 'gxtxt.math.symbol.reference.v1' or child['attributes']['symbol_id'] != index_symbol:
            raise CoefficientError('CoefficientLookup', 'Coefficient lookup must use the index of its own finite sum')
        used.add(symbol)
    if not used or used != set(tables):
        raise CoefficientError('CoefficientLookup', 'Every bound coefficient must occur in an indexed lookup')
    authority.assert_current()
    return tables, relationships
