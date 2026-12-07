"""Exact ordered difference of two admitted dimensionless scalar AST Functions."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
from pathlib import Path
import re

from ast_function_v1 import AstFunction, fail
from ast_pointwise_addition_v1 import AstSum, SumOwner, encoded

OPERATION = 'gxtxt.ast.pointwise-subtract.v1'
MINUS = 'gxtxt.math.arithmetic.subtract.v1'
MINUS_SCHEMA = 'urn:gxtxt:p012:proposal:operator:arithmetic-subtract:v1'


def operand_references(source):
    provenance = source.get('provenance')
    steps = provenance.get('transformations') if isinstance(provenance, dict) else None
    if not isinstance(steps, list) or not steps or not isinstance(steps[-1], dict) or steps[-1].get('operation_id') != OPERATION:
        return None
    refs = steps[-1].get('inputs')
    if not isinstance(refs, list) or len(refs) != 2:
        fail('OperandSource', 'An AST difference requires two ordered canonical Dataset references')
    for ref in refs:
        if (not isinstance(ref, dict) or set(ref) != {'kind', 'id', 'revision', 'content_sha256'}
                or ref['kind'] != 'canonical_dataset' or not isinstance(ref['id'], str)
                or not 1 <= len(ref['id']) <= 128 or not isinstance(ref['revision'], str)
                or not ref['revision'] or not isinstance(ref['content_sha256'], str)
                or re.fullmatch('[0-9a-f]{64}', ref['content_sha256']) is None):
            fail('OperandSource', 'Each operand requires its exact Dataset ID, revision and content digest')
    return refs


class AstDifference(AstSum):
    """Reuse the exact live sum capture and common declaration checks."""
    def __init__(self, owner, operands):
        super().__init__(owner, operands)
        self._configure_difference()
        root = self.template['definition']['nodes'][0]
        root.update(operator_id=MINUS, operator_schema_sha256=owner.rows[MINUS_SCHEMA]['sha256'])

    def _configure_difference(self):
        self.operation_digest = sha256(Path(__file__).read_bytes()).hexdigest()

    def _metadata(self, title):
        metadata = super()._metadata(title)
        metadata.update(description=f"Pointwise difference of Dataset {self.references[0]['id']} minus Dataset {self.references[1]['id']}.",
                        tags=['ast','difference'])
        return metadata

    def _provenance(self, source, definition_sha):
        result = AstFunction._provenance(self, source, definition_sha)
        result['transformations'].append(dict(operation_id=OPERATION, operation_version='1.0.0',
            implementation_sha256=self.operation_digest, inputs=deepcopy(self.references),
            result_definition_sha256=definition_sha, qualification='exact_identity'))
        result['origin'] = dict(kind='derived', method_id=OPERATION, sources=deepcopy(self.references),
            statement='Pointwise subtraction preserves the left and right source expressions in order.')
        return result


class CommittedAstDifference(AstDifference):
    """Revalidate the complete committed difference under canonical Dataset custody."""
    def __init__(self, owner, source):
        refs = operand_references(source)
        citations = source['metadata']['references']
        if refs is None or len(citations) != 2:
            fail('OperandSource', 'A stored AST difference must cite its two original Functions')
        instances = []
        for ref, citation in zip(refs, citations, strict=True):
            uri = citation.get('identifier', '')
            match = re.fullmatch(r'urn:uuid:([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})#revision=([1-9][0-9]{0,18})', uri)
            if match is None or citation.get('label') != ref['id']:
                fail('OperandIdentity', 'Each stored operand must cite its original Dataset and Function')
            instances.append(dict(instance_id=match[1], scientific_revision=int(match[2])))
        SumOwner.__init__(self, owner, refs, instances)
        self._configure_difference()
        definition = source['definition']
        root = definition['root_node_id']
        node = next((n for n in definition['nodes'] if n['id']==root),None)
        if (node is None or node['operator_id'] != MINUS or node['operator_schema_sha256'] != owner.rows[MINUS_SCHEMA]['sha256']
                or len(node['children']) != 2 or definition['binders']):
            fail('ResultDefinition', 'The stored AST difference must retain its ordered binary subtraction root')

    def validate(self, source):
        return SumOwner.validate(self, source)
