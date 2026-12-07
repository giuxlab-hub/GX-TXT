"""Faithful C03 notation for the formal finite rectangular-pulse transform."""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
from pathlib import Path
import re
from types import SimpleNamespace

from ast_function_notation_v1 import NOTATION, _Tree, fail
from ast_function_semantics_v1 import encoded
from notation_compiler_v1 import symbol_tex, text_tex

SOURCE_SCHEMA = 'gxtxt.mathematical.function.laplace-pulse.v1'
OBJECT_SCHEMA = 'urn:gxtxt:mathematics:laplace-pulse-function:v1'
SERIALIZER = 'gxtxt.laplace-pulse.notation.v1'
LINEAR_EXPRESSION = 'F(s) = ∫_0^T A exp(−st) dt'
INTEGRAL = 'gxtxt.math.calculus.integral.v1'
EXPONENTIAL = 'gxtxt.math.function.exp.v1'
MULTIPLY = 'gxtxt.math.arithmetic.multiply.v1'
NEGATIVE = 'gxtxt.math.arithmetic.negative.v1'
SYMBOL = 'gxtxt.math.symbol.reference.v1'
CONSTANT = 'gxtxt.math.constant.reference.v1'
ZERO = {'kind': 'integer', 'decimal': '0'}
_QUALIFICATION_TEX = {
    '≤': r'\ensuremath{\le}', '≠': r'\ensuremath{\ne}', '−': r'\ensuremath{-}',
    'µ': r'\ensuremath{\mu}', '·': r'\ensuremath{\cdot}',
}


def _qualification_latex(value):
    if len(value.encode('utf-8')) > 4096:
        fail('TextLimit', 'Pulse qualification exceeds the original notation text profile')
    groups = re.split('([' + ''.join(_QUALIFICATION_TEX) + '])', value)
    # Escape each inert source-text run with the original formatter and splice
    # only the fixed math and Unit glyphs into its established paragraph box.
    if len(groups) == 1:
        return text_tex(value, wrap=True)
    escaped = ''.join(_QUALIFICATION_TEX[part] if part in _QUALIFICATION_TEX
                      else text_tex(part)[len(r'\text{'):-1] for part in groups)
    return r'\text{\parbox{0.80\linewidth}{\raggedright ' + escaped + r'\strut}}'


def serializer_identity(framework):
    path = Path(framework) / 'core/mathematics/laplace_pulse_notation_v1.py'
    return dict(id=SERIALIZER, version='1.0.0',
                implementation_sha256=hashlib.sha256(path.read_bytes()).hexdigest())


def unit_anchor(symbol_id):
    return dict(kind='symbol_unit', symbol_id=symbol_id, logical_flat_index=0)


def unit_label(source, reference):
    if reference['registry_context_sha256'] != source['unit_context']['fingerprint_sha256']:
        fail('PulseUnit', 'The Unit differs from the original pulse context')
    identity = reference['unit_id']
    for entry in source['unit_context']['definitions']:
        if entry['unit_id'] == identity:
            label = entry['original_definition']['label']
            return label + ' (' + identity + ')' if label and label != identity else identity
    # The admitted original Unit grammar can resolve compound Unit IDs without
    # adding each expression as an independent registry definition.
    return identity


class _PulseTree(_Tree):
    def __init__(self, owner, source):
        super().__init__(owner, source)
        self.linear = {}
        self.juxtaposed = set()

    def node(self, kind, content, primary, latex, linear, contexts=()):
        part = super().node(kind, content, primary, latex, linear, contexts)
        self.linear[part[0]] = linear
        return part

    def text(self, value, primary, contexts=(), role='qualification'):
        if not value:
            fail('Text', 'A pulse qualification requires source content')
        return self.node('text', dict(text=value, role=role), primary,
                         _qualification_latex(value), value, contexts)

    def _occurrence(self, op, path, arity, attributes):
        identity = self.root
        for ordinal in path:
            identity = self.definition_nodes[identity]['children'][ordinal]
        node = self.definition_nodes[identity]
        if (node['operator_id'] != op or len(node['children']) != arity
                or node['attributes'] != attributes):
            fail('PulseDefinition', 'The occurrence differs from the finite pulse expression')
        return self.anchor(identity, path)

    def _symbol_occurrence(self, identity, op, path):
        primary = self._occurrence(op, path, 0, dict(symbol_id=identity))
        declaration = dict(kind='constant' if op == CONSTANT else 'symbol', symbol_id=identity)
        return self.symbol(identity, primary, [declaration, unit_anchor(identity)])

    def _compact_row(self, parts, primary, separator=''):
        item = self.node('row', dict(items=[part[0] for part in parts]), primary,
                         separator.join(part[1] for part in parts),
                         separator.join(part[2] for part in parts))
        if not separator:
            self.juxtaposed.add(item[0])
        return item

    def _integral(self):
        binder_id = self.definition_nodes[self.root]['attributes']['binder_id']
        primary = self._occurrence(INTEGRAL, [], 1, dict(binder_id=binder_id))
        index, binder = self.binders[binder_id]
        semantics = binder['semantics']
        if (semantics['kind'] != 'continuous_integral' or semantics['integral_kind'] != 'definite'
                or semantics['integration_convention'] != 'unilateral_laplace'
                or semantics['variable_symbol_id'] != 't'
                or self.definition_nodes[self.root]['children'] != [semantics['integrand_node_id']]):
            fail('PulseBinder', 'Expected the source unilateral integral and bound time Symbol')

        def field(name):
            return dict(kind='definition_field', pointer=f'/binders/{index}/semantics/{name}')

        time_unit = self.symbols['t']['type']['unit']
        lower, upper = semantics['lower'], semantics['upper']
        bound_value = self.symbols['T']['declared_assignment']['value']
        if (lower != dict(kind='finite', value=ZERO, unit=time_unit)
                or upper != dict(kind='finite', value=bound_value, unit=time_unit)
                or self.symbols['T']['type']['unit'] != time_unit or semantics['measure_unit'] != time_unit):
            fail('PulseBounds', 'Expected the original zero and declared duration in the measure Unit')

        binder_anchor = dict(kind='binder', binder_id=binder_id)
        time = dict(kind='symbol', symbol_id='t')
        lower_part = self.literal(lower['value'], field('lower'), [binder_anchor, unit_anchor('t')])
        upper_part = self.symbol('T', field('upper'),
                                 [binder_anchor, dict(kind='constant', symbol_id='T'), unit_anchor('T')])

        integrand = self._occurrence(MULTIPLY, [0], 2, {})
        exponential = self._occurrence(EXPONENTIAL, [0, 1], 1, {})
        negative = self._occurrence(NEGATIVE, [0, 1, 0], 1, {})
        product = self._occurrence(MULTIPLY, [0, 1, 0, 0], 2, {})
        self.active_contexts = [binder_anchor]
        spectral = self._symbol_occurrence('s', SYMBOL, [0, 1, 0, 0, 0])
        variable = self._symbol_occurrence('t', SYMBOL, [0, 1, 0, 0, 1])
        st = self._compact_row([spectral, variable], product)
        minus_st = self._compact_row([self.glyph('−', negative), st], negative)
        name = self.node('operator_name', dict(operator_id=EXPONENTIAL), exponential, r'\exp', 'exp')
        exp = self.node('application', dict(function_id=name[0], arguments=[minus_st[0]]), exponential,
                        name[1] + r'\left(' + minus_st[1] + r'\right)', 'exp(' + minus_st[2] + ')')
        amplitude = self._symbol_occurrence('A', CONSTANT, [0, 0])
        body = self._compact_row([amplitude, exp], integrand, ' ')
        self.active_contexts = []

        label = self.symbols['t']['label']
        latex = (r'\int_{' + lower_part[1] + '}^{' + upper_part[1] + '} ' + body[1]
                 + r'\,\mathrm{d}' + symbol_tex(label))
        linear = f'∫_{lower_part[2]}^{upper_part[2]} {body[2]} d{label}'
        return self.node('integral', dict(mode='definite', binder_id=binder_id, body_id=body[0],
                         variable_symbol_id='t', lower_id=lower_part[0], upper_id=upper_part[0]),
                         primary, latex, linear,
                         [binder_anchor, field('variable_symbol_id'), time, unit_anchor('t'), field('measure_unit')])

    def _qualifications(self):
        integration = self.source['domains']['integration']
        self.qualify('Integration interval. ' + integration['coverage']['qualified_statement'],
                     dict(kind='domain', domain_id=integration['domain_id']))
        convergence = self.source['convergence']['claims'][0]['claim']['domain']
        self.qualify('Region of convergence. ' + convergence['coverage']['qualified_statement'],
                     dict(kind='metadata', section='convergence', pointer='/claims/0/claim/domain'),
                     [dict(kind='domain', domain_id=convergence['domain_id'])])
        for index, assumption in enumerate(self.source['scientific_assumptions']):
            anchor = dict(kind='metadata', section='scientific_assumptions', pointer=f'/{index}/statement')
            part = self.qualify(assumption['statement'], anchor)
            self.assumptions.append(dict(assumption_id=assumption['id'], notation_node_id=part[0]))
        for symbol in self.source['symbols']:
            identity = symbol['id']
            unit = symbol['type']['unit']['unit_id']
            self.qualify(symbol['label'] + ' in ' + unit + '.', unit_anchor(identity),
                         [dict(kind='symbol', symbol_id=identity)])
        for constant in self.source['constants']:
            identity = constant['symbol_id']
            target = dict(kind='constant', symbol_id=identity)
            unit = unit_anchor(identity)
            symbol = self.symbol(identity)
            value = self.literal(self.symbols[identity]['declared_assignment']['value'], target, [unit])
            self.qualifiers.append(self.node('aligned',
                dict(rows=[dict(left_id=symbol[0], relation='=', right_id=value[0])]),
                target, symbol[1] + '=' + value[1], symbol[2] + ' = ' + value[2], [unit]))
        snapshot = self.source['scientific_status']['evaluation_snapshot']
        self.qualify(snapshot['reason'], dict(kind='metadata', section='scientific_status',
                                             pointer='/evaluation_snapshot/reason'))

    def build(self, identities):
        body = self._integral()
        primary = self.anchor(self.root, [])
        if (self.source['definition']['output_symbol_ids'] != ['F']
                or self.source['domains']['definition']['coordinate_order'] != ['s']):
            fail('PulseSignature', 'The transform requires the declared complex input and output')

        output = self.symbol('F', contexts=[unit_anchor('F')])
        spectral = self.symbol('s', contexts=[unit_anchor('s')])
        signature = self.node('application', dict(function_id=output[0], arguments=[spectral[0]]), primary,
                              output[1] + '(' + spectral[1] + ')', output[2] + '(' + spectral[2] + ')')
        equation = self.node('aligned', dict(rows=[dict(left_id=signature[0], relation='=', right_id=body[0])]),
                             primary, signature[1] + '=' + body[1], signature[2] + ' = ' + body[2])
        if equation[2] != LINEAR_EXPRESSION:
            fail('PulseSignature', 'The Symbols differ from the fixed formal pulse signature')
        self._qualifications()
        root = self.row([equation, *self.qualifiers], primary)
        display = r'\begin{gathered}' + r'\\'.join(part[1] for part in [equation, *self.qualifiers]) + r'\end{gathered}'
        return dict(schema='gxtxt.mathematical.notation.proposal.v4',
            source_definition_sha256=identities['source_definition_sha256'],
            source_projection_id=identities['source_projection_id'],
            source_view_sha256=identities['source_view_sha256'],
            serializer=serializer_identity(self.owner.framework), root_id=root[0], nodes=self.nodes,
            linear_text=root[2], latex=dict(inline=equation[1], display=display, packages=['amsmath', 'amssymb']),
            qualification='Formal unilateral Laplace transform of the declared finite rectangular pulse.',
            assumptions=self.assumptions,
            layout_budget=dict(max_occurrences=8192, max_input_text_scalars=262144,
                               max_shaped_glyphs=262144, max_primitives=262144))


def generated(source, identities, codec, framework):
    if source.get('schema') != SOURCE_SCHEMA or source['definition']['kind'] != 'expression_ast':
        fail('PulseSource', 'Expected the registered formal pulse source')
    tree = _PulseTree(SimpleNamespace(codec=codec, framework=framework), source)
    notation = tree.build(identities)
    return notation, tree.linear, tree.juxtaposed


def serialize(owner, source):
    notation, _, _ = generated(source, owner.projections(source), owner.codec, owner.framework)
    owner.catalog.validate_document(encoded(notation), NOTATION, owner.rows[NOTATION]['sha256'])
    return notation
