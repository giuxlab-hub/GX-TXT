"""Exact pointwise addition of two admitted scalar expression Functions."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import hashlib
from pathlib import Path
import re

from ast_function_v1 import AstFunction, fail
from ast_function_semantics_v1 import encoded
from definition_graph_v1 import DefinitionGraph

OPERATION = 'gxtxt.ast.pointwise-add.v1'
PLUS = 'gxtxt.math.arithmetic.add.v1'
PLUS_SCHEMA = 'urn:gxtxt:p012:proposal:operator:arithmetic-add:v1'
VERSION = '1.0.0'


def operand_references(source):
    provenance = source.get('provenance')
    steps = provenance.get('transformations') if isinstance(provenance, dict) else None
    if not isinstance(steps, list) or not steps or not isinstance(steps[-1], dict) or steps[-1].get('operation_id') != OPERATION:
        return None
    refs = steps[-1].get('inputs')
    if not isinstance(refs, list) or len(refs) != 2:
        fail('OperandSource', 'An AST sum requires two ordered canonical Dataset references')
    for ref in refs:
        if (not isinstance(ref, dict) or set(ref) != {'kind', 'id', 'revision', 'content_sha256'}
                or ref['kind'] != 'canonical_dataset' or not isinstance(ref['id'], str)
                or not 1 <= len(ref['id']) <= 128 or not isinstance(ref['revision'], str)
                or not ref['revision'] or not isinstance(ref['content_sha256'], str)
                or re.fullmatch('[0-9a-f]{64}', ref['content_sha256']) is None):
            fail('OperandSource', 'Each operand requires its exact Dataset ID, revision and content digest')
    return refs


def joined_definition(left, right, schema_digest, output_id):
    """Keep both DAGs and every child ordinal, including shared subexpressions."""
    nodes, roots = [], []
    for side, source in (('a', left), ('b', right)):
        definition = source['definition']
        if (set(definition) != {'kind','nodes','root_node_id','output_symbol_ids','binders'}
                or definition['kind'] != 'expression_ast' or definition['binders']):
            fail('OperandDefinition', 'Pointwise addition requires scalar expressions without lexical binders')
        original = definition['nodes']
        mapped = {node['id']:side + str(index) for index, node in enumerate(original)}
        for node in original:
            entry = deepcopy(node)
            entry['id'] = mapped[node['id']]
            entry['children'] = [mapped[child] for child in node['children']]
            nodes.append(entry)
        roots.append(mapped[definition['root_node_id']])
    nodes.insert(0, dict(id='sum', operator_id=PLUS, operator_schema_sha256=schema_digest,
                         children=roots, attributes={}))
    DefinitionGraph(nodes, 'sum')
    return dict(kind='expression_ast', root_node_id='sum', nodes=nodes,
                output_symbol_ids=[output_id], binders=[])


def common_recipe(owner, left, right):
    """Check the expression signature and the declared scope before composing."""
    recipe = owner.recipe(left)
    other = owner.recipe(right)
    for key in ('constants', 'parameters', 'domains', 'evaluation_policy', 'convergence',
                'scientific_assumptions', 'source_precision'):
        if recipe[key] != other[key]:
            fail('OperandDeclaration', 'Pointwise addition requires matching declarations for ' + key)
    if (recipe['evaluation_policy']['finite_policies'] or recipe['convergence']['claims']
            or recipe['scientific_assumptions']):
        fail('OperandQualification', 'Bound policies and qualified convergence require a corresponding composition rule')
    symbols, outputs = [], []
    for source in (left, right):
        output_ids = source['definition']['output_symbol_ids']
        output = [s for s in source['symbols'] if s['role'] == 'output']
        if len(output) != 1 or output_ids != [output[0]['id']]:
            fail('OperandSignature', 'Pointwise addition requires one declared scalar output on each operand')
        symbols.append([s for s in source['symbols'] if s['role'] != 'output'])
        outputs.append(output[0])
    if symbols[0] != symbols[1] or outputs[0]['type'] != outputs[1]['type']:
        fail('OperandUnit', 'Pointwise addition requires compatible input declarations and matching output Units and types')
    output_type = outputs[0]['type']
    if (output_type['kind'] != 'scalar' or output_type['number_kind'] != 'real'
            or output_type['unit']['quantity_semantics'] != 'linear'):
        fail('OperandUnit', 'The declared outputs must be scalar real linear quantities')
    used = {s[key] for s in symbols[0] for key in ('id','label')}
    label = 'h'
    index = 0
    while label in used:
        index += 1
        label = 'h' + str(index)
    output = dict(deepcopy(outputs[0]), id=label, label=label)
    recipe['symbols'] = deepcopy(symbols[0]) + [output]
    recipe['definition'] = joined_definition(left, right, owner.rows[PLUS_SCHEMA]['sha256'], label)
    return recipe


class SumOwner(AstFunction):
    def __init__(self, owner, references, instances):
        super().__init__(owner.codec, owner.catalog, list(owner.rows.values()),
                         owner.declaration, owner.authority, owner.framework)
        self.references = deepcopy(references)
        self.instances = deepcopy(instances)
        self.operation_digest = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()

    def _metadata(self, title):
        refs = [dict(label=ref['id'], identifier='urn:uuid:' + instance['instance_id']
                     + '#revision=' + str(instance['scientific_revision']))
                for ref, instance in zip(self.references, self.instances)]
        return dict(title=title, description='Pointwise sum of Dataset '+self.references[0]['id']+' and Dataset '+self.references[1]['id']+'.',
                    tags=['ast','sum'], references=refs,
                    origin=dict(kind='declared', sources=[], statement='The caller supplied the result title. The citations identify the two operands.'))

    def _provenance(self, source, definition_sha):
        result = super()._provenance(source, definition_sha)
        # The constructor records its installed provider and recipe in sources.
        # The new operation owns the complete canonical revision tokens in its
        # ordered inputs and derived origin; the readable Dataset IDs are in metadata.
        result['transformations'].append(dict(operation_id=OPERATION, operation_version=VERSION,
            implementation_sha256=self.operation_digest, inputs=deepcopy(self.references),
            result_definition_sha256=definition_sha, qualification='exact_identity'))
        result['origin'] = dict(kind='derived', method_id=OPERATION, sources=deepcopy(self.references),
                               statement='Pointwise addition preserves both ordered source expressions.')
        return result

    def validate(self, source):
        if (source['identity']['scientific_revision'] != 1 or
                any(i['instance_id'] == source['identity']['instance_id'] for i in self.instances)):
            fail('ResultIdentity', 'The sum must have its own initial Function identity')
        if source['metadata'] != self._metadata(source['metadata']['title']):
            fail('ResultMetadata', 'The result must retain both original Function citations')
        return super().validate(source)


class AstSum(SumOwner):
    """Live construction/publication proof bound to both canonical operand captures."""
    def __init__(self, owner, operands):
        if len(operands) != 2:
            fail('OperandCount', 'Pointwise addition requires two Functions')
        sources, references, instances = [], [], []
        for admitted, source, ref, carrier in operands:
            if not isinstance(admitted, AstFunction) or source['unit_context'] != owner.unit_context:
                fail('OperandFamily', 'Choose two admitted scalar AST Functions in the current Unit context')
            if (ref['kind'] != 'canonical_dataset' or type(carrier) is not bytes or
                    hashlib.sha256(carrier).hexdigest() != ref['content_sha256']):
                fail('OperandSource', 'The canonical Dataset differs from the captured operand')
            decoded = owner.codec._tcl.call('::GX::workspaceNative','mathematical_carrier_decode',carrier)
            if owner.codec.decode(str(decoded).encode('utf-8')) != source:
                fail('OperandSource', 'The original captured carrier differs from its admitted source')
            admitted.validate(source)
            sources.append(source)
            references.append(ref)
            instances.append(source['identity'])
        super().__init__(owner, references, instances)
        self.template = common_recipe(owner, *sources)

    def _recipe(self, title):
        return dict(self.template, metadata=self._metadata(title))

    def result(self, title):
        return self.construct(self._recipe(title))

    def validate(self, source):
        if self.recipe(source) != self._recipe(source['metadata']['title']):
            fail('ResultDefinition', 'The result does not match the two captured source expressions')
        return super().validate(source)


class CommittedAstSum(SumOwner):
    """Read an already-committed sum under the canonical Dataset content proof."""
    def __init__(self, owner, source):
        refs = operand_references(source)
        citations = source['metadata']['references']
        if refs is None or len(citations) != 2:
            fail('OperandSource', 'A stored AST sum must cite its two original Functions')
        instances = []
        for ref, citation in zip(refs, citations):
            uri = citation.get('identifier', '')
            match = re.fullmatch(r'urn:uuid:([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})#revision=([1-9][0-9]{0,18})', uri)
            if match is None or citation.get('label') != ref['id']:
                fail('OperandIdentity', 'Each stored operand must cite its original Dataset and Function')
            instances.append(dict(instance_id=match[1], scientific_revision=int(match[2])))
        super().__init__(owner, refs, instances)
        root = source['definition']['root_node_id']
        node = next((n for n in source['definition']['nodes'] if n['id'] == root), None)
        if node is None or node['operator_id'] != PLUS or len(node['children']) != 2:
            fail('ResultDefinition', 'The stored AST sum must retain its binary addition root')
