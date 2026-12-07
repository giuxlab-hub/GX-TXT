"""Review a prescribed path, a solved trajectory or a single quadratic state."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
from fractions import Fraction
import hashlib
import json
import math

import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare


def api(name, operation, *arguments):
    return gxtxt_api_call(name, operation, list(arguments))


def curve(operation, *arguments):
    return api('CURVE_SOURCE_API_v1', operation, *arguments)


def units(operation, *arguments):
    return api('UNIT_REGISTRY_API_v1', operation, *arguments)


def digest(record):
    return hashlib.sha256(json.dumps(record, sort_keys=True, separators=(',', ':'), allow_nan=False).encode()).hexdigest()


def column_hash(values):
    return hashlib.sha256(np.ascontiguousarray(values, dtype='<f8').tobytes()).hexdigest()


def si_coordinates(variable, values, target):
    symbol = variable['unit']
    if not symbol or not units('compatible', symbol, target):
        raise ValueError(f"{variable['variable_id']} requires a unit compatible with {target}.")
    # Preserve the physical zero of the potential and the elapsed-time scale.
    units('homogeneous_coordinate_plan', symbol, target)
    if any(variable.get(key) for key in ('to_canonical', 'from_canonical')):
        registered = units('definition', symbol)
        if any(variable.get(k, '') != registered.get(k, '') for k in ('canonical_unit', 'to_canonical', 'from_canonical')):
            raise ValueError(f"{variable['variable_id']} has a custom calibration. Select explicitly calibrated trajectory coordinates.")
    return np.asarray(units('convert_values', values, symbol, target), dtype=float).reshape(-1)


def prescribed_path(request):
    if request['path'] == 'reference':
        time = np.linspace(0, 1, 17)
        position = 1 + 2*time
        origin = dict(kind='prescribed_reference', definition='q(t) = 1 m + (2 m/s) t',
                      sampling='17 equally spaced times from 0 to 1 s', time_unit='s', position_unit='m')
        return time, position, origin
    if request['path'] != 'dataset':
        raise ValueError('Choose a canonical Dataset path or the straight-line reference.')
    source = {k:request[k] for k in ('dataset_id','x_variable_id','y_variable_id')}
    if source['x_variable_id'] == source['y_variable_id']:
        raise ValueError('Choose distinct time and displacement variables.')
    handle = curve('open', source)
    try:
        desc = curve('describe', handle)
        n = desc['row_count']
        if not 3 <= n <= 512:
            raise ValueError('The scalar trajectory requires 3–512 complete observations.')
        page = curve('page', handle, 0, n)
        pairs = np.asarray(page['rows'], dtype=float)
        if (pairs.shape != (n,2) or page['source_id'] != desc['source_id'] or
                page['source_rows'] != list(range(n)) or not np.isfinite(pairs).all()):
            raise ValueError('Trajectory coordinates must be finite and retain their original Dataset row order.')
        attrs = {v['variable_id']:v for v in desc['variables']}
        tvar, qvar = (attrs[source[k]] for k in ('x_variable_id','y_variable_id'))
        time = si_coordinates(tvar, pairs[:,0], 's')
        position = si_coordinates(qvar, pairs[:,1], 'm')
        identity = curve('dataset_identity', source['dataset_id'])
        if desc['source_identities'] != [identity]:
            raise ValueError('The trajectory changed during the read.')
        origin = dict(source, kind='canonical_dataset', identity=identity, source_id=desc['source_id'],
                      time_unit=tvar['unit'], position_unit=qvar['unit'], observation_sha256_le_binary64=column_hash(pairs))
        return time, position, origin
    finally:
        curve('close', handle)


def array_node(values):
    a = np.asarray(values, dtype=float).reshape(-1)
    return dict(kind='array', shape=[len(a),1], real=a.tolist())


def owner_result(operation, model, operands):
    return api('NUMERIC_API_v1', 'callModelOperation', 'foundation.variational.'+operation, model, operands,
               dict(kind='struct', fields={}))


def finite_series(values, n, quantity):
    data = np.asarray(values, dtype=float)
    if data.shape not in {(n,), (n,1)} or not np.isfinite(data).all():
        raise ValueError(f'Numeric returned an incomplete or nonfinite {quantity} series.')
    return data.reshape(-1)


STATE_FIELDS = (
    ('position', 'm'), ('velocity', 'm/s'), ('mass', 'kg'), ('stiffness', 'kg/s^2'),
)
LEGENDRE = 'foundation.variational.legendre'


def compare_quadratic_value(value, reference, absolute_tolerance):
    relative_tolerance = 1e-7
    limit = absolute_tolerance + relative_tolerance * abs(reference)
    difference = abs(value - reference)
    return dict(within_tolerance=bool(difference <= limit), allowed_absolute_error=limit,
                absolute_tolerance=absolute_tolerance, relative_tolerance=relative_tolerance)


def legendre_state(request):
    rows = request['coordinates']
    if type(rows) is not list or not 1 <= len(rows) <= 32:
        raise ValueError('Enter between 1 and 32 Cartesian coordinates for this state.')
    labels = []
    expected_fields = {'label', *(name for name, _ in STATE_FIELDS)}
    for row in rows:
        if not isinstance(row, dict) or row.keys() != expected_fields:
            raise ValueError('Each coordinate requires exactly a label, position, velocity, mass and stiffness.')
        label = row['label']
        if (type(label) is not str or not 1 <= len(label) <= 32 or label != label.strip()
                or not label.isprintable() or label in labels):
            raise ValueError('Each coordinate needs a unique printable label of 1–32 characters.')
        for field, _ in STATE_FIELDS:
            value = row[field]
            if type(value) not in (float, int) or not math.isfinite(value):
                raise ValueError(f'{label}: enter a finite {field}.')
        if row['mass'] <= 0:
            raise ValueError(f'{label}: mass must be positive.')
        labels.append(label)
    q, v, mass, stiffness = ([row[key] for row in rows] for key, _ in STATE_FIELDS)
    model = dict(kind='struct', fields=dict(kind=dict(kind='text', value='quadratic_lagrangian'),
                                            mass=array_node(mass), stiffness=array_node(stiffness)))
    result = owner_result('legendre', model, [array_node(q), array_node(v)])
    # The public numeric wire returns a scalar for a one-component momentum.
    momentum = finite_series(np.atleast_1d(result['momentum']),len(rows),'momentum')
    hamiltonian = float(np.asarray(result['hamiltonian']).item())
    if not math.isfinite(hamiltonian):
        raise ValueError('The Numeric owner returned a nonfinite Hamiltonian. Check the scales of this state.')
    # The Study verifies the exact values encoded in the binary64 request.
    # Signed kinetic and potential terms can individually exceed binary64.
    exact_q, exact_v, exact_mass, exact_k = (
        [Fraction.from_float(float(value)) for value in component] for component in (q, v, mass, stiffness))
    momenta = [m * speed for m, speed in zip(exact_mass, exact_v)]
    energy = sum((p * speed + k * x * x for p, speed, k, x in zip(momenta, exact_v, exact_k, exact_q)),
                 Fraction(0)) / 2
    try:
        reference_p = [float(p) for p in momenta]
        reference_h = float(energy)
    except OverflowError as error:
        raise ValueError('The quadratic reference exceeds binary64 range. Check the scales of this state.') from error
    if (any(p and rounded == 0 for p, rounded in zip(momenta, reference_p))
            or energy and reference_h == 0):
        raise ValueError('A nonzero quadratic reference is too small for binary64. Check the scales of this state.')
    momentum_checks = [dict(label=label, **compare_quadratic_value(p, expected, 1e-7))
                       for label, p, expected in zip(labels, momentum, reference_p)]
    energy_check = compare_quadratic_value(hamiltonian, reference_h, 1e-6)
    agreement = dict(momentum=momentum_checks, hamiltonian=energy_check,
                     passed=energy_check['within_tolerance'] and
                            all(check['within_tolerance'] for check in momentum_checks))
    return dict(study='diagonal_quadratic_legendre_state_v1', source_kind='declared_cartesian_state',
                model='quadratic_lagrangian', operation='NUMERIC_API_v1/callModelOperation/'+LEGENDRE,
                coordinate_order=labels, coordinates=rows,
                units=dict(STATE_FIELDS, momentum='kg*m/s', hamiltonian='kg*m^2/s^2'),
                momentum=momentum.tolist(), hamiltonian=hamiltonian, reference_agreement=agreement,
                quadratic_reference=dict(momentum=reference_p,hamiltonian=reference_h),
                method='Declared real diagonal quadratic model. Numeric uses the analytical derivative pᵢ = mᵢvᵢ '
                       'and sums the exact signed binary input products for H = ½ Σ(mᵢvᵢ² + kᵢqᵢ²) '
                       'before rounding the total to binary64.')


def legendre_report(meta):
    reference = meta['quadratic_reference']
    lines = [f"Hamiltonian H = {meta['hamiltonian']:.15g} J",
             f"Quadratic reference H = {reference['hamiltonian']:.15g} J", '']
    for index, row in enumerate(meta['coordinates']):
        lines += [f"{row['label']}    p = {meta['momentum'][index]:.15g} kg·m/s    "
                  f"(m v = {reference['momentum'][index]:.15g} kg·m/s)",
                  f"    q = {row['position']:.12g} m, v = {row['velocity']:.12g} m/s, "
                  f"m = {row['mass']:.12g} kg, k = {row['stiffness']:.12g} N/m."]
    lines += ['', 'L = ½ Σ(mᵢ vᵢ² − kᵢ qᵢ²). The positive masses make the velocity-to-momentum map invertible.',
              meta['method'], 'The Study separately computes quadratic references from the exact rational values '
              'of the entered binary64 numbers, then rounds the final values for comparison.',
              'This transform evaluates one declared state. Assessing conservation requires a trajectory.']
    agreement = meta['reference_agreement']
    if agreement['passed']:
        lines.insert(0, 'Numerical momentum and Hamiltonian agree with their quadratic references within the Study tolerances.')
    else:
        failed = [f"momentum of {check['label']}" for check in agreement['momentum'] if not check['within_tolerance']]
        if not agreement['hamiltonian']['within_tolerance']:
            failed.append('total Hamiltonian')
        lines.insert(0, 'Numerical accuracy check failed for ' + ', '.join(failed) +
                     '. Publication is unavailable for this state.')
    lines.append('Agreement requires an absolute difference within 1e-7 kg·m/s for momentum or 1e-6 J for energy, '
                 'plus 1e-7 times the absolute reference value.')
    return '\n'.join(lines)


def publish_legendre(request, meta):
    if not meta['reference_agreement']['passed']:
        raise ValueError('Numerical accuracy check failed against the quadratic reference. This state cannot be published.')
    dataset = request['output_id']
    pub = lambda op, *args: api('DATASET_PUBLICATION_API_v2', op, *args)
    writer = pub('begin',dict(dataset_id=dataset,contract='table.generic',storage='hdf5',
                              source=request['title'],capabilities_required=['complete_variable'],
                              provenance=json.dumps(meta,ensure_ascii=False,allow_nan=False)))
    try:
        # One row represents the simultaneous state; H occurs exactly once.
        pub('declare_dimension',writer,'state',1,{})
        def write(name, label, unit, value):
            pub('declare_variable',writer,name,dict(dimension_ids='state',dtype='float64',
                unit=unit,display_label=label,semantic_role='generic',coordinate_role='data'))
            pub('write_variable',writer,name,np.array([value],dtype=float))
        state_units = meta['units']
        for i,row in enumerate(meta['coordinates'],1):
            for name,_ in STATE_FIELDS:
                write(f'{name}_{i}',f"{row['label']} · {name}",state_units[name],row[name])
            write(f'momentum_{i}',f"{row['label']} · momentum",state_units['momentum'],meta['momentum'][i-1])
        write('hamiltonian','Total Hamiltonian',state_units['hamiltonian'],meta['hamiltonian'])
        receipt=pub('finalize',writer)
    except Exception:
        pub('abort',writer)
        raise
    if receipt['dataset_id'] != dataset:
        return dict(status='dataset_receipt_failed',dataset_ids=[dataset],message='Inspect the committed Dataset receipt before retrying.')
    return dict(status='state_stored',dataset_ids=[dataset])


def solve_trajectory(request, mass, stiffness):
    q0, v0, duration = (request[key] for key in ('initial_position', 'initial_velocity', 'duration'))
    count = request['sample_count']
    if any(type(value) not in (int, float) or not math.isfinite(value) for value in (q0, v0, duration)):
        raise ValueError('Enter finite initial position, initial velocity and duration in SI units.')
    if duration <= 0 or type(count) is not int or not 3 <= count <= 512:
        raise ValueError('Use a positive duration and 3–512 output samples, including both endpoints.')
    coefficient = -stiffness / mass
    if not math.isfinite(coefficient) or stiffness != 0 and coefficient == 0:
        raise ValueError('The signed stiffness-to-mass ratio is outside binary64 range.')
    grid = np.linspace(0., duration, count)
    if not np.isfinite(grid).all() or not np.all(np.diff(grid) > 0):
        raise ValueError('The requested output times must be distinct finite seconds.')
    # Public Numeric arrays use column-major wire order. The state is [q, v].
    matrix = dict(kind='array', shape=[2, 2], real=[0., coefficient, 1., 0.])
    model = dict(kind='struct', fields=dict(kind=dict(kind='text', value='linear_ode'), matrix=matrix))
    reltol, abstol = 1e-9, 1e-11
    options = dict(kind='struct', fields=dict(method=dict(kind='text', value='ode45'),
                                               reltol=array_node([reltol]), abstol=array_node([abstol])))
    result = api('NUMERIC_API_v1', 'callModelOperation', 'foundation.ode.solve', model,
                 [array_node(grid), array_node([q0, v0])], options)
    if (not result['success'] or result['cancelled'] or result['terminated_by_event']
            or result['output_count'] != count or result['backend_method'] != 'ode45'):
        raise ValueError('The registered ode45 solver did not complete the requested trajectory.')
    time = finite_series(result['time'], count, 'ODE time')
    state = np.asarray(result['state_real'], dtype=float)
    imaginary = np.asarray(result['state_imaginary'], dtype=float)
    if (not np.array_equal(time, grid) or state.shape != (count, 2) or imaginary.shape != state.shape
            or not np.isfinite(state).all() or np.any(imaginary != 0) or not np.array_equal(state[0], [q0, v0])):
        raise ValueError('Numeric must return both real, finite state components on the entire requested grid.')
    source = dict(kind='solved_initial_value_problem', model='linear_ode', equation='dq/dt = v; dv/dt = -(k/m) q',
                  state_order=['position', 'solver_velocity'], backend_method=result['backend_method'],
                  initial_position_m=q0, initial_velocity_m_per_s=v0, duration_s=duration, sample_count=count,
                  acceleration_coefficient_per_s2=coefficient, relative_tolerance=reltol,
                  absolute_tolerance=dict(position_m=abstol, velocity_m_per_s=abstol),
                  grid='uniform including both endpoints',
                  coarse_diagnostics_grid=math.sqrt(abs(coefficient)) * (duration / (count - 1)) > 0.5,
                  diagnostics_grid_warning_criterion='sqrt(abs(k/m)) * output spacing > 0.5')
    return time, state[:, 0], state[:, 1], source


def state_energies(mass, stiffness, position, speed):
    # Sum the exact signed products of the represented ODE states before rounding.
    m, k = (Fraction.from_float(value) for value in (mass, stiffness))
    energies = []
    for q, v in zip(position, speed):
        x, u = Fraction.from_float(float(q)), Fraction.from_float(float(v))
        energy = (m * u * u + k * x * x) / 2
        try:
            rounded = float(energy)
        except OverflowError as error:
            raise ValueError('A solved state has energy outside binary64 range.') from error
        if energy and rounded == 0:
            raise ValueError('A nonzero solved-state energy is too small for binary64.')
        energies.append(rounded)
    return np.array(energies)


def constrained_free_path(request):
    """Minimize the discrete kinetic action on a uniform piecewise-linear path."""
    mass, duration, start, end = (request[k] for k in ('mass', 'duration', 'initial_position', 'final_position'))
    if any(type(x) not in (int, float) or not math.isfinite(x) for x in (mass, duration, start, end)):
        raise ValueError('The mass, duration and endpoint positions must be finite SI values.')
    count = request['interval_count']
    if mass <= 0 or duration <= 0 or type(count) is not int or not 2 <= count <= 511:
        raise ValueError('Enter positive mass and duration and 2–511 velocity intervals.')
    dt = duration / count
    nodes = [(0, start), (count, end)]
    if 'waypoint_index' in request or 'waypoint_position' in request:
        index, position = request.get('waypoint_index'), request.get('waypoint_position')
        if (type(index) is not int or not 0 < index < count or type(position) not in (int, float)
                or not math.isfinite(position)):
            raise ValueError('A waypoint needs an interior knot index and a finite position in metres.')
        nodes.insert(1, (index, position))
    if dt == 0:
        raise ValueError('The time step is below the representable range in seconds.')
    exact_dt = Fraction(duration) / count
    block_velocities = [(Fraction(q1)-Fraction(q0))/((j-i)*exact_dt)
                        for (i, q0), (j, q1) in zip(nodes,nodes[1:])]
    def physical(quantity):
        try:
            rounded = float(quantity)
        except OverflowError as error:
            raise ValueError('The physical result exceeds binary64 range in SI units.') from error
        if quantity and rounded == 0:
            raise ValueError('The nonzero physical result is too small to represent in SI units.')
        return rounded

    # Solve in dimensionless velocities. Both the SQP feasibility tolerance
    # and the absolute difference step then have a reproducible scale.
    speed_unit = max(map(abs,block_velocities)) or Fraction(1)
    velocity_scale = physical(speed_unit)
    targets = [float((Fraction(q)-Fraction(start))/(exact_dt*speed_unit)) for _,q in nodes[1:]]
    # The first equality always represents the final position. An additional
    # equality fixes the prefix displacement up to the specified interior knot.
    boundary = [(nodes[-1][0], targets[-1])]
    if len(nodes) == 3:
        boundary.append((nodes[1][0], targets[0]))
    matrix = np.array([np.arange(count) < index for index, _ in boundary], dtype=float)
    equality = dict(kind='array', shape=list(matrix.shape), real=matrix.ravel(order='F').tolist())
    prescribed = array_node([target for _, target in boundary])
    model = dict(kind='struct', fields=dict(kind=dict(kind='text', value='quadratic_norm'),
                                            center=array_node(np.zeros(count))))
    options = dict(kind='struct', fields=dict(constraints=dict(kind='struct', fields=dict(Aeq=equality, beq=prescribed))))
    parameter = array_node([0.0])  # This time-independent model still requires the declared parameter operand.
    solve = api('NUMERIC_API_v1', 'callModelOperation', 'foundation.variational.constrained',
                model, [parameter, array_node(np.zeros(count))], options)
    # At the exact minimum the original SQP can stop at its first BFGS
    # update with status 102. Only an identically stationary free path can
    # be certified separately. Check the returned quantities below.
    exact_rest = not solve['converged'] and solve['status'] == 102 and all(q == start for _, q in nodes)
    if not solve['converged'] and not exact_rest:
        raise ValueError(f"Numeric could not qualify a constrained minimum (status {solve['status']}).")
    speeds = finite_series(solve['point'], count, 'normalized interval velocity')
    velocity_step = 2.0**-15
    def first_variation(step):
        result = api('NUMERIC_API_v1','callModelOperation','foundation.variational.first_variation',
                     model,[array_node(speeds),parameter],
                     dict(kind='struct',fields=dict(step=array_node([step]))))
        return finite_series(result['gradient'], count, 'first variation')

    primary_gradient = first_variation(velocity_step)
    gradient = first_variation(velocity_step / 2)
    refinement = float(np.max(np.abs(gradient - primary_gradient)))
    if refinement > 2e-6:
        raise ValueError('Halving the difference step did not reproduce the normalized first variation.')
    time = np.linspace(0.0, duration, count + 1)
    velocities = [physical(speed_unit*Fraction(float(u))) for u in speeds]
    weight = Fraction(mass)*exact_dt/2
    action = physical(weight*speed_unit**2*Fraction(float(solve['objective'])))
    derivative = [physical(weight*speed_unit*Fraction(float(g))) for g in gradient]
    position = Fraction(start)
    positions = [start]
    for u in speeds:
        position += exact_dt*speed_unit*Fraction(float(u))
        positions.append(physical(position))
    positions = np.asarray(positions)
    if not np.all(np.diff(time) > 0):
        raise ValueError('The constrained path or its physical action is outside the finite SI range.')
    # On each unconstrained block the unique continuous minimum has constant
    # velocity. Check both the original owner result and the allowed variations.
    reference_norm = Fraction(0)
    stationarity = []
    for ((left, _), (right, _)), speed in zip(zip(nodes,nodes[1:]),block_velocities):
        expected = float(speed/speed_unit)
        velocity_tolerance = 1e-6 * abs(expected) if expected else 1e-8
        if (np.max(np.abs(speeds[left:right]-expected)) > velocity_tolerance or
                np.max(np.abs(gradient[left:right]-2*expected)) > 2e-6):
            raise ValueError('Numeric did not resolve the analytic velocity or first variation on a free span.')
        stationarity.append(float(np.max(np.abs(gradient[left:right]-np.mean(gradient[left:right])))))
        reference_norm += (right-left)*speed**2
    reference_action = physical(weight*reference_norm)
    if not math.isclose(action, reference_action, rel_tol=1e-6):
        raise ValueError('Numeric did not resolve the independent constrained velocity and action references.')
    endpoint_errors = [float(positions[i] - q) for i, q in nodes[1:]]
    if any(abs(error) > max(8*math.ulp(q), 1e-7*abs(q-start) if q != start else 1e-10*dt*velocity_scale)
           for error, (_, q) in zip(endpoint_errors, nodes[1:])):
        raise ValueError('The calculated displacement does not resolve the specified position constraints.')
    # The public Script bridge decodes a single scalar as a number and
    # multiple equalities as a column. Preserve the expected count and order.
    equality_residual = finite_series(np.atleast_1d(solve['equality_residual']), len(boundary), 'equality residual')
    multipliers = finite_series(np.atleast_1d(solve['kkt_multipliers']), len(boundary), 'equality multiplier')
    if exact_rest and (solve['objective'] != 0 or solve['kkt_stationarity_norm'] != 0 or
                       any(np.any(values != 0) for values in
                           (speeds, primary_gradient, gradient, equality_residual, multipliers))):
        raise ValueError('Numeric did not return the exact rest state required to certify zero kinetic action.')
    # The normalized owner reports grad(Q) - A^T lambda = 0. Undo both
    # normalizations when differentiating action with respect to fixed positions.
    sensitivities = [physical(Fraction(mass)*speed_unit*Fraction(float(v))/2) for v in multipliers]
    if np.max(np.abs(gradient-matrix.T@multipliers)) > 2e-6:
        raise ValueError('The owner multipliers do not resolve the first variation on the declared constraints.')
    columns = dict(time=time, position=positions)
    meta = dict(study='fixed_endpoint_free_particle_v1', model='quadratic_norm',
                source=dict(kind='fixed_endpoint_free_particle', mass_kg=mass, duration_s=duration,
                            intervals=count, step_s=dt, fixed_nodes=[dict(index=i, position_m=q) for i, q in nodes]),
                samples=count+1, column_units=dict(time='s', position='m'),
                column_sha256_le_binary64={k:column_hash(a) for k,a in columns.items()},
                lagrangian_latex=r'L(v)=\frac{1}{2}mv^2', action_latex=r'S_h=\frac{m\Delta t}{2}\sum_i v_i^2',
                action=action, reference_action=reference_action, action_unit='kg*m^2/s',
                velocity_scale_m_per_s=velocity_scale, normalized_central_difference_steps=[velocity_step,velocity_step/2],
                difference_refinement_max_change=refinement, normalized_equality_residual=equality_residual.tolist(),
                fixed_position_sensitivities=[dict(knot=i, derivative_kg_m_per_s=value)
                                              for (i, _), value in zip(boundary, sensitivities)],
                interval_velocities_m_per_s=velocities, velocity_gradient_kg_m=derivative,
                normalized_projected_gradient_by_span=stationarity, position_constraint_errors_m=endpoint_errors,
                backend_status=int(solve['status']), backend_converged=bool(solve['converged']),
                minimum_qualification='exact_zero_kinetic_action' if exact_rest else 'constrained_solver',
                kkt_stationarity_norm_numeric=float(solve['kkt_stationarity_norm']),
                operations=['NUMERIC_API_v1/callModelOperation/foundation.variational.'+op
                            for op in ('constrained','first_variation')])
    return meta, columns


def calculate(request):
    if request['path'] == 'fixed_endpoints':
        return constrained_free_path(request)
    mass, stiffness = float(request['mass']), float(request['stiffness'])
    if not math.isfinite(mass) or mass <= 0 or not math.isfinite(stiffness):
        raise ValueError('Enter a finite positive mass and a finite signed stiffness.')
    solved = request['path'] == 'solved'
    if solved:
        time, q, solver_velocity, source = solve_trajectory(request, mass, stiffness)
    else:
        time, q, source = prescribed_path(request)
    n = len(time)
    if (len(q)!=n or not np.isfinite(time).all() or not np.isfinite(q).all() or
            not np.all(time[1:] > time[:-1]) or not np.isfinite(np.diff(time)).all()):
        raise ValueError('Time must remain finite and strictly increasing in seconds. Rows are used in their source order.')
    model = dict(kind='struct', fields=dict(kind=dict(kind='text', value='quadratic_lagrangian'),
                                            mass=array_node([mass]), stiffness=array_node([stiffness])))
    operands = [array_node(time), array_node(q)]
    action = owner_result('action', model, operands)
    equation = owner_result('euler_lagrange_residual', model, operands)
    total = float(np.asarray(action['action']).item())
    if not math.isfinite(total):
        raise ValueError('Numeric could not represent the sampled action as a finite number.')
    velocity = finite_series(action['velocity'], n, 'velocity')
    if not np.array_equal(velocity, finite_series(equation['velocity'], n, 'Euler–Lagrange velocity')):
        raise ValueError('The two original operations returned different derivatives of the prescribed path.')
    columns = dict(time=time, position=q, velocity=velocity, lagrangian=finite_series(action['density'],n,'Lagrangian'),
                   momentum=finite_series(equation['momentum'],n,'momentum'),
                   residual=finite_series(equation['residual'],n,'Euler–Lagrange residual'))
    meta = dict(study='prescribed_quadratic_lagrangian_v1',source=source,model='quadratic_lagrangian',
                coordinate='one Cartesian displacement relative to the chosen spring origin',
                mass_kg=mass,stiffness_N_per_m=stiffness,constraints='no additional constraints; fixed endpoint variations',
                action_definition='integral (m*v^2/2 - k*q^2/2) dt',residual_definition='d/dt(dL/dv) - dL/dq',
                numerical_method='Numeric sampled gradient, finite differences of the declared Lagrangian, trapezoidal time quadrature',
                operations=['NUMERIC_API_v1/callModelOperation/foundation.variational.'+name for name in ('action','euler_lagrange_residual')],
                samples=n,time_bounds_s=[float(time[0]),float(time[-1])],endpoint_positions_m=[float(q[0]),float(q[-1])],
                column_units=dict(time='s',position='m',velocity='m/s',lagrangian='J',momentum='kg*m/s',residual='N'),
                column_sha256_le_binary64={k:column_hash(a) for k,a in columns.items()},
                action_J_s=total,max_interior_abs_residual_N=float(np.max(abs(columns['residual'][1:-1]))),
                endpoint_residuals_N=[float(columns['residual'][0]),float(columns['residual'][-1])])
    if solved:
        energy = state_energies(mass, stiffness, q, solver_velocity)
        drift = float(np.max(np.abs(energy - energy[0])))
        if not math.isfinite(drift):
            raise ValueError('The measured energy deviation exceeds binary64 range.')
        for name in ('velocity', 'lagrangian', 'momentum', 'residual'):
            columns['sampled_' + name] = columns.pop(name)
            meta['column_units']['sampled_' + name] = meta['column_units'].pop(name)
        columns.update(solver_velocity=solver_velocity, mechanical_energy=energy)
        # These values are in SI. The registry represents mechanical dimensions with kg, m and s.
        energy_unit = 'kg*m^2/s^2'
        meta['column_units'].update(solver_velocity='m/s', mechanical_energy=energy_unit,
                                    sampled_lagrangian=energy_unit, sampled_residual='kg*m/s^2')
        meta.update(study='solved_quadratic_lagrangian_v1',
                    constraints='one free Cartesian coordinate; prescribed initial position and velocity',
                    energy_definition='(m v² + k q²)/2 from both ODE state components, rounded after the signed sum',
                    sampled_diagnostics='action, density, momentum and residual from output times and positions only',
                    initial_energy_J=float(energy[0]), final_energy_J=float(energy[-1]),
                    max_abs_energy_change_J=drift,
                    max_central_abs_residual_N=float(np.max(abs(columns['sampled_residual'][2:-2]))) if n >= 5 else None,
                    column_sha256_le_binary64={key: column_hash(values) for key, values in columns.items()})
        meta['operations'].insert(0, 'NUMERIC_API_v1/callModelOperation/foundation.ode.solve')
    if source['kind']=='prescribed_reference':
        reference = 2*mass - (13/6)*stiffness
        if not math.isfinite(reference):
            raise ValueError('The analytical comparison is outside the finite range.')
        meta['reference_action_J_s'] = reference
    return meta, columns


def report(meta, columns):
    src=meta['source']
    if src['kind'] == 'fixed_endpoint_free_particle':
        lines = [f"Free particle of mass {src['mass_kg']:.12g} kg. L = ½mv².",
                 f"{src['intervals']} equal intervals of {src['step_s']:.12g} s. The path is linear within each interval."]
        for node in src['fixed_nodes']:
            lines.append(f"Fixed q({columns['time'][node['index']]:.12g} s) = {node['position_m']:.12g} m.")
        lines += [f"Interval action = {meta['action']:.12g} kg·m²/s. Independent minimum = {meta['reference_action']:.12g} kg·m²/s.",
                  "Variations preserve each fixed position. The velocity gradient may be nonzero at the minimum.",
                  "Central difference steps in normalized velocity: "+
                  ", ".join(f"{step:.8g}" for step in meta['normalized_central_difference_steps'])+
                  f". Peak gradient change = {meta['difference_refinement_max_change']:.3g}.",
                  "Peak projected gradient on each free span (dimensionless): "+
                  ", ".join(f"{x:.3g}" for x in meta['normalized_projected_gradient_by_span']),
                  "Interval     velocity (m/s)     ∂S/∂v (kg·m)"]
        if len(src['fixed_nodes']) == 3:
            lines.insert(2, "A prescribed interior position can require an impulse and a change in interval velocity.")
        if meta['minimum_qualification'] == 'exact_zero_kinetic_action':
            lines.insert(2, "The constrained solver stopped at rest (status 102, convergence not reported). "
                         "All prescribed positions coincide. Every returned interval velocity and first variation is zero. "
                         "The kinetic action is a positive multiple of a sum of squares, so zero is its global minimum.")
        for i, (speed, slope) in enumerate(zip(meta['interval_velocities_m_per_s'],meta['velocity_gradient_kg_m']), 1):
            lines.append(f"{i}     {speed:.12g}     {slope:.12g}")
        for sensitivity in meta['fixed_position_sensitivities']:
            lines.append(f"Action sensitivity to position at knot {sensitivity['knot']}: "
                         f"{sensitivity['derivative_kg_m_per_s']:.12g} kg·m/s.")
        return '\n'.join(lines)
    if src['kind'] == 'solved_initial_value_problem':
        central = meta['max_central_abs_residual_N']
        residual_peak = (f"{central:.9g} N" if central is not None else "unavailable (fewer than 5 samples)")
        lines = [f"Integrated {meta['samples']} times from 0 to {src['duration_s']:.12g} s with {src['backend_method']}.",
                 f"m = {meta['mass_kg']:.12g} kg, k = {meta['stiffness_N_per_m']:.12g} N/m. "
                 f"q(0) = {src['initial_position_m']:.12g} m, v(0) = {src['initial_velocity_m_per_s']:.12g} m/s.",
                 "dq/dt = v, m dv/dt = −k q. Positive k gives a restoring force, zero k gives free motion "
                 "and negative k allows exponential growth.",
                 "Local solver tolerances: relative 1e−9, absolute 1e−11 m for q and 1e−11 m/s for v.",
                 f"Final state: q = {columns['position'][-1]:.12g} m, v = {columns['solver_velocity'][-1]:.12g} m/s.",
                 f"Mechanical energy ½(mv² + kq²) from the solver state: initial {meta['initial_energy_J']:.12g} J, "
                 f"final {meta['final_energy_J']:.12g} J. Maximum |E(t) − E(0)| = {meta['max_abs_energy_change_J']:.9g} J.",
                 "This deviation measures numerical energy change at the output times. The tolerance settings "
                 "control local integration error and provide no global error or conservation certificate.", "",
                 f"Sampled action S = {meta['action_J_s']:.12g} J·s. The variational operations estimate velocity "
                 "from positions, differentiate L numerically and integrate its sampled density by trapezoids.",
                 f"Sampled residual R = d(∂L/∂v)/dt − ∂L/∂q. Endpoints: {meta['endpoint_residuals_N'][0]:.9g}, "
                 f"{meta['endpoint_residuals_N'][1]:.9g} N. Peak |R| excluding the first and last two rows: "
                 f"{residual_peak}.",
                 "Endpoint differencing affects nearby rows. The action and residual depend on the output grid. "
                 "A small sampled residual alone cannot establish stationarity.", "",
                 f"First {min(12, meta['samples'])} of {meta['samples']} output times:",
                 "t (s)     q (m)     solver v (m/s)     energy (J)     sampled v (m/s)     sampled R (N)"]
        if src['coarse_diagnostics_grid']:
            lines.insert(1, 'Coarse output grid: √(|k|/m) × Δt exceeds 0.5. The sampled action and residual '
                            'may miss motion between outputs. Increase the sample count to check convergence.')
        for row in zip(*(columns[k][:12] for k in ('time', 'position', 'solver_velocity', 'mechanical_energy',
                                                    'sampled_velocity', 'sampled_residual'))):
            lines.append('     '.join(format(value, '.9g') for value in row))
        return '\n'.join(lines)
    lines=[f"Source: {src['dataset_id']} · {src['x_variable_id']} ({src['time_unit']}) / {src['y_variable_id']} ({src['position_unit']})"
           if src['kind']=='canonical_dataset' else 'Prescribed reference: q(t) = 1 m + (2 m/s) t, from 0 to 1 s.',
           f"m = {meta['mass_kg']:.12g} kg, k = {meta['stiffness_N_per_m']:.12g} N/m. L = ½ m v² − ½ k q².",
           f"Sampled action S = ∫ L dt = {meta['action_J_s']:.15g} J·s.",
           f"R = d(∂L/∂v)/dt − ∂L/∂q = m q̈ + k q. Peak |R| across interior rows: {meta['max_interior_abs_residual_N']:.12g} N.",
           'Endpoint residuals: '+', '.join(f'{x:.12g} N' for x in meta['endpoint_residuals_N'])+'.']
    if 'reference_action_J_s' in meta:
        lines += [f"Exact action for this prescribed path: {meta['reference_action_J_s']:.15g} J·s. "
                  f"Sampled minus exact: {meta['action_J_s']-meta['reference_action_J_s']:.9g} J·s.",
                  'Here v = 2 m/s, p = 2m in SI units and the analytical residual is k q(t).']
    lines += ['Fixed endpoint variations δq(t₀) = δq(t₁) = 0. One independent coordinate; no additional constraints.',
              'The path is supplied. A stationary path would satisfy R = 0. A small sampled residual is not proof of stationarity.',
              'Velocity uses sampled time differences; momentum uses finite differences of L. Differentiation can amplify noise or cancellation, especially at endpoints. Action uses trapezoidal quadrature.',
              f"Rows shown: {min(12,meta['samples'])} of {meta['samples']}.",
              't (s)     q (m)     v (m/s)     L (J)     p (kg·m/s)     R (N)']
    for row in zip(*(columns[k][:12] for k in ('time','position','velocity','lagrangian','momentum','residual'))):
        lines.append('     '.join(format(v,'.9g') for v in row))
    if 'identity' in src:lines.append('Source SHA-256: '+src['identity']['sha256'])
    return '\n'.join(lines)


def publish(request, meta, columns):
    pub=lambda op,*args:api('DATASET_PUBLICATION_API_v2',op,*args)
    plot=lambda op,*args:api('PLOT_DATASET_API_v4',op,*args)
    dataset=request['output_id']
    src=meta['source']
    definition=dict(dataset_id=dataset,contract='table.generic',storage='hdf5',source='Quadratic Lagrangian Study',
                    capabilities_required=['complete_variable'],provenance=json.dumps(meta,allow_nan=False))
    if 'identity' in src:
        definition.update(source_dataset_ids=[src['dataset_id']],source_variable_ids=[src['x_variable_id'],src['y_variable_id']])
    writer=pub('begin',definition)
    try:
        pub('declare_dimension',writer,'sample',meta['samples'],{})
        for name,values in columns.items():
            spec=dict(dimension_ids='sample',dtype='float64',unit=meta['column_units'][name],
                      semantic_role='time' if name=='time' else 'generic')
            if name=='time':spec.update(coordinate_role='coordinate',axis_kind='explicit')
            else:spec.update(coordinate_role='data',coordinate_variable_ids='time')
            pub('declare_variable',writer,name,spec)
            pub('write_variable',writer,name,values)
        if 'identity' in src and curve('dataset_identity',src['dataset_id']) != src['identity']:
            raise ValueError('The trajectory changed before publication. Review it again.')
        receipt=pub('finalize',writer)
    except Exception:
        pub('abort',writer)
        raise
    if receipt['dataset_id']!=dataset:
        return dict(status='dataset_receipt_failed',dataset_ids=[dataset],message='Inspect the committed Dataset receipt before retrying.')
    graph=None
    try:
        spec=plot('new_spec','plot.dataset.xy',request['title'])
        spec['multi_panel']=True
        spec['panels']=[]
        if src['kind'] == 'fixed_endpoint_free_particle':
            panels = [('position', 'Constrained displacement (m)')]
        elif src['kind'] == 'solved_initial_value_problem':
            panels = [('position', 'Solved displacement (m)'), ('solver_velocity', 'Solver velocity (m/s)'),
                      ('mechanical_energy', 'Solver-state energy (J)'), ('sampled_residual', 'Sampled residual (N)')]
        else:
            panels = [('position', 'Prescribed displacement (m)'), ('lagrangian', 'Lagrangian (J)'),
                      ('residual', 'Euler–Lagrange residual (N)')]
        axis_labels = {'position': 'q (m)', 'solver_velocity': 'v (m/s)',
                       'mechanical_energy': 'E (J)', 'sampled_residual': 'R (N)'} if src['kind'] == 'solved_initial_value_problem' else {}
        for name, label in panels:
            axes=dict(x=dict(label='Time (s)',display_unit='s'),y_left=dict(label=axis_labels.get(name, label)))
            series=dict(id=name,dataset_id=dataset,x_variable_id='time',y_variable_id=name,axis='left',kind='line',label=label)
            spec['panels'].append(dict(id=name,axes=axes,series=[series],annotations=[]))
        spec['native_presentation']=dict(schema='GXTXT_NATIVE_GRAPH_PRESENTATION_v1',legend=dict(placement='none'))
        if not plot('validate_spec',spec):raise ValueError('Native Plot v4 refused the variational presentation.')
        graph=plot('create_plot',spec,'variant')
        plot('render',graph)
        return dict(status='rendered',dataset_ids=[dataset],graph=graph)
    except Exception as exc:
        result=dict(status='graph_failed',dataset_ids=[dataset],message=str(exc))
        if graph is not None or hasattr(exc,'created_plot'):result['graph']=graph if graph is not None else exc.created_plot
        return result


gxtxt_parameter_declare('study_request','string',required=True)
request=json.loads(base64.b64decode(gxtxt_context()['parameters']['study_request'],validate=True))
state = request.get('calculation') == 'legendre'
if state:
    meta = legendre_state(request)
else:
    meta,columns = calculate(request)
revision=digest(meta)
if request['action']=='review':
    summary = legendre_report(meta) if state else report(meta,columns)
    result=dict(summary=summary,characterization=meta,source_revision=revision)
    if state:
        result['publishable'] = meta['reference_agreement']['passed']
elif request['action']=='publish' and request['source_revision']==revision:
    meta['review_sha256']=revision
    result=publish_legendre(request,meta) if state else publish(request,meta,columns)
else:
    raise ValueError('Review the current inputs before publication.')
result.update(action=request['action'],request_id=request['request_id'],dataset=request.get('dataset_id',''))
print('GXTXT_VARIATIONAL_STUDY '+base64.b64encode(json.dumps(result,allow_nan=False,separators=(',',':')).encode()).decode(),flush=True)
