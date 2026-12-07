"""Review and publish a unilateral Laplace transform through the public Numeric owner."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
import hashlib
import json
import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare


def api(owner, operation, *args):
    return gxtxt_api_call(owner, operation, list(args))


def digest(data):
    raw = json.dumps(data, sort_keys=True, separators=(',', ':'), allow_nan=False).encode()
    return hashlib.sha256(raw).hexdigest()


def evaluate(request):
    model = dict(kind=request['waveform'], amplitude=request['amplitude'], signal_unit=request['signal_unit'])
    for parameter in ('damping_per_s', 'angular_frequency_rad_per_s'):
        if parameter in request:
            model[parameter] = request[parameter]
    omega = np.asarray(request['omega'], dtype=float).reshape(-1)
    if not 1 <= len(omega) <= 1024:
        raise ValueError('Enter 1–1024 imaginary coordinates in radians per second.')
    sigma = np.full(omega.size, request['sigma'], dtype=float)
    result = api('NUMERIC_API_v1', 'laplace_causal_pair', model, sigma, omega)
    if result['schema'] != 'gxtxt.numeric.laplace_causal_pair.v1' or result['transform'] != 'unilateral':
        raise ValueError('The numerical service returned a different transform contract.')
    columns = {key: np.asarray(result[key]).reshape(-1) for key in ('s_real', 's_imag', 'real', 'imag')}
    if not np.array_equal(columns['s_real'], sigma) or not np.array_equal(columns['s_imag'], omega):
        raise ValueError('The numerical result changed the requested complex coordinates.')
    if any(v.size != len(omega) or not np.isfinite(v).all() for v in columns.values()):
        raise ValueError('The transform result is incomplete or contains nonfinite values.')
    # Bind the transposed scientific values and the reported underflow qualifications
    # to this review before a publication can be submitted.
    records = np.column_stack(tuple(columns.values())).astype('<f8', copy=False)
    meta = dict(study='unilateral_laplace_v1', owner='NUMERIC_API_v1/laplace_causal_pair',
                model=model, sigma=float(sigma[0]), omega=omega.tolist(), transform_unit=result['result_unit'],
                formula=result['formula'], integration_domain=result['integration_domain'], region=result['region'],
                method=result['method'], tolerance_policy=result['tolerance_policy'],
                columns=list(columns), scientific_sha256=hashlib.sha256(records.tobytes(order='C')).hexdigest())
    if result['region'] == 'strict_right_half_plane':
        meta['roc_lower_real_per_s'] = float(result['roc_lower_real_per_s'])
    for key in ('real_underflow', 'imag_underflow'):
        flags = np.asarray(result[key], dtype=bool).reshape(-1)
        if flags.size != len(omega):
            raise ValueError('Incomplete numerical underflow qualifications.')
        meta[key + '_indices'] = np.flatnonzero(flags).tolist()
    return meta, columns


def notes(meta, columns):
    model = meta['model']
    expressions = {'step': 'A', 'exponential': 'A exp(−at)',
                   'sine': 'A exp(−at) sin(wt)', 'cosine': 'A exp(−at) cos(wt)'}
    lines = [
        'F(s) = ∫₀∞ f(t) exp(−st) dt, with s = σ + iω.',
        f"f(t) = {expressions[model['kind']]} for t ≥ 0 and zero for t < 0.",
        f"A = {model['amplitude']:.15g} {model['signal_unit']}. Time is in seconds.",
    ]
    if 'damping_per_s' in model:
        lines.append(f"a = {model['damping_per_s']:.15g} per second.")
    if 'angular_frequency_rad_per_s' in model:
        lines.append(f"w = {model['angular_frequency_rad_per_s']:.15g} rad/s.")
    if meta['region'] == 'entire_plane':
        lines.append('F(s) = 0. The zero waveform converges over the entire complex plane.')
    else:
        lines.append(f"F(s) = {meta['formula']}. Convergence requires Re(s) > {meta['roc_lower_real_per_s']:.15g} per second.")
    lines += [f"Analytical pair evaluated in binary64 at σ = {meta['sigma']:.15g} per second.",
              f"ω (rad/s)     Re F ({meta['transform_unit']})     Im F ({meta['transform_unit']})"]
    for i in range(min(12, len(columns['s_imag']))):
        lines.append('     '.join(format(columns[key][i], '.12g') for key in ('s_imag','real','imag')))
    if len(columns['s_imag']) > 12:
        lines.append(f"Showing 12 of {len(columns['s_imag'])} points. Publication retains all points.")
    for part in ('real','imag'):
        count = len(meta[part+'_underflow_indices'])
        if count:
            lines.append(f"{count} {part} component(s) rounded to zero by binary64 underflow. Their row indices are retained.")
    lines.append(meta['tolerance_policy'])
    return '\n'.join(lines)


def publish(request, meta, columns):
    dataset = request['output_id']
    pub = 'DATASET_PUBLICATION_API_v2'
    plot = 'PLOT_DATASET_API_v4'
    writer = api(pub, 'begin', dict(dataset_id=dataset, contract='table.generic', storage='hdf5',
                 capabilities_required=['complete_variable'], source='Unilateral Laplace transform',
                 provenance=json.dumps(meta, allow_nan=False)))
    try:
        api(pub, 'declare_dimension', writer, 'point', len(columns['s_imag']), {})
        for key, values in columns.items():
            axis = key == 's_imag'
            spec = dict(dimension_ids='point', dtype='float64', coordinate_role='coordinate' if axis else 'data',
                        unit=('1/s' if key in ('s_real','s_imag') else meta['transform_unit']),semantic_role='generic')
            if axis:
                spec['axis_kind'] = 'explicit'
            else:
                spec['coordinate_variable_ids'] = 's_imag'
            api(pub, 'declare_variable', writer, key, spec)
            api(pub, 'write_variable', writer, key, values)
        receipt = api(pub, 'finalize', writer)
    except Exception:
        api(pub, 'abort', writer)
        raise
    if receipt['dataset_id'] != dataset:
        return dict(status='dataset_receipt_failed', dataset_ids=[dataset], message='Inspect the committed Dataset receipt before retrying.')
    graph = None
    try:
        spec = api(plot, 'new_spec', 'plot.dataset.xy', request['title'])
        panel = spec['panels'][0]
        panel['axes'] = dict(x=dict(label='Im(s) (rad/s)'), y_left=dict(label=f"Transform ({meta['transform_unit']})"))
        difference = np.diff(columns['s_imag'])
        connected = difference.size and (np.all(difference>0) or np.all(difference<0))
        panel['series'] = [
            dict(id=key, dataset_id=dataset, x_variable_id='s_imag', y_variable_id=key, axis='left',
                 kind='line' if connected else 'scatter',label=label,style=style)
            for key,label,style in [('real','Real part',dict(color='#246a9f',line_style='solid')),
                                    ('imag','Imaginary part',dict(color='#b05d16',line_style='dashed'))]
        ]
        if not api(plot, 'validate_spec', spec):
            raise ValueError('Native Plot v4 refused the transform presentation.')
        graph = api(plot, 'create_plot', spec, 'variant')
        api(plot, 'render', graph)
        return dict(status='rendered',dataset_ids=[dataset],graph=graph)
    except Exception as error:
        result = dict(status='graph_failed', dataset_ids=[dataset], message=str(error))
        if graph is not None or hasattr(error, 'created_plot'):
            result['graph'] = graph if graph is not None else error.created_plot
        return result


gxtxt_parameter_declare('study_request','string',required=True)
request = json.loads(base64.b64decode(gxtxt_context()['parameters']['study_request'], validate=True))
meta, columns = evaluate(request)
revision = digest(meta)
if request['action'] == 'review':
    result = dict(summary=notes(meta, columns), characterization=meta, source_revision=revision)
elif request['action'] == 'publish' and request['source_revision'] == revision:
    meta['review_sha256'] = revision
    result = publish(request, meta, columns)
else:
    raise ValueError('Review the current signal and transform coordinates before publication.')
result.update(action=request['action'],request_id=request['request_id'],dataset='')
encoded = base64.b64encode(json.dumps(result,allow_nan=False,separators=(',',':')).encode())
print('GXTXT_LAPLACE_STUDY '+encoded.decode(),flush=True)
