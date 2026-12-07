"""Typed lexical transformations of admitted scalar and finite expression recipes."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import re

from ast_function_v1 import fail
from ast_scalar_composition_v1 import covers
from itertools import count
from domain_semantics_v1 import Interval, _Request
from lexical_semantics_v1 import check_lexical_bindings

SYMBOL = 'gxtxt.math.symbol.reference.v1'
_SCALAR_REFS = {'symbol_id', 'index_symbol_id', 'variable_symbol_id',
                'derivative_symbol_id', 'path_symbol_id', 'parameter_symbol_id'}
_VECTOR_REFS = {'argument_symbol_ids', 'bound_symbol_ids', 'referenced_symbol_ids',
                'visible_bound_symbol_ids', 'output_symbol_ids', 'variable_symbol_ids',
                'path_symbol_ids', 'variation_symbol_ids', 'index_symbol_ids', 'coordinate_order'}
_SCOPED_SECTIONS = ('definition', 'symbols', 'constants', 'parameters', 'domains',
                    'evaluation_policy', 'convergence', 'scientific_assumptions')


def _rename_references(value, old, new):
    """Rewrite only typed local ID fields. External source IDs and prose retain their meaning."""
    if isinstance(value, list):
        for item in value:
            _rename_references(item, old, new)
    elif isinstance(value, dict):
        for key, item in value.items():
            if key in _SCALAR_REFS and item == old:
                value[key] = new
            elif key in _VECTOR_REFS:
                value[key] = [new if identity == old else identity for identity in item]
            elif key not in ('origin', 'source', 'sources', 'provider_source', 'derivation_source',
                             'declaration_source', 'rule', 'binding_receipt'):
                _rename_references(item, old, new)


def _declaration(recipe, identity):
    for row in recipe['symbols']:
        if row['id'] == identity:
            return row
    fail('UnknownSymbol', 'Choose a Symbol declared by this Function')


def _rename(recipe, old, new, label):
    row = _declaration(recipe, old)
    if row['role'] not in ('free_input', 'bound_variable', 'bound_index'):
        fail('SymbolRole', 'Choose a free coordinate or a lexically bound Symbol')
    if type(new) is not str or not re.fullmatch(r'[A-Za-z][A-Za-z0-9_.:-]{0,127}', new):
        fail('SymbolIdentity', 'The replacement must be a valid mathematical Symbol ID')
    if type(label) is not str or not label.strip() or len(label) > 256:
        fail('SymbolLabel', 'Supply a nonempty mathematical Symbol label of at most 256 characters')
    if new != old and any(s['id'] == new for s in recipe['symbols']):
        fail('SymbolCollision', 'The requested Symbol ID already belongs to a different declaration')
    row.update(id=new, label=label)
    if old != new:
        for key in _SCOPED_SECTIONS:
            _rename_references(recipe[key], old, new)


def rename_symbol(recipe, old, new, label):
    check_lexical_bindings(recipe['definition'], recipe['symbols'])
    result = deepcopy(recipe)
    _rename(result, old, new, label)
    check_lexical_bindings(result['definition'], result['symbols'])
    return result


def _single(source, role):
    found = [row for row in source['symbols'] if row['role'] == role]
    if len(found) != 1:
        fail('SubstitutionSignature', 'Coordinate substitution requires one free input and one result')
    return found[0]


def _fresh(stem, existing):
    i = 1
    while stem + str(i) in existing:
        i += 1
    return stem + str(i)


def _support(owner, outer, inner, target, incoming):
    # Both domain readers use the same current Unit authority. Local coordinate names may differ.
    proof = _Request(inner, owner.authority)
    old_id, new_id = target['id'], incoming['id']
    slots = ('definition', 'admitted_evaluation', 'requested_query_or_sample')
    for slot in slots:
        old = deepcopy(outer['domains'][slot])
        _rename_references(old, old_id, new_id)
        # The target and the incoming expression's result must have identical quantity types.
        # The current interval rule compares in the incoming coordinate unit as well.
        domain = proof.domain(old, slot)
        inputs = proof.domain(inner['domains'][slot], slot)
        if domain is None and inputs is None:
            continue
        if domain is None or inputs is None:
            fail('SubstitutionDomain', 'The input, admission and requested domain slots must be explicit on both Functions')
        proof.compatible(domain, inputs)
        if domain['order'] != (new_id,) or len(domain['regions']) != 1:
            fail('SubstitutionDomain', 'The outer slot needs one proved Cartesian interval')
        region, exclusions = domain['regions'][0]
        if exclusions:
            fail('SubstitutionDomain', 'Pulling back an excluded outer region is unavailable')
        for cell, witness in proof.atoms(new_id):
            if not proof.inside(inputs, {new_id:witness}):
                continue
            value = proof.infer(inner['definition']['root_node_id'], {new_id:cell}, {})
            if not isinstance(value, tuple) or not isinstance(value[0], Interval) or not covers(region[new_id], value[0]):
                fail('SubstitutionImage', 'The replacement expression leaves the selected outer domain in ' + slot)
    owner.authority.assert_current()


def substitute_coordinate(owner, outer, inner, symbol_id):
    """Substitute one admitted real expression, including inside a finite lexical scope."""
    target = _single(outer, 'free_input')
    incoming = _single(inner, 'free_input')
    output = _single(inner, 'output')
    if target['id'] != symbol_id or target['type'] != output['type'] or outer['unit_context'] != inner['unit_context']:
        fail('SubstitutionSignature', 'Choose the original free coordinate and a replacement with its exact type and Unit')
    if (len(inner['symbols']) != 2 or inner['definition']['binders'] or inner['parameters'] or inner['constants']
            or any(s['scientific_assumptions'] or s['evaluation_policy']['assumptions'] for s in (outer, inner))):
        fail('SubstitutionProfile', 'The replacement needs a scalar expression in one free coordinate with explicit unconditional support')
    if target['type'] != incoming['type']:
        fail('SubstitutionCoordinateUnit', 'This interval rule requires the same input and output coordinate type')
    source_precision = outer['scientific_status']['source_precision']
    replacement_precision = inner['scientific_status']['source_precision']
    if (replacement_precision['source_exactness'] != 'exact'
            or replacement_precision['rounding_policy'] != source_precision['rounding_policy']
            or not set(replacement_precision['representations']) <= set(source_precision['representations'])):
        fail('SubstitutionPrecision', 'The replacement precision must be covered by the result declaration')
    if inner['provider']['provider_id'] != 'function.scalar_real_ast_v1':
        fail('SubstitutionProvider', 'Choose an admitted scalar AST Function as the replacement')
    _support(owner, outer, inner, target, incoming)
    result = owner.recipe(outer)
    new_id, label = incoming['id'], incoming['label']
    ids = {s['id'] for s in result['symbols']} | {new_id}
    labels = {s['label'] for s in result['symbols']} | {label}
    for decl in result['symbols']:
        if decl['id'] == symbol_id or (decl['id'] != new_id and decl['label'] != label):
            continue
        if decl['role'] not in ('bound_index', 'bound_variable'):
            fail('SymbolCollision', 'A different visible declaration already uses the incoming Symbol ID or label')
        fresh_id = _fresh('bound', ids)
        fresh_label = _fresh('j', labels)
        _rename(result, decl['id'], fresh_id, fresh_label)
        ids.add(fresh_id)
        labels.add(fresh_label)
    _rename(result, symbol_id, new_id, label)
    result['domains'] = deepcopy(inner['domains'])
    # Keep the original binder body roots and all parents, including shared DAG occurrences.
    # Replace each actual free reference in place. All copies share the same imported descendants.
    definition = result['definition']
    nodes = definition['nodes']
    replacement = inner['definition']
    root_id = replacement['root_node_id']
    occupied = {n['id'] for n in nodes}
    mapped = {}
    available = ('replacement' + str(i) for i in count(1))
    for source in replacement['nodes']:
        if source['id'] != root_id:
            identity = next(n for n in available if n not in occupied)
            mapped[source['id']] = identity
    def transfer(source, identity):
        return dict(deepcopy(source), id=identity, children=[mapped[k] for k in source['children']])
    root = next(n for n in replacement['nodes'] if n['id'] == root_id)
    references = [i for i,n in enumerate(nodes) if n['operator_id'] == SYMBOL and n['attributes']['symbol_id'] == new_id]
    if not references:
        fail('SubstitutionOccurrence', 'The selected free Symbol has no expression occurrence')
    for index in references:
        nodes[index] = transfer(root, nodes[index]['id'])
    nodes.extend(transfer(n,mapped[n['id']]) for n in replacement['nodes'] if n['id'] != root_id)
    check_lexical_bindings(definition, result['symbols'])
    return result
