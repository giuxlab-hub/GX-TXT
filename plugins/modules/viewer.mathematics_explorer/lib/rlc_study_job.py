"""Study ideal RLC circuits and continuous low-order rational transfer functions."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
from decimal import Decimal, InvalidOperation
from fractions import Fraction
from hashlib import sha256
import json
import math
import re

import numpy as np
from gxtxt import GXTXTBridgeError, gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare


CIRCUITS = {
    'series_rlc': {
        'source': 'Ideal series RLC AC study',
        'measurement': 'capacitor_voltage_over_input_voltage',
        'label': 'Capacitor voltage',
        'ratio': 'Vc/Vin',
        'impedance_definition': 'R + s L + 1/(s C)',
        'transfer_definition': '1/(1 + s R C + s^2 L C)',
        'phase_convention': 'Continuous phase of Vc/Vin on increasing positive frequencies. '
                            'It agrees with the principal phase on this ideal series RLC branch.',
    },
    'parallel_rlc': {
        'source': 'Ideal current-driven parallel RLC AC study',
        'measurement': 'resistor_branch_current_over_injected_current',
        'label': 'Resistor current',
        'ratio': 'Ir/Iin',
        'impedance_definition': '1/(1/R + 1/(s L) + s C)',
        'transfer_definition': 'Zin/R = s L/(R + s L + s^2 R L C)',
        'phase_convention': 'Current enters the parallel network and resistor current leaves the '
                            'driven node through R. Phase of Ir/Iin is in (-90, 90) degrees.',
    },
}


def positive(value, name):
    if isinstance(value, bool):
        raise ValueError(f'{name} must be a positive finite number.')
    result = float(value)
    if not math.isfinite(result) or result <= 0:
        raise ValueError(f'{name} must be a positive finite number.')
    return result


def frequency_axes(request):
    unit = request['frequency_unit']
    if unit not in ('Hz', 'rad/s'):
        raise ValueError('Specify the frequency unit as Hz or rad/s.')
    values = request['frequencies']
    if not isinstance(values, list) or not 2 <= len(values) <= 512:
        raise ValueError('Review requires 2 to 512 frequency samples.')
    axis = np.array([positive(v, 'Frequency') for v in values])
    if np.any(axis[1:] <= axis[:-1]):
        raise ValueError('Frequencies must be strictly increasing.')
    with np.errstate(over='ignore', under='ignore'):
        omega = 2 * math.pi * axis if unit == 'Hz' else axis
        hz = axis if unit == 'Hz' else omega / (2 * math.pi)
    for coordinates in (hz, omega):
        if (not np.isfinite(coordinates).all() or np.any(coordinates <= 0)
                or np.any(coordinates[1:] <= coordinates[:-1])):
            raise ValueError('Frequency samples must remain finite, positive and distinct in both Hz and rad/s.')
    return hz, omega


def response(request):
    topology = request.get('topology', 'series_rlc')
    if not isinstance(topology, str) or topology not in CIRCUITS:
        raise ValueError('Choose a series or parallel RLC circuit.')
    circuit = CIRCUITS[topology]
    if request.get('measurement', circuit['measurement']) != circuit['measurement']:
        raise ValueError('The requested measurement does not match this RLC study.')
    resistance = positive(request['resistance_ohm'], 'Resistance (Ohm)')
    inductance = positive(request['inductance_h'], 'Inductance (H)')
    capacitance = positive(request['capacitance_f'], 'Capacitance (F)')
    hz, omega = frequency_axes(request)
    with np.errstate(over='raise', invalid='raise', divide='raise'):
        if topology == 'series_rlc':
            capacitor_reactance = 1 / (omega * capacitance)
            impedance = resistance + 1j * (omega * inductance - capacitor_reactance)
            transfer = (-1j * capacitor_reactance) / impedance
        else:
            admittance = 1 / resistance + 1j * (omega * capacitance - 1 / (omega * inductance))
            impedance = 1 / admittance
            transfer = impedance / resistance
        if not np.isfinite(impedance).all() or not np.isfinite(transfer).all() or np.any(abs(transfer)==0):
            raise ValueError('This component or frequency range exceeds the finite response range.')
    empty = {'kind':'empty'}
    phasor = {'kind':'array','shape':[hz.size,1],'real':transfer.real,'imaginary':transfer.imag}
    gain = gxtxt_api_call('SIGNAL_API_v1','frequency_metric.gain',[empty,phasor,empty])
    columns = dict(frequency_hz=hz, angular_frequency=omega, impedance_real=impedance.real,
                   impedance_imaginary=impedance.imag, transfer_real=transfer.real, transfer_imaginary=transfer.imag,
                   impedance_magnitude=np.abs(impedance), impedance_phase=np.angle(impedance,deg=True),
                   gain_db=np.asarray(gain['gain_db']).reshape(-1),
                   transfer_phase=np.rad2deg(np.asarray(gain['phase_rad']).reshape(-1)))
    for name, values in columns.items():
        if values.shape!=hz.shape or not np.isfinite(values).all():
            raise ValueError(f'The {name} response is unavailable for the requested frequencies.')
    return dict(topology=topology, measurement=circuit['measurement'],
                parameters={'R_ohm':resistance,'L_H':inductance,'C_F':capacitance},
                frequency_input_unit=request['frequency_unit'], ac_convention='s = j 2 pi f',
                impedance_definition=circuit['impedance_definition'], transfer_definition=circuit['transfer_definition'],
                gain_reference=f"20 log10 abs({circuit['ratio']})", units=dict(frequency_hz='Hz', angular_frequency='rad/s',
                    impedance_real='Ohm',impedance_imaginary='Ohm',transfer_real='1',transfer_imaginary='1',
                    impedance_magnitude='Ohm',impedance_phase='deg',gain_db='dB',transfer_phase='deg'),
                columns={name:values.tolist() for name,values in columns.items()})


def publish_table(dataset_id, analysis, origin, source):
    def publication(method, *args):
        return gxtxt_api_call('DATASET_PUBLICATION_API_v2', method, list(args))

    writer = publication('begin', dict(dataset_id=dataset_id, contract='table.generic',
                         storage='hdf5', capabilities_required=['complete_variable'],
                         source=source, provenance=json.dumps(origin, allow_nan=False)))
    try:
        columns = analysis['columns']
        publication('declare_dimension', writer, 'sample', len(columns['frequency_hz']), {})
        for name, values in columns.items():
            descriptor = dict(dimension_ids='sample', dtype='float64', unit=analysis['units'][name],
                              semantic_role='frequency' if name == 'frequency_hz' else 'generic')
            if name == 'frequency_hz':
                descriptor.update(coordinate_role='coordinate', axis_kind='explicit')
            else:
                descriptor.update(coordinate_role='data', coordinate_variable_ids='frequency_hz')
            publication('declare_variable', writer, name, descriptor)
            publication('write_variable', writer, name, np.asarray(values, dtype=np.float64))
        receipt = publication('finalize', writer)
    except Exception:
        publication('abort', writer)
        raise
    if receipt['dataset_id'] != dataset_id:
        raise ValueError('Unexpected Dataset publication receipt. Inspect the Job before retrying.')


def publish_bode(dataset_id, title, measurement_label, kind):
    def plot(method, *args):
        return gxtxt_api_call('PLOT_DATASET_API_v4', method, list(args))

    spec = plot('new_spec', 'plot.dataset.xy', title)
    spec['multi_panel'] = True
    spec['panels'] = []
    for name, label, unit in [('gain_db', f'{measurement_label} gain', 'dB'),
                              ('transfer_phase', f'{measurement_label} phase', 'deg')]:
        axes = dict(x=dict(label='Frequency (Hz)', display_unit='Hz', scale='log'),
                    y_left=dict(label=f'{label} ({unit})', display_unit=unit))
        series = dict(id=name, dataset_id=dataset_id, x_variable_id='frequency_hz',
                      y_variable_id=name, axis='left', kind=kind, label=label)
        spec['panels'].append(dict(id=name, axes=axes, series=[series], annotations=[]))
    spec['native_presentation'] = dict(schema='GXTXT_NATIVE_GRAPH_PRESENTATION_v1',
                                       legend=dict(placement='none'))
    if not plot('validate_spec', spec):
        raise ValueError('The native Bode PlotSpec could not be validated.')
    graph = plot('create_plot', spec, 'variant')
    try:
        plot('render', graph)
    except Exception as exc:
        return dict(graph=graph, status='render_failed', message=str(exc))
    return dict(graph=graph, status='rendered')


def publish_outputs(packet, analysis, origin, source, label, kind='line'):
    dataset_id = packet['output_id']
    publish_table(dataset_id, analysis, origin, source)
    try:
        result = publish_bode(dataset_id, packet['title'], label, kind)
    except Exception as exc:
        result = dict(status='graph_failed', message=str(exc))
        if hasattr(exc, 'created_plot'):
            result.update(graph=exc.created_plot, graph_stage=exc.plot_stage)
    return dict(result, dataset_ids=[dataset_id])


def rational_coefficients(request, name):
    data = request[name]
    if (not isinstance(data, list) or not 1 <= len(data) <= 3
            or any(type(x) not in (int, float) or not math.isfinite(x) for x in data)):
        raise ValueError(f'Enter one to three finite real {name} coefficients in descending powers of s.')
    return [float(x) for x in data]


def signal_array(values):
    return {'kind': 'array', 'shape': [len(values), 1], 'real': np.asarray(values, dtype=float)}


def root_pairs(result, name):
    real = np.asarray(result[name + '_real']).reshape(-1)
    imag = np.asarray(result[name + '_imaginary']).reshape(-1)
    if real.shape != imag.shape or not np.isfinite(real).all() or not np.isfinite(imag).all():
        raise ValueError(f'Signal returned an unrepresentable {name} result.')
    return [[float(r), float(i)] for r, i in zip(real, imag)]


def root_text(roots):
    return ', '.join(f'{r:.9g}{i:+.9g}j' if i else f'{r:.9g}' for r, i in roots) or 'none'


def imaginary_axis_zeros(coefficients, omega):
    """Check exact zeros of a real polynomial of degree at most two at binary64 coordinates."""
    a, b, c = [Fraction(v) for v in ([0.] * (3 - len(coefficients)) + coefficients)]
    if b:
        return np.zeros(omega.size, dtype=bool)
    if not a:
        return np.full(omega.size, c == 0)
    return np.asarray([a * Fraction(float(w)) ** 2 == c for w in omega])


def inspected_stage(numerator, denominator, *, optional_dc=False):
    if not denominator[0]:
        raise ValueError('The denominator must start with a nonzero coefficient.')
    effective = next((numerator[i:] for i, value in enumerate(numerator) if value), [0.0])
    if len(effective) > len(denominator):
        raise ValueError('Choose a proper transfer with numerator degree at most the denominator degree.')
    # The Signal owner divides both polynomials by the leading denominator.
    coefficients = np.array(effective + denominator)
    with np.errstate(over='ignore', under='ignore'):
        normalized = coefficients / denominator[0]
    if not np.isfinite(normalized).all() or np.any((coefficients != 0) & (normalized == 0)):
        raise ValueError('The normalized coefficients exceed the representable range of the Signal provider.')
    model = {'kind': 'struct', 'fields': {
        'kind': {'kind': 'text', 'value': 'tf'}, 'domain': {'kind': 'text', 'value': 'continuous'},
        'numerator': signal_array(effective), 'denominator': signal_array(denominator),
    }}
    empty = {'kind': 'empty'}
    info = gxtxt_api_call('SIGNAL_API_v1', 'lti.inspect', [model, empty, empty])
    poles, zeros = root_pairs(info, 'poles'), root_pairs(info, 'zeros')
    if len(poles) != len(denominator)-1 or len(zeros) != len(effective)-1:
        raise ValueError('Signal could not resolve all polynomial roots at the declared degrees.')
    dc_gain = None
    dc_out_of_range = False
    if info['dc_gain_defined']:
        dc_gain = [float(np.asarray(info[k]).item()) for k in ('dc_gain_real', 'dc_gain_imaginary')]
        if not all(map(math.isfinite, dc_gain)):
            if not optional_dc:
                raise ValueError('Signal returned an unrepresentable DC gain.')
            dc_gain = None
            dc_out_of_range = True
    return dict(model=model, numerator=effective, denominator=denominator, poles=poles,
                zeros=zeros, stable=bool(info['stable']), dc_gain=dc_gain, dc_out_of_range=dc_out_of_range)


def stage_sweep(stage, evaluation, points, hz, omega, angular_input):
    sweep = gxtxt_api_call('SIGNAL_API_v1', evaluation, [stage['model'], points, {'kind': 'empty'}])
    if not angular_input and not np.array_equal(np.asarray(sweep['frequency_hz']).reshape(-1), hz):
        raise ValueError('The frequencies returned by Signal differ from the requested coordinates.')
    real = np.asarray(sweep['value_real']).reshape(-1)
    imag = np.asarray(sweep['value_imaginary']).reshape(-1)
    if real.shape != hz.shape or imag.shape != hz.shape or not (np.isfinite(real).all() and np.isfinite(imag).all()):
        raise ValueError('The sampled complex response exceeds the finite range of the Signal provider.')
    if imaginary_axis_zeros(stage['denominator'], omega).any():
        raise ValueError('A requested coordinate has an exact denominator zero. Select a different sweep.')
    if not np.array_equal((real == 0) & (imag == 0), imaginary_axis_zeros(stage['numerator'], omega)):
        raise ValueError('The numerical response cannot distinguish a polynomial zero from rounding or underflow at this frequency.')
    return real, imag


def exact_transfer(stage, omega):
    """Evaluate the recorded binary64 polynomials exactly to check the numerical owners."""
    def polynomial(coefficients):
        real = imaginary = Fraction(0)
        for coefficient in coefficients:
            real, imaginary = Fraction(coefficient) - omega * imaginary, omega * real
        return real, imaginary

    nr, ni = polynomial(stage['numerator'])
    dr, di = polynomial(stage['denominator'])
    norm = dr * dr + di * di
    if not norm:
        raise ValueError('An original or retained denominator vanishes at this coordinate.')
    return (nr * dr + ni * di) / norm, (ni * dr - nr * di) / norm


class UnresolvedQuotientPrecision(ValueError):
    """Numeric returned a quotient that fails the admitted source-bit tolerance."""


class UnavailableSweep(ValueError):
    """A requested coordinate lies outside the domain of this study."""


def check_quotient_domain(first, second, omega, packet):
    for coefficients, cause in ((first['denominator'], 'Stage A has a denominator zero'),
                                (second['denominator'], 'Stage B has a denominator zero'),
                                (second['numerator'], 'Stage B is zero')):
        excluded = np.flatnonzero(imaginary_axis_zeros(coefficients, omega))
        if excluded.size:
            where = packet['frequencies'][int(excluded[0])]
            raise UnavailableSweep(f"{cause} at {where} {packet['frequency_unit']}. Select a different sweep.")


def quotient_dc_range_issue(first, second):
    """Qualify the optional DC diagnostic independently of the requested positive frequencies."""
    a = Fraction(first['numerator'][-1]) * Fraction(second['denominator'][-1])
    b = Fraction(first['denominator'][-1]) * Fraction(second['numerator'][-1])
    if not b or not second['denominator'][-1]:
        return ''  # The source-domain checks report this separately.
    try:
        rounded = float(a / b)
    except OverflowError:
        return 'The DC quotient exceeds the finite binary64 range.'
    if a and rounded == 0:
        return 'The nonzero DC quotient rounds to zero in binary64.'
    for label, stage in (('A', first), ('B', second)):
        if stage['dc_out_of_range']:
            return f'Stage {label} has a nonfinite DC response from Signal.'
        gain = stage['dc_gain']
        if gain is None:
            continue
        if gain[1] != 0:
            raise ValueError('Signal returned a non-real DC gain for a real transfer model.')
        exact = Fraction(stage['numerator'][-1]) / Fraction(stage['denominator'][-1])
        if abs(Fraction(gain[0]) - exact) * 10**12 > abs(exact):
            return f'Stage {label} DC response cannot be resolved to relative precision 1e-12.'
    # Signal rounds each stage independently. Guard the actual Numeric operands
    # too, even if the exact ratio of source coefficients lies just inside range.
    if first['dc_gain'] is not None and second['dc_gain'] is not None and second['dc_gain'][0]:
        try:
            float(Fraction(first['dc_gain'][0]) / Fraction(second['dc_gain'][0]))
        except OverflowError:
            return 'The ratio of the Signal DC responses exceeds the finite binary64 range.'
    return ''


def combined_response(operation, first, second, combined, omega, values):
    """Let Numeric combine the Signal values and verify the attained response precision."""
    operands = [dict(kind='vector', value=np.asarray(column, dtype=float)) for column in values]
    result = gxtxt_api_call('NUMERIC_API_v1', 'complexBinary', [operation, *operands])
    real, imag = (np.asarray(result[k], dtype=float).reshape(-1) for k in ('real', 'imaginary'))
    if (real.shape != omega.shape or imag.shape != omega.shape
            or not np.isfinite(real).all() or not np.isfinite(imag).all()):
        raise ValueError('Numeric returned an unrepresentable combined response or an unexpected shape.')

    for w, r, i in zip(omega, real, imag):
        coordinate = Fraction(float(w))
        ar, ai = exact_transfer(first, coordinate)
        br, bi = exact_transfer(second, coordinate)
        if operation == 'divide':
            norm = br * br + bi * bi
            if not norm:
                raise ValueError('Stage B has zero response at the requested coordinate.')
            expected = ((ar * br + ai * bi) / norm, (ai * br - ar * bi) / norm)
        else:
            expected = (ar + br, ai + bi) if operation == 'add' else (ar - br, ai - bi)
        # Check both the original paths and the unreduced coefficients retained for publication.
        for er, ei in (expected, exact_transfer(combined, coordinate)):
            scale = max(abs(er), abs(ei))
            error = max(abs(Fraction(float(r)) - er), abs(Fraction(float(i)) - ei))
            if ((not scale) != (r == 0 and i == 0) or error * 10**12 > scale):
                if operation == 'divide':
                    raise UnresolvedQuotientPrecision('The response quotient cannot be resolved to relative precision 1e-12.')
                raise ValueError('The parallel response cannot resolve this cancellation to relative precision 1e-12.')
    return real, imag


def parallel_coefficient(token, field):
    """Admit the entered decimal before its spelling is lost to a float conversion."""
    if not isinstance(token, str) or not re.fullmatch(r'[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?', token):
        raise ValueError(f'{field} needs a finite decimal coefficient.')
    try:
        decimal = Decimal(token)
        value = float(decimal)
    except (InvalidOperation, OverflowError, ValueError) as exc:
        raise ValueError(f'{field} is outside the binary64 coefficient range.') from exc
    if not math.isfinite(value) or (value == 0 and not decimal.is_zero()):
        raise ValueError(f'{field} would overflow or round a nonzero coefficient to zero.')
    if decimal == decimal.to_integral_value() and Decimal.from_float(value) != decimal:
        raise ValueError(f'{field} needs an integer exactly representable in binary64.')
    return value


def decode_study_request(raw):
    packet = json.loads(raw)
    if (not isinstance(packet, dict) or packet.get('topology') != 'continuous_tf'
            or packet.get('composition') not in ('parallel_sum', 'parallel_difference', 'response_quotient')):
        return packet, None
    # The JSON decoder normally rounds a number containing a decimal point or
    # exponent immediately. Keep the four coefficient vectors' original tokens.
    literal = json.loads(raw, parse_float=str, parse_int=str)
    sources = {}
    for key, stage, tokens in (('stage_a', packet, literal),
                               ('stage_b', packet.get('second_stage'), literal.get('second_stage'))):
        if not isinstance(stage, dict):
            raise ValueError('This operation requires two transfer stages.')
        sources[key] = {}
        for field in ('numerator', 'denominator'):
            original = tokens.get(field)
            label = f'Stage {key[-1].upper()} {field}'
            if not isinstance(original, list) or not 1 <= len(original) <= 3:
                raise ValueError(f'{label} needs one to three decimal coefficients in descending powers of s.')
            stage[field] = [parallel_coefficient(v, f'{label} coefficient {i}')
                            for i, v in enumerate(original, 1)]
            sources[key][field] = original
    return packet, sources


def rational_study(packet, coefficient_inputs):
    if packet['action'] not in ('review', 'publish'):
        raise ValueError('Choose Review or Publish.')
    hz, omega = frequency_axes(packet)
    numerator = rational_coefficients(packet, 'numerator')
    denominator = rational_coefficients(packet, 'denominator')
    quotient = packet.get('composition') == 'response_quotient'
    first = inspected_stage(numerator, denominator, optional_dc=quotient)
    stages = [first]
    effective = first['numerator']
    dc_gain = first['dc_gain']
    dc_issue = ''
    composition = {}
    operations = {'parallel_sum': 'add', 'parallel_difference': 'subtract', 'response_quotient': 'divide'}
    operation = operations.get(packet.get('composition'))
    parallel = operation in ('add', 'subtract')
    if 'composition' in packet:
        if 'second_stage' not in packet or operation is None:
            raise ValueError('Choose two stages and a supported transfer operation.')
        allowed = {'action', 'request_id', 'topology', 'frequency_unit', 'frequencies', 'numerator',
                   'denominator', 'second_stage', 'composition', 'source_revision', 'output_id', 'title'}
        if set(packet) - allowed:
            raise ValueError('This transfer study accepts dimensionless continuous stages in SI time only.')
    if 'second_stage' in packet:
        raw = packet['second_stage']
        if not isinstance(raw, dict) or set(raw) != {'numerator', 'denominator'}:
            raise ValueError('Stage B requires numerator and denominator coefficients.')
        second_input = {key: rational_coefficients(raw, key) for key in ('numerator', 'denominator')}
        first_input = dict(numerator=numerator, denominator=denominator)
        if operation and any(original[field] != stage[field] for original, stage in
                            ((packet, first_input), (raw, second_input)) for field in ('numerator', 'denominator')):
            raise ValueError('Both stages require coefficients exactly representable in binary64.')
        method = 'composeContinuousCascade'
        arguments = [first_input, second_input]
        if quotient:
            method = 'composeContinuousQuotient'
        elif parallel:
            method = 'composeContinuousParallel'
            arguments.append(operation)
        product = gxtxt_api_call('MATHEMATICS_EXPLORER_API_v1', method, arguments)
        second = inspected_stage(second_input['numerator'], second_input['denominator'], optional_dc=quotient)
        stages.append(second)
        numerator = np.asarray(product['numerator']).reshape(-1).tolist()
        denominator = np.asarray(product['denominator']).reshape(-1).tolist()
        effective = np.asarray(product['effective_numerator']).reshape(-1).tolist() if operation else numerator
        composition = dict(composition=product['composition'], stage_a=first_input, stage_b=second_input,
                           coefficient_owner=product['coefficient_owner'],
                           response_composition='Product of the two original complex stage responses at each coordinate.',
                           degree_convention='Original factors before cancellation. Relative degree is undefined for a zero transfer.')
        if operation:
            # A quotient may be improper. Evaluate the original two admitted
            # models; the cross-products serve as an independent precision check.
            combined = (dict(numerator=effective, denominator=denominator) if quotient
                        else inspected_stage(effective, denominator))
            composition.update(operation=operation,
                               coefficient_inputs=coefficient_inputs,
                               coefficient_input_policy='Original decimal spellings. Integral values must be exactly representable in binary64. Other finite decimals round to nearest binary64, ties to even. Nonzero values rounding to zero are refused.',
                               response_composition='NUMERIC_API_v1/complexBinary on the two ordered original Signal responses.',
                               response_precision='Each complex response is checked against the exact input-bit stage combination and retained coefficients to relative infinity-norm error 1e-12. Exact zeros must agree.')
            if quotient:
                composition.update(domain_rule=product['domain_rule'],
                                   stage_a_denominator_roots=first['poles'],
                                   stage_b_denominator_roots=second['poles'],
                                   stage_b_numerator_roots=second['zeros'],
                                   interpretation='Ordered response ratio A/B. No causal realization or stability claim.')
            else:
                composition['coupling'] = 'Ideal common input, compatible dimensionless outputs, no mutual loading.'
        if not product['zero_function']:
            composition['relative_degree'] = int(product['relative_degree'])
        if quotient:
            dc_issue = quotient_dc_range_issue(first, second)
        if dc_issue or dc_gain is None or second['dc_gain'] is None:
            dc_gain = None
        elif quotient and (not first['denominator'][-1] or not second['denominator'][-1]
                           or not second['numerator'][-1] or not any(second['dc_gain'])):
            dc_gain = None
        elif operation:
            values = [[v] for v in dc_gain + second['dc_gain']]
            try:
                dc_real, dc_imag = combined_response(operation, first, second, combined, np.array([0.0]), values)
            except UnresolvedQuotientPrecision:
                dc_issue = 'The DC quotient cannot be resolved to relative precision 1e-12.'
                dc_gain = None
            else:
                dc_gain = [float(dc_real[0]), float(dc_imag[0])]
        else:
            value = complex(*dc_gain) * complex(*second['dc_gain'])
            if not math.isfinite(value.real) or not math.isfinite(value.imag) or (
                    value == 0 and complex(*dc_gain) != 0 and complex(*second['dc_gain']) != 0):
                raise ValueError('The cascaded DC gain exceeds the representable range.')
            dc_gain = [value.real, value.imag]
    poles = [pole for stage in stages for pole in stage['poles']]
    zero_function = not any(effective)
    zeros = [] if zero_function else [zero for stage in stages for zero in stage['zeros']]
    if parallel:
        zeros = combined['zeros']
    stable = all(stage['stable'] for stage in stages)
    if quotient:
        poles = first['poles'] + second['zeros']
        zeros = [] if zero_function else first['zeros'] + second['poles']
        stable = all(r < 0 for r, _ in poles)
    empty = {'kind': 'empty'}
    angular_input = packet['frequency_unit'] == 'rad/s'
    evaluation = 'response.evaluate' if angular_input else 'response.frequency'
    origin = dict(topology='continuous_tf', measurement='dimensionless_output_over_input',
                  numerator=numerator, effective_numerator=effective, denominator=denominator,
                  power_order='descending', laplace_variable_unit='1/s',
                  coefficient_convention='SI time in seconds; numerator and denominator use a common scale',
                  frequency_input_unit=packet['frequency_unit'], input_frequencies=packet['frequencies'],
                  roots_unit='1/s', denominator_roots=poles, numerator_roots=zeros,
                  zero_function=zero_function, all_denominator_roots_strictly_left=stable,
                  root_policy='Original polynomials; common roots are retained. No internal stability inference.',
                  dc_gain=dc_gain, dc_gain_policy='SIGNAL_API_v1/lti.inspect',
                  response_owner='SIGNAL_API_v1/' + evaluation,
                  gain_owner='SIGNAL_API_v1/frequency_metric.gain',
                  phase_convention='Principal phase in degrees; unavailable at a zero response.',
                  undefined_bode_storage='At zero magnitude gain_db is negative infinity, transfer_phase is NaN and bode_defined is 0.')
    origin.update(composition)
    if parallel:
        origin['dc_gain_policy'] = 'Original SIGNAL_API_v1/lti.inspect DC values combined by NUMERIC_API_v1/complexBinary when both are defined.'
        origin['root_policy'] = 'Poles from both original denominators; roots of combined unreduced numerator. Common factors retain their original exclusions.'
    if quotient:
        origin['measurement'] = 'stage_a_response_over_stage_b_response'
        origin['transfer_unit'] = '1'
        if dc_issue:
            origin['dc_gain_limitation'] = dc_issue
        origin['root_policy'] = 'Cross-product denominator roots are A poles and B zeros. Cross-product numerator roots include B poles, which remain excluded. Both original stage domains apply.'
        origin['dc_gain_policy'] = 'Original Signal DC responses divided by Numeric only where both are available and B is nonzero.'
    stability = 'yes' if stable else 'no'
    lines = [f'Denominator roots (1/s): {root_text(poles)}',
             'Numerator zeros: identically zero polynomial; every finite regular point is a zero.'
             if zero_function else f'Numerator roots (1/s): {root_text(zeros)}',
             f'All computed denominator roots strictly left of the imaginary axis: {stability}.',
             'Roots are reported before cancellation. Internal stability is not inferred.',
             f'DC gain: {dc_gain[0]:.9g}' if dc_gain is not None else 'DC gain unavailable under the Signal denominator check.']
    if quotient and dc_gain is None:
        lines[-1] = 'DC quotient unavailable. ' + (dc_issue or 'Both original DC responses must be defined and the divisor B must be nonzero and numerically resolved.')
    if composition:
        description = 'Ideal unilateral cascade A followed by B. Each stage retains its original poles.'
        coefficient_label = 'Unreduced cascade coefficients'
        if parallel:
            sign = '+' if operation == 'add' else '−'
            description = f'Ideal parallel A {sign} B. Both stages share the input and retain their original poles.'
            description += ' Calculations use the binary64 coefficients shown below. Publication retains their original decimal spellings.'
            coefficient_label = 'Unreduced parallel coefficients'
        elif quotient:
            description = 'Response quotient A / B. Both stages must be defined and B must be nonzero.'
            description += f" Excluded stage B denominator roots (1/s): {root_text(second['poles'])}."
            if composition.get('relative_degree', 0) < 0:
                description += ' The quotient is improper and is used for frequency evaluation only.'
            coefficient_label = 'Unreduced quotient coefficients'
        lines[:0] = [
            description,
            f"Stage A coefficients: {first_input['numerator']} / {first_input['denominator']}",
            f"Stage B coefficients: {second_input['numerator']} / {second_input['denominator']}",
            f'{coefficient_label}: {numerator} / {denominator}',
            'Relative degree: ' + str(composition.get('relative_degree', 'undefined for a zero transfer')),
        ]
    near_axis = lambda real, imag: abs(real) <= 64 * np.finfo(float).eps * max(abs(real), abs(imag), 1.0)
    if any(near_axis(r, i) for r, i in poles):
        lines.append('A computed denominator root is on or numerically close to the imaginary axis.')
    reason = ''
    columns = {}
    style = 'line'
    points = signal_array(hz)
    if angular_input:
        points = signal_array(np.zeros(omega.size))
        points['imaginary'] = omega
    try:
        # An excluded original point cannot acquire a value by cancellation.
        if quotient:
            check_quotient_domain(first, second, omega, packet)
        real, imag = stage_sweep(first, evaluation, points, hz, omega, angular_input)
        if composition:
            br, bi = stage_sweep(second, evaluation, points, hz, omega, angular_input)
        if operation:
            real, imag = combined_response(operation, first, second, combined, omega, (real, imag, br, bi))
        elif composition:
            zero = ((real == 0) & (imag == 0)) | ((br == 0) & (bi == 0))
            with np.errstate(over='ignore', under='ignore', invalid='ignore'):
                response = (real + 1j * imag) * (br + 1j * bi)
            if not np.isfinite(response).all() or not np.array_equal(response == 0, zero):
                raise ValueError('The cascaded complex response exceeds the representable range.')
            real, imag = response.real, response.imag
    except UnavailableSweep as exc:
        reason = str(exc)
    except GXTXTBridgeError as exc:
        if exc.identifier != 'GXTXT:Signal:PoleEvaluation':
            raise
        reason = 'Signal refused the sampled denominator at its numerical tolerance. Review a different frequency range.'
    else:
        magnitude = np.hypot(real, imag)
        defined = magnitude > 0
        gain, phase = np.full(hz.size, -np.inf), np.full(hz.size, np.nan)
        if not np.isfinite(magnitude).all():
            raise ValueError('The response magnitude exceeds the finite binary64 range.')
        if defined.any():
            nonzero = signal_array(real[defined])
            nonzero['imaginary'] = imag[defined]
            metric = gxtxt_api_call('SIGNAL_API_v1', 'frequency_metric.gain', [empty, nonzero, empty])
            gain[defined] = np.asarray(metric['gain_db']).reshape(-1)
            phase[defined] = np.degrees(np.arctan2(imag[defined], real[defined]))
            if not np.isfinite(gain[defined]).all():
                raise ValueError('The finite nonzero response has an unrepresentable gain.')
        else:
            reason = 'All sampled responses are zero. The Bode Graph has no finite gain or phase to publish.'
        has_axis_root = any(near_axis(r, i) and omega[0] <= i <= omega[-1] for r, i in poles + zeros)
        if has_axis_root or not defined.all() or np.any(np.abs(np.diff(phase)) > 180):
            style = 'scatter'
            lines.append('The Graph marks individual samples across an axis root, missing phase or phase jump.')
        columns = dict(frequency_hz=hz, angular_frequency=omega, transfer_real=real, transfer_imaginary=imag,
                       transfer_magnitude=magnitude, gain_db=gain, transfer_phase=phase, bode_defined=defined.astype(float))
        heading = 'Frequency (Hz)    H real    H imaginary    Gain (dB)    Phase (deg)'
        if angular_input:
            heading = 'Angular frequency (rad/s)    ' + heading
        lines.append(heading)
        for i, f in enumerate(hz):
            bode = f'{gain[i]:.8g}    {phase[i]:.8g}' if defined[i] else '−∞    undefined'
            coordinate = f'{omega[i]:.9g}    {f:.9g}' if angular_input else f'{f:.9g}'
            lines.append(f'{coordinate}    {real[i]:.8g}    {imag[i]:.8g}    {bode}')
    origin.update(graph_series_kind=style, publication_limitation=reason,
                  units=dict(frequency_hz='Hz', angular_frequency='rad/s', transfer_real='1', transfer_imaginary='1',
                             transfer_magnitude='1', gain_db='dB', transfer_phase='deg', bode_defined='1'),
                  column_sha256_le_binary64={k: sha256(v.astype('<f8').tobytes()).hexdigest() for k, v in columns.items()})
    digest = sha256(json.dumps(origin, sort_keys=True, separators=(',', ':'), allow_nan=False).encode()).hexdigest()
    if reason:
        lines.insert(0, reason)
    if packet['action'] == 'review':
        return dict(summary='\n'.join(lines), characterization=origin, publishable=not reason, source_revision=digest)
    if reason or packet.get('source_revision') != digest:
        raise ValueError(reason or 'Review the current transfer function and frequencies before publishing.')
    origin['review_sha256'] = digest
    return publish_outputs(packet, dict(columns=columns, units=origin['units']), origin,
                           'Continuous rational transfer study', 'Transfer', style)


def study(packet, coefficient_inputs):
    if packet.get('topology') == 'continuous_tf':
        return rational_study(packet, coefficient_inputs)
    analysis = response(packet)
    circuit = CIRCUITS[analysis['topology']]
    origin = {name: value for name, value in analysis.items() if name != 'columns'}
    origin['input_frequencies'] = packet['frequencies']
    origin['component_units'] = dict(R_ohm='Ohm', L_H='H', C_F='F')
    origin['phase_convention'] = circuit['phase_convention']
    origin['column_sha256_le_binary64'] = {
        name: sha256(np.asarray(values, dtype='<f8').tobytes()).hexdigest()
        for name, values in analysis['columns'].items()
    }
    origin['gain_phase_owner'] = 'SIGNAL_API_v1/frequency_metric.gain'
    serialized = json.dumps(origin, sort_keys=True, allow_nan=False, separators=(',', ':')).encode()
    digest = sha256(serialized).hexdigest()
    if packet['action'] == 'review':
        columns = analysis['columns']
        count = len(columns['frequency_hz'])
        summary = (f"{count} samples from {columns['frequency_hz'][0]:.8g} to "
                   f"{columns['frequency_hz'][-1]:.8g} Hz\n"
                   f"Input impedance magnitude: {min(columns['impedance_magnitude']):.8g} to "
                   f"{max(columns['impedance_magnitude']):.8g} Ohm\n"
                   f"{circuit['label']} gain (20 log10 |{circuit['ratio']}|): {min(columns['gain_db']):.8g} to "
                   f"{max(columns['gain_db']):.8g} dB\n"
                   f"{circuit['label']} phase is continuous across this sweep, in degrees.")
        return dict(analysis, summary=summary, source_revision=digest)
    if packet['action'] != 'publish' or packet.get('source_revision') != digest:
        raise ValueError('Review the current circuit and frequencies before publication.')
    origin['review_sha256'] = digest
    return publish_outputs(packet, analysis, origin, circuit['source'], circuit['label'])


gxtxt_parameter_declare('study_request', 'string', required=True)
packet, coefficient_inputs = decode_study_request(base64.b64decode(gxtxt_context()['parameters']['study_request'], validate=True))
result = study(packet, coefficient_inputs)
result.update(action=packet['action'], request_id=packet['request_id'])
wire = json.dumps(result, allow_nan=False, separators=(',', ':')).encode()
print('GXTXT_RLC_STUDY ' + base64.b64encode(wire).decode('ascii'), flush=True)
