"""Bounded exact consistency for a retained scaled-polynomial value.

This rule checks immutable state, not installed producer, Unit, Source or
execution authority. The original registered Numeric owner evaluates models.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from dataclasses import dataclass
from fractions import Fraction

from ordered_scalar_v1 import OrderedRealContext, BoundedRealArithmetic
from retained_state_transport_v1 import RetainedState, StoredElement

RULE = 'gxtxt.rule.scaled-polynomial.exact-affine-consistency.v1'
FIELDS = frozenset(('kind', 'coefficients', 'scaled_coefficients',
                    'x_center', 'x_scale', 'degree', 'scaling'))


class PolynomialStateError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def _fail(code, message):
    raise PolynomialStateError(code, message)


@dataclass(frozen=True)
class PolynomialConsistency:
    """A data proof, never a capability for model evaluation/publication."""
    state_projection_sha256: str
    degree: int
    normalization: str
    field_blocks: tuple
    derived_operations: int
    remaining_derived_bits: int

    def receipt(self):
        return {'schema': 'gxtxt.math.scaled-polynomial-consistency.v1',
                'rule_id': RULE, 'state_projection_sha256': self.state_projection_sha256,
                'degree': self.degree, 'normalization': self.normalization,
                'coefficient_consistency': 'exact_affine_transform',
                'coefficient_authority': 'scaled_coefficients',
                'physical_coefficients': 'validated_immutable_derived_view',
                'derived_operations': self.derived_operations,
                'remaining_derived_bits': self.remaining_derived_bits,
                'state_bytes_preserved': True,
                'producer_profile_source_unit_admission': False,
                'Numeric_restore_or_evaluate_performed': False,
                'parameter_inference_or_mathematical_admission': False}


def check_scaled_polynomial(state):
    """Check the finite binary64 degree0..63 exact-consistency subset.

    Original floating-point fits may have rounded physical coefficients.
    Such states are unavailable under this exact subset, not corrupt, and
    are never repaired. Signed zeros remain unchanged in the source.
    """
    if type(state) is not RetainedState:
        _fail('RetainedStateRequired', 'The rule requires original checked retained bytes')
    root = state.typed_state()
    if root['kind'] != 'scalar_struct':
        _fail('PolynomialFields', 'A polynomial requires its exact scalar structure')
    fields = {field['name']: field['value'] for field in root['fields']}
    if set(fields) != FIELDS or len(root['fields']) != 7:
        _fail('PolynomialFields', 'A polynomial requires exactly its seven retained fields')
    blocks = {}
    for name, leaf in fields.items():
        expected = 'character_array' if name in ('kind', 'scaling') else 'numeric_array'
        if leaf['kind'] != expected:
            _fail('PolynomialFieldType', 'Polynomial field '+name+' has an unsupported retained type')
        blocks[name] = leaf['block_id']
    if len(set(blocks.values())) != 7 or state.receipt()['block_count'] != 7:
        _fail('PolynomialBlockIdentity', 'Polynomial fields require seven distinct retained blocks')
    if state.receipt()['decoded_byte_count'] > 1077:
        _fail('PolynomialBudget', 'Polynomial state exceeds the bounded degree63 profile')
    descriptors = {name: state.block_descriptor(identity) for name, identity in blocks.items()}

    def text(name, choices):
        block = descriptors[name]
        raw = state.block_bytes(blocks[name])
        if block['dtype'] != 'uint8' or block['shape'] != [1, len(raw)]:
            _fail('PolynomialText', 'Polynomial text requires its exact UTF-8 character row')
        value = raw.decode('utf-8')
        if value not in choices:
            _fail('PolynomialText', 'Unsupported polynomial '+name+' convention')
        return value

    text('kind', ('polynomial_export',))
    normalization = text('scaling', ('none', 'center_scale'))
    source = OrderedRealContext()

    def values(name, count):
        block = descriptors[name]
        if block['dtype'] != 'binary64' or block['shape'] not in ([count, 1], [1, count]):
            _fail('PolynomialNumericShape', 'Polynomial field '+name+' requires its exact binary64 vector shape')
        raw = state.block_bytes(blocks[name])
        return tuple(source.value(StoredElement('binary64', tuple(block['shape']), i,
                           raw[i*8:(i+1)*8]).finite_scalar()) for i in range(count))

    degree_value = values('degree', 1)[0]
    if degree_value.denominator != 1 or not 0 <= degree_value.numerator <= 63:
        _fail('PolynomialDegree', 'Retained polynomial degree requires an exact integer0..63')
    degree = degree_value.numerator
    center, scale = values('x_center', 1)[0], values('x_scale', 1)[0]
    if scale <= 0:
        _fail('PolynomialScale', 'Retained polynomial scale must be strictly positive')
    if ((normalization == 'none' and (center != 0 or scale != 1)) or
            (normalization == 'center_scale' and degree == 0)):
        _fail('PolynomialNormalization', 'Polynomial degree and retained normalization disagree')
    physical = values('coefficients', degree+1)
    scaled = values('scaled_coefficients', degree+1)
    # Reserve loop/list work before allocating or performing the transform.
    # At degree63 this is6051 derived operations and64 final comparisons.
    steps = 3*degree*(degree+1)//2+3
    if steps+degree+1 > 8192:
        _fail('PolynomialBudget', 'Polynomial proof exceeds its bounded work limit')
    arithmetic = BoundedRealArithmetic()
    op = arithmetic.operation
    affine_a = op('divide', Fraction(1), scale)
    affine_b = op('divide', op('negative', center), scale)
    result = [scaled[0]]  # Ascending physical powers; bounded at64 elements.
    for coefficient in scaled[1:]:
        size = len(result)
        following = [None]*(size+1)
        following[0] = op('add', op('multiply', affine_b, result[0]), coefficient)
        for k in range(1, size):
            following[k] = op('add', op('multiply', affine_b, result[k]),
                              op('multiply', affine_a, result[k-1]))
        following[size] = op('multiply', affine_a, result[size-1])
        result = following
    for i, coefficient in enumerate(physical):
        if result[degree-i] != coefficient:
            _fail('CoefficientConsistencyUnavailable',
                  'Physical coefficient '+str(i)+' is outside the exact-affine-consistency subset')
    return PolynomialConsistency(state.projection_sha256, degree, normalization,
                                 tuple(blocks.items()), arithmetic.operations,
                                 arithmetic.remaining_bits)
