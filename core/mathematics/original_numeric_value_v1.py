"""Prepare checked retained data for existing Numeric/wire owners.

This adapter performs representation changes only. It neither admits a producer
profile nor restores/evaluates a scientific model. Original owners must still
validate source rights, profile/Unit/parameter/inference rules and operations.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from dataclasses import dataclass
import numpy as np
from gxtxt_cell_v1 import CellArray
from gxtxt_scientific_binary_v1 import DTYPES, shape_checked
from retained_state_transport_v1 import RetainedState


class NumericValueError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def fail(code, message):
    raise NumericValueError(code, message)


@dataclass(frozen=True)
class PreparedNumericValue:
    value: object
    state_projection_sha256: str
    decoded_byte_count: int

    def receipt(self):
        return {'schema': 'gxtxt.mathematics.original-numeric-input.v1',
                'state_projection_sha256': self.state_projection_sha256,
                'decoded_byte_count': self.decoded_byte_count,
                'original_numeric_input_data_prepared': True,
                'producer_profile_admitted': False, 'Numeric_owner_called': False,
                'source_permission_or_mathematical_admission': False}


def prepare_original_numeric_value(state):
    """Return fresh containers and exact readonly arrays in original wire form.

    Native Numeric arrays/cells have at least two dimensions. Symbolic exact
    scalars, struct arrays and non-row character arrays need a separately
    reviewed owner representation; they are never rounded or collapsed here.
    """
    if type(state) is not RetainedState:
        fail('CheckedState', 'Numeric input preparation requires a verified retained data owner')
    aliases = {'binary32': 'float32', 'binary64': 'float64',
               'complex_binary32': 'complex64', 'complex_binary64': 'complex128'}

    def prepare(node):
        kind = node['kind']
        if kind == 'scalar_struct':
            return {field['name']: prepare(field['value']) for field in node['fields']}
        if kind == 'numeric_array':
            descriptor = state.block_descriptor(node['block_id'])
            shape = descriptor['shape']
            if len(shape) < 2:
                fail('NativeShape', 'Original Numeric arrays require their actual native rank, without implicit expansion')
            dtype = DTYPES[aliases.get(descriptor['dtype'], descriptor['dtype'])]
            count = shape_checked(shape, np.dtype(dtype).itemsize)
            raw = state.block_bytes(node['block_id'])
            try:
                value = np.frombuffer(raw, dtype=dtype, count=count).reshape(shape, order='C')
            except (ValueError, OverflowError) as error:
                raise NumericValueError('NativeShape', 'Original Numeric cannot represent this exact array shape') from error
            # Source is immutable bytes. The original wire owner writes these
            # logical values in column order, preserving dtype, bits and shape.
            assert not value.flags.writeable
            return value
        if kind == 'character_array':
            descriptor = state.block_descriptor(node['block_id'])
            shape = descriptor['shape']
            if shape != [0, 0] and not (len(shape) == 2 and shape[0] == 1 and shape[1] > 0):
                fail('CharacterShape', 'This original text wire requires a character row or native0-by-0 empty text')
            return state.block_bytes(node['block_id']).decode('utf-8', errors='strict')
        if kind == 'cell_array':
            items = [prepare(item) for item in node['items']]
            shape = node['shape']
            if len(shape) < 2:
                fail('NativeCellShape', 'Original Numeric cells require their actual native rank')
            # The retained format is row major; the original CellArray contract
            # is column order. Reorder containers, never their scientific axes.
            flat = np.empty(len(items), dtype=object)
            for index, item in enumerate(items):
                flat[index] = item
            try:
                ordered = flat.reshape(shape, order='C').ravel(order='F').tolist()
                return CellArray(ordered, shape)
            except (ValueError, OverflowError) as error:
                raise NumericValueError('NativeCellShape', 'Original Numeric cannot represent this exact cell shape') from error
        if kind == 'exact_scalar':
            fail('ExactScalarConversion', 'Exact symbolic scalars require an explicit original-owner conversion and precision policy')
        fail('NativeValueUnavailable', 'This typed value needs an additional original owner wire representation')

    value = prepare(state.typed_state())
    return PreparedNumericValue(value, state.projection_sha256, state.receipt()['decoded_byte_count'])
