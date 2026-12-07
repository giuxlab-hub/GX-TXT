"""Exact addition of two admitted retained polynomial Functions.

The caller holds the source reads and the installed output profile. This owner
checks the data, derives the result and verifies its C02/C03 correspondence.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
from copy import deepcopy
from fractions import Fraction
import hashlib
from pathlib import Path
import struct

from ordered_scalar_v1 import BoundedRealArithmetic, OrderedRealContext
from retained_polynomial_function_v1 import PolynomialFunction, FunctionSourceError, encoded, fail
from retained_polynomial_notation_v1 import serialize
from retained_state_transport_v1 import PROJECTION

OPERATION = 'gxtxt.polynomial.add.v1'
SUPPORTS = (
    ('definition', 'support.definition', 'mathematical_definition'),
    ('admitted_evaluation', 'support.admitted', 'declared_admission'),
    ('requested_query_or_sample', 'support.requested', 'requested_queries'),
)
DESCRIPTION = 'Sum of two retained polynomial Functions, exact on their stored binary64 coefficients.'


def _exact_float(value):
    try:
        number = float(value)
    except OverflowError:
        fail('CoefficientNotRepresentable', 'The exact sum exceeds the finite binary64 range')
    if Fraction.from_float(number) != value:
        fail('CoefficientNotRepresentable', 'The exact coefficient sum cannot be stored as binary64')
    return number


def _add_coefficients(left, right, arithmetic):
    count = max(len(left), len(right))
    left = (0.0,) * (count - len(left)) + left
    right = (0.0,) * (count - len(right)) + right
    result = [_exact_float(arithmetic.operation('add', Fraction.from_float(a), Fraction.from_float(b)))
              for a, b in zip(left, right)]
    first = next((i for i, number in enumerate(result) if number != 0), count - 1)
    return result[first:]


def _coefficients(owner, source):
    state, proof, _ = owner.checked_state(source['definition']['retained_model'])
    blocks = dict(proof.field_blocks)

    def values(name):
        raw = state.block_bytes(blocks[name])
        return struct.unpack('<' + 'd' * (len(raw) // 8), raw)

    return (values('coefficients'), values('scaled_coefficients'),
            values('x_center')[0], values('x_scale')[0], proof.normalization)


def _output_state(owner, left, right):
    lp, lq, center, scale, normalization = left
    rp, rq, other_center, other_scale, other_normalization = right
    arithmetic = BoundedRealArithmetic()
    physical = _add_coefficients(lp, rp, arithmetic)
    if len(physical) == 1 or (center, scale) != (other_center, other_scale):
        # Both physical projections have already passed exact affine validation.
        scaled, center, scale, normalization = physical, 0.0, 1.0, 'none'
    else:
        try:
            scaled = _add_coefficients(lq, rq, arithmetic)
        except FunctionSourceError as error:
            if error.code != 'CoefficientNotRepresentable':
                raise
            # The exact physical coefficients were checked first. Switching
            # to their identity basis preserves the polynomial without rounding.
            scaled, center, scale, normalization = physical, 0.0, 1.0, 'none'
        else:
            if normalization != other_normalization:
                normalization = 'none'  # Both bases are the identity in this case.
    degree = len(physical) - 1
    if len(scaled) != degree + 1:
        fail('CoefficientConsistency', 'The two exact coefficient projections have different degrees')
    blocks, fields = [], []
    for name, value in (('kind', 'polynomial_export'), ('coefficients', physical),
                        ('scaled_coefficients', scaled), ('x_center', [center]),
                        ('x_scale', [scale]), ('degree', [degree]), ('scaling', normalization)):
        is_text = isinstance(value, str)
        raw = value.encode('ascii') if is_text else struct.pack('<' + 'd' * len(value), *value)
        block_id = 'block.%04d' % (len(blocks) + 1)
        digest = hashlib.sha256(raw).hexdigest()
        fields.append(dict(name=name, value=dict(
            kind='character_array' if is_text else 'numeric_array', block_id=block_id)))
        blocks.append(dict(block_id=block_id, dtype='uint8' if is_text else 'binary64',
                           shape=[1, len(value)], logical_order='row_major', byte_order='little_endian',
                           component_order='real_then_imaginary_per_element', decoded_byte_count=len(raw),
                           decoded_sha256=digest, chunks=[dict(index=0, decoded_offset=0,
                               decoded_byte_count=len(raw), decoded_sha256=digest,
                               data_base64=base64.b64encode(raw).decode('ascii'))]))
    tree = dict(kind='scalar_struct', fields=fields)
    projection = dict(projection=PROJECTION, state=tree,
                      blocks=[{k: v for k, v in block.items() if k != 'chunks'} for block in blocks])
    return dict(schema='gxtxt.complete_retained_state.proposal.v1', construction_status='retained_theory',
                state_profile=dict(id=owner.profile['profile_id'], version=owner.profile['version'],
                                   profile_sha256=hashlib.sha256(owner.profile_bytes).hexdigest()),
                owner=deepcopy(owner.profile['owner']), dependencies=deepcopy(owner.profile['dependencies']),
                state=tree, blocks=blocks, total_decoded_byte_count=sum(b['decoded_byte_count'] for b in blocks),
                state_projection_sha256=owner.codec.digest_value(projection))


def _intersection(left, right, slot):
    order = OrderedRealContext()
    intervals = [s['domains'][slot]['representation']['regions'][0]['intervals'][0] for s in (left, right)]
    lower = max((v['lower']['value'] for v in intervals), key=order.value)
    upper = min((v['upper']['value'] for v in intervals), key=order.value)
    if order.compare(lower, upper) >= 0:
        fail('EmptyDomainIntersection', 'The operands have no positive-width common ' + slot + ' interval')
    return lower, upper


class PolynomialSum(PolynomialFunction):
    """Result verifier constructed from the two original admitted reads in operand order."""

    def __init__(self, output_owner, operands):
        super().__init__(output_owner.codec, output_owner.catalog, list(output_owner.rows.values()),
                         output_owner.declaration, output_owner.profile_bytes, output_owner.authority,
                         output_owner.framework)
        if len(operands) != 2:
            fail('OperandCount', 'Polynomial addition requires two canonical Function operands')
        self.output_owner = output_owner
        self.references, self.instances = [], []
        sources, coefficients = [], []
        for owner, source, reference, carrier in operands:
            if not isinstance(owner, PolynomialFunction):
                fail('OperandFamily', 'The installed add operation requires two retained polynomial Functions')
            owner.validate(source)
            if source['unit_context'] != self.unit_context:
                # The registered projection authenticates the entire earlier context
                # from the current registry. This polynomial family uses only linear 1.
                previous = self.authority.historical_read(source['unit_context'])
                if previous.unit(owner.unit) != self.authority.unit(self.unit):
                    fail('OperandUnit', 'The retained polynomial operands must use the same dimensionless Unit')
            # No filesystem authority is inferred from this data reference.
            # The managed caller holds the read token and the complete portable revision.
            if (set(reference) != {'kind', 'id', 'revision', 'content_sha256'} or
                    reference['kind'] != 'canonical_dataset' or not reference['revision'] or
                    type(carrier) is not bytes or hashlib.sha256(carrier).hexdigest() != reference['content_sha256']):
                fail('OperandSource', 'The operand must name the exact captured canonical Dataset bytes')
            body = self.codec._tcl.call('::GX::workspaceNative', 'mathematical_carrier_decode', carrier)
            if self.codec.decode(str(body).encode('utf-8')) != source:
                fail('OperandSource', 'The admitted operand differs from its captured Function')
            self.references.append(deepcopy(reference))
            self.instances.append(deepcopy(source['identity']))
            sources.append(source)
            coefficients.append(_coefficients(owner, source))
        self.result_state = _output_state(self, *coefficients)
        self.checked_state(self.result_state)
        self.intervals = {slot: _intersection(*sources, slot) for slot, _, _ in SUPPORTS}
        self.implementation_sha256 = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()

    def _origin(self):
        return dict(kind='derived', method_id=OPERATION, sources=deepcopy(self.references),
                    statement='Coefficient-wise addition on the exact stored polynomial values.')

    def _provenance(self, source, state_value, definition_sha):
        provenance = super()._provenance(source, state_value, definition_sha)
        provenance['sources'].extend(deepcopy(self.references))
        provenance['transformations'].append(dict(
            operation_id=OPERATION, operation_version='1.0.0', implementation_sha256=self.implementation_sha256,
            inputs=deepcopy(self.references), result_definition_sha256=definition_sha, qualification='exact_identity'))
        provenance['origin'] = self._origin()
        return provenance

    def _metadata(self, title):
        references = [dict(label=ref['id'], identifier='urn:uuid:' + ident['instance_id'] +
                           '#revision=' + str(ident['scientific_revision']))
                      for ref, ident in zip(self.references, self.instances)]
        return dict(title=title, description=DESCRIPTION, tags=['polynomial', 'retained', 'sum'],
                    references=references, origin=self._origin())

    def result(self, title):
        # Original constructor supplies the retained symbols, Parameters and fresh instance.
        lower, upper = self.intervals['definition']
        source = self.output_owner.construct(self.result_state, lower, upper, title=title)
        for slot, identity, coverage in SUPPORTS:
            source['domains'][slot] = self._domain(identity, *self.intervals[slot], coverage)
        source['metadata'] = self._metadata(title)
        definition = self.projections(source)['source_definition_sha256']
        source['provenance'] = self._provenance(source, self.result_state, definition)
        state, proof, _ = self.checked_state(self.result_state)
        source['notation'] = serialize(self, source, state, proof)
        self.validate(source)
        return source

    def validate(self, source):
        if source['definition']['retained_model'] != self.result_state:
            fail('ResultState', 'The retained coefficients differ from the exact sum of the two operands')
        if (source['identity']['scientific_revision'] != 1 or
                source['identity']['instance_id'] in [v['instance_id'] for v in self.instances]):
            fail('ResultIdentity', 'The sum requires a new Function instance and initial revision')
        for slot, identity, coverage in SUPPORTS:
            if source['domains'][slot] != self._domain(identity, *self.intervals[slot], coverage):
                fail('ResultDomain', 'The result differs from the operands’ ' + slot + ' intersection')
        if source['metadata'] != self._metadata(source['metadata']['title']):
            fail('ResultMetadata', 'The result must retain both original operand identities')
        return super().validate(source)
