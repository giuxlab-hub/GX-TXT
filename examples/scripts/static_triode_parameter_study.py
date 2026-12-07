# SPDX-License-Identifier: GPL-3.0-or-later
"""Registered GX-TXT Python example for a fixed-voltage 6BX7-GT parameter study.

Declare MATHEMATICAL_MODEL_PROVIDER_API_v1@1 and NUMERIC_API_v1@1 in the
Script Library. Select the published static Koren Function in the parameters.
"""
import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare

api = 'MATHEMATICAL_MODEL_PROVIDER_API_v1'
gxtxt_parameter_declare('function_dataset', 'string', default='e01_koren_static_function',
                        description='Published static Koren Function Dataset ID')
dataset_id = gxtxt_context()['parameters']['function_dataset']
source = gxtxt_api_call(api, 'read_dataset_function', [dataset_id])['receipt']
if not source.get('static_triode_parameter_study_available'):
    raise ValueError('Select a static Koren Function that admits parameter studies.')

# Each row holds plate and grid voltages in that order. Both stay fixed.
points = np.array([[100.0, -5.0]], dtype=np.float64)
request = dict(coordinate_ids=['vak', 'vgk'], coordinate_units=['V', 'V'],
               points_xy=points, study={'kind': 'local_sensitivity'})
local = gxtxt_api_call(api, 'study_static_triode_parameters', [dataset_id, request])
if (source['carrier_sha256'], source['dataset_revision']) != (
        local['dataset']['carrier_sha256'], local['dataset']['dataset_revision']):
    raise ValueError('The selected Function changed before the study completed.')

samples = local['samples']
print(f"Fixed electrodes: plate 100 V, grid -5 V. Dataset {dataset_id}, carrier SHA-256 {source['carrier_sha256']}")
print(f"Nominal current {samples['currents_mA'][0, 0]:.9g} mA")
print('Baseline voltage is ' + ('inside' if np.asarray(samples['inside_training_hull']).item()
                                else 'outside') + ' the original training hull.')
for j, name in enumerate(samples['study']['parameter_ids']):
    if samples['derivative_resolved'][0, j]:
        slope = samples['jacobian'][0, j]
        print(f"{name}: {slope:.9g} mA per normalized coefficient unit")
    else:
        print(f"{name}: derivative unavailable at this numerical resolution")

# The Numeric API can also probe the installed model directly. Its result
# identifies the evaluator and coefficients. The call above additionally binds
# its result to the selected Dataset's revision and carrier.
sweep = {'kind': 'sweep', 'parameter_id': 'mu', 'values': np.array([10., 12.])}
raw = gxtxt_api_call('NUMERIC_API_v1', 'koren_static_parameter_study', [points, sweep, 30000])
mu = raw['metadata']['parameter_ids'].index('mu')
for j, value in enumerate(raw['arrays']['theta'][:, mu]):
    label = 'nominal' if j == 0 else 'probe'
    current = raw['arrays']['currents_mA'][0, j]
    resolved = raw['arrays']['current_resolved'][0, j]
    text = f"{current:.9g} mA" if resolved else 'current numerically unresolved'
    print(f"{label} mu={value:.9g}: {text}")
