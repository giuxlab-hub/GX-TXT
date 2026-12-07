"""Bounded parameter sweeps and fixed-electrode local sensitivities of the 6BX7-GT model."""
# SPDX-License-Identifier: GPL-3.0-or-later
import configparser
import hashlib
import json
import math
import os
from pathlib import Path
import struct
import subprocess
import tempfile
import time

import numpy as np

from gxtxt_koren_static_actor_v1 import PROFILE as FIXED_PROFILE
from gxtxt_koren_static_actor_v1 import _held, _model_module, fail, points_array
from gxtxt_mathematical_worker_v1 import framework_file, read_regular, configured_octave
from gxtxt_script_bridge_server import NumericArray

DIRECTORY = 'plugins/models/function.koren_static_6bx7_v1'
PROFILE = DIRECTORY + '/parameter_study_actor.json'
PROFILE_SHA256 = '471a27e4c4ba87145989a6a9a156610dbadbe962f799fb9e7378cbe586e3b985'
LAUNCHER = DIRECTORY + '/study_koren_parameters_v1.m'
OPERATION = 'koren_static_parameter_study'
STEPS = (1e-3, 5e-4, 2.5e-4)


def _bits(array):
    return array.astype('<f8', copy=False).tobytes(order='F')


def _sweep_values(value):
    if type(value) in (float, int):
        result = np.array([value], dtype=np.float64)
    elif isinstance(value, NumericArray) and value.dtype == 'float64':
        shape = value.shape
        if len(shape) not in (1, 2) or (len(shape) == 2 and 1 not in shape):
            fail('Arguments', 'Supply a single binary64 row or column of parameter values.')
        result = np.asarray(value.values).ravel(order='F')
    else:
        fail('Arguments', 'Supply a finite parameter value or binary64 vector.')
    if not 1 <= result.size <= 128 or not np.all(np.isfinite(result)):
        fail('Arguments', 'A sweep requires 1 to 128 finite parameter values.')
    return result


def prepare_design(study, model):
    """Build one immutable baseline followed by explicitly ordered one-parameter probes."""
    owner = _model_module()
    descriptor = read_regular(framework_file(owner.DESCRIPTOR), 65536, owner.SOURCES[owner.DESCRIPTOR])
    original = configparser.ConfigParser(interpolation=None)
    original.read_string(descriptor.decode('utf-8'))
    settings = original['parameters']
    if tuple(settings['names'].split(';')) != owner.PARAMETERS:
        fail('SourceChanged', 'The model descriptor parameter order changed.')
    lower = np.asarray(settings['lower'].split(';'), dtype=np.float64)
    upper = np.asarray(settings['upper'].split(';'), dtype=np.float64)
    baseline = np.frombuffer(model.parameter_bytes, dtype='<f8')
    if type(study) is not dict:
        fail('Arguments', 'Choose a local sensitivity or one-parameter sweep.')
    kind = study.get('kind')
    parameter_id = ''
    if kind == 'local_sensitivity' and set(study) == {'kind'}:
        rows = [baseline]
        for index, value in enumerate(baseline):
            for step in STEPS:
                for sign in (1, -1):
                    row = baseline.copy()
                    row[index] += sign * abs(value) * step
                    rows.append(row)
        theta = np.stack(rows)
    elif kind == 'sweep' and set(study) == {'kind', 'parameter_id', 'values'}:
        parameter_id = study['parameter_id']
        if type(parameter_id) is not str or parameter_id not in owner.PARAMETERS:
            fail('Arguments', 'Choose a coefficient from the original Koren model descriptor.')
        values = _sweep_values(study['values'])
        theta = np.tile(baseline, (1 + values.size, 1))
        theta[1:, owner.PARAMETERS.index(parameter_id)] = values
    else:
        fail('Arguments', 'Choose local_sensitivity, or sweep with a parameter ID and values.')
    if not np.all((theta >= lower) & (theta <= upper)):
        fail('ParameterDomain', 'Every requested coefficient must remain inside its original descriptor bounds.')
    return theta, kind, parameter_id


def _derivatives(points, theta, currents):
    """Estimate both truncation and subtraction error at the frozen parameter vector."""
    baseline = currents[:, 0]
    jacobian = np.full((len(points), 5), np.nan)
    elasticity = np.full_like(jacobian, np.nan)
    differences = np.full_like(jacobian, np.nan)
    normal = np.finfo(np.float64).tiny
    eps = np.finfo(np.float64).eps
    for index, nominal in enumerate(theta[0]):
        begin = 1 + 6 * index
        plus = currents[:, begin:begin + 6:2]
        minus = currents[:, begin + 1:begin + 6:2]
        width = theta[begin:begin + 6:2, index] - theta[begin + 1:begin + 6:2, index]
        if not np.all(width > 0):
            fail('Precision', 'No distinct centered interval is available at the retained coefficient.')
        slopes = (plus - minus) / width
        richardson = (4.0 * slopes[:, 1:] - slopes[:, :-1]) / 3.0
        delta = np.abs(richardson[:, 1] - richardson[:, 0])
        positive = (baseline >= normal) & np.all((plus >= normal) & (minus >= normal), axis=1)
        # Propagate the binary64 subtraction scale through the last two stencils.
        # Equal rounded probes alone cannot establish a zero derivative.
        noise = 8 * eps * (np.abs(plus) + np.abs(minus)) / width
        roundoff = (4 * noise[:, 2] + noise[:, 1]) / 3
        slope = richardson[:, 1]
        resolved = positive & (np.abs(slope) > roundoff) & (delta <= 1e-6 * np.abs(slope) + roundoff)
        # In the original evaluator V_gk multiplies the only Kvb-dependent term.
        if index == 2:
            structural_zero = positive & (points[:, 1] == 0) & np.all(plus == minus, axis=1)
            resolved |= structural_zero
        with np.errstate(over='ignore', invalid='ignore', divide='ignore'):
            scaled = nominal * slope / baseline
        resolved &= np.isfinite(slope) & np.isfinite(scaled)
        differences[positive, index] = delta[positive]
        jacobian[resolved, index] = slope[resolved]
        elasticity[resolved, index] = scaled[resolved]
    return dict(jacobian=jacobian, elasticity=elasticity, refinement_difference=differences,
                derivative_resolved=np.isfinite(jacobian).astype(np.float64))


def evaluate(host, value, study, timeout_ms):
    if (type(timeout_ms) not in (float, int) or not math.isfinite(timeout_ms)
            or timeout_ms != int(timeout_ms) or not 1 <= timeout_ms <= 30000):
        fail('Budget', 'A parameter study requires a deadline of 1 to 30000 milliseconds.')
    deadline = time.monotonic() + timeout_ms / 1000
    workspace = os.environ.get('GXTXT_BRIDGE_WORKSPACE')
    if not workspace or not host.run_id or not host.session:
        fail('Ownership', 'Run this study through a registered Session Job.')
    points = points_array(value)
    owner = _model_module()
    held = {}

    def source(relative, maximum, digest):
        path = framework_file(relative)
        data, stamp = _held(path, maximum, digest)
        held[path] = (maximum, digest, stamp)
        return data

    model = owner.FixedKorenModel(source)
    theta, kind, parameter_id = prepare_design(study, model)
    count, variants = len(points), len(theta)
    if count * variants > 4096:
        fail('Budget', 'Nominal and perturbed model evaluations together may not exceed 4096.')
    try:
        inside = model.coverage([tuple(map(float, row)) for row in points])
    except ValueError as error:
        fail('Domain', str(error))
    profile = json.loads(source(PROFILE, 65536, PROFILE_SHA256))
    fixed = json.loads(source(FIXED_PROFILE, 65536, profile['original_actor_sha256']))
    launcher = source(LAUNCHER, 65536, profile['launcher']['sha256'])
    evaluator = source(owner.EVALUATOR, 65536, owner.SOURCES[owner.EVALUATOR])
    executable = configured_octave(host)
    limit = 67108864
    runtime_bytes, stamp = _held(executable, limit, None)
    runtime_hash = hashlib.sha256(runtime_bytes).hexdigest()
    held[executable] = (limit, runtime_hash, stamp)
    payload = struct.pack('<II', count, variants) + _bits(points) + _bits(theta)
    with tempfile.TemporaryDirectory(prefix='koren-study-', dir=workspace) as directory:
        private = Path(directory)
        script = private / Path(LAUNCHER).name
        inputs = {script: launcher, private/'triode_koren_v1.m': evaluator, private/'input.bin': payload}
        for path, data in inputs.items():
            path.write_bytes(data)
        env = dict(os.environ)
        env.pop('OCTAVE_PATH', None)
        env.pop('OCTAVE_HOME', None)
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            fail('Budget', 'Preparation exceeded the parameter study deadline.')
        try:
            subprocess.run([str(executable), '--no-init-file', '--no-site-file', '--quiet', '--no-gui',
                            str(script), directory], cwd=directory, env=env, stdin=subprocess.DEVNULL,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=remaining, check=True)
        except subprocess.TimeoutExpired:
            fail('Budget', 'The parameter study exceeded its Octave deadline.')
        except subprocess.CalledProcessError:
            fail('Octave', 'The original Octave evaluator could not complete the parameter study.')
        except OSError as error:
            fail('RuntimeUnavailable', str(error))
        raw = read_regular(private/'output.bin', 8 * count * variants)
        if len(raw) != 8 * count * variants or any(path.read_bytes() != data for path, data in inputs.items()):
            fail('Protocol', 'The parameter study inputs or result dimensions changed.')
    for path, (maximum, digest, previous) in held.items():
        if _held(path, maximum, digest)[1] != previous:
            fail('SourceChanged', 'An authenticated parameter study dependency changed.')
    currents = np.frombuffer(raw, dtype='<f8').reshape((count, variants), order='F')
    if np.any(~np.isfinite(currents)) or np.any(currents < 0):
        fail('Protocol', 'The original evaluator returned invalid plate currents.')
    arrays = dict(points_xy=points, theta=theta, currents_mA=currents,
                  inside_training_hull=np.asarray(inside, dtype=np.float64).reshape(-1, 1),
                  current_resolved=(currents >= np.finfo(np.float64).tiny).astype(np.float64))
    if kind == 'local_sensitivity':
        arrays.update(_derivatives(points, theta, currents))
    digests = {key: hashlib.sha256(_bits(array)).hexdigest() for key, array in arrays.items()}
    wire = {key: NumericArray(array.ravel(order='F'), list(array.shape)) for key, array in arrays.items()}
    if time.monotonic() > deadline:
        fail('Budget', 'The parameter study exceeded its deadline during result verification.')
    return dict(schema='gxtxt.koren-static.parameter-study.v1', coordinate_ids=['vak', 'vgk'],
                coordinate_units=['V', 'V'], response_unit='mA', arrays=wire,
                metadata=dict(kind=kind, parameter_ids=list(owner.PARAMETERS), parameter_id=parameter_id,
                              fixed_electrodes=True, baseline_column=0, derivative_unit='mA per normalized model coefficient',
                              elasticity_unit='1', relative_steps=list(STEPS) if kind == 'local_sensitivity' else []),
                receipt=dict(actor_profile_sha256=PROFILE_SHA256, evaluator_sha256=owner.SOURCES[owner.EVALUATOR],
                             octave_sha256=runtime_hash, descriptor_sha256=owner.SOURCES[owner.DESCRIPTOR],
                             frozen_parameter_sha256=hashlib.sha256(model.parameter_bytes).hexdigest(),
                             training_hull_sha256=model.hull_sha256, input_sha256=hashlib.sha256(payload).hexdigest(),
                             output_sha256=hashlib.sha256(raw).hexdigest(), array_sha256=digests, point_count=count,
                             design_count=variants, model_evaluations=count * variants, executed_original_static_model=True,
                             fit_performed=False, interpolation_performed=False))
