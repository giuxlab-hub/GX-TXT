% SPDX-License-Identifier: GPL-3.0-or-later
% Registered GX-TXT Octave example for a fixed-voltage 6BX7-GT parameter study.
% Declare MATHEMATICAL_MODEL_PROVIDER_API_v1@1 and NUMERIC_API_v1@1 in the
% Script Library. Select the published static Koren Function in the parameters.
api = 'MATHEMATICAL_MODEL_PROVIDER_API_v1';
gxtxt_parameter_declare('function_dataset', 'string', 'default', 'e01_koren_static_function', ...
                        'description', 'Published static Koren Function Dataset ID');
context = gxtxt_context();
dataset_id = context.parameters.function_dataset;
opened = gxtxt_api_call(api, 'read_dataset_function', {dataset_id});
if (!isfield(opened.receipt, 'static_triode_parameter_study_available') || ...
    !opened.receipt.static_triode_parameter_study_available)
  error('Select a static Koren Function that admits parameter studies.');
endif

% Each row holds plate and grid voltages in that order. Both stay fixed.
points = [100, -5];
request = struct('coordinate_ids', {{'vak'; 'vgk'}}, 'coordinate_units', {{'V'; 'V'}}, ...
                 'points_xy', points, 'study', struct('kind', 'local_sensitivity'));
local = gxtxt_api_call(api, 'study_static_triode_parameters', {dataset_id, request});
if (!strcmp(local.dataset.carrier_sha256, opened.receipt.carrier_sha256) || ...
    !strcmp(local.dataset.dataset_revision, opened.receipt.dataset_revision))
  error('The selected Function changed before the study completed.');
endif

samples = local.samples;
fprintf('Fixed electrodes: plate 100 V, grid -5 V. Dataset %s, carrier SHA-256 %s\n', dataset_id, local.dataset.carrier_sha256);
fprintf('Nominal current %.9g mA\n', samples.currents_mA(1, 1));
location = 'outside';
if (samples.inside_training_hull(1)), location = 'inside'; endif
fprintf('Baseline voltage is %s the original training hull.\n', location);
for j = 1:numel(samples.study.parameter_ids)
  name = samples.study.parameter_ids{j};
  if (samples.derivative_resolved(1, j))
    fprintf('%s: %.9g mA per normalized coefficient unit\n', name, samples.jacobian(1, j));
  else
    fprintf('%s: derivative unavailable at this numerical resolution\n', name);
  endif
endfor

% The Numeric API can also probe the installed model directly. Its result
% identifies the evaluator and coefficients. The call above additionally binds
% its result to the selected Dataset's revision and carrier.
sweep = struct('kind', 'sweep', 'parameter_id', 'mu', 'values', [10; 12]);
raw = gxtxt_api_call('NUMERIC_API_v1', 'koren_static_parameter_study', {points, sweep, 30000});
mu = find(strcmp(raw.metadata.parameter_ids, 'mu'));
for j = 1:rows(raw.arrays.theta)
  label = 'probe';
  if (j == 1), label = 'nominal'; endif
  if (raw.arrays.current_resolved(1, j))
    fprintf('%s mu=%.9g: %.9g mA\n', label, raw.arrays.theta(j, mu), raw.arrays.currents_mA(1, j));
  else
    fprintf('%s mu=%.9g: current numerically unresolved\n', label, raw.arrays.theta(j, mu));
  endif
endfor
