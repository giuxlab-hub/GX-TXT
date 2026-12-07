"""C03 extension for admitted one-axis fixed indexed Parameters.

Scientific admission and lexical binding remain the caller's authority. This
owner retains the original AST serializer unchanged for historical carriers.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import hashlib
from pathlib import Path

from ast_function_notation_v1 import _Tree, NOTATION, fail
from ast_function_semantics_v1 import encoded

SERIALIZER = 'gxtxt.ast-indexed-function.notation.v1'
OPERATOR = 'gxtxt.math.parameter.indexed.v1'


def _integer(value):
    if type(value) is not dict or set(value) != {'kind', 'decimal'} or value['kind'] != 'integer':
        fail('IndexedParameter', 'An indexed Parameter axis requires exact integer coordinates')
    try:
        result = int(value['decimal'])
    except (ValueError, TypeError):
        fail('IndexedParameter', 'Invalid exact integer coordinate')
    if str(result) != value['decimal']:
        fail('IndexedParameter', 'Noncanonical integer coordinate')
    return result


class IndexedTree(_Tree):
    def dense(self, identity):
        matches = [row for row in self.source['parameters'] if row['symbol_id'] == identity]
        if len(matches) != 1 or identity not in self.symbols:
            fail('IndexedParameter', 'Expected one declared indexed Parameter')
        param = matches[0]; value = param['value']; typ = self.symbols[identity]['type']
        if (param['declaration_role'] != 'fixed' or value.get('kind') != 'indexed_dense'
                or value.get('logical_order') != 'row_major' or value.get('missing_index_policy') != 'unavailable'
                or typ.get('kind') != 'vector' or typ.get('units', {}).get('kind') != 'uniform'
                or len(value.get('axes', [])) != 1 or len(value.get('shape', [])) != 1
                or value['storage'].get('kind') != 'inline_exact_values'):
            fail('IndexedParameter', 'Expected one-axis uniform fixed inline vector')
        unit = typ['units']['unit']
        definitions = [row for row in self.source['unit_context']['definitions'] if row['unit_id'] == unit.get('unit_id')]
        if (unit.get('registry_context_sha256') != self.source['unit_context']['fingerprint_sha256']
                or unit.get('quantity_semantics') != 'linear' or len(definitions) != 1
                or value.get('element_number_kind') != typ.get('component_number_kind')):
            fail('IndexedParameter', 'Indexed Parameter Unit and element type must match their source')
        axis = value['axes'][0]; count = axis['length']
        if type(count) is not int or not 1 <= count <= 256 or value['shape'] != [count] or typ.get('shape') != [count]:
            fail('IndexedParameter', 'Indexed Parameter shape exceeds the bounded profile')
        origin, step = _integer(axis['origin']), _integer(axis['step'])
        if step != 1 or len(value['storage']['values_row_major']) != count or len(value['components_row_major']) != count:
            fail('IndexedParameter', 'Indexed axis and declared components must agree')
        seen = set()
        for offset, component in enumerate(value['components_row_major']):
            cid = component['component_id']
            if (cid in seen or component['indices'] != [dict(kind='integer', decimal=str(origin+offset))]
                    or component['unit_ref'] != dict(symbol_id=identity, logical_flat_index=offset)
                    or component['fit_role'] != 'fixed' or component['covariance_binding']['kind'] != 'not_applicable'):
                fail('IndexedParameter', 'Indexed components must retain identities, offsets, fixed roles and Units')
            seen.add(cid)
        return param, value, typ, axis

    def expression(self, identity, path):
        source = self.definition_nodes[identity]
        if source['operator_id'] != OPERATOR:
            return super().expression(identity, path)
        self.work += 1
        if self.work > 8192:
            fail('NotationBudget', 'AST occurrence expansion exceeds its profile')
        attrs, children = source['attributes'], source['children']
        if set(attrs) != {'symbol_id'} or len(children) != 1:
            fail('IndexedParameter', 'Indexed lookup requires one lexical index child')
        _, _, _, axis = self.dense(attrs['symbol_id'])
        index = self.definition_nodes[children[0]]
        if (index['operator_id'] != 'gxtxt.math.symbol.reference.v1' or index['children']
                or index['attributes'] != {'symbol_id': axis['index_symbol_id']}):
            fail('IndexedParameter', 'Indexed lookup must use its declared lexical axis Symbol')
        bound = [self.binders[c['binder_id']][1] for c in self.active_contexts if c.get('kind') == 'binder']
        if (not bound or bound[-1]['binding_mode'] != 'lexical'
                or bound[-1]['semantics']['index_symbol_id'] != axis['index_symbol_id']
                or axis['index_symbol_id'] not in bound[-1]['bound_symbol_ids']
                or self.symbols[axis['index_symbol_id']].get('scope_owner_binder_id') != bound[-1]['binder_id']):
            fail('IndexedParameter', 'Indexed lookup must be owned by the active lexical binder')
        primary = self.anchor(identity, path)
        base = self.symbol(attrs['symbol_id'], primary, [dict(kind='symbol', symbol_id=attrs['symbol_id'])])
        sub = self.expression(children[0], path+[0])
        return self.node('scripts', dict(base_id=base[0], subscript_id=sub[0]), primary,
                         '{'+base[1]+'}_{'+sub[1]+'}', base[2]+'_('+sub[2]+')')

    def declarations(self):
        dense = [row for row in self.source['parameters'] if row['value']['kind'] == 'indexed_dense']
        identities = {row['symbol_id'] for row in dense}
        original = self.source
        self.source = dict(original, symbols=[s for s in original['symbols'] if s['id'] not in identities],
                           parameters=[p for p in original['parameters'] if p['symbol_id'] not in identities])
        try:
            super().declarations()
        finally:
            self.source = original
        for param in dense:
            identity = param['symbol_id']; _, value, typ, axis = self.dense(identity)
            anchor = dict(kind='symbol', symbol_id=identity)
            self.qualify('Indexed Parameter '+identity+'; axis '+axis['index_symbol_id']+'; origin '+str(_integer(axis['origin']))+
                         '; step 1; length '+str(axis['length'])+'; Unit '+typ['units']['unit']['unit_id']+'; fixed.', anchor)
            for offset, component in enumerate(value['components_row_major']):
                target = dict(kind='parameter_component', symbol_id=identity, component_id=component['component_id'])
                unit = dict(kind='symbol_unit', symbol_id=identity, logical_flat_index=offset)
                literal = self.literal(value['storage']['values_row_major'][offset], target, [unit])
                label = self.text(identity+'['+str(_integer(component['indices'][0]))+'] ('+component['component_id']+')', target, [unit])
                self.qualifiers.append(self.node('aligned', dict(rows=[dict(left_id=label[0], relation='=', right_id=literal[0])]),
                    target, label[1]+'='+literal[1], label[2]+' = '+literal[2], [unit]))

    def build(self):
        result = super().build()
        result['serializer'] = dict(id=SERIALIZER, version='1.0.0', implementation_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest())
        return result


def serialize(owner, source):
    value = IndexedTree(owner, source).build()
    owner.catalog.validate_document(encoded(value), NOTATION, owner.rows[NOTATION]['sha256'])
    return value
