"""Fit and evaluate finite real harmonic partial sums through registered GX-TXT owners."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
import hashlib
import json
import math

import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare


def call(api, operation, *args):
    return gxtxt_api_call(api, operation, list(args))


def numeric(operation, *args):
    return call('NUMERIC_API_v1', operation, *args)


def units(operation, *args):
    return call('UNIT_REGISTRY_API_v1', operation, *args)


def source(operation, *args):
    return call('CURVE_SOURCE_API_v1', operation, *args)


def digest(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(',', ':'), allow_nan=False).encode()).hexdigest()


def exact_input(request):
    descriptor = {k: request[k] for k in ('dataset_id', 'x_variable_id', 'y_variable_id')}
    if descriptor['x_variable_id'] == descriptor['y_variable_id']:
        raise ValueError('Choose separate time and response variables.')
    token = source('open', descriptor)
    try:
        desc = source('describe', token)
        n = desc['row_count']
        if not 3 <= n <= 4096:
            raise ValueError('This Study supports 3–4096 source observations. The entire selected pair must fit.')
        pages = []
        for start in range(0, n, 512):
            count = min(512, n-start)
            page = source('page', token, start, count)
            values = np.asarray(page['rows'], dtype=float)
            if (page['source_id'] != desc['source_id'] or page['source_rows'] != list(range(start,start+count))
                    or values.shape != (count, 2) or not np.isfinite(values).all()):
                raise ValueError('All source observations must be paired, finite and traceable to their original Dataset rows.')
            pages.append(values)
        identity = source('dataset_identity', descriptor['dataset_id'])
        if desc['source_identities'] != [identity]:
            raise ValueError('The source changed while reading observations.')
        variables = {r['variable_id']:r for r in desc['variables']}
        for key in ('x_variable_id','y_variable_id'):
            variable = variables[descriptor[key]]
            if any(variable.get(k) for k in ('to_canonical','from_canonical')):
                symbol = variable['unit']
                registered = units('definition',symbol)
                # A new Dataset with the same symbol cannot represent a different
                # per-variable calibration without carrying the conversion too.
                if any(variable.get(k,'') != registered.get(k,'') for k in ('canonical_unit','to_canonical','from_canonical')):
                    raise ValueError(f"{descriptor[key]} has a custom unit conversion. Use explicitly calibrated coordinates before this Study.")
        xu, yu = (variables[descriptor[k]]['unit'] for k in ('x_variable_id','y_variable_id'))
        time_variable = variables[descriptor['x_variable_id']]
        time_axis = {key: time_variable[key] for key in
                     ('semantic_role', 'value_kind', 'time_reference', 'time_origin') if time_variable.get(key)}
        return np.vstack(pages), dict(descriptor, identity=identity, source_id=desc['source_id'],
                                      x_unit=xu, y_unit=yu, time_axis=time_axis)
    finally:
        source('close', token)


def evaluation(model, abscissa):
    q = np.asarray(abscissa, dtype=float).reshape(-1,1)
    result = numeric('curve_model_evaluate',model,q)
    x = np.asarray(result['x']).reshape(-1)
    y = np.asarray(result['y']).reshape(-1)
    if not np.array_equal(q[:,0],x) or y.shape != x.shape or not np.isfinite(y).all():
        raise ValueError('Numeric could not evaluate the complete finite Fourier model at the requested coordinates.')
    return y


def fit_study(request):
    observations, origin = exact_input(request)
    x,y = observations.T
    order, retained = request['fit_order'], request['retained_order']
    if type(order) is not int or not 1 <= order <= 32 or type(retained) is not int or not 0 <= retained <= order:
        raise ValueError('Choose fitted order 1–32 and retained order between zero and the fitted order.')
    orders = request.get('retained_orders', [retained])
    if (not isinstance(orders, list) or not orders or len(orders)>order+1 or
            any(type(n) is not int or not 0 <= n <= order for n in orders) or
            len(set(orders)) != len(orders) or orders[0] != retained):
        raise ValueError('Choose distinct retained orders between zero and the fitted order.')
    if len(x) < 2*order+1:
        raise ValueError(f'Order {order} requires at least {2*order+1} independent observations.')
    period = float(request['period'])
    xu, yu = origin['x_unit'], origin['y_unit']
    if not xu or not units('compatible',xu,'s') or not math.isfinite(period) or period <= 0:
        raise ValueError('The time variable requires a registered time unit and the period must be finite and positive.')
    definition = units('definition',yu)
    if not yu or definition['conversion_kind']=='opaque':
        raise ValueError('The response requires a registered linear unit or the explicit dimensionless unit 1.')
    target = definition['canonical_unit'] or yu
    units('homogeneous_coordinate_plan',yu,target)
    origin_time = float(x.min())
    with np.errstate(over='ignore',invalid='ignore',under='ignore'):
        cycles = (x-origin_time)/period
    if not np.isfinite(cycles).all() or np.unique(cycles).size != np.unique(x).size:
        raise ValueError('The period and source coordinates do not preserve distinct finite phases at this precision.')
    period_seconds = float(np.asarray(units('convert_values',period,xu,'s')).item())
    if not math.isfinite(period_seconds) or period_seconds<=0 or not math.isfinite(order/period_seconds):
        raise ValueError('The period or harmonic frequencies are outside the finite physical range.')
    fitted = numeric('curve_model_fit','fourier',x.reshape(-1,1),y.reshape(-1,1),dict(order=order,period=period))
    coef = np.asarray(fitted['coefficients']).reshape(-1)
    if (coef.size!=2*order+1 or not np.isfinite(coef).all() or fitted['basis']!='explicit_period'
            or float(np.asarray(fitted['origin']).item())!=origin_time or float(np.asarray(fitted['period']).item())!=period):
        raise ValueError('The fitted basis differs from the requested order, phase origin or declared period.')
    model={k:fitted[k] for k in ('model','origin','period','order','coefficients','fundamental_angular_frequency')}
    model['parametric']=False
    omega = float(np.asarray(model['fundamental_angular_frequency']).item())
    if not math.isfinite(omega) or omega <= 0:
        raise ValueError('The fitted angular frequency cannot be represented in the source time unit.')
    def truncated(n):
        if n == order:
            return model
        limited = coef.copy()
        limited[2*n+1:] = 0
        return numeric('curve_model_parameter_state', model, limited.reshape(-1,1))['model']

    full_values = evaluation(model, x)
    full_error = y - full_values
    if not np.isfinite(full_error).all():
        raise ValueError('An observed-minus-fitted difference is outside the finite numerical range.')
    partial = truncated(retained)
    partial_values = full_values if retained == order else evaluation(partial, x)
    partial_error = y - partial_values
    if not np.isfinite(partial_error).all():
        raise ValueError('An observed-minus-reconstructed difference is outside the finite numerical range.')
    source_sha=hashlib.sha256(np.ascontiguousarray(observations,dtype='<f8').tobytes()).hexdigest()
    provenance=dict(study='finite_sample_fourier_v1',source=origin,observations_sha256_le_binary64=source_sha,
                    rows=len(x),period=float(np.asarray(model['period']).item()),
                    origin_time=float(np.asarray(model['origin']).item()),time_unit=xu,response_unit=yu,
                    fundamental_angular_frequency=omega,observation_bounds=[origin_time,float(x.max())],
                    period_seconds=period_seconds,fit_order=order,retained_order=retained,
                    coefficients=coef.tolist(),coefficient_order='DC, cos1, sin1, ..., cosN, sinN',
                    basis='2*pi*k*(t-origin_time)/period',solver=fitted['solver'],window='none',
                    sample_grid='all original observed times, in original Dataset order',fit_owner='NUMERIC_API_v1/curve_model_fit',
                    evaluation_owner='NUMERIC_API_v1/curve_model_evaluate',truncation_owner='NUMERIC_API_v1/curve_model_parameter_state',
                    full_max_abs_residual=float(max(abs(full_error))),partial_max_abs_residual=float(max(abs(partial_error))),
                    sample_preview=[[i,float(x[i]),float(y[i]),float(full_values[i]),float(partial_values[i]),float(partial_error[i])]
                                    for i in range(min(8,len(x)))])
    # Sample the existing model over the observed span or one complete period, whichever is longer.
    end_cycle=max(1.0,float(cycles.max()))
    count = 0 if end_cycle > 4095/(16*order) else max(129,1+math.ceil(16*order*end_cycle))
    reason=''
    grid=None
    axis = origin['time_axis']
    kind = axis.get('value_kind', 'number')
    # Publication v2 writes binary64 coordinates as numbers. Native Plot also
    # admits elapsed-time values and numbers on the same elapsed-time axis.
    if kind != 'number' and not (kind == 'elapsed_time' and axis.get('semantic_role') == 'elapsed_time'):
        reason = f"The source coordinate kind '{kind}' cannot share a native axis with a numerical reconstruction."
    elif count:
        t=np.linspace(origin_time,origin_time+end_cycle*period,count)
        if not np.isfinite(t).all() or not np.all(np.diff(t)>0):
            reason='Distinct display times over the requested span cannot be represented.'
        else:
            full_grid=evaluation(model,t)
            grid = dict(time=t, fitted=full_grid,
                        partial=evaluation(partial,t) if retained<order else full_grid)
    else:
        reason='The observed span exceeds the 4096-point display budget at 16 samples per highest fitted harmonic.'
    if len(orders) > 1:
        sweep = []
        for n in orders:
            if n == retained:
                column = 'partial'
                error = provenance['partial_max_abs_residual']
            elif n == order:
                column = 'fitted'
                error = provenance['full_max_abs_residual']
            else:
                column = f'partial_{n}'
                limited = truncated(n)
                residual = y - evaluation(limited, x)
                if not np.isfinite(residual).all():
                    raise ValueError(f'The observed residual at order {n} is outside the finite numerical range.')
                error = float(np.max(np.abs(residual)))
                if grid is not None:
                    grid[column] = evaluation(limited, t)
            sweep.append(dict(order=n, variable_id=column, max_abs_residual=error))
        provenance.update(retained_orders=orders, order_sweep=sweep)
    provenance['display_policy']='Uniform display grid over at least one declared period; minimum 16 intervals per fitted harmonic.'
    provenance['display_points']=count if grid is not None else 0
    provenance['display_bounds'] = [float(t[0]), float(t[-1])] if grid is not None else None
    return provenance, grid, reason


def notes(p,reason):
    source_info=p['source']
    unit=p['response_unit']
    lines=[f"Source {source_info['dataset_id']}: {source_info['x_variable_id']} ({p['time_unit']}), {source_info['y_variable_id']} ({unit}); {p['rows']} observations.",
           f"Source SHA-256: {source_info['identity']['sha256']}",
           f"Period {p['period']:.12g} {p['time_unit']}; origin {p['origin_time']:.12g} {p['time_unit']}; fundamental {1/p['period_seconds']:.12g} Hz.",
           f"Fitted order {p['fit_order']}; retained order {p['retained_order']}. Solver: {p['solver']}. Window: none.",
           f"DC (a₀/2) = {p['coefficients'][0]:.15g} {unit}. Phase convention: A cos(kθ − φ), θ = 2π(t − origin)/period.",
           f"k     Hz     cosine ({unit})     sine ({unit})     amplitude ({unit})     phase (rad)"]
    for k in range(1,p['fit_order']+1):
        a,b=p['coefficients'][2*k-1:2*k+1]
        amplitude=math.hypot(a,b)
        if not math.isfinite(amplitude): raise ValueError('A harmonic amplitude is outside the finite numerical range.')
        phase=f'{math.atan2(b,a):.12g}' if amplitude else 'undefined'
        lines.append(f"{k}    {k/p['period_seconds']:.12g}    {a:.12g}    {b:.12g}    {amplitude:.12g}    {phase}")
    lines.extend([f"Maximum absolute observed residual: fitted {p['full_max_abs_residual']:.12g} {unit}; partial {p['partial_max_abs_residual']:.12g} {unit}.",
          'The partial sum keeps the fitted DC and the first retained harmonics. Small fitted amplitudes can have numerically unstable phases.',
          'Coefficients describe these finite observations at the declared period. The residual measures sample agreement; convergence of an underlying continuous Fourier series has not been established.'])
    lines.append(f"Observed rows (showing {len(p['sample_preview'])} of {p['rows']}, zero-based). Time in {p['time_unit']}; values in {unit}.")
    lines.append('Row     time     observed     fitted     partial     observed − partial')
    for row in p['sample_preview']:
        lines.append('    '.join(format(v,'.10g') for v in row))
    lo, hi = p['observation_bounds']
    lines.append(f"Observed time range: {lo!r} to {hi!r} {p['time_unit']}.")
    lines.append(f"Fitted angular frequency: {p['fundamental_angular_frequency']!r} rad per {p['time_unit']}.")
    if p['display_bounds'] is not None:
        start, stop = p['display_bounds']
        lines.append(f"Reconstruction time range: {start!r} to {stop!r} {p['time_unit']}.")
    if 'order_sweep' in p:
        lines.append(f"Order sweep at the original observations. Maximum absolute residual ({unit}):")
        lines.extend(f"S_{row['order']}    {row['max_abs_residual']:.12g}" for row in p['order_sweep'])
    if reason: lines.append('Graph unavailable. '+reason)
    return '\n'.join(lines)


def publish(request,p,grid):
    def writer_call(op,*args):
        return call('DATASET_PUBLICATION_API_v2',op,*args)
    def plot(op,*args):
        return call('PLOT_DATASET_API_v4',op,*args)
    dataset=request['output_id']
    src=p['source']
    handle=writer_call('begin',dict(dataset_id=dataset,contract='table.generic',storage='hdf5',capabilities_required=['complete_variable'],
            source='Fourier partial-sum Study',source_dataset_ids=[src['dataset_id']],source_variable_ids=[src['x_variable_id'],src['y_variable_id']],provenance=json.dumps(p,allow_nan=False)))
    try:
        writer_call('declare_dimension',handle,'sample',len(grid['time']),{})
        for name,values in grid.items():
            unit = p['time_unit'] if name == 'time' else p['response_unit']
            opts = dict(dimension_ids='sample', dtype='float64', unit=unit, semantic_role='generic')
            if name == 'time':
                opts.update(coordinate_role='coordinate', axis_kind='explicit')
                axis = src['time_axis']
                opts.update({key: axis[key] for key in ('semantic_role', 'time_reference', 'time_origin') if key in axis})
            else:
                opts.update(coordinate_role='data', coordinate_variable_ids='time')
            writer_call('declare_variable',handle,name,opts)
            writer_call('write_variable',handle,name,values)
        if source('dataset_identity',src['dataset_id'])!=src['identity']:
            raise ValueError('The source changed before publication. Review the current Dataset.')
        receipt=writer_call('finalize',handle)
    except Exception:
        writer_call('abort',handle)
        raise
    if receipt['dataset_id']!=dataset:
        return dict(status='dataset_receipt_failed',dataset_ids=[dataset],message='Inspect the committed Dataset receipt before retrying.')
    graph=None
    try:
        if source('dataset_identity',src['dataset_id'])!=src['identity']:
            raise ValueError('The source changed after Dataset publication. The original sample series cannot be attached safely.')
        spec=plot('new_spec','plot.dataset.xy',request['title'])
        panel=spec['panels'][0]
        panel['axes']=dict(x=dict(label=f"Time ({p['time_unit']})",display_unit=p['time_unit']),
                           y_left=dict(label=f"{src['y_variable_id']} ({p['response_unit']})",display_unit=p['response_unit']))
        # Distinct points and lines distinguish actual observations from the sampled model.
        panel['series']=[dict(id='observations',dataset_id=src['dataset_id'],x_variable_id=src['x_variable_id'],y_variable_id=src['y_variable_id'],axis='left',kind='scatter',label='Observations')]
        models = []
        orders = p.get('retained_orders', [p['retained_order']])
        if p['fit_order'] not in orders:
            models.append(('fitted', p['fit_order']))
        models.extend((row['variable_id'],row['order']) for row in
                      p.get('order_sweep', [dict(variable_id='partial',order=p['retained_order'])]))
        colors = ('#aa4e12','#008060','#7250a0','#4c7183','#9a4467')
        for name,n in models:
            if name == 'fitted':
                label, color, style = 'Fitted', '#165785', 'solid'
            else:
                index = orders.index(n)
                label, color, style = 'Partial', colors[index % len(colors)], ('dashed','dotted','solid')[index % 3]
            panel['series'].append(dict(id=name,dataset_id=dataset,x_variable_id='time',y_variable_id=name,axis='left',kind='line',label=f'{label} (order {n})',
                                        style=dict(color=color,line_style=style)))
        if not plot('validate_spec',spec):raise ValueError('Native Plot v4 refused the Fourier presentation.')
        graph=plot('create_plot',spec,'variant')
        plot('render',graph)
        return dict(status='rendered',dataset_ids=[dataset],graph=graph)
    except Exception as exc:
        result=dict(status='graph_failed',dataset_ids=[dataset],message=str(exc))
        if graph is not None or hasattr(exc,'created_plot'):result['graph']=graph if graph is not None else exc.created_plot
        return result


gxtxt_parameter_declare('study_request','string',required=True)
request=json.loads(base64.b64decode(gxtxt_context()['parameters']['study_request'],validate=True))
p,grid,reason=fit_study(request)
revision=digest(p)
if request['action']=='review':
    report=dict(summary=notes(p,reason),characterization=p,publishable=not reason,source_revision=revision)
elif request['action']=='publish' and request['source_revision']==revision and not reason:
    p['review_sha256']=revision
    report=publish(request,p,grid)
else:
    raise ValueError(reason or 'Review the current samples, period and harmonic orders before publishing.')
report.update(action=request['action'],request_id=request['request_id'],dataset=request['dataset_id'])
print('GXTXT_FOURIER_STUDY '+base64.b64encode(json.dumps(report,allow_nan=False,separators=(',',':')).encode()).decode(),flush=True)
