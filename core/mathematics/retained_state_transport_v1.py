"""Verify complete retained bytes and typed paths, without admitting a model.

The caller holds the original source lease and installed schema/profile owners.
No constructor result grants producer, Unit, Numeric restoration/evaluation,
parameter, inference, source permission or mathematical authority.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
from copy import deepcopy
from dataclasses import dataclass
import hashlib

from scalar_semantics_v1 import check_scalar

SCHEMA = 'urn:gxtxt:p012:proposal:complete-retained-state:v1'
TARGET = 'urn:gxtxt:p012:proposal:retained-target:v1'
PROJECTION = 'urn:gxtxt:p012:proposal:retained-state-projection:v1'
MAX_BYTES = 8388608
CHUNK_BYTES = 49152
WIDTHS = {'bool': 1, 'int8': 1, 'uint8': 1, 'int16': 2, 'uint16': 2,
          'int32': 4, 'uint32': 4, 'int64': 8, 'uint64': 8,
          'binary32': 4, 'binary64': 8, 'complex_binary32': 8, 'complex_binary64': 16}


class RetainedTransportError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def fail(code, message):
    raise RetainedTransportError(code, message)


def shape_count(shape, limit):
    if any(type(dimension) is not int or dimension < 0 for dimension in shape):
        fail('Shape', 'Retained logical dimensions require nonnegative exact integers')
    # A later zero axis still denotes an empty array. Validate every dimension
    # first, then avoid a false allocation-budget refusal on an empty product.
    if 0 in shape:
        return 0
    count = 1
    for dimension in shape:
        if dimension and count > limit // dimension:
            fail('ShapeBudget', 'Retained shape exceeds its bounded element count')
        count *= dimension
    return count


@dataclass(frozen=True)
class StoredElement:
    """One unchanged logical element; source dtype remains explicit authority."""
    dtype: str
    source_shape: tuple
    logical_flat_index: int
    raw: bytes

    def __post_init__(self):
        if (self.dtype not in WIDTHS or type(self.raw) is not bytes or
                len(self.raw) != WIDTHS[self.dtype] or type(self.source_shape) is not tuple or
                type(self.logical_flat_index) is not int or not 0 <= self.logical_flat_index <
                shape_count(self.source_shape, MAX_BYTES // WIDTHS[self.dtype])):
            fail('ElementType', 'Stored element requires an exact source dtype, shape, index and byte width')

    def finite_scalar(self):
        """Project exact finite numeric bits; never narrow/promote a source dtype."""
        if self.dtype == 'bool':
            fail('BooleanParameter', 'Boolean storage is not a numeric parameter scalar')
        if self.dtype.startswith(('int', 'uint')):
            value = {'kind': 'integer', 'decimal': str(int.from_bytes(
                self.raw, 'little', signed=self.dtype.startswith('int')))}
        else:
            kind = 'binary32' if self.dtype.endswith('32') else 'binary64'
            width = 4 if kind == 'binary32' else 8
            scalar = lambda raw: {'kind': kind, 'bits': raw[::-1].hex()}
            value = ({'kind': 'complex', 'real': scalar(self.raw[:width]),
                      'imaginary': scalar(self.raw[width:])}
                     if self.dtype.startswith('complex_') else scalar(self.raw))
        # Original common finite/canonical scalar owner supplies this check.
        check_scalar(value)
        return value


class RetainedState:
    """One immutable carrier's checked data; no model/profile fallback loader."""
    def __init__(self, codec, catalog, source, schema_sha256, target_schema_sha256,
                 *, admitted_constants=()):
        if type(source) is not bytes or not 1 <= len(source) <= 16777216:
            fail('Input', 'Complete retained source requires one to16MiB exact bytes')
        self._codec, self._catalog = codec, catalog
        self._target_sha256 = target_schema_sha256
        self._structural = catalog.validate_document(source, SCHEMA, schema_sha256)
        # Pin the target schema before providing any typed path operation.
        catalog.resolve_document_reference(TARGET, target_schema_sha256)
        self._source = source
        self._value = codec.decode(source)
        self._blocks = {}
        self._raw = {}
        self._node_count = 0
        self._constants = tuple(admitted_constants)
        value = self._value
        identities = [b['block_id'] for b in value['blocks']]
        if len(identities) != len(set(identities)):
            fail('BlockDuplicate', 'Complete state block identities must be unique')
        dependencies = [d['dependency_id'] for d in value['dependencies']]
        if len(dependencies) != len(set(dependencies)):
            fail('DependencyDuplicate', 'Complete state dependency identities must be unique')
        # Reserve the whole request before decoding or joining any block.
        total = 0
        for block in value['blocks']:
            count = shape_count(block['shape'], MAX_BYTES)
            size = count * WIDTHS[block['dtype']]
            if size != block['decoded_byte_count']:
                fail('BlockShape', 'Exact dtype and shape must match the decoded byte count')
            total += size
            if total > MAX_BYTES:
                fail('AggregateBytes', 'Complete retained decoded bytes exceed8MiB')
        if total != value['total_decoded_byte_count']:
            fail('AggregateBytes', 'Complete retained byte total differs from its blocks')
        for block in value['blocks']:
            size = block['decoded_byte_count']
            chunks = block['chunks']
            if len(chunks) != (size + CHUNK_BYTES - 1) // CHUNK_BYTES:
                fail('ChunkCount', 'Complete blocks require canonical consecutive chunks')
            buffer = bytearray(size)
            for index, chunk in enumerate(chunks):
                offset = index * CHUNK_BYTES
                count = min(CHUNK_BYTES, size - offset)
                encoded = chunk['data_base64']
                if (chunk['index'] != index or chunk['decoded_offset'] != offset or
                        chunk['decoded_byte_count'] != count or
                        len(encoded) != 4 * ((count + 2) // 3)):
                    fail('ChunkLayout', 'Retained chunk index, offset, length or encoding is noncanonical')
                try:
                    raw = base64.b64decode(encoded, validate=True)
                except ValueError as error:
                    raise RetainedTransportError('ChunkBase64', 'Retained chunk has invalid Base64') from error
                if len(raw) != count or base64.b64encode(raw).decode('ascii') != encoded:
                    fail('ChunkBase64', 'Retained chunk must use canonical padded Base64')
                if hashlib.sha256(raw).hexdigest() != chunk['decoded_sha256']:
                    fail('ChunkHash', 'Retained decoded chunk differs from its hash')
                buffer[offset:offset + count] = raw
            raw = bytes(buffer)
            if hashlib.sha256(raw).hexdigest() != block['decoded_sha256']:
                fail('BlockHash', 'Retained decoded block differs from its hash')
            if block['dtype'] == 'bool' and any(b not in (0, 1) for b in raw):
                fail('BooleanBits', 'Logical retained storage requires canonical zero/one bytes')
            self._blocks[block['block_id']] = block
            self._raw[block['block_id']] = raw
        seen = set()
        stack = [(value['state'], 1)]
        while stack:
            node, depth = stack.pop()
            self._node_count += 1
            if depth > 64 or self._node_count > 8192:
                fail('TreeBudget', 'Complete retained typed tree exceeds64levels or8192values')
            kind = node['kind']
            children = ()
            if kind == 'scalar_struct':
                names = [f['name'] for f in node['fields']]
                if len(names) != len(set(names)):
                    fail('FieldDuplicate', 'Retained field identities must be unique')
                children = [f['value'] for f in node['fields']]
            elif kind in ('cell_array', 'struct_array'):
                count = shape_count(node['shape'], 8192)
                if kind == 'struct_array':
                    count *= len(node['field_names'])
                children = node['items'] if kind == 'cell_array' else node['values']
                if count != len(children) or count > 8192:
                    fail('ContainerShape', 'Typed retained container count differs from logical shape and fields')
            elif kind in ('numeric_array', 'character_array'):
                identity = node['block_id']
                if identity not in self._blocks:
                    fail('BlockMissing', 'Typed retained leaf references an absent block')
                seen.add(identity)
                if kind == 'character_array':
                    if self._blocks[identity]['dtype'] != 'uint8':
                        fail('CharacterType', 'Retained character bytes require uint8 storage')
                    try:
                        self._raw[identity].decode('utf-8', errors='strict')
                    except UnicodeError as error:
                        raise RetainedTransportError('CharacterEncoding', 'Retained character bytes are not UTF-8') from error
            elif kind == 'exact_scalar':
                check_scalar(node['value'], admitted_real_named_constants=frozenset(self._constants))
            stack.extend((child, depth + 1) for child in reversed(children))
        if seen != set(self._blocks):
            fail('BlockUnused', 'Complete retained carrier contains an unreferenced block')
        projection = {'projection': PROJECTION, 'state': value['state'], 'blocks': [
            {key: item for key, item in block.items() if key != 'chunks'} for block in value['blocks']]}
        self._projection_sha256 = codec.digest_value(projection)
        if self._projection_sha256 != value['state_projection_sha256']:
            fail('StateProjection', 'Complete retained state projection differs from its exact content')
        self._decoded_bytes = total

    @property
    def projection_sha256(self):
        return self._projection_sha256

    @staticmethod
    def _offset(indices, shape):
        if len(indices) != len(shape):
            fail('PathRank', 'Retained logical coordinates must preserve the exact source rank')
        offset = 0
        for index, size in zip(indices, shape):
            if type(index) is not int or not 0 <= index < size:
                fail('PathBounds', 'Retained logical coordinate is outside its source shape')
            offset = offset * size + index
        return offset

    def _walk(self, path):
        node = self._value['state']
        for step in path:
            kind = step['kind']
            if kind == 'field' and node['kind'] == 'scalar_struct':
                fields = {f['name']: f['value'] for f in node['fields']}
                if step['name'] not in fields:
                    fail('PathField', 'Retained typed path references an absent field')
                node = fields[step['name']]
            elif kind == 'cell_element' and node['kind'] == 'cell_array':
                node = node['items'][self._offset(step['logical_indices'], node['shape'])]
            elif kind == 'struct_element_field' and node['kind'] == 'struct_array':
                if step['name'] not in node['field_names']:
                    fail('PathField', 'Retained struct element has no such field')
                index = self._offset(step['logical_indices'], node['shape'])
                node = node['values'][index * len(node['field_names']) + node['field_names'].index(step['name'])]
            else:
                fail('PathType', 'Retained path step does not apply to its actual typed value')
        return node

    def select(self, target):
        import json
        encoded = json.dumps(target, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
        self._catalog.validate_json_value(encoded, TARGET, self._target_sha256)
        if target['state_projection_sha256'] != self.projection_sha256:
            fail('TargetState', 'Retained target must identify this containing complete carrier')
        node = self._walk(target['value_path'])
        selection = target['selection']
        if selection['kind'] == 'whole_value':
            return deepcopy(node)
        if selection['kind'] == 'exact_scalar':
            if node['kind'] != 'exact_scalar':
                fail('TargetType', 'Exact scalar target requires an actual exact scalar leaf')
            return deepcopy(node['value'])
        if node['kind'] != 'numeric_array' or node['block_id'] != selection['block_id']:
            fail('TargetBlock', 'Numeric target must identify its actual typed leaf block')
        block = self._blocks[node['block_id']]
        index = selection['logical_flat_index']
        width = WIDTHS[block['dtype']]
        if index >= block['decoded_byte_count'] // width:
            fail('TargetBounds', 'Retained numeric element is outside its actual source block')
        return StoredElement(block['dtype'], tuple(block['shape']), index,
                             self._raw[node['block_id']][index * width:(index + 1) * width])

    def block_bytes(self, identity):
        if identity not in self._raw:
            fail('BlockMissing', 'Complete carrier has no such retained block')
        return self._raw[identity]

    def typed_state(self):
        return deepcopy(self._value['state'])

    def block_descriptor(self, identity):
        if identity not in self._blocks:
            fail('BlockMissing', 'Complete carrier has no such retained block')
        return deepcopy({k: v for k, v in self._blocks[identity].items() if k != 'chunks'})

    def receipt(self):
        return {'schema': 'gxtxt.mathematics.retained-transport-receipt.v1',
                'state_projection_sha256': self.projection_sha256,
                'source_raw_sha256': hashlib.sha256(self._source).hexdigest(),
                'decoded_byte_count': self._decoded_bytes, 'block_count': len(self._blocks),
                'typed_value_count': self._node_count, 'transport_and_typed_tree_checked': True,
                'producer_profile_source_unit_admission': False, 'Numeric_restore_or_evaluate_performed': False,
                'parameter_inference_or_mathematical_admission': False}
