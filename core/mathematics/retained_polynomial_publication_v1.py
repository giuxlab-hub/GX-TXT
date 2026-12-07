"""Canonical read of an immutable, previously published polynomial sum."""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import re
from pathlib import Path

import retained_polynomial_addition_v1 as addition
from retained_polynomial_function_v1 import PolynomialFunction, fail


def operand_references(source):
    """Recognize the one installed transform. The caller supplies all authority."""
    provenance = source.get('provenance')
    steps = provenance.get('transformations') if isinstance(provenance, dict) else None
    if not isinstance(steps, list) or not steps or not isinstance(steps[-1], dict):
        return None
    step = steps[-1]
    if step.get('operation_id') != addition.OPERATION:
        return None
    refs = step.get('inputs')
    if not isinstance(refs, list) or len(refs) != 2:
        fail('OperandSource', 'A retained sum requires two ordered Dataset references')
    for ref in refs:
        if (not isinstance(ref, dict) or set(ref) != {'kind', 'id', 'revision', 'content_sha256'}
                or ref['kind'] != 'canonical_dataset' or not isinstance(ref['id'], str)
                or not 1 <= len(ref['id']) <= 128 or not isinstance(ref['revision'], str)
                or not ref['revision'] or not isinstance(ref['content_sha256'], str)
                or re.fullmatch('[0-9a-f]{64}', ref['content_sha256']) is None):
            fail('OperandSource', 'A sum requires the canonical identity, revision and digest of each operand')
    return refs


class CommittedPolynomialSum(addition.PolynomialSum):
    """Check stored source, proof lineage and notation without resolving live parents.

    The original binary reader binds these projections and the whole carrier to
    the canonical Registry record. New publications use the live sum verifier.
    """

    def __init__(self, owner, source, *, historical_backend=None):
        PolynomialFunction.__init__(self, owner.codec, owner.catalog, list(owner.rows.values()),
                                    owner.declaration, owner.profile_bytes, owner.authority, owner.framework)
        if historical_backend is None:
            self.implementation_sha256 = hashlib.sha256(Path(addition.__file__).read_bytes()).hexdigest()
        else:
            # The managed reader selected this backend from the installed catalog.
            # A saved transformation retains the implementation that created it.
            implementations = [row['sha256'] for row in historical_backend['framework_files']
                               if row['path'] == 'core/mathematics/retained_polynomial_addition_v1.py']
            if len(implementations) != 1:
                fail('OperandSource', 'The registered historical backend must identify the original addition implementation')
            self.implementation_sha256 = implementations[0]
        self.references = operand_references(source)
        citations = source.get('metadata', {}).get('references')
        if self.references is None or not isinstance(citations, list) or len(citations) != 2:
            fail('OperandIdentity', 'A stored sum requires both original Function citations')
        self.instances = []
        for ref, citation in zip(self.references, citations):
            if not isinstance(citation, dict) or citation.get('label') != ref['id']:
                fail('OperandIdentity', 'A stored Function citation differs from its Dataset reference')
            uri = citation.get('identifier')
            match = re.fullmatch(r'urn:uuid:([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})#revision=([1-9][0-9]{0,18})',
                                 uri) if isinstance(uri, str) else None
            if match is None:
                fail('OperandIdentity', 'A stored operand requires its original Function identity and revision')
            self.instances.append(dict(instance_id=match[1], scientific_revision=int(match[2])))

    def validate(self, source):
        identity = source['identity']
        if (identity['scientific_revision'] != 1 or
                any(identity['instance_id'] == parent['instance_id'] for parent in self.instances)):
            fail('ResultIdentity', 'The stored sum requires a distinct initial Function instance')
        if source['metadata'] != self._metadata(source['metadata']['title']):
            fail('ResultMetadata', 'The stored sum must retain its original source identities')
        return PolynomialFunction.validate(self, source)
