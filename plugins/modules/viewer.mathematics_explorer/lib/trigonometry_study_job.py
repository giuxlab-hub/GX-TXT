"""Guided plane-angle, polar-coordinate and triangle calculations."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
from fractions import Fraction
from hashlib import sha256
import json
import math

import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare


# Enclose pi rather than using binary64 pi for the small complement of two angles.
# Use rational bounds only for the domain and argument reduction. Numeric owns sin.
PI_LOWER = Fraction('3.14159265358979323846264338327950288419716939937510582097494459230781640628620899')
PI_UPPER = PI_LOWER + Fraction(1, 10**80)


def numeric(operation, *arguments):
    return gxtxt_api_call('NUMERIC_API_v1', operation, list(arguments))


def units(operation, *arguments):
    return gxtxt_api_call('UNIT_REGISTRY_API_v1', operation, list(arguments))


def scalar(value):
    result = float(np.asarray(value).item())
    if not math.isfinite(result):
        raise ValueError('The requested result is outside the finite numerical range.')
    return result


def unary(name, value):
    operand = {'kind': 'scalar', 'value': value}
    return scalar(numeric('array_unary', name, operand)['values'])


def angle(value, source, target):
    return scalar(units('convert_values', value, source, target))


def degree_frame(degrees):
    turns = round(degrees / 90)
    return turns % 4, degrees - 90 * turns


def rotate(x, y, quadrant):
    return ((x,y),(-y,x),(-x,-y),(y,-x))[quadrant]


def sine_of_small_angle(value, unit):
    """Retain tiny positive or signed angles until the final length or ratio is known."""
    radians = value if unit == 'rad' else value * Fraction.from_float(angle(1.0, 'deg', 'rad'))
    # Below 2**-27 rad, |sin(t)/t - 1| <= t**2/6, below binary64 precision.
    if abs(radians) <= Fraction(1, 1 << 27):
        return radians
    return Fraction.from_float(unary('sin',float(radians)))


def coordinates(x_angle, phase, unit, radius=1.0):
    total = Fraction.from_float(x_angle) + Fraction.from_float(phase)
    if unit == 'deg':
        quadrant, residual = degree_frame(total)
        frame = numeric('cartesian_coordinates',float(residual),radius,{'angle_unit':'deg'})
        x, y = scalar(frame['x']), scalar(frame['y'])
        # Apply the radius before rounding a subnormal angle into a coordinate.
        if abs(residual) <= Fraction(1, 1 << 22):
            y = float(Fraction.from_float(radius)*sine_of_small_angle(residual,'deg'))
        x, y = rotate(x,y,quadrant)
        return x, y, residual == 0 and quadrant % 2 == 1
    if not phase:
        frame = numeric('cartesian_coordinates',x_angle,radius,{'angle_unit':'rad'})
        return scalar(frame['x']), scalar(frame['y']), False
    # Two-term addition retains phase when its sum cannot be expressed as one binary64 angle.
    try:
        leading = float(total)
        trailing = float(total - Fraction.from_float(leading))
    except OverflowError:
        leading, trailing = x_angle, phase
    angles = np.array([[leading],[trailing]])
    frame = numeric('cartesian_coordinates',angles,np.ones((2,1)),{'angle_unit':'rad'})
    ca, cb = np.asarray(frame['x']).reshape(-1)
    sa, sb = np.asarray(frame['y']).reshape(-1)
    x = math.fsum((ca*cb,-sa*sb))
    y = math.fsum((sa*cb,ca*sb))
    return scalar(radius*x), scalar(radius*y), False


def result_text(value):
    return format(value, '.15g')


def periodic_curves(theta, phase, unit, result):
    """Sample both reviewed angles over two turns of relative angular displacement."""
    per_turn = 64
    indices = range(-per_turn, per_turn + 1)
    period = result['period']
    offsets = [i * (period / per_turn) for i in indices]
    endpoints = [(result['original_cosine'], result['original_sine']), (result['cosine'], result['sine'])]
    turns = [Fraction(i, per_turn) for i in indices]

    if unit == 'deg':
        start = Fraction.from_float(theta)
        starts = (start, start + Fraction.from_float(phase))
        frames = [degree_frame(initial + turn * 360) for initial in starts for turn in turns]
    else:
        # Evaluate the small displacements independently of possibly huge input radians.
        frames = [degree_frame(turn * 360) for turn in turns]
    residuals = np.array([float(remainder) for _, remainder in frames]).reshape(-1, 1)
    if unit == 'rad':
        residuals = units('convert_values', residuals, 'deg', 'rad')
    values = np.asarray(residuals).reshape(-1, 1)
    evaluated = numeric('cartesian_coordinates', values, np.ones(values.shape), {'angle_unit': unit})
    x = np.asarray(evaluated['x']).reshape(-1)
    y = np.asarray(evaluated['y']).reshape(-1)
    if x.size != len(frames) or y.size != len(frames) or not (np.isfinite(x).all() and np.isfinite(y).all()):
        raise ValueError('The registered periodic calculation returned an incomplete coordinate array.')
    if unit == 'deg':
        tiny = [(i, remainder) for i, (_, remainder) in enumerate(frames)
                if abs(remainder) <= Fraction(1, 1 << 22)]
        if tiny:
            radians_per_degree = Fraction.from_float(angle(1.0, 'deg', 'rad'))
            for i, remainder in tiny:
                y[i] = float(remainder * radians_per_degree)
    coordinates_by_frame = [rotate(float(cx), float(sy), q) for (q, _), cx, sy in zip(frames, x, y)]

    samples = dict(offset=offsets)
    for j, (name, endpoint) in enumerate(zip(('original', 'shifted'), endpoints)):
        if unit == 'deg':
            coordinates = coordinates_by_frame[j * len(turns):(j + 1) * len(turns)]
        else:
            cx, sy = endpoint
            coordinates = [
                rotate(cx, sy, q) if remainder == 0 else
                (math.fsum((cx * dx, -sy * dy)), math.fsum((sy * dx, cx * dy)))
                for (q, remainder), (dx, dy) in zip(frames, coordinates_by_frame)]
        # Integer turns share the exact reviewed endpoint, including signed zero.
        for i in (0, per_turn, 2 * per_turn):
            coordinates[i] = endpoint
        samples[name + '_cosine'] = [pair[0] for pair in coordinates]
        samples[name + '_sine'] = [pair[1] for pair in coordinates]
    return dict(angle_unit=unit, value_unit='1', samples_per_turn=per_turn, period=period, **samples)


def study(packet):
    mode, unit = packet['mode'], packet['angle_unit']
    if (packet['action'] not in ('review', 'periodic') or unit not in ('deg','rad') or
            (packet['action'] == 'periodic' and mode != 'angle')):
        raise ValueError('Choose a calculation and an angle unit of deg or rad.')
    a = scalar(packet['first'])
    b = scalar(packet['second']) if mode != 'inverse' else None
    rows = []
    results = {}

    def report(key, name, value, symbol=''):
        results[key] = value
        text = result_text(value) if isinstance(value, (float, int)) else value
        rows.append(f'{name}: {text}' + (f' {symbol}' if symbol else ''))

    if mode == 'angle':
        cosine, sine, pole = coordinates(a,b,unit)
        base_x, base_y = coordinates(a,0,unit)[:2] if b else (cosine,sine)
        report('original_cosine', 'Original angle / unit-circle X', base_x)
        report('original_sine', 'Original angle / unit-circle Y', base_y)
        if unit == 'deg':
            total = Fraction.from_float(a) + Fraction.from_float(b)
            reduced = total % 360
            if reduced > 180:
                reduced -= 360
            report('principal_deg', 'Angle plus shift, in (−180, 180], rounded', float(reduced), 'deg')
        report('sine', 'Sine / unit-circle Y', sine)
        report('cosine', 'Cosine / unit-circle X', cosine)
        if pole:
            report('tangent', 'Tangent', 'Undefined at an odd quarter turn')
        elif cosine == 0 or not math.isfinite(sine/cosine):
            report('tangent', 'Tangent', 'Outside the finite range at this precision')
        else:
            report('tangent', 'Tangent', sine/cosine)
            if abs(cosine) < 8 * math.ulp(1.0):
                rows.append('The tangent is ill-conditioned near an odd quarter turn at this precision.')
        report('period', 'Sine and cosine period', angle(2 * math.pi,'rad',unit),unit)
        report('tangent_period', 'Tangent period', angle(math.pi,'rad',unit),unit)
    elif mode == 'inverse':
        if -1 <= a <= 1:
            for key, label in (('asin','Principal arcsine'),('acos','Principal arccosine')):
                report(key, label, angle(unary(key,a),'rad',unit),unit)
        else:
            rows.append('Real arcsine and arccosine require an input from −1 to 1.')
        report('atan','Principal arctangent',angle(unary('atan',a),'rad',unit),unit)
    elif mode in ('to_polar','to_cartesian','sas','asa'):
        length_unit = packet['length_unit']
        if not isinstance(length_unit,str) or not length_unit or not (
                length_unit == '1' or units('compatible',length_unit,'m')):
            raise ValueError('Choose a length unit compatible with m, or 1 for dimensionless geometry.')
        if mode == 'to_polar':
            pair = numeric('polar_coordinates', a,b,{'angle_unit':unit})
            report('radius','Radius',scalar(pair['radius']),length_unit)
            if bool(np.asarray(pair['angle_undefined']).item()):
                report('direction','Direction','Undefined at the origin')
            else:
                y = {'kind':'scalar','value':b}
                x = {'kind':'scalar','value':a}
                principal = scalar(numeric('array_binary','atan2',y,x)['values'])
                report('direction','Direction from positive X (signed principal angle)',angle(principal,'rad',unit),unit)
                wrapped = scalar(pair['theta'])
                report('frame_direction','Direction in the nonnegative polar frame',wrapped,unit)
                if wrapped == 0 and principal != 0:
                    rows.append('The registered polar frame snaps values close to its angular cut to zero.')
        elif mode == 'to_cartesian':
            x, y, _ = coordinates(a,0,unit,b)
            report('x','X coordinate',x,length_unit)
            report('y','Y coordinate',y,length_unit)
        else:
            c = scalar(packet['third'])
            low, high = (Fraction(180),Fraction(180)) if unit == 'deg' else (PI_LOWER,PI_UPPER)
            straight_exact = (low+high)/2
            if a <= 0:
                raise ValueError('A triangle side must be positive.')
            if mode == 'sas':
                included = Fraction.from_float(c)
                if low != high and low < included < high:
                    raise ValueError('The included angle cannot be distinguished from a half turn at this precision.')
                if b <= 0 or c <= 0 or included >= high:
                    raise ValueError('Enter two positive sides and an included angle strictly inside a half turn.')
                # c² = (a-b)² + [2 sqrt(a b) sin(C/2)]². Keep the half-angle
                # and side products scaled through the public radius calculation.
                half_sine = sine_of_small_angle(Fraction.from_float(c)/2,unit)
                mean = Fraction.from_float(a) if a == b else (
                    Fraction.from_float(unary('sqrt',a))*Fraction.from_float(unary('sqrt',b)))
                chord = scalar(float(2*mean*half_sine))
                pair = numeric('polar_coordinates',a-b,chord,{'angle_unit':'rad'})
                side = scalar(pair['radius'])
                if side <= 0:
                    raise ValueError('The opposite side is below the representable numerical range.')
                report('opposite','Side opposite the included angle',side,length_unit)
            else:
                # Input side a is opposite A. Side b is opposite B.
                angle_a, angle_b = Fraction.from_float(b), Fraction.from_float(c)
                angle_sum = angle_a+angle_b
                if low != high and low < angle_sum < high:
                    raise ValueError('The remaining angle cannot be resolved relative to a half turn.')
                angle_c = straight_exact-angle_sum
                if angle_a <= 0 or angle_b <= 0 or angle_c <= 0:
                    raise ValueError('Two positive triangle angles must sum to less than a half turn.')

                def triangle_sine(value):
                    return sine_of_small_angle(min(value,straight_exact-value),unit)

                denominator = triangle_sine(angle_a)
                report('angle_c','Remaining angle C',float(angle_c),unit)
                if float(angle_c) == float(straight_exact):
                    rows.append('The displayed angle C rounds to a half turn. Side calculations retain the angular complement.')
                for key,label,value in (('side_b','Side b opposite B',angle_b),('side_c','Side c opposite C',angle_c)):
                    side = scalar(float(Fraction.from_float(a)*triangle_sine(value)/denominator))
                    if side <= 0:
                        raise ValueError('A triangle side is below the representable numerical range.')
                    report(key,label,side,length_unit)
    else:
        raise ValueError('Unknown trigonometric calculation.')
    identity = dict(mode=mode,angle_unit=unit,inputs={k:packet[k] for k in ('first','second','third','length_unit') if k in packet},results=results)
    digest = sha256(json.dumps(identity,sort_keys=True,allow_nan=False).encode()).hexdigest()
    if packet['action'] == 'periodic':
        if packet.get('source_revision') != digest:
            raise ValueError('The angle or its scientific review changed. Choose Calculate again.')
        return dict(action='periodic', request_id=packet['request_id'], source_revision=digest,
                    curves=periodic_curves(a, b, unit, results))
    return dict(action='review',request_id=packet['request_id'],source_revision=digest,
                summary='\n'.join(rows), calculation=identity)


gxtxt_parameter_declare('study_request','string',required=True)
packet = json.loads(base64.b64decode(gxtxt_context()['parameters']['study_request'],validate=True))
result = study(packet)
wire = json.dumps(result,allow_nan=False,separators=(',',':')).encode()
print('GXTXT_TRIG_STUDY '+base64.b64encode(wire).decode('ascii'),flush=True)
