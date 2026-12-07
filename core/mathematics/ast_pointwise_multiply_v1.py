"""Compose two current dimensionless scalar AST Functions with their original order."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
from pathlib import Path
import re

from ast_function_v1 import AstFunction, fail
from ast_pointwise_addition_v1 import AstSum, SumOwner, encoded

OPERATION = 'gxtxt.ast.pointwise-multiply.v1'
MULTIPLY = 'gxtxt.math.arithmetic.multiply.v1'
MULTIPLY_SCHEMA = 'urn:gxtxt:p012:proposal:operator:arithmetic-multiply:v1'


def operand_references(source):
    provenance = source.get('provenance')
    steps = provenance.get('transformations') if isinstance(provenance, dict) else None
    if (not isinstance(steps, list) or not steps or not isinstance(steps[-1], dict)
            or steps[-1].get('operation_id') != OPERATION):
        return None
    refs = steps[-1].get('inputs')
    if not isinstance(refs, list) or len(refs) != 2:
        fail('OperandSource', 'Expected two ordered canonical Dataset references')
    for ref in refs:
        if (not isinstance(ref, dict) or set(ref) != {'kind', 'id', 'revision', 'content_sha256'}
                or ref['kind'] != 'canonical_dataset' or not isinstance(ref['id'], str)
                or not 1 <= len(ref['id']) <= 128 or not isinstance(ref['revision'], str)
                or not ref['revision'] or not isinstance(ref['content_sha256'], str)
                or re.fullmatch('[0-9a-f]{64}', ref['content_sha256']) is None):
            fail('OperandSource', 'Each operand requires its exact Dataset ID, revision and content digest')
    return refs


class ProductSource:
    def _bind_operator(self, owner):
        self.operation_digest = sha256(Path(__file__).read_bytes()).hexdigest()
        self.operator_digest = owner.rows[MULTIPLY_SCHEMA]['sha256']

    def _metadata(self, title):
        metadata = super()._metadata(title)
        first, second = (ref['id'] for ref in self.references)
        metadata.update(description=f"Scalar product of ordered Datasets {first} and {second}.",
                        tags=['ast', 'product'])
        return metadata

    def _provenance(self, source, definition_sha):
        result = AstFunction._provenance(self, source, definition_sha)
        result['transformations'].append(dict(operation_id=OPERATION, operation_version='1.0.0',
            implementation_sha256=self.operation_digest, inputs=deepcopy(self.references),
            result_definition_sha256=definition_sha, qualification='exact_identity'))
        result['origin'] = dict(kind='derived', method_id=OPERATION, sources=deepcopy(self.references),
            statement='Scalar multiplication preserves both source expressions in order.')
        return result


class AstProduct(ProductSource, AstSum):
    """Recheck live source bytes and derive the exact registered product."""
    def __init__(self, owner, operands):
        super().__init__(owner, operands)
        self._bind_operator(owner)
        definition = self.template['definition']
        nodes = {node['id']: node for node in definition['nodes']}
        root = nodes[definition['root_node_id']]
        root.update(operator_id=MULTIPLY, operator_schema_sha256=self.operator_digest)


class CommittedAstProduct(ProductSource, SumOwner):
    """Read a published carrier using its canonical content and original citations."""
    def __init__(self, owner, source):
        refs = operand_references(source)
        citations = source['metadata']['references']
        if refs is None or len(citations) != 2:
            fail('OperandSource', 'The stored operation requires two original Function citations')
        instances = []
        for ref, citation in zip(refs, citations, strict=True):
            match = re.fullmatch(r'urn:uuid:([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})#revision=([1-9][0-9]{0,18})',
                                 citation.get('identifier', ''))
            if match is None or citation.get('label') != ref['id']:
                fail('OperandIdentity', 'Each stored operand must cite its original Dataset and Function')
            instances.append(dict(instance_id=match[1], scientific_revision=int(match[2])))
        super().__init__(owner, refs, instances)
        self._bind_operator(owner)
        definition = source['definition']
        nodes = {node['id']: node for node in definition['nodes']}
        root = nodes.get(definition['root_node_id'])
        if (root is None or root['operator_id'] != MULTIPLY
                or root['operator_schema_sha256'] != self.operator_digest
                or len(root['children']) != 2 or definition['binders']):
            fail('ResultDefinition', 'The stored scalar result must retain its ordered registered root')
