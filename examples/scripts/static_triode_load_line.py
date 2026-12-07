# SPDX-License-Identifier: GPL-3.0-or-later
"""Registered Python Script for a 6BX7-GT load line and numerical small-signal parameters.

Select an existing static Function and an unused output prefix in the Script parameters.
The two new Datasets and the native Graph stay in the Session. Publishes use create-only IDs.
"""
import json
from hashlib import sha256
from pathlib import Path

import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare

model_api = 'MATHEMATICAL_MODEL_PROVIDER_API_v1'
publish_api = 'DATASET_PUBLICATION_API_v2'
plots = 'PLOT_DATASET_API_v4'


def call(api, method, *args):
    return gxtxt_api_call(api, method, list(args))


def publish(dataset, function, origin, columns):
    writer = call(publish_api, 'begin', dict(dataset_id=dataset, contract='table.generic',
                  storage='hdf5', capabilities_required=['complete_variable'], source_dataset_ids=[function],
                  source='Fixed-bias static triode circuit', provenance=json.dumps(origin, allow_nan=False)))
    try:
        call(publish_api, 'declare_dimension', writer, 'sample', len(columns[0][2]), {})
        for index, (key, unit, values) in enumerate(columns):
            attributes = dict(dimension_ids='sample', dtype='float64', unit=unit)
            if index == 0:
                attributes.update(coordinate_role='coordinate', axis_kind='explicit')
            else:
                attributes.update(coordinate_role='data', coordinate_variable_ids=columns[0][0])
            call(publish_api, 'declare_variable', writer, key, attributes)
            call(publish_api, 'write_variable', writer, key, np.asarray(values, dtype=np.float64))
        return call(publish_api, 'finalize', writer)['dataset_id']
    except BaseException:
        call(publish_api, 'abort', writer)
        raise


def solve(function, prefix, supply, resistance, grid_bias, voltage_range):
    admitted = call(model_api, 'read_dataset_function', function)
    proof = admitted['receipt']
    carrier = sha256(admitted['function_uint8'].tobytes(order='F')).hexdigest()
    if (proof['provider_id'] != 'function.koren_static_6bx7_v1' or not proof['static_triode_sampling_available']
            or proof['coordinate_units'] != ['V', 'V'] or proof['response_unit'] != 'mA'):
        raise ValueError('Expected a static 6BX7-GT Function with electrode voltages in V and current in mA')
    if not (np.isfinite([supply, resistance, grid_bias, *voltage_range]).all()
            and resistance > 0 and 0 <= voltage_range[0] < voltage_range[1] <= supply):
        raise ValueError('Invalid supply, resistance, grid bias or plate voltage bracket')
    history = []

    def sample(plate, grid):
        points = np.column_stack(np.broadcast_arrays(plate, grid)).astype(np.float64)
        result = call(model_api, 'sample_static_triode_dataset', function,
                      dict(coordinate_ids=['vak', 'vgk'], coordinate_units=['V', 'V'], points_xy=points))
        source, actor, samples = result['dataset'], result['receipt'], result['samples']
        if (source['carrier_sha256'] != carrier or source['definition_sha256'] != proof['source_definition_sha256']
                or source['dataset_revision'] != proof['dataset_revision']
                or not actor['executed_original_static_model'] or not actor['registered_execution_performed']
                or actor['fit_performed'] or actor['interpolation_performed']):
            raise ValueError('Function identity or execution changed')
        if not np.array_equal(samples['points_xy'], points) or not np.all(samples['inside_training_hull'] == 1):
            raise ValueError('Sampling requires the original coordinate order and points inside the training hull')
        current = np.asarray(samples['values'])
        if current.shape != (len(plate), 1) or not np.isfinite(current).all():
            raise ValueError('Unexpected current values or shape')
        history.append(dict(points=len(plate), input_sha256=actor['input_sha256'],
                            output_sha256=actor['output_sha256'], model_sha256=actor['evaluator_sha256']))
        return current[:, 0]

    def load_mA(plate):
        return 1000 * (supply - plate) / resistance

    curve = np.linspace(*voltage_range, 101)
    characteristic = sample(curve, grid_bias)
    plate, current = curve, characteristic
    for iteration in range(3):
        balance = current - load_mA(plate)
        exact = np.flatnonzero(balance == 0)
        crossings = np.flatnonzero(np.signbit(balance[:-1]) != np.signbit(balance[1:]))
        if len(exact) == 1:
            index = exact[0]
            if any(i not in (index - 1, index) for i in crossings):
                raise ValueError('More than one sampled root or sign change')
            lower = upper = vq = float(plate[index])
            break
        if len(exact) or len(crossings) != 1:
            raise ValueError('The sampled bracket must contain exactly one observed sign change')
        i = crossings[0]
        lower, upper = map(float, plate[i:i+2])
        vq = lower - balance[i] * (upper - lower) / (balance[i+1] - balance[i])
        if iteration < 2:
            plate = np.linspace(lower, upper, 33)
            current = sample(plate, grid_bias)

    steps = np.array([0.1, 0.05, 0.025, 0.0125])
    offsets = np.zeros_like(steps)
    plate_shifts = np.concatenate(([0.], offsets, offsets, steps, -steps))
    grid_shifts = np.concatenate(([0.], steps, -steps, offsets, offsets))
    local = sample(vq + plate_shifts, grid_bias + grid_shifts)
    iq = float(local[0])
    residual = iq - load_mA(vq)
    if abs(residual) > 1e-8:
        raise ValueError('The evaluated circuit residual exceeds 1e-8 mA')
    gplus, gminus, pplus, pminus = np.split(local[1:], 4)
    central = np.column_stack((gplus-gminus, pplus-pminus)) / (2*steps[:, None])
    richardson = (4*central[1:]-central[:-1])/3
    gm, gp = richardson[-1]
    if gp <= 0 or not np.allclose(richardson[-2], richardson[-1], rtol=1e-8, atol=0):
        raise ValueError('Local differential estimates did not converge to a positive plate conductance')
    origin = dict(function_dataset=function, carrier_sha256=carrier,
                  definition_sha256=proof['source_definition_sha256'], dataset_revision=proof['dataset_revision'],
                  training_hull_sha256=proof['training_hull_sha256'], supply_V=supply, resistance_ohm=resistance,
                  grid_bias_V=grid_bias, plate_interval_V=list(voltage_range), final_bracket_V=[lower, upper],
                  branch='One observed crossing on sampled interval; global uniqueness untested',
                  derivative_method='Centered voltage differences with Richardson extrapolation',
                  derivative_steps_V=steps.tolist(), actor_samples=history)
    q_values = [('plate_voltage', 'V', [vq]), ('plate_current', 'mA', [iq]),
                ('balance_residual', 'mA', [residual]), ('transconductance', 'mA/V', [gm]),
                ('plate_resistance', 'Ohm', [1000/gp]), ('effective_mu', '1', [gm/gp])]
    curve_id = publish(prefix+'_curve', function, origin,
                       [('plate_voltage', 'V', curve), ('plate_current', 'mA', characteristic),
                        ('load_current', 'mA', load_mA(curve))])
    q_id = publish(prefix+'_q', function, origin, q_values)
    spec = call(plots, 'new_spec', 'plot.dataset.xy', '6BX7-GT load line and operating point')
    spec['native_presentation'] = dict(schema='GXTXT_NATIVE_GRAPH_PRESENTATION_v1',
                                       legend=dict(placement='inside', inside_preset='northwest'))
    panel = spec['panels'][0]
    panel['axes'] = dict(x=dict(label='Plate voltage (V)', display_unit='V'),
                         y_left=dict(label='Current (mA)', display_unit='mA'))
    panel['series'] = [
        dict(id=key, dataset_id=dataset, x_variable_id='plate_voltage', y_variable_id=var,
             axis='left', kind=kind, label=label, **style)
        for key, dataset, var, kind, label, style in [
            ('plate', curve_id, 'plate_current', 'line', f'Plate at grid {grid_bias:g} V', {}),
            ('load', curve_id, 'load_current', 'line', f'{supply:g} V / {resistance/1000:g} kΩ load', {}),
            ('q', q_id, 'plate_current', 'scatter', 'Operating point', dict(style=dict(marker='circle', marker_size=8)))]]
    if not call(plots, 'validate_spec', spec):
        raise ValueError('Invalid load-line PlotSpec')
    graph = call(plots, 'create_plot', spec, 'variant')
    call(plots, 'render', graph)
    artifact = Path(call(plots, 'artifacts', graph)['graph_artifact'])
    return dict(source=function, curve=curve_id, q=q_id, graph=graph, png=str(artifact),
                png_sha256=sha256(artifact.read_bytes()).hexdigest(), fingerprint=call(plots, 'source_fingerprint', graph),
                values={key: float(value[0]) for key, unit, value in q_values})


gxtxt_parameter_declare('function_dataset', 'string', default='e01_koren_static_function',
                        description='Stored 6BX7-GT static Function Dataset ID')
gxtxt_parameter_declare('output_prefix', 'string', default='e01_load_line',
                        description='Unused prefix for the curve and operating-point Datasets')
parameters = gxtxt_context()['parameters']
result = solve(parameters['function_dataset'], parameters['output_prefix'], 250., 5000., -10., (90., 190.))
q = result['values']
print(f"Operating point: {q['plate_voltage']:.6f} V, {q['plate_current']:.6f} mA")
print(f"Numerical small-signal parameters: gm {q['transconductance']:.6f} mA/V, "
      f"rp {q['plate_resistance']:.4f} Ohm, effective mu {q['effective_mu']:.6f}")
print('E01_LOAD_LINE '+json.dumps(result, allow_nan=False), flush=True)
