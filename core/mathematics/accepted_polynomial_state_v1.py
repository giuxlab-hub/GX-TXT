"""Retain the two coefficient bases and physical frame of a Curve Fitter polynomial."""
# SPDX-License-Identifier: GPL-3.0-or-later
from dataclasses import dataclass
import base64
import hashlib
import json
import math
import struct

from retained_state_transport_v1 import CHUNK_BYTES, PROJECTION, RetainedState


def finite(value):
    if type(value) not in (float, int) or not math.isfinite(value):
        raise ValueError('The fitted polynomial requires finite real coefficients and coordinates.')
    if type(value) is int and int(float(value)) != value:
        raise ValueError('The integer is outside the exact binary64 representation of the Numeric state.')
    return float(value)


def original_fields(pairs):
    result = dict(pairs)
    if len(result) != len(pairs):
        raise ValueError('The retained fit state contains a duplicate field.')
    return result


def _real(text):
    value = float(text)
    if not math.isfinite(value):
        raise ValueError('Workspace JSON requires a finite original real value.')
    return value


def decode_handoff(wire):
    """Decode the original Workspace wire. Tagged mathematical JSON is a separate codec."""
    if type(wire) is not bytes or not 0 < len(wire) <= 1048576:
        raise ValueError('The original fit handoff must contain at most 1 MiB of UTF-8.')
    result = json.loads(wire.decode('utf-8'), object_pairs_hook=original_fields,
                        parse_float=_real, parse_constant=_real)
    if type(result) is not dict or result.get('schema') != 'gxtxt.curve_fit.polynomial_function_handoff.v1':
        raise ValueError('Expected the committed polynomial handoff from Curve Fitter.')
    return result


def vector(state, name):
    values = state[name]
    # Curve Fitter serializes a Numeric row or column vector as a JSON array.
    if type(values) is not list or not 2 <= len(values) <= 13:
        raise ValueError('Curve Fitter polynomial coefficients must have degree 1 through 12.')
    return tuple(finite(value) for value in values)


@dataclass(frozen=True)
class AcceptedPolynomial:
    original_state: bytes
    coefficients: tuple
    scaled_coefficients: tuple
    center: float | None
    scale: float | None
    delta_u: float
    delta_v: float

    @classmethod
    def read(cls, text, digest, delta_u, delta_v):
        if type(text) is not str or not 0 < len(text) <= 1048576:
            raise ValueError('Missing or oversized retained polynomial state.')
        raw = text.encode('utf-8')
        if hashlib.sha256(raw).hexdigest() != digest:
            raise ValueError('The original Numeric model-state digest does not match its bytes.')
        state = json.loads(raw, object_pairs_hook=original_fields, parse_float=_real, parse_constant=_real)
        if not isinstance(state, dict) or state.get('kind') != 'polynomial_export':
            raise ValueError('The accepted Numeric state is not a polynomial export.')
        simple = {'kind', 'coefficients'}
        normalized = simple | {'scaled_coefficients', 'x_center', 'x_scale'}
        if set(state) != simple and set(state) != normalized:
            raise ValueError('Unsupported or incomplete accepted polynomial state.')
        physical = vector(state, 'coefficients')
        scaled, center, scale = (), None, None
        if 'scaled_coefficients' in state:
            scaled = vector(state, 'scaled_coefficients')
            center, scale = finite(state['x_center']), finite(state['x_scale'])
            if len(scaled) != len(physical) or scale <= 0:
                raise ValueError('The retained polynomial bases have inconsistent lengths or an invalid scale.')
        return cls(raw, physical, scaled, center, scale, finite(delta_u), finite(delta_v))

    @property
    def evaluated_coefficients(self):
        return self.scaled_coefficients or self.coefficients

    def arrays(self):
        """Binary64 arrays are in the original descending order and physical frame."""
        arrays = {'coefficients': self.coefficients, 'delta_u': (self.delta_u,), 'delta_v': (self.delta_v,)}
        if self.scaled_coefficients:
            arrays.update(scaled_coefficients=self.scaled_coefficients,
                          x_center=(self.center,), x_scale=(self.scale,))
        return arrays

    def definition(self, operators):
        """Horner DAG in the recorded order, including both additive translations."""
        nodes = []

        def node(identity, operation, children=(), **attributes):
            operation_id = 'gxtxt.math.' + operation + '.v1'
            nodes.append(dict(id=identity, operator_id=operation_id, operator_schema_sha256=operators[operation_id],
                              children=list(children), attributes=attributes))
            return identity

        node('x', 'symbol.reference', symbol_id='x')
        node('delta_u', 'constant.reference', symbol_id='delta_u')
        coordinate = node('translated', 'arithmetic.add', ('x', 'delta_u'))
        if self.scaled_coefficients:
            node('center', 'constant.reference', symbol_id='center')
            node('scale', 'constant.reference', symbol_id='scale')
            centered = node('centered', 'arithmetic.subtract', (coordinate, 'center'))
            coordinate = node('normalized', 'arithmetic.divide', (centered, 'scale'))
        value = node('q0', 'parameter.reference', symbol_id='q0')
        for index in range(1, len(self.evaluated_coefficients)):
            product = node('product'+str(index), 'arithmetic.multiply', (value, coordinate))
            coefficient = node('q'+str(index), 'parameter.reference', symbol_id='q'+str(index))
            value = node('accumulator'+str(index), 'arithmetic.add', (product, coefficient))
        node('delta_v', 'constant.reference', symbol_id='delta_v')
        root = node('response', 'arithmetic.subtract', (value, 'delta_v'))
        return dict(kind='retained_numeric_model', root_node_id=root, nodes=nodes, binders=[], output_symbol_ids=['y'])


def binary64(value):
    return dict(kind='binary64', bits=struct.pack('>d', finite(value)).hex())


def verified_model(handoff):
    """Reconcile original Numeric bytes with the Fitter's two physically distinct axes."""
    reference = handoff['reference']
    producer = handoff['producer']
    if (reference['schema'] != 'gxtxt.fit_result_ref.v1' or producer['module_id'] != 'viewer.dataset_curve_fit'
            or producer['workspace_id'] != reference['document_id']
            or any(producer[key] != reference[key] for key in ('generation', 'fit_curve_id', 'provenance_sha256'))):
        raise ValueError('The handoff does not identify one committed fit and Workspace generation.')
    axes = handoff['axes']
    orientation = {'y_of_x': ('x', 'y'), 'x_of_y': ('y', 'x')}.get(handoff['orientation'])
    if orientation != (axes['independent_axis'], axes['response_axis']):
        raise ValueError('Curve Fitter coordinate orientation disagrees with the captured axes.')
    source = handoff['source']
    for axis in ('x', 'y'):
        descriptor = axes[axis]['descriptor']
        if (source[axis + '_variable_id'] != axes[axis]['variable_id']
                or descriptor['variable_id'] != axes[axis]['variable_id'] or descriptor['unit'] != axes[axis]['unit']):
            raise ValueError('The captured Variable identity or Unit disagrees with its Dataset descriptor.')
    for key in ('training_domain', 'evaluation_domain'):
        bounds = handoff[key]
        if type(bounds) is not list or len(bounds) != 2 or finite(bounds[0]) >= finite(bounds[1]):
            raise ValueError('The captured domain requires two finite, increasing physical bounds.')
    model = handoff['model']
    polynomial = AcceptedPolynomial.read(model['state_json'], model['state_sha256'], model['delta_u'], model['delta_v'])
    count = len(polynomial.coefficients)
    if (model['kind'] != 'polynomial_export' or model['name'] not in ('linear', 'polynomial')
            or type(model['degree']) is not int or model['degree'] != count - 1
            or (model['name'] == 'linear' and count != 2) or model['coefficient_order'] != 'descending'):
        raise ValueError('The original fit and its exported polynomial degree or order disagree.')
    expected = polynomial.arrays()
    if polynomial.scaled_coefficients:
        if model['normalization_source'] != 'retained_numeric_state':
            raise ValueError('The original scaled state must supply its normalization.')
    elif (model['normalization_source'] != 'unscaled_numeric_state'
          or any(model[k] is not None for k in ('scaled_coefficients', 'x_center', 'x_scale'))):
        raise ValueError('Unscaled Numeric state cannot acquire normalization fields.')
    for key, values in expected.items():
        observed = model[key] if key in ('coefficients', 'scaled_coefficients') else [model[key]]
        if type(observed) is not list or [binary64(x) for x in observed] != [binary64(x) for x in values]:
            raise ValueError('The handoff differs from the original Numeric field ' + key + '.')
    transform = handoff['evidence']['translation']
    for coord, axis, delta in zip(('u', 'v'), orientation, (polynomial.delta_u, polynomial.delta_v)):
        row = transform[coord]
        if (row['physical_axis'] != axis or row['variable_id'] != axes[axis]['variable_id']
                or row['unit'] != axes[axis]['unit'] or binary64(row['delta']) != binary64(delta)):
            raise ValueError('The physical translation differs from its original accepted fit.')
    return polynomial


def _block(name, raw, dtype, length):
    chunks = []
    for offset in range(0, len(raw), CHUNK_BYTES):
        part = raw[offset:offset + CHUNK_BYTES]
        chunks.append(dict(index=len(chunks), decoded_offset=offset, decoded_byte_count=len(part),
                           decoded_sha256=hashlib.sha256(part).hexdigest(),
                           data_base64=base64.b64encode(part).decode('ascii')))
    return dict(block_id=name, dtype=dtype, shape=[1, length], logical_order='row_major',
                byte_order='little_endian', component_order='real_then_imaginary_per_element',
                decoded_byte_count=len(raw), decoded_sha256=hashlib.sha256(raw).hexdigest(), chunks=chunks)


def retained_model(codec, handoff, profile, numeric):
    """Preserve the complete Fitter record alongside addressable Numeric coefficients."""
    polynomial = verified_model(handoff)
    raw = json.dumps(handoff, ensure_ascii=False, allow_nan=False, sort_keys=True,
                     separators=(',', ':')).encode('utf-8')
    if len(raw) > 1048576:
        raise ValueError('The retained fit exceeds the original handoff limit.')
    blocks = [_block('handoff', raw, 'uint8', len(raw))]
    fields = [dict(name='handoff', value=dict(kind='character_array', block_id='handoff'))]
    for key, values in polynomial.arrays().items():
        blocks.append(_block(key, struct.pack('<' + 'd' * len(values), *values), 'binary64', len(values)))
        fields.append(dict(name=key, value=dict(kind='numeric_array', block_id=key)))
    tree = dict(kind='scalar_struct', fields=fields)
    projection = dict(projection=PROJECTION, state=tree,
                      blocks=[{k: v for k, v in row.items() if k != 'chunks'} for row in blocks])
    return dict(schema='gxtxt.complete_retained_state.proposal.v1', state_profile=profile,
                construction_status='accepted_fit_requires_provenance',
                owner=dict(api_id='NUMERIC_API_v1', evaluate_operation_id='model_query',
                           restore=dict(kind='owner_restore', operation_id='model_state_decode'),
                           implementation_source=numeric),
                dependencies=[dict(dependency_id='numeric.model_query', role='numeric_owner', source=numeric)],
                state=tree, blocks=blocks, total_decoded_byte_count=sum(row['decoded_byte_count'] for row in blocks),
                state_projection_sha256=codec.digest_value(projection))


def read_retained_model(codec, catalog, stored, schema_sha, target_sha, profile, numeric):
    raw = json.dumps(stored, ensure_ascii=False, allow_nan=False, separators=(',', ':')).encode('utf-8')
    transport = RetainedState(codec, catalog, raw, schema_sha, target_sha)
    handoff = decode_handoff(transport.block_bytes('handoff'))
    if retained_model(codec, handoff, profile, numeric) != stored:
        raise ValueError('The accepted fit and its retained scientific projection disagree.')
    return handoff
