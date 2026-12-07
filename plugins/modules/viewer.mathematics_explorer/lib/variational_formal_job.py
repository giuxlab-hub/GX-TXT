"""Review and store a declared quadratic Function using its public provider."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
from decimal import Decimal, InvalidOperation
from fractions import Fraction
import hashlib
import json
import re

import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare

API = 'MATHEMATICAL_MODEL_PROVIDER_API_v1'
PROVIDER = 'function.variational_quadratic_v1'


def exact_decimal(value):
    if not isinstance(value, str) or len(value) > 80:
        raise ValueError('Enter a bounded finite decimal value.')
    try:
        decimal = Decimal(value)
    except InvalidOperation as exc:
        raise ValueError('Enter a finite decimal value.') from exc
    if not decimal.is_finite() or abs(decimal.adjusted()) > 100:
        raise ValueError('Enter a finite decimal value with exponent between -100 and 100.')
    number = Fraction(decimal)
    if number.denominator == 1:
        return number, dict(kind='integer', decimal=str(number.numerator))
    return number, dict(kind='rational', numerator=str(number.numerator), denominator=str(number.denominator))


def run(request):
    action = request['action']
    if action not in ('review', 'publish'):
        raise ValueError('Unknown declared Function action.')
    label = request['coordinate']
    kind = request['model_kind']
    if kind not in ('lagrangian', 'hamiltonian'):
        raise ValueError('Choose Lagrangian or Hamiltonian.')
    reserved = {'m', 'k'} | ({'v', 'L'} if kind == 'lagrangian' else {'p', 'H'})
    if not re.fullmatch(r'[A-Za-z][A-Za-z0-9_]{0,31}', label) or label in reserved:
        raise ValueError('Choose a distinct coordinate label beginning with an ASCII letter.')
    mass, mass_value = exact_decimal(request['mass'])
    _, stiffness_value = exact_decimal(request['stiffness'])
    if mass <= 0:
        raise ValueError('Mass must be positive.')
    recipe = dict(kind=kind, coordinate_label=label, mass_kg=mass_value, stiffness_n_per_m=stiffness_value)
    raw = json.dumps(dict(recipe=recipe), ensure_ascii=False, allow_nan=False).encode()
    constructed = gxtxt_api_call(API, 'construct_declared_function',
                                 [PROVIDER, np.frombuffer(raw, dtype=np.uint8).reshape(-1, 1)])
    proof = constructed['receipt']
    data = constructed['function_uint8']
    carrier = data.tobytes(order='F')
    digest = hashlib.sha256(carrier).hexdigest()
    if proof['provider_id'] != PROVIDER or proof['carrier_sha256'] != digest:
        raise ValueError('The constructed Function carrier failed identity verification.')
    context = gxtxt_api_call(API, 'construction_context', [PROVIDER])
    binding = context['provider']
    if binding['provider_id'] != PROVIDER:
        raise ValueError('The provider binding changed.')
    document = json.loads(carrier[64:])
    symbols = document['symbols']
    expected_ids = ['q', 'v', 'm', 'k', 'L'] if kind == 'lagrangian' else ['q', 'p', 'm', 'k', 'H']
    expected_units = ['m', 'm/s', 'kg', 'kg/s^2', 'kg*m^2/s^2'] if kind == 'lagrangian' else ['m', 'kg*m/s', 'kg', 'kg/s^2', 'kg*m^2/s^2']
    if (document['provider'] != binding or [row['id'] for row in symbols] != expected_ids or
            [row['type']['unit']['unit_id'] for row in symbols] != expected_units or
            symbols[0]['label'] != label or symbols[0]['role'] != 'free_input' or
            [row['value']['value'] for row in document['parameters']] != [mass_value, stiffness_value] or
            proof['declared_formula_scale'] != '1' or proof['root_to_declared_unit_ratio'] != '1/1000' or
            proof['complete_definition_box_proved'] is not True or proof['numeric_samples_evaluated'] != 0):
        raise ValueError('The declared Function differs from the reviewed model, units or scale proof.')
    review_identity = dict(recipe=recipe, provider=binding,
                           unit_fingerprint=context['unit_context']['fingerprint_sha256'],
                           semantic_rule_id=context['semantic_rule_id'], profile_sha256=context['profile_sha256'],
                           recipe_schema_id=context['recipe_schema_id'], recipe_schema_sha256=context['recipe_schema_sha256'])
    revision = hashlib.sha256(json.dumps(review_identity, sort_keys=True, separators=(',', ':'),
                                         ensure_ascii=False, allow_nan=False).encode()).hexdigest()
    result = dict(action=action, request_id=request['request_id'], dataset='', source_revision=revision)
    if action == 'review':
        notation = document['notation']['latex']['display']
        formula = (f'L({label}, v) = (m·v² − k·{label}²)/2' if kind == 'lagrangian'
                   else f'H({label}, p) = (p²/m + k·{label}²)/2')
        result['summary'] = '\n'.join((
            formula,
            f"Coordinate: {label} (m); {'v (m/s)' if kind == 'lagrangian' else 'p (kg*m/s)'}. Output: kg*m^2/s^2 (joules).",
            f"Fixed mass: {request['mass']} kg; fixed stiffness: {request['stiffness']} kg/s^2 (N/m).",
            'A declared Function; no trajectory or motion has been solved.',
            'The Function Viewer presents the stored canonical expression and source details.',
            '', 'Canonical carrier LaTeX:', notation))
        return result
    if revision != request['source_revision']:
        raise ValueError('The declared Function changed. Review it again before storing.')
    target = request['output_id']
    published = gxtxt_api_call(API, 'publish_function', [PROVIDER, data,
                                dict(dataset_id=target, label=request['title'])])
    if published['dataset_id'] != target or published['sha256'] != digest:
        raise ValueError('The published Function differs from the constructed carrier. Inspect the Job receipt.')
    result.update(status='function_stored', dataset_ids=[target])
    return result


gxtxt_parameter_declare('study_request', 'string', required=True)
request = json.loads(base64.b64decode(gxtxt_context()['parameters']['study_request'], validate=True))
answer = json.dumps(run(request), ensure_ascii=False, allow_nan=False).encode()
print('GXTXT_VARIATIONAL_FORMAL ' + base64.b64encode(answer).decode(), flush=True)
