"""Publish a sampled physical Function through the canonical Dataset and Graph owners."""
# SPDX-License-Identifier: GPL-3.0-or-later
from contextlib import ExitStack
from hashlib import sha256
import json
import os
from pathlib import Path

import numpy as np


def _axis(value, name):
    axis = np.asarray(value)
    if axis.dtype != np.float64 or axis.ndim not in (1, 2) or (axis.ndim == 2 and 1 not in axis.shape):
        raise ValueError(f'The {name} axis requires a binary64 vector.')
    axis = axis.ravel(order='F')
    if not 2 <= axis.size <= 32768 or not np.isfinite(axis).all() or not np.all(axis[1:] > axis[:-1]):
        raise ValueError(f'The {name} axis requires at least two finite, strictly increasing coordinates.')
    return axis


def surface_plot_spec(schema, dataset, title, units, style='surface', labels=('x','y','z'), contour_levels=None):
    if style not in ('surface', 'mesh', 'contour3'):
        raise ValueError('Choose surface, mesh or contours for a sampled physical field.')
    config = dict(plot_type=style, reduction_mode='none', point_order='dataset_order')
    if contour_levels is not None:
        if style != 'contour3' or type(contour_levels) is not int or not 2 <= contour_levels <= 512:
            raise ValueError('A native contour Graph accepts an integer from 2 to 512 levels.')
        config['contour_levels'] = contour_levels
    return dict(schema=schema, graph_type='cartesian_3d', graph_id='plot.dataset.xyz',
                title=title, dataset_id=dataset, x_variable_id='x', y_variable_id='y', z_variable_id='z',
                config=config,
                axes={key: dict(label=label, display_unit=unit, scale='linear', direction='normal')
                      for key, label, unit in zip(('x','y','z'), labels, units, strict=True)})


def publish_sampled_grid(host, source_id, revision, carrier_sha, dataset_id, provenance, arrays, units):
    """Stage checked float64 arrays and let the original Dataset owner commit under the source guard."""
    from gxtxt_scientific_binary_v1 import write_buffer

    x, y, z = arrays
    x = _axis(x, 'x')
    y = _axis(y, 'y')
    if (x.size*y.size > 65536 or z.shape != (y.size,x.size)
            or z.dtype != np.float64 or not np.isfinite(z).all()):
        raise ValueError('Surface response bytes must match the two selected axes.')
    origin = json.dumps(provenance, ensure_ascii=False, allow_nan=False, separators=(',',':'))
    scope = Path(os.environ['GXTXT_BRIDGE_WORKSPACE'])
    with ExitStack() as files:
        blocks = {}
        for role, values in (('x',x),('y',y),('z',z)):
            descriptor = write_buffer(scope, values)
            files.callback((scope/descriptor['resource_id']).unlink, missing_ok=True)
            descriptor['shape'] = ';'.join(map(str, descriptor['shape']))
            descriptor['resource_root'] = str(scope)
            blocks[role] = dict(__gxtxt_binary_resource=1, shape=';'.join(map(str,values.shape)), resource=descriptor)
        result = host.as_dict(host.call('::GX::MathematicsExplorer::_publishFunctionSurfaceGrid',
            host.session, host.module_id, source_id, revision, carrier_sha, dataset_id, origin,
            units, x.size, y.size, blocks))
    return dict(dataset_id=str(result['dataset_id']),sha256=str(result['sha256']))


def _slice_label(axis, value, unit):
    coordinate = str(float(value)).removesuffix('.0')
    return f"{axis} = {coordinate} {unit}"


def render_published_surface(host, publication, title, units, style, contour_levels=None):
    """Preserve the identity of every already committed Dataset or Graph after a late failure."""
    outcome = dict(dataset_id=publication['dataset_id'],dataset_sha256=publication['sha256'])
    try:
        host.record_publications(publication)
    except Exception as error:
        return dict(outcome,status='dataset_receipt_failed',message=str(error))

    def plot(operation, *args):
        return host.invoke_registered('PLOT_DATASET_API_v4',operation,list(args))

    def check_dataset():
        payload = host.as_dict(host.call('::GX::sessionInspectionDatasetPayload', publication['dataset_id'], host.session))
        if str(payload['sha256']) != publication['sha256']:
            raise ValueError('The published physical grid changed before the Graph operation completed.')

    outside = publication.get('outside_training_hull_count', 0)
    if outside:
        title = f"{title} ({outside} of {publication['point_count']} points extrapolated)"
    stage = 'create'
    try:
        if 'section' in publication:
            section = publication['section']
            spec = plot('new_spec','plot.dataset.xy',title)
            panel = spec['panels'][0]
            panel['axes'] = dict(x=dict(label=publication.get('coordinate_label', section['varying_axis']),display_unit=units[0]),
                                 y_left=dict(label=publication.get('response_label','Function response'),display_unit=units[1]))
            label = _slice_label(section['held_axis'], section['held_value'], section['held_unit'])
            panel['series'] = [dict(id='slice',dataset_id=publication['dataset_id'],kind='line_marker',axis='left',
                                    x_variable_id=section['varying_axis'],y_variable_id=publication.get('response_id','z'),label=label)]
            spec['native_presentation'] = dict(schema='GXTXT_NATIVE_GRAPH_PRESENTATION_v1',legend=dict(placement='above'))
        else:
            schema = plot('new_spec','plot.dataset.xyz',title)['schema']
            spec = surface_plot_spec(schema, publication['dataset_id'], title, units, style,
                                     publication.get('labels', ('x','y','z')), contour_levels)
        if not plot('validate_spec',spec):
            raise ValueError('The Plot owner refused the sampled surface specification.')
        check_dataset()
        outcome['graph'] = plot('create_plot',spec,'variant')
        stage = 'render'
        check_dataset()
        plot('render',outcome['graph'])
        check_dataset()
    except Exception as error:
        if stage == 'create' and hasattr(error,'created_plot'):
            outcome.update(graph=error.created_plot,graph_stage=error.plot_stage)
        outcome.update(status='graph_'+stage+'_failed',message=str(error))
        return outcome
    return dict(outcome,status='rendered')


def _checked_arrays(host, sampled, roles, operation='sample_surface_dataset'):
    from gxtxt_script_bridge_server import NumericArray, encode_value
    from gxtxt_scientific_binary_v1 import write_buffer

    source, proof, samples = sampled['dataset'], sampled['receipt'], sampled['samples']
    # Encode each original typed array separately so even a later encoding
    # failure can release the temporary blocks already owned by this call.
    array_ids = {}
    wire = encode_value(dict(dataset=source, receipt=proof, samples={
        key: value for key, value in samples.items() if key not in roles}), array_ids)
    scope = Path(os.environ['GXTXT_BRIDGE_WORKSPACE'])
    values = []
    with ExitStack() as files:
        for key in roles:
            value = samples[key]
            if type(value) is not NumericArray or value.dtype != 'float64':
                raise ValueError('A sampled physical surface needs its original binary64 arrays.')
            array = value.values.reshape(value.shape, order='F')
            if array.size > 64 and os.environ.get('GXTXT_BRIDGE_TYPED_DESCRIPTORS') != '1':
                # This private delivery is consumed by the held registered owner
                # inside the Job, regardless of the external client's wire mode.
                number = str(len(array_ids))
                array_ids[id(value)] = number
                node = dict(kind='numeric_array', array_id=number, shape=value.shape,
                            binary=write_buffer(scope, array))
            else:
                node = encode_value(value, array_ids)
            if 'binary' in node:
                files.callback((scope / node['binary']['resource_id']).unlink, missing_ok=True)
            wire['fields']['samples']['fields'][key] = node
            values.append(array)
        host.modules['MATHEMATICAL_MODEL_PROVIDER_API_v1'].validate_encoded_result(
            host, operation, sampled, wire)

    return values


def publish_source_grid(host, sampled, expected, output_id, check_sources):
    """Keep the admitted Function, sampled values and physical coordinates together."""
    source = sampled['dataset']
    proof = sampled['receipt']
    samples = sampled['samples']
    if source['dataset_revision'] != expected:
        raise ValueError('The selected physical Function changed. Reload its scientific details and review the grid.')
    if (samples['layout'] != 'grid_yx' or samples['dimension_ids'] != ['y', 'x']
            or set(samples) != {'layout', 'dimension_ids', 'x', 'y', 'z'}
            or proof['operation'] != 'surface_grid' or not proof['registered_execution_performed']
            or not source['mathematical_dataset_admission']):
        raise ValueError('A native surface needs a sampled rectangular grid of the selected Function.')

    values = _checked_arrays(host, sampled, ('x', 'y', 'z'))
    x, y, z = values
    x = _axis(x, 'x')
    y = _axis(y, 'y')
    units = [*source['coordinate_units'], source['response_unit']]
    origin = dict(schema='gxtxt.mathematics.physical_surface_graph.v1',
                  source={key: value for key, value in source.items() if key != 'dataset_revision'},
                  sampling=proof, dimension_ids=samples['dimension_ids'],
                  shape_yx=[int(y.size), int(x.size)],
                  sampled_bounds_xy=[[float(x[0]), float(x[-1])], [float(y[0]), float(y[-1])]],
                  axis_sha256={key: sha256(axis.astype('<f8', copy=False).tobytes()).hexdigest()
                               for key, axis in (('x', x), ('y', y))})
    check_sources()
    publication = publish_sampled_grid(host, source['id'], expected, source['carrier_sha256'],
                                       output_id, origin, (x, y, z), units)
    return publication, units


def publish_source_slice(host, sampled, expected, output_id, held_id, check_sources):
    """Publish a one-dimensional scientific cut through the original sampled points."""
    source, proof, samples = sampled['dataset'], sampled['receipt'], sampled['samples']
    if source['dataset_revision'] != expected:
        raise ValueError('The selected physical Function changed. Review the slice again.')
    if (samples['layout'] != 'points_xy' or samples['dimension_ids'] != ['point', 'coordinate']
            or set(samples) != {'layout', 'dimension_ids', 'points_xy', 'values'}
            or proof['operation'] != 'surface_evaluate' or not proof['registered_execution_performed']
            or not source['mathematical_dataset_admission']):
        raise ValueError('A held-axis slice needs a registered ordered point sample from the selected Function.')
    points, response = _checked_arrays(host, sampled, ('points_xy', 'values'))
    if points.ndim != 2 or points.shape[1] != 2 or response.shape != (len(points), 1) or len(points) < 2:
        raise ValueError('A slice needs at least two physical points and one response per point.')
    ids = source['coordinate_ids']
    units = source['coordinate_units']
    held = ids.index(held_id)
    free = 1 - held
    fixed = points[:, held]
    if not np.all(fixed.view(np.uint64) == fixed[0].view(np.uint64)):
        raise ValueError('The held coordinate must have the same binary64 value at every point in the slice.')
    varying = _axis(points[:, free], ids[free])
    response = response[:, 0]
    label = _slice_label(held_id, fixed[0], units[held])
    section = dict(held_axis=held_id, held_value=float(fixed[0]), held_value_hex=float(fixed[0]).hex(),
                   held_unit=units[held], varying_axis=ids[free], varying_unit=units[free],
                   sampled_limits=[float(varying[0]),float(varying[-1])], count=int(varying.size))
    origin = dict(schema='gxtxt.mathematics.physical_surface_slice.v1',
                  source={key: value for key, value in source.items() if key != 'dataset_revision'},
                  sampling=proof, section=section)
    request = dict(dataset_id=output_id, contract='table.generic', storage='csv',
                   source='Physical Function slice', source_dataset_ids=[source['id']],
                   provenance=json.dumps(origin, ensure_ascii=False, allow_nan=False, separators=(',', ':')),
                   x_variable=dict(variable_id=ids[free], dtype='float64', unit=units[free],
                                   display_label=ids[free], coordinate_role='coordinate', axis_kind='explicit'),
                   y_variable=dict(variable_id='z', dtype='float64', unit=source['response_unit'], display_label=label),
                   x_values=varying.tolist(), y_values=response.tolist())
    check_sources()
    batch = host.as_dict(host.call('::GX::MathematicsExplorer::_publishPiecewiseSamples', host.session,
                                   host.module_id, source['id'], expected, source['carrier_sha256'], [request]))
    row, = host.as_list(batch['datasets'])
    published = host.as_dict(row)
    return dict(dataset_id=str(published['dataset_id']), sha256=str(published['sha256']), section=section), [
        units[free], source['response_unit']]


def publish_triode(host, sampled, query, axes, expected, output_id, held_axis, check_sources):
    """Publish the authenticated static model with each voltage's training-hull qualification."""
    source, proof, samples = sampled['dataset'], sampled['receipt'], sampled['samples']
    if source['dataset_revision'] != expected:
        raise ValueError('The selected static triode Function has changed. Review its voltages again.')
    if (samples['coordinate_ids'] != ['vak', 'vgk'] or samples['coordinate_units'] != ['V', 'V']
            or samples['response_unit'] != 'mA' or not proof['registered_execution_performed']
            or not proof['executed_original_static_model'] or not proof['mathematical_dataset_admission']):
        raise ValueError('Publication requires the registered static triode result in V, V and mA.')
    points, values, mask = _checked_arrays(
        host, sampled, ('points_xy', 'values', 'inside_training_hull'), 'sample_static_triode_dataset')
    requested = query['points_xy']
    submitted = requested.values.reshape(requested.shape, order='F')
    if (not np.array_equal(points.view(np.uint64), submitted.view(np.uint64))
            or mask.shape != values.shape or values.shape != (len(points), 1)
            or not np.isin(mask, [0.0, 1.0]).all()
            or np.count_nonzero(mask == 0) != proof['outside_training_hull_count']):
        raise ValueError('The sampled voltages or training hull classifications differ from the admitted sample.')

    provenance = dict(schema='gxtxt.mathematics.static_triode_graph.v1',
                      source={k: v for k, v in source.items() if k != 'dataset_revision'},
                      source_revision_sha256=sha256(expected.encode('utf-8')).hexdigest(),
                      sampling=proof, coordinates=samples['coordinate_ids'], units=['V', 'V', 'mA'],
                      coverage=dict(inside_training_hull=mask[:, 0].astype(int).tolist(),
                                    meaning=samples['coverage_meaning']))
    if axes is not None:
        plate, grid = axes
        units = ['V', 'V', 'mA']
        shape = (len(grid), len(plate))
        provenance.update(shape_yx=list(shape), sample_order='vgk rows, vak columns')
        check_sources()
        result = publish_sampled_grid(host, source['id'], expected, source['carrier_sha256'], output_id,
                                      provenance, (plate, grid, values.reshape(shape)), units)
        result['labels'] = ['Plate voltage (vak)', 'Grid voltage (vgk)', 'Plate current (ia)']
    else:
        fixed_index = {'x': 0, 'y': 1}[held_axis]
        fixed = points[:, fixed_index]
        if len(points) < 2 or not np.all(fixed.view(np.uint64) == fixed[0].view(np.uint64)):
            raise ValueError('A triode slice needs one fixed voltage for every sampled point.')
        varying_id = samples['coordinate_ids'][1 - fixed_index]
        varying = _axis(points[:, 1 - fixed_index], varying_id)
        section = dict(held_axis=samples['coordinate_ids'][fixed_index], held_unit='V',
                       held_value=float(fixed[0]), held_value_hex=float(fixed[0]).hex(),
                       varying_axis=varying_id, varying_unit='V',
                       sampled_limits=[float(varying[0]), float(varying[-1])], count=len(varying))
        provenance.update(section=section, sample_order='increasing ' + varying_id)
        request = dict(dataset_id=output_id, contract='table.generic', storage='csv',
                       source='Static triode Function slice', source_dataset_ids=[source['id']],
                       provenance=json.dumps(provenance, ensure_ascii=False, allow_nan=False, separators=(',', ':')),
                       x_variable=dict(variable_id=varying_id, dtype='float64', unit='V',
                                       coordinate_role='coordinate', axis_kind='explicit'),
                       y_variable=dict(variable_id='ia', dtype='float64', unit='mA', display_label='Plate current'),
                       x_values=varying.tolist(), y_values=values[:, 0].tolist())
        check_sources()
        batch = host.as_dict(host.call('::GX::MathematicsExplorer::_publishPiecewiseSamples', host.session,
                                       host.module_id, source['id'], expected, source['carrier_sha256'], [request]))
        row, = host.as_list(batch['datasets'])
        published = host.as_dict(row)
        units = ['V', 'mA']
        voltage_label = {'vak': 'Plate voltage', 'vgk': 'Grid voltage'}[varying_id]
        result = dict(dataset_id=str(published['dataset_id']), sha256=str(published['sha256']),
                      section=section, response_id='ia',
                      coordinate_label=f'{voltage_label} ({varying_id}) [{units[0]}]',
                      response_label=f'Plate current (ia) [{units[1]}]')
    result['point_count'] = proof['point_count']
    result['outside_training_hull_count'] = proof['outside_training_hull_count']
    return result, units
