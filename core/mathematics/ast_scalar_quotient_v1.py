"""Guarded ordered division of two authenticated dimensionless scalar Functions."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
from pathlib import Path
import re

from ast_function_v1 import AstFunction, fail
from ast_pointwise_addition_v1 import AstSum, SumOwner, encoded


OPERATION = 'gxtxt.ast.pointwise-divide.v1'
INSTANCE = re.compile(r'urn:uuid:([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})#revision=([1-9][0-9]{0,18})')


def checked_references(source, operation):
    provenance = source.get('provenance')
    steps = provenance.get('transformations') if isinstance(provenance, dict) else None
    if not isinstance(steps, list) or not steps or not isinstance(steps[-1], dict):
        return None
    if steps[-1].get('operation_id') != operation:
        return None
    refs = steps[-1].get('inputs')
    if not isinstance(refs, list) or len(refs) != 2:
        fail('OperandSource', 'Two original Dataset references are required')
    for ref in refs:
        if (not isinstance(ref, dict) or set(ref) != {'kind', 'id', 'revision', 'content_sha256'}
                or ref['kind'] != 'canonical_dataset' or not isinstance(ref['id'], str)
                or not 1 <= len(ref['id']) <= 128 or not isinstance(ref['revision'], str)
                or not ref['revision'] or not isinstance(ref['content_sha256'], str)
                or re.fullmatch(r'[0-9a-f]{64}', ref['content_sha256']) is None):
            fail('OperandSource', 'Each operand requires its Dataset ID, revision and content digest')
    return refs


def operand_references(source):
    return checked_references(source, OPERATION)


class ScalarOperation:
    operation = OPERATION
    operator = 'gxtxt.math.arithmetic.divide.v1'
    schema = 'urn:gxtxt:p012:proposal:operator:arithmetic-divide:v1'
    name = 'quotient'
    implementation = Path(__file__)

    def _bind(self, owner):
        self.operation_digest = sha256(self.implementation.read_bytes()).hexdigest()
        self.operator_digest = owner.rows[self.schema]['sha256']

    def _check_operands(self, definition, root):
        # The scalar Function owner proves the denominator nonzero on each
        # declared domain cell when validating both new and stored results.
        if len(root['children']) != 2 or definition['binders']:
            fail('ResultDefinition', 'Expected an ordered binary scalar expression without binders')

    def _metadata(self, title):
        result = super()._metadata(title)
        left, right = (ref['id'] for ref in self.references)
        result.update(description=f'Scalar {self.name} of ordered Datasets {left} and {right}.',
                      tags=['ast', self.name])
        return result

    def _provenance(self, source, definition_sha):
        result = AstFunction._provenance(self, source, definition_sha)
        result['transformations'].append(dict(operation_id=self.operation, operation_version='1.0.0',
            implementation_sha256=self.operation_digest, inputs=deepcopy(self.references),
            result_definition_sha256=definition_sha, qualification='exact_identity'))
        result['origin'] = dict(kind='derived', method_id=self.operation, sources=deepcopy(self.references),
                                statement=f'The scalar {self.name} retains both ordered source expressions.')
        return result


class ScalarQuotient(ScalarOperation, AstSum):
    def __init__(self, owner, operands):
        super().__init__(owner, operands)
        self._bind(owner)
        definition = self.template['definition']
        root = next(node for node in definition['nodes'] if node['id'] == definition['root_node_id'])
        root.update(operator_id=self.operator, operator_schema_sha256=self.operator_digest)
        self._check_operands(definition, root)


class StoredScalarQuotient(ScalarOperation, SumOwner):
    def __init__(self, owner, source):
        refs = checked_references(source, self.operation)
        citations = source['metadata']['references']
        if refs is None or len(citations) != 2:
            fail('OperandSource', 'The result must cite its two original Functions')
        instances = []
        for ref, citation in zip(refs, citations, strict=True):
            match = INSTANCE.fullmatch(citation.get('identifier', ''))
            if not match or ref['id'] != citation.get('label'):
                fail('OperandIdentity', 'The Dataset label and Function identity must match the original citation')
            instances.append(dict(instance_id=match[1], scientific_revision=int(match[2])))
        super().__init__(owner, refs, instances)
        self._bind(owner)
        definition = source['definition']
        root = next((node for node in definition['nodes'] if node['id'] == definition['root_node_id']), None)
        if (root is None or root['operator_id'] != self.operator
                or root['operator_schema_sha256'] != self.operator_digest):
            fail('ResultDefinition', 'The stored Function does not contain the registered scalar operator')
        self._check_operands(definition, root)
