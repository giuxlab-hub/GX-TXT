"""Frozen 6BX7-GT model identity and training-domain classification."""
# SPDX-License-Identifier: GPL-3.0-or-later
import csv
from fractions import Fraction
from hashlib import sha256
import io
import math
import re
import struct

MODEL = 'triode.koren_v1'
PROVIDER = 'function.koren_static_6bx7_v1'
DESCRIPTOR = 'plugins/models/triode.koren_v1/model.ini'
EVALUATOR = 'plugins/models/triode.koren_v1/runtime/triode_koren_v1.m'
ADAPTER = 'plugins/models/triode.koren_v1/spice/triode_koren_v1_spice.m'
TRAINING = ('session_generator_libraries/gxtxt.accepted_generators/generators/triode_fit_spice/'
            'data/real_training_reference_439.csv')
SOURCES = {
    DESCRIPTOR: 'fcc9293b0d04e859b957e67e4d5fcbfe7f871d484ba4af7e4e386aff64f4218c',
    EVALUATOR: 'f2cfac48c35a0209b5aec261475ef1b456d293f62bafc91cb272f32d33261726',
    ADAPTER: 'bfd11aa69c4a9806c807c8010cdffc0db24f675a9fffb1a4ac0dc86bc6b64c64',
    TRAINING: '065b8f45fcd1d1c4bd9553e6594b3a549ee507737281e7f6e366c6cfff801d4f',
}
PARAMETERS = ('mu', 'Kp', 'Kvb', 'Kg1', 'Ex')
PUBLISHED_VALUES = ('10.813884978151192', '77.284607645620596', '654.33045589862036',
                    '485.64217355533503', '1.3034825268711401')
THETA = tuple(float(value) for value in PUBLISHED_VALUES)
INPUTS = ('vak', 'vgk')
UNITS = ('V', 'V', 'mA')
MAX_POINTS = 4096
TRAINING_ROWS = 439
CHART = dict(kind='managed_resource', id='GE.6BX7-GT.datasheet', revision='pages.3.and.4',
             content_sha256='c2eaf04aba66802a44bbff9c6c084bb1067114e26afa8ba504b6f86d34a1a294')
FROZEN_FIT = dict(kind='managed_resource', id='GXTXT.6BX7-GT.static.spice.archive', revision='2026-09-13',
                  content_sha256='10b0f702f600b54edb91c813a2bbe5e70f9426f3d3afca1c5930b22cb37b5a5e')
MODEL_SOURCE = dict(kind='provider_model', id=MODEL, revision='1', content_sha256=SOURCES[EVALUATOR])
TRAINING_SOURCE = dict(kind='managed_resource', id='GXTXT.6BX7-GT.training.439', revision='accepted.fixture.v1',
                       content_sha256=SOURCES[TRAINING])


def binary64(value):
    if type(value) is not float or not math.isfinite(value):
        raise ValueError('Koren model state requires finite binary64 data.')
    return dict(kind='binary64', bits=struct.pack('>d', value).hex())


def exact_float(value):
    if (type(value) is not dict or set(value) != {'kind', 'bits'} or value['kind'] != 'binary64'
            or not re.fullmatch('[0-9a-f]{16}', value['bits'])):
        raise ValueError('Koren model state requires exact binary64 bit strings.')
    number, = struct.unpack('>d', bytes.fromhex(value['bits']))
    if not math.isfinite(number):
        raise ValueError('Koren model state requires finite binary64 data.')
    return number


def _cross(a, b, p):
    return (b[0]-a[0])*(p[1]-a[1])-(b[1]-a[1])*(p[0]-a[0])


def _hull(coordinates):
    points = sorted(set(coordinates))
    def edge(ordered):
        result = []
        for point in ordered:
            while len(result) >= 2 and _cross(result[-2], result[-1], point) <= 0:
                result.pop()
            result.append(point)
        return result
    return tuple(edge(points)[:-1]+edge(reversed(points))[:-1])


class FixedKorenModel:
    """Hold the original model, adapter, fitted coefficients and packaged hull."""

    def __init__(self, read_source):
        checked = {path: read_source(path, 1048576, digest) for path, digest in SOURCES.items()}
        records = csv.DictReader(io.StringIO(checked[TRAINING].decode('ascii'), newline=''))
        if records.fieldnames != ['X_V', 'Vg_V', 'Y_mA']:
            raise ValueError('The installed Koren reference has an unexpected coordinate order.')
        values = [tuple(float(row[key]) for key in records.fieldnames) for row in records]
        if (len(values) != TRAINING_ROWS or not all(math.isfinite(v) for row in values for v in row)
                or sorted({row[1] for row in values}) != list(range(-50, 1, 5))):
            raise ValueError('The installed Koren reference is not the original eleven-family training fixture.')
        # Use exact predicates on the original binary64 coordinates. A point
        # exactly on an edge is admitted to the hull; there is no tolerance halo.
        points = [tuple(Fraction(v) for v in row[:2]) for row in values]
        self.vertices = _hull(points)
        if len(self.vertices) < 3:
            raise ValueError('The packaged Koren training hull is not two-dimensional.')
        self.training_rows = len(values)
        self.bounds = tuple((float(min(axis)), float(max(axis)))
                            for axis in zip(*self.vertices, strict=True))
        self.hull_bytes = b''.join(struct.pack('<2d', *point) for point in self.vertices)
        self.hull_sha256 = sha256(self.hull_bytes).hexdigest()
        self.parameter_bytes = struct.pack('<5d', *THETA)

    def coverage(self, points):
        """Classify ordered physical inputs within the bounded static envelope."""
        if not 1 <= len(points) <= MAX_POINTS:
            raise ValueError('Provide one to 4096 ordered (V_ak, V_gk) points.')
        edges = tuple(zip(self.vertices, self.vertices[1:]+self.vertices[:1], strict=True))
        results = []
        for row in points:
            if (len(row) != 2 or any(type(value) is not float or not math.isfinite(value) for value in row)
                    or any(not lower <= value <= upper for value, (lower, upper) in zip(row, self.bounds, strict=True))):
                raise ValueError('Koren sampling requires finite (V_ak, V_gk) within the fixed axis bounds.')
            point = tuple(Fraction(value) for value in row)
            results.append(all(_cross(a, b, point) >= 0 for a, b in edges))
        return tuple(results)
