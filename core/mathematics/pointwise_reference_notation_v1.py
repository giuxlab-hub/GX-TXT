"""Faithful native C03 formula for an ordered sum of referenced Function Datasets."""
# SPDX-License-Identifier: GPL-3.0-or-later
from hashlib import sha256
from pathlib import Path

from ast_function_notation_v1 import NOTATION, _Tree, encoded, fail
from notation_compiler_v1 import text_tex
from pointwise_source_addition_v1 import REFERENCE


class ReferencedSumNotation(_Tree):
    def qualify(self, value, primary, contexts=()):
        # The exact portable revision includes the complete Registry metadata.
        # Cite its digest in the equation and keep the occurrence anchored to
        # the original, unabridged C02 provenance record for inspection.
        if primary.get('kind') == 'metadata' and primary.get('section') == 'provenance':
            parts = primary['pointer'].split('/')
            if len(parts) == 3 and parts[1] == 'sources' and parts[2].isdecimal():
                ref = self.source['provenance']['sources'][int(parts[2])]
                if ref['kind'] == 'canonical_dataset':
                    revision_sha = sha256(ref['revision'].encode('utf-8')).hexdigest()
                    value = 'Dataset '+ref['id']+', portable revision SHA-256 '+revision_sha+'.'
        return super().qualify(value, primary, contexts)

    def expression(self, identity, path):
        node = self.definition_nodes[identity]
        if node['operator_id'] != REFERENCE:
            return super().expression(identity, path)
        anchor = self.anchor(identity, path)
        attrs = node['attributes']
        if node['children'] or self.source['domains']['definition']['coordinate_order'] != ['u']:
            fail('OperandSignature', 'A referenced sum requires the common scalar coordinate.')
        pointer = '/nodes/' + str(self.indices[identity]) + '/attributes/'
        def field(name):
            return dict(kind='definition_field', pointer=pointer+name)
        ref = attrs['source']
        if ref['kind'] != 'canonical_dataset':
            fail('OperandSource', 'The source occurrence requires a canonical Function Dataset.')
        operands = self.definition_nodes[self.root]['children']
        if len(operands) != 2 or path not in ([0], [1]) or operands[path[0]] != identity:
            fail('OperandSignature', 'A referenced sum must identify two ordered source occurrences.')
        index = str(path[0]+1)
        base = self.node('text', dict(text='F', role='source_label'), anchor, text_tex('F'), 'F')
        ordinal = self.node('text', dict(text=index, role='source_label'), anchor, text_tex(index), index)
        name = self.node('scripts', dict(base_id=base[0], subscript_id=ordinal[0]), anchor,
                         '{'+base[1]+'}_{'+ordinal[1]+'}', 'F'+index, [field('source/id')])
        arg = self.symbol('u', contexts=[anchor])
        self.qualify('F'+index+' = Dataset '+ref['id']+', output '+attrs['output_symbol_id']+'.',
                     anchor, [field('source/id'), field('output_symbol_id')])
        self.qualify('F'+index+' definition SHA-256 '+attrs['source_definition_sha256']+
                     ', canonical SHA-256 '+ref['content_sha256']+'.', anchor,
                     [field('source_definition_sha256'), field('source/content_sha256')])
        return self.node('application', dict(function_id=name[0], arguments=[arg[0]]), anchor,
                         name[1]+'('+arg[1]+')', name[2]+'('+arg[2]+')', [field('source')])

    def build(self):
        result = super().build()
        result['serializer'] = dict(id='gxtxt.pointwise-reference.notation.v1', version='1.0.0',
                                    implementation_sha256=sha256(Path(__file__).read_bytes()).hexdigest())
        return result


def serialize(owner, source):
    result = ReferencedSumNotation(owner, source).build()
    owner.catalog.validate_document(encoded(result), NOTATION, owner.rows[NOTATION]['sha256'])
    return result
