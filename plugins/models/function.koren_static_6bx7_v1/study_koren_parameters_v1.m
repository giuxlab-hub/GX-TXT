% Fixed parameter study protocol for the original installed Koren evaluator.
% SPDX-License-Identifier: GPL-3.0-or-later
args = argv();
if (numel(args) != 1)
  error('GXTXT:Koren:Protocol', 'One private parameter study directory is required.');
endif
root = args{1};
addpath(root, '-begin');
if (!strcmp(which('triode_koren_v1'), fullfile(root, 'triode_koren_v1.m')))
  error('GXTXT:Koren:SourceChanged', 'The held original evaluator is unavailable.');
endif

input = fopen(fullfile(root, 'input.bin'), 'rb', 'ieee-le');
if (input < 0)
  error('GXTXT:Koren:Protocol', 'The held parameter study input is unavailable.');
endif
unwind_protect
  shape = fread(input, 2, 'uint32');
  if (numel(shape) != 2 || any(shape < 1) || shape(2) > 129 || prod(shape) > 4096)
    error('GXTXT:Koren:Budget', 'The voltage and parameter grid exceeds the admitted size.');
  endif
  [points, points_read] = fread(input, [shape(1), 2], '*double');
  [theta, theta_read] = fread(input, [shape(2), 5], '*double');
  if (points_read != shape(1)*2 || theta_read != shape(2)*5 || ...
      !isequal(size(points), [shape(1), 2]) || !isequal(size(theta), [shape(2), 5]) || ...
      any(!isfinite(points(:))) || any(!isfinite(theta(:))) || !isempty(fread(input, 1, '*uint8')))
    error('GXTXT:Koren:Protocol', 'Expected complete voltage pairs and five coefficients per design row.');
  endif
unwind_protect_cleanup
  fclose(input);
end_unwind_protect

currents = zeros(shape(1), shape(2));
for variant = 1:shape(2)
  values = triode_koren_v1(theta(variant, :), points(:, 1), points(:, 2));
  if (!isa(values, 'double') || !isreal(values) || !isequal(size(values), [shape(1), 1]) || ...
      any(!isfinite(values)) || any(values < 0))
    error('GXTXT:Koren:Result', 'The original model returned an invalid current column.');
  endif
  currents(:, variant) = values;
endfor
output = fopen(fullfile(root, 'output.bin'), 'wb', 'ieee-le');
if (output < 0)
  error('GXTXT:Koren:Protocol', 'Cannot open the parameter study result.');
endif
unwind_protect
  if (fwrite(output, currents, 'double') != numel(currents))
    error('GXTXT:Koren:Protocol', 'Cannot write the complete parameter study result.');
  endif
unwind_protect_cleanup
  fclose(output);
end_unwind_protect
