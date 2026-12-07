"""Draft native C03 rendering for the qualified nested-source operation."""
# SPDX-License-Identifier: GPL-3.0-or-later
from hashlib import sha256
from pathlib import Path

from ast_function_notation_v1 import NOTATION, _Tree, encoded, fail
from nested_source_plan_v1 import OPERATOR
from notation_compiler_v1 import text_tex
from pointwise_reference_notation_v1 import ReferencedSumNotation
from pointwise_source_addition_v1 import REFERENCE

SERIALIZER = 'gxtxt.nested-source-reference.notation.v1'


class NestedReferenceNotation(ReferencedSumNotation):
    """Reuse native notation nodes and canonical provenance qualification."""

    def _reference_name(self, identity, path, number):
        definition = self.definition_nodes[identity]
        if (definition['operator_id'] != REFERENCE or definition['children']
                or definition['attributes']['source']['kind'] != 'canonical_dataset'):
            fail('OperandSource', 'Nested display requires the two original canonical Function references.')
        attrs = definition['attributes']
        ref = attrs['source']
        anchor = self.anchor(identity,path)
        prefix = '/nodes/'+str(self.indices[identity])+'/attributes/'
        def field(name):
            return dict(kind='definition_field',pointer=prefix+name)
        letter = self.node('text',dict(text='F',role='source_label'),anchor,text_tex('F'),'F')
        ordinal = self.node('text',dict(text=number,role='source_label'),anchor,text_tex(number),number)
        name = self.node('scripts',dict(base_id=letter[0],subscript_id=ordinal[0]),anchor,
                         '{'+letter[1]+'}_{'+ordinal[1]+'}','F'+number,[field('source/id')])
        self.qualify('F'+number+' = Dataset '+ref['id']+', output '+attrs['output_symbol_id']+'.',
                     anchor,[field('source/id'),field('output_symbol_id')])
        self.qualify('F'+number+' definition SHA-256 '+attrs['source_definition_sha256']+
                     ', canonical SHA-256 '+ref['content_sha256']+'.',anchor,
                     [field('source_definition_sha256'),field('source/content_sha256')])
        return name

    def expression(self, identity, path):
        root = self.definition_nodes[identity]
        if identity != self.root or path or root['operator_id'] != OPERATOR or len(root['children']) != 2:
            fail('OperandSignature', 'Nested display requires the exact reviewed composition root.')
        outer_id, inner_id = root['children']
        outer = self._reference_name(outer_id,[0],'1')
        inner = self._reference_name(inner_id,[1],'2')
        coordinate, = self.source['domains']['definition']['coordinate_order']
        inner_anchor = self.anchor(inner_id,[1])
        argument = self.symbol(coordinate, contexts=[inner_anchor])
        nested = self.node('application',dict(function_id=inner[0],arguments=[argument[0]]),inner_anchor,
                           inner[1]+'('+argument[1]+')',inner[2]+'('+argument[2]+')')
        return self.node('application',dict(function_id=outer[0],arguments=[nested[0]]),self.anchor(identity,path),
                         outer[1]+'('+nested[1]+')',outer[2]+'('+nested[2]+')')

    def build(self):
        result = _Tree.build(self)
        result['serializer'] = dict(id=SERIALIZER,version='1.0.0',
                                   implementation_sha256=sha256(Path(__file__).read_bytes()).hexdigest())
        return result


def serialize(owner, source):
    result = NestedReferenceNotation(owner, source).build()
    owner.catalog.validate_document(encoded(result),NOTATION,owner.rows[NOTATION]['sha256'])
    return result
