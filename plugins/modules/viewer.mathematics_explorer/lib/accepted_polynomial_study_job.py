"""Render one admitted saved Curve Fitter study through the ordinary Session Job."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
import json

from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare


def summary(study):
    x_unit, y_unit = study['coordinate_unit'], study['response_unit']
    lower, upper = study['interval']
    status = study['status'].replace('_', ' ').capitalize()
    identity = study['identity']
    training_lower, training_upper = study['evaluation_receipt']['training_domain']
    lines = [
        f"{study['dataset_id']} · scientific revision {identity['scientific_revision']}",
        f"{status} on [{lower}, {upper}] {x_unit}.",
        f"Training interval [{training_lower}, {training_upper}] {x_unit}.",
        "Bounded numerical candidates. Finite sampling does not establish completeness.",
    ]
    for row in study['candidates']:
        qualified = ' · outside training' if row['training_extrapolation'] else ''
        lines.append(f"{row['kind'].replace('_', ' ')}: {row['x']} {x_unit} → {row['response']} {y_unit}{qualified}")
        if 'original_residual_verified' in row and not row['original_residual_verified']:
            lines.append('The original fitted response exceeds the requested root residual tolerance.')
        if 'original_tangent' in row:
            lines.append(f"Original model tangent: {row['original_tangent']} {y_unit}/{x_unit}")
    lines.append('Interval endpoints:')
    for row in study['endpoints']:
        qualified = ' · outside training' if row['training_extrapolation'] else ''
        lines.append(f"{row['x']} {x_unit} → {row['response']} {y_unit}{qualified}")
    for failure in study['solver']['failures']:
        lines.append(f"Solver: {failure}")
    return '\n'.join(lines)


def integral_summary(study):
    integral = study['integral']
    lower, upper = study['interval']
    x_unit, y_unit = study['coordinate_unit'], study['response_unit']
    unit = integral['unit']
    count = integral['outside_training_sample_count']
    return '\n'.join((
        f"{study['dataset_id']} · scientific revision {study['identity']['scientific_revision']}",
        f"Signed trapezoidal estimate on [{lower}, {upper}] {x_unit}: {integral['value']} {unit}.",
        f"Integrated fitted response ({y_unit}) over its original predictor ({x_unit}).",
        f"{integral['fine']['sample_count']} fine samples, {integral['coarse']['sample_count']} coarse samples.",
        f"Observed refinement difference {integral['refinement_difference']} {unit}.",
        "The difference provides neither an error bound nor a fit uncertainty estimate.",
        f"Fine samples outside the fit training interval: {count}.",
    ))


def shape_summary(study):
    lower, upper = study['interval']
    x_unit = study['coordinate_unit']
    unit = study['second_derivative_unit']
    derivative_unit = f"({unit['numerator']}) / ({unit['denominator']})²"
    samples, curvature = study['samples'], study['curvature']
    lines = [
        f"{study['dataset_id']} · scientific revision {study['identity']['scientific_revision']}",
        f"Analytic second derivative of the retained fit on [{lower}, {upper}] {x_unit}.",
        f"{len(samples['x'])} samples. Second derivative Unit {derivative_unit}.",
        f"Second derivative range [{min(samples['second_derivative']):.8g}, {max(samples['second_derivative']):.8g}].",
        f"Samples outside training: {sum(samples['training_extrapolation'])}.",
    ]
    if curvature['status'] == 'evaluated':
        lines.append(f"Unsigned curvature in the explicit equal-scale Euclidean metric (Unit 1). "
                     f"Sample range [{min(samples['curvature']):.8g}, {max(samples['curvature']):.8g}].")
    elif curvature['reason'] == 'equal_scale_euclidean_requires_two_unit_1_axes':
        lines.append('Metric curvature is unavailable. The equal-scale Euclidean metric requires two canonical Unit 1 axes.')
    else:
        lines.append('Select the explicit equal-scale Euclidean metric to evaluate curvature on these Unit 1 axes.')
    if study['candidates']:
        lines.append('Inflection candidate intervals with opposite sampled concavity:')
    else:
        lines.append('No sampled concavity reversal in the chosen interval.')
    for row in study['candidates']:
        left, right = row['interval']
        first, second = row['second_derivative']
        qualified = ' · extends outside training' if row['training_extrapolation'] else ''
        lines.append(f"[{left:.8g}, {right:.8g}] {x_unit}, "
                     f"second derivative {first:.8g} → {second:.8g} {derivative_unit}{qualified}")
    lines.append('Finite sampling does not establish completeness or an exact inflection coordinate.')
    return '\n'.join(lines)


def pair_summary(study):
    x_unit, y_unit = study['coordinate_unit'], study['response_unit']
    left, right = study['sources']
    lower, upper = study['interval']
    qualification = study['qualification'].replace('_',' ')
    solver = study['solver']
    tolerances = solver['options']
    lines = [
        f"{left['dataset_id']} (revision {left['scientific_identity']['scientific_revision']}) and "
        f"{right['dataset_id']} (revision {right['scientific_identity']['scientific_revision']})",
        f"{study['status'].replace('_',' ').capitalize()} on [{lower}, {upper}] {x_unit}.",
        f"{qualification.capitalize()}. Finite sampling does not establish completeness.",
        f"Displayed predictor and response Units are from {left['dataset_id']}.",
        f"Coordinate tolerance: {tolerances['x_tolerance']} {x_unit}. "
        f"Response residual tolerance: {tolerances['response_tolerance']} {y_unit}.",
    ]
    for title,key in (('Candidates','candidates'), ('Interval endpoints','endpoints')):
        if not study[key]:
            continue
        lines.append(title+':')
        for row in study[key]:
            text = f"{row['x']} {x_unit}: left {row['left_response']} {y_unit}, right {row['right_response']} {y_unit}"
            text += f", residual {row['residual']} {y_unit}"
            if row['left_training_extrapolation']:
                text += ' · left outside training'
            if row['right_training_extrapolation']:
                text += ' · right outside training'
            if key == 'candidates' and not row['original_residual_verified']:
                text += ' · residual exceeds tolerance'
            lines.append(text)
    if study['left_units'] != study['right_units']:
        lines.append(f"Right fit originally uses {' / '.join(study['right_units'])}. "
                     "The original Unit Registry converted its predictor and ordinate proportionally.")
    if solver['failures']:
        lines.append('Original solver warnings:')
        lines.extend(str(failure) for failure in solver['failures'])
    # Bound only presentation. The typed report retains original evidence.
    rendered = '\n'.join(lines).encode('utf-8')
    if len(rendered)>16384:
        return rendered[:16000].decode('utf-8',errors='ignore')+'\nSee the complete typed Study report in the Job log.'
    return rendered.decode('utf-8')


gxtxt_parameter_declare('study_request', 'string', required=True)
request = json.loads(base64.b64decode(gxtxt_context()['parameters']['study_request'], validate=True))
assert request['action']=='review'
dataset = request['dataset']
arguments = request['study']
api='MATHEMATICAL_MODEL_PROVIDER_API_v1'
if 'second' in request:
    second=request['second']
    study=gxtxt_api_call(api,'study_accepted_polynomial_intersections',[dataset,second,arguments])
    assert study['schema']=='gxtxt.accepted-polynomial.intersections.v1'
    left,right=study['sources']
    assert (left['dataset_id'],right['dataset_id'])==(dataset,second)
    assert left['dataset_revision']==arguments['expected_left_revision']
    assert right['dataset_revision']==arguments['expected_right_revision']
    report=dict(action=request['action'],request_id=request['request_id'],dataset=dataset,second=second,
                source_revision=left['dataset_revision'],second_revision=right['dataset_revision'],summary=pair_summary(study),study=study)
else:
    study=gxtxt_api_call(api,'study_accepted_polynomial',[dataset,arguments])
    assert study['schema']=='gxtxt.accepted-polynomial.study.v1'
    assert study['dataset_id']==dataset and study['dataset_revision']==arguments['expected_dataset_revision']
    assert study['mode']==arguments['mode']
    render = {'integral': integral_summary, 'shape': shape_summary}.get(study['mode'], summary)
    rendered = render(study)
    report=dict(action=request['action'],request_id=request['request_id'],dataset=dataset,
                source_revision=study['dataset_revision'],summary=rendered,study=study)
payload = json.dumps(report,ensure_ascii=False,allow_nan=False,separators=(',', ':')).encode()
print('GXTXT_ACCEPTED_POLYNOMIAL_STUDY ' + base64.b64encode(payload).decode('ascii'),flush=True)
