"""Run the byte-exact installed Koren evaluator through bounded Octave."""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import json
import math
import os
from pathlib import Path
import struct
import subprocess
import tempfile
import time

from gxtxt_mathematical_worker_v1 import framework_file, identity, read_regular, configured_octave
from gxtxt_script_bridge_server import ROOT, BridgeError, NumericArray

PROVIDER = 'function.koren_static_6bx7_v1'
PROFILE = f'plugins/models/{PROVIDER}/octave_actor.json'
OPERATION = 'koren_static_evaluate'
LAUNCHER = f'plugins/models/{PROVIDER}/evaluate_koren_static_v1.m'


def fail(code, message):
    raise BridgeError('GXTXT:Koren:'+code, message)


def _held(path, maximum, expected=None):
    before = identity(path.stat(follow_symlinks=False))
    raw = read_regular(path, maximum, expected)
    if identity(path.stat(follow_symlinks=False)) != before:
        fail('SourceChanged', 'The installed Koren actor changed while being held.')
    return raw, before


def _model_module():
    from gxtxt_function_execution_v1 import _owners
    return _owners(('koren_static_model_v1',))['koren_static_model_v1']


def points_array(value):
    import numpy as np
    if (not isinstance(value, NumericArray) or value.dtype != 'float64' or len(value.shape) != 2
            or not 1 <= value.shape[0] <= 4096 or value.shape[1] != 2):
        fail('Arguments', 'Koren sampling requires one to 4096 rows of ordered N-by-2 binary64 voltages.')
    result = np.asarray(value.values).reshape(value.shape, order='F')
    if not np.isfinite(result).all():
        fail('Arguments', 'Koren sampling requires finite voltage coordinates.')
    return result.copy(order='F')


def evaluate(host, value, timeout_ms):
    """Installed Numeric operation for one immutable fitted vector and model."""
    start = time.monotonic()
    if (type(timeout_ms) not in (float, int) or not math.isfinite(timeout_ms)
            or timeout_ms != int(timeout_ms) or not 1 <= timeout_ms <= 30000):
        fail('Budget', 'Koren evaluation requires an explicit deadline from 1 to 30000 ms.')
    deadline = start + timeout_ms/1000.
    points = points_array(value)
    own = _model_module()
    held = {}

    def source(relative, maximum, expected=None):
        path = framework_file(relative)
        raw, version = _held(path, maximum, expected)
        held[path] = (version, hashlib.sha256(raw).hexdigest(), maximum)
        return raw

    model = own.FixedKorenModel(source)
    try:
        in_hull = model.coverage([tuple(map(float, row)) for row in points])
    except ValueError as error:
        fail('Domain', str(error))
    raw_profile = source(PROFILE, 65536)
    runtime = json.loads(raw_profile)
    if (runtime.get('schema') != 'gxtxt.koren-static-octave-actor.v1'
            or runtime.get('provider_id') != PROVIDER or runtime.get('operation_id') != OPERATION
            or runtime.get('evaluator') != dict(path=own.EVALUATOR, sha256=own.SOURCES[own.EVALUATOR])
            or runtime.get('launcher', {}).get('path') != LAUNCHER):
        fail('SourceChanged', 'The installed fixed Koren actor profile differs.')
    launcher = source(LAUNCHER, 65536, runtime['launcher']['sha256'])
    evaluator = source(own.EVALUATOR, 65536, own.SOURCES[own.EVALUATOR])
    executable = configured_octave(host)
    octave, version = _held(executable, 67108864)
    runtime_digest = hashlib.sha256(octave).hexdigest()
    held[executable] = version, runtime_digest, 67108864
    remaining = deadline-time.monotonic()
    if remaining <= 0:
        fail('Budget', 'Koren Octave preparation exceeded its deadline.')
    workspace = os.environ.get('GXTXT_BRIDGE_WORKSPACE')
    if not workspace or not host.run_id or not host.session:
        fail('Ownership', 'The original Koren evaluation requires a managed Job workspace.')
    payload = (struct.pack('<I', len(points)) + model.parameter_bytes
               + points.astype('<f8', copy=False).tobytes(order='F'))
    with tempfile.TemporaryDirectory(prefix='koren-', dir=workspace) as directory:
        private = Path(directory)
        (private/'triode_koren_v1.m').write_bytes(evaluator)
        script = private/Path(LAUNCHER).name
        script.write_bytes(launcher)
        (private/'input.bin').write_bytes(payload)
        env = os.environ.copy()
        env.pop('OCTAVE_PATH', None)
        env.pop('OCTAVE_HOME', None)
        try:
            process = subprocess.Popen([str(executable), '--no-init-file', '--no-site-file', '--quiet',
                                        '--no-gui', str(script), directory], cwd=directory, env=env,
                                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            try:
                status = process.wait(timeout=max(0., deadline-time.monotonic()))
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
                fail('Budget', 'The original Octave evaluator exceeded its deadline.')
        except OSError as error:
            fail('RuntimeUnavailable', str(error))
        if status != 0:
            fail('Octave', 'The original fixed Octave evaluator failed.')
        output = read_regular(private/'output.bin', 8*len(points))
        if len(output) != 8*len(points):
            fail('Protocol', 'The original Octave result lost its exact current-column length.')
        if ((private/'triode_koren_v1.m').read_bytes() != evaluator or script.read_bytes() != launcher
                or (private/'input.bin').read_bytes() != payload):
            fail('SourceChanged', 'The private original Octave source or operands changed.')
    for path, (identity_before, digest, maximum) in held.items():
        if _held(path, maximum, digest)[1] != identity_before:
            fail('SourceChanged', 'An exact installed Koren actor dependency changed.')
    if time.monotonic() > deadline:
        fail('Budget', 'The original Koren evaluation exceeded its deadline during result checks.')
    values = struct.unpack(f'<{len(points)}d', output)
    if any(not math.isfinite(current) or current < 0 for current in values):
        fail('Protocol', 'The original Octave actor must return finite nonnegative mA values.')
    return dict(
        schema='gxtxt.koren-static.numeric-result.v1',
        coordinate_ids=['vak','vgk'], coordinate_units=['V','V'], response_unit='mA',
        values=NumericArray(values,[len(values),1]),
        inside_training_hull=NumericArray([float(value) for value in in_hull],[len(values),1]),
        receipt=dict(actor_profile_sha256=hashlib.sha256(raw_profile).hexdigest(),
                     evaluator_sha256=own.SOURCES[own.EVALUATOR], octave_sha256=runtime_digest,
                     frozen_parameter_sha256=hashlib.sha256(model.parameter_bytes).hexdigest(),
                     training_hull_sha256=model.hull_sha256, input_sha256=hashlib.sha256(payload).hexdigest(),
                     output_sha256=hashlib.sha256(output).hexdigest(), child_pid=process.pid,
                     executed_original_static_model=True, fit_performed=False, interpolation_performed=False))
