"""Review or publish a sampled physical Function through the registered Session owners."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
from hashlib import sha256
import json

import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare


def coordinates(text, label, fixed):
    words = text.split()
    if fixed and len(words) != 1:
        raise ValueError(f'Enter one {label} coordinate for the held axis.')
    if not fixed and not 2 <= len(words) <= 32768:
        raise ValueError(f'Enter 2 to 32,768 space-separated {label} coordinates.')
    try:
        values = np.asarray([float(word) for word in words], dtype='float64')
    except ValueError as error:
        raise ValueError(f'Each {label} coordinate must be a real number.') from error
    if not np.isfinite(values).all() or not np.all(values[1:] > values[:-1]):
        raise ValueError(f'Enter finite, strictly increasing {label} coordinates.')
    return values


def display_value(value):
    """Keep adjacent finite binary64 coordinates distinguishable in the review."""
    return str(float(value)).removesuffix('.0')


def review_identity(revision, x, y):
    digest = sha256(revision.encode('utf-8'))
    for axis in (x, y):
        digest.update(len(axis).to_bytes(8, 'big'))
        digest.update(axis.astype('<f8', copy=False).tobytes())
    return digest.hexdigest()


def sampled_partials(request, dataset, query, x, y):
    """Use the reviewed grid's original neighbours for both sampled partial derivatives."""
    if query["layout"] != "grid_yx" or request["style"] not in ("surface", "mesh", "contour3"):
        raise ValueError("Choose a rectangular surface grid to inspect both partial derivatives.")
    col, row = request["x_index"], request["y_index"]
    if type(col) is not int or not 0 <= col < len(x) or type(row) is not int or not 0 <= row < len(y):
        raise ValueError("Choose an X and Y coordinate from the reviewed grid.")
    boundary = request["boundary"]
    if boundary not in ("one_sided", "nan"):
        raise ValueError("Choose one-sided endpoints or unavailable endpoint derivatives.")

    # On each axis the Numeric owner uses the two neighbours of the selected
    # coordinate, or the nearest pair for a one-sided endpoint.
    left, bottom = max(0, col - 1), max(0, row - 1)
    xs = x[left:col + 2]
    ys = y[bottom:row + 2]
    local = dict(query, x=xs, y=ys)
    sample = gxtxt_api_call("MATHEMATICAL_MODEL_PROVIDER_API_v1", "sample_surface_dataset", [dataset, local])
    source, values = sample["dataset"], sample["samples"]["z"]
    revision = review_identity(source["dataset_revision"], x, y)
    if revision != request["source_revision"]:
        raise ValueError("The Function or its coordinates changed. Review the grid again.")
    if source["id"] != dataset or values.shape != (len(ys), len(xs)) or sample["receipt"]["query_count"] != values.size:
        raise ValueError("The registered sample differs from the selected surface grid.")

    def array(matrix):
        return dict(kind="array", shape=list(matrix.shape), real=matrix.ravel(order="F"))

    axes = dict(kind="cell", shape=[1, 2], items=[array(ys[:, None]), array(xs[:, None])])
    options = dict(kind="struct", fields=dict(boundary=dict(kind="text", value=boundary)))
    derivatives = gxtxt_api_call("NUMERIC_API_v1", "foundation", [
        "calculus", "gradient_grid", axes, array(values), dict(kind="empty"), options])
    ux, uy = source["coordinate_units"]
    uz = source["response_unit"]
    lines = [f"Sampled partial derivatives at X = {display_value(x[col])} {ux}, Y = {display_value(y[row])} {uy}."]
    for component, label, unit, endpoint in [
            ("axis2", "X", ux, col in (0, len(x)-1)), ("axis1", "Y", uy, row in (0, len(y)-1))]:
        real, imaginary = derivatives[component + "_real"], derivatives[component + "_imaginary"]
        if real.shape != values.shape or imaginary.shape != values.shape or np.any(imaginary != 0):
            raise ValueError("The registered Numeric result is incompatible with the real surface.")
        value = real[row - bottom, col - left]
        if boundary == "nan" and endpoint and np.isnan(value):
            text = "unavailable under the selected endpoint policy"
        elif np.isfinite(value) and (boundary != "nan" or not endpoint):
            stencil = "one-sided endpoint" if endpoint else "secant through adjacent coordinates"
            text = f"{display_value(value)} {uz}/{unit} ({stencil})"
        else:
            raise ValueError("The registered Numeric result has an invalid derivative at the selected coordinate.")
        lines.append(f"Partial with respect to {label}: {text}.")
    return dict(summary="\n".join(lines), source_revision=revision)


def rectangle_extrema(request, dataset, query, x, y):
    if request["style"] not in ("surface", "mesh", "contour3") or query["layout"] != "grid_yx":
        raise ValueError("Review a rectangular physical Function grid before finding its extrema.")
    read = gxtxt_api_call("MATHEMATICAL_MODEL_PROVIDER_API_v1", "read_dataset_function", [dataset])
    revision = read["receipt"]["dataset_revision"]
    identity = review_identity(revision, x, y)
    if request["source_revision"] != identity:
        raise ValueError("The Function or coordinates changed. Review the grid again.")
    bounds = dict(query, x=x[[0, -1]], y=y[[0, -1]])
    report = gxtxt_api_call("MATHEMATICS_EXPLORER_API_v1", "analyzeSurfaceExtrema", [dataset, bounds, revision])
    source = report["dataset"]
    if source["id"] != dataset or source["dataset_revision"] != revision:
        raise ValueError("The extrema report belongs to a different Function revision.")
    ux, uy = source["coordinate_units"]
    uz = source["response_unit"]
    extent = "full declared domain" if report["whole_declared_domain"] else "reviewed subrectangle"
    lines = [f"Closed rectangle ({extent}): X [{display_value(x[0])}, {display_value(x[-1])}] {ux}, "
             f"Y [{display_value(y[0])}, {display_value(y[-1])}] {uy}."]
    edges = dict(x_lower=f"X = {display_value(x[0])} {ux}", x_upper=f"X = {display_value(x[-1])} {ux}",
                 y_lower=f"Y = {display_value(y[0])} {uy}", y_upper=f"Y = {display_value(y[-1])} {uy}")
    for key in ("minimum", "maximum"):
        result = report[key]
        exact = result["numerator"]
        if result["denominator"] != "1":
            exact += "/" + result["denominator"]
        lines.append(f"Exact {key}: {exact} {uz}.")
        for name in result["corners"]:
            corner = report["corners"][name]
            lines.append(f"  X = {display_value(corner['x'])} {ux}, Y = {display_value(corner['y'])} {uy}. "
                         f"Numeric evaluation: {display_value(corner['evaluated_z'])} {uz}.")
        for edge in result["edges"]:
            lines.append(f"  The entire edge at {edges[edge]} attains this {key}.")
    return dict(summary="\n".join(lines), source_revision=identity)


def review_triode(dataset, query, x, y, held):
    """Read the registered static model and retain the submitted voltage order."""
    points = query.get('points_xy')
    if points is None:
        points = np.column_stack((np.tile(x, len(y)), np.repeat(y, len(x))))
    request = dict(coordinate_ids=query['coordinate_ids'], coordinate_units=query['coordinate_units'],
                   points_xy=points)
    result = gxtxt_api_call('MATHEMATICAL_MODEL_PROVIDER_API_v1', 'sample_static_triode_dataset',
                            [dataset, request])
    source, proof, samples = result['dataset'], result['receipt'], result['samples']
    values = samples['values']
    mask = samples['inside_training_hull']
    if (source['id'] != dataset or samples['coordinate_ids'] != ['vak', 'vgk']
            or samples['coordinate_units'] != ['V', 'V'] or samples['response_unit'] != 'mA'
            or not proof['registered_execution_performed'] or not proof['executed_original_static_model']
            or not proof['mathematical_dataset_admission'] or proof['point_count'] != len(points)
            or not np.array_equal(samples['points_xy'].view(np.uint64), points.view(np.uint64))
            or values.shape != (len(points), 1) or mask.shape != values.shape
            or not np.isfinite(values).all() or not np.isin(mask, [0, 1]).all()
            or np.count_nonzero(mask == 0) != proof['outside_training_hull_count']):
        raise ValueError('The registered triode result differs from the selected voltage coordinates or units.')
    dimensions = []
    for name, axis in (('Plate voltage (vak)', x), ('Grid voltage (vgk)', y)):
        if len(axis) == 1:
            dimensions.append(f'{name} held at {display_value(axis[0])} V.')
        else:
            dimensions.append(f'{name}: {len(axis)} coordinates from {display_value(axis[0])} to {display_value(axis[-1])} V.')
    outside = proof['outside_training_hull_count']
    inside = len(points) - outside
    dimensions.extend([
        f'Plate current at {len(points)} sampled points: {display_value(values.min())} to {display_value(values.max())} mA.',
        f'Training hull coverage: {inside} inside or on the hull, {outside} extrapolated within the voltage envelope.',
    ])
    return dict(summary='\n'.join(dimensions), view='slice' if held else 'grid',
                source_revision=review_identity(source['dataset_revision'], x, y))


def koren_parameter_study(request, dataset):
    """Use the registered Koren owner at one fixed electrode pair; never refit."""
    if request.get('provider_id') != 'function.koren_static_6bx7_v1':
        raise ValueError('Choose a Koren static Function.')
    points = np.asarray([[request['vak'], request['vgk']]], dtype='float64')
    if not np.isfinite(points).all():
        raise ValueError('Both electrode voltages must be finite.')
    names = ['mu', 'Kp', 'Kvb', 'Kg1', 'Ex']
    action = request['action']
    study = dict(kind='local_sensitivity' if action == 'koren_local' else 'sweep')
    if action == 'koren_sweep':
        parameter = request['parameter_id']
        values = np.asarray(request['values'], dtype='float64')
        bounds = {'mu': (1, 100), 'Kp': (0.1, 1000), 'Kvb': (0, 100000),
                  'Kg1': (0.001, 100000), 'Ex': (0.5, 3)}
        if parameter not in bounds or values.ndim != 1 or not 1 <= len(values) <= 128 or not np.isfinite(values).all():
            raise ValueError('Choose a parameter and 1 to 128 finite ordered values.')
        lower, upper = bounds[parameter]
        if np.any(values < lower) or np.any(values > upper):
            raise ValueError(f'{parameter} values must be within the descriptor computational bounds [{lower}, {upper}].')
        study.update(parameter_id=parameter, values=values)
    result = gxtxt_api_call('MATHEMATICAL_MODEL_PROVIDER_API_v1', 'study_static_triode_parameters',
        [dataset, dict(coordinate_ids=['vak', 'vgk'], coordinate_units=['V', 'V'], points_xy=points, study=study)])
    source, receipt, samples = result['dataset'], result['receipt'], result['samples']
    def digest(key, obj):
        value = obj.get(key)
        return isinstance(value, str) and len(value) == 64 and all(c in '0123456789abcdef' for c in value)
    if (source.get('id') != dataset or not source.get('dataset_revision')
            or not all(digest(k, source) for k in ('carrier_sha256', 'definition_sha256'))
            or not all(digest(k, receipt) for k in ('frozen_parameter_sha256', 'evaluator_sha256', 'training_hull_sha256'))
            or receipt.get('executed_original_static_model') is not True
            or receipt.get('fit_performed') is not False or receipt.get('interpolation_performed') is not False
            or samples.get('study', {}).get('kind') != study['kind']
            or samples.get('study', {}).get('parameter_ids') != names
            or samples.get('coordinate_ids') != ['vak', 'vgk']
            or samples.get('coordinate_units') != ['V', 'V'] or samples.get('response_unit') != 'mA'):
        raise ValueError('The registered parameter Study receipt does not identify the original fixed model.')
    actual_points = np.asarray(samples['points_xy'])
    hull = np.asarray(samples['inside_training_hull'])
    theta = np.asarray(samples['theta'])
    currents = np.asarray(samples['currents_mA'])
    resolved = np.asarray(samples['current_resolved'])
    # The local owner evaluates the frozen baseline and 30 derivative probes.
    count = 31 if action == 'koren_local' else 1 + len(values)
    if (actual_points.shape != (1, 2) or actual_points.dtype != np.float64
            or not np.array_equal(actual_points.view(np.uint64), points.view(np.uint64))
            or hull.shape != (1, 1) or not np.isin(hull, [0, 1]).all()
            or theta.shape != (count, 5) or not np.isfinite(theta).all()
            or currents.shape != (1, count) or resolved.shape != currents.shape
            or not np.isfinite(currents).all() or not np.isin(resolved, [0, 1]).all()):
        raise ValueError('The registered parameter Study returned incompatible coordinates, shapes or values.')
    if action == 'koren_sweep' and not np.array_equal(theta[1:, names.index(parameter)].view(np.uint64), values.view(np.uint64)):
        raise ValueError('The registered sweep changed the requested parameter order or values.')
    lines = [f'Fixed electrodes: vak = {display_value(points[0, 0])} V; vgk = {display_value(points[0, 1])} V.',
             'Original model coefficients use their normalized descriptor conventions; current is in mA.',
             'This is local fixed-electrode analysis, not a refit or an uncertainty estimate.',
             ('Baseline voltage is inside or on the training hull.' if hull[0, 0] else
              'Baseline voltage is outside the training hull (extrapolated within the envelope).'),
             'Baseline hull coverage does not validate altered parameter models.']
    def current(col):
        text = display_value(currents[0, col]) + ' mA'
        if not resolved[0, col]:
            text += ' (zero or subnormal: numerical resolution not established)'
        return text
    lines.append('Frozen nominal current: ' + current(0) + '.')
    if action == 'koren_local':
        jac = np.asarray(samples['jacobian']); elasticity = np.asarray(samples['elasticity'])
        refinement = np.asarray(samples['refinement_difference']); mask = np.asarray(samples['derivative_resolved'])
        if any(v.shape != (1, 5) for v in (jac, elasticity, refinement, mask)) or not np.isin(mask, [0, 1]).all():
            raise ValueError('The registered sensitivity result has incompatible shapes or mask.')
        lines.append('Local sensitivity: mA per unit increment in each normalized descriptor coefficient; elasticity is dimensionless.')
        for i, name in enumerate(names):
            if not mask[0, i]:
                lines.append(f'{name}: derivative unresolved; no sensitivity or elasticity is reported.')
            else:
                if not all(np.isfinite(v[0, i]) for v in (jac, elasticity, refinement)):
                    raise ValueError('A resolved derivative contains a nonfinite result.')
                lines.append(f'{name}: {display_value(jac[0,i])} mA per coefficient unit; elasticity {display_value(elasticity[0,i])}; refinement difference {display_value(refinement[0,i])} mA per coefficient unit.')
    else:
        lines.append(f'{parameter} sweep in requested order (descriptor computational bounds [{lower}, {upper}]):')
        for i, value in enumerate(values, 1):
            lines.append(f'{i}. {parameter} = {display_value(value)}: {current(i)}.')
    return dict(summary='\n'.join(lines))


gxtxt_parameter_declare('study_request', 'string', required=True)
request = json.loads(base64.b64decode(gxtxt_context()['parameters']['study_request'], validate=True))
dataset = request['dataset']
if request['action'] in ('koren_local', 'koren_sweep'):
    result = koren_parameter_study(request, dataset)
else:
    style = request['style']
    contour_levels = request.get('contour_levels')
    if 'contour_levels' in request and (
            style != 'contour3' or type(contour_levels) is not int or not 2 <= contour_levels <= 512):
        raise ValueError('Choose an integer from 2 to 512 contour levels for a native contour Graph.')
    held = {'hold X': 'x', 'hold Y': 'y'}.get(style)
    x = coordinates(request['x'], 'X', held == 'x')
    y = coordinates(request['y'], 'Y', held == 'y')
    selected_provider = request.get('provider_id', 'function.physical_surface_v1')
    if selected_provider == 'function.koren_static_6bx7_v1':
        query = dict(coordinate_ids=['vak', 'vgk'], coordinate_units=['V', 'V'])
        limit = 2048
    elif selected_provider == 'function.physical_surface_v1':
        query = dict(coordinate_ids=['x', 'y'], coordinate_units=['V', '1'])
        limit = 65536
    else:
        raise ValueError('This Function has no supported physical Study operation.')
    if x.size * y.size > limit:
        raise ValueError(f'The selected Study exceeds the {limit:,} sample allowance.')
    if held == 'x':
        query.update(layout='points_xy', points_xy=np.column_stack((np.full(y.size,x[0]),y)))
    elif held == 'y':
        query.update(layout='points_xy', points_xy=np.column_stack((x,np.full(x.size,y[0]))))
    else:
        query.update(layout='grid_yx', x=x, y=y)
    provider = 'MATHEMATICAL_MODEL_PROVIDER_API_v1'
    if request['action'] == 'partials':
        if selected_provider != 'function.physical_surface_v1':
            raise ValueError('Choose a rectangular physical surface Function to inspect sampled partial derivatives.')
        result = sampled_partials(request, dataset, query, x, y)
    elif request['action'] == 'extrema':
        if selected_provider != 'function.physical_surface_v1':
            raise ValueError('Select the declared bilinear physical voltage Function to find rectangle extrema.')
        result = rectangle_extrema(request, dataset, query, x, y)
    elif request['action'] == 'review' and selected_provider == 'function.koren_static_6bx7_v1':
        result = review_triode(dataset, query, x, y, held)
    elif request['action'] == 'review':
        sampled = gxtxt_api_call(provider, 'sample_surface_dataset', [dataset, query])
        source = sampled['dataset']
        proof = sampled['receipt']
        bx, by = proof['source_bounds_xy']
        ux, uy = source['coordinate_units']
        uz = source['response_unit']
        domain_text = f"Declared domain: X [{display_value(bx[0])}, {display_value(bx[1])}] {ux}, Y [{display_value(by[0])}, {display_value(by[1])}] {uy}."
        if held:
            values = sampled['samples']['values']
            points = sampled['samples']['points_xy']
            if points.shape != query['points_xy'].shape or values.shape != (len(points),1) or proof['query_count'] != values.size:
                raise ValueError('The registered sample shape differs from the reviewed slice.')
            fixed, unit, free, free_unit = (x[0], ux, y, uy) if held == 'x' else (y[0], uy, x, ux)
            summary = (f"{domain_text}\nHeld {held.upper()} = {display_value(fixed)} {unit}; "
                       f"{len(free)} coordinates on the varying axis [{display_value(free[0])}, {display_value(free[-1])}] {free_unit}.\n"
                       f"Sampled response: {display_value(values.min())} to {display_value(values.max())} {uz}.")
        else:
            values = sampled['samples']['z']
            if values.shape != (len(y),len(x)) or proof['query_count'] != values.size:
                raise ValueError('The registered sample shape differs from the reviewed grid.')
            summary = (f"{domain_text}\nSampled grid: {len(x)} X coordinates [{display_value(x[0])}, {display_value(x[-1])}] {ux} and "
                       f"{len(y)} Y coordinates [{display_value(y[0])}, {display_value(y[-1])}] {uy}.\n"
                       f"Response at the {values.size} grid points: {display_value(values.min())} to {display_value(values.max())} {uz}.")
        result = dict(summary=summary, view='slice' if held else 'grid', source_revision=review_identity(source['dataset_revision'], x, y))
    elif request['action'] == 'publish':
        read = gxtxt_api_call(provider, 'read_dataset_function', [dataset])
        revision = read['receipt']['dataset_revision']
        if review_identity(revision, x, y) != request['source_revision']:
            raise ValueError('The Function or coordinates changed. Review the grid again.')
        options = dict(expected_dataset_revision=revision, output_id=request['output_id'], title=request['title'])
        if held:
            options['held_axis'] = held
            operation = 'publishSurfaceSlice'
        else:
            options['style'] = style
            if contour_levels is not None:
                options['contour_levels'] = contour_levels
            operation = 'publishSurfaceGraph'
        result = gxtxt_api_call('MATHEMATICS_EXPLORER_API_v1', operation, [dataset, query, options])
        result['dataset_ids'] = [result['dataset_id']]
    else:
        raise ValueError('Choose grid review or Graph publication.')
result.update(action=request['action'], dataset=dataset, request_id=request['request_id'])
payload = json.dumps(result, ensure_ascii=False, allow_nan=False, separators=(',', ':')).encode()
if len(payload) > 128 * 1024:
    raise ValueError('The Study report exceeds the available Job result size.')
print('GXTXT_SURFACE_STUDY ' + base64.b64encode(payload).decode('ascii'), flush=True)
