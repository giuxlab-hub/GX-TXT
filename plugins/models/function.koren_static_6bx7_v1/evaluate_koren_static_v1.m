% Fixed managed Koren adapter. The original installed model does the evaluation.
% SPDX-License-Identifier: GPL-3.0-or-later
args = argv();
if (numel(args) != 1)
  error('GXTXT:Koren:Protocol', 'One private evaluation directory is required.');
endif
root = args{1};
addpath(root, '-begin');
model = fullfile(root, 'triode_koren_v1.m');
if (!strcmp(which('triode_koren_v1'), model))
  error('GXTXT:Koren:SourceChanged', 'The held original evaluator is unavailable.');
endif
input = fopen(fullfile(root, 'input.bin'), 'rb', 'ieee-le');
if (input < 0)
  error('GXTXT:Koren:Protocol', 'The held binary64 input is unavailable.');
endif
unwind_protect
  count = fread(input, 1, '*uint32');
  if (numel(count) != 1 || count < 1 || count > 4096)
    error('GXTXT:Koren:Budget', 'The fixed static evaluator requires one to 4096 ordered points.');
  endif
  theta = fread(input, [5, 1], '*double');
  points = fread(input, [count, 2], '*double');
  if (numel(theta) != 5 || !isequal(size(points), [double(count), 2]) || ...
      any(!isfinite([theta; points(:)])) || !isempty(fread(input, 1, '*uint8')))
    error('GXTXT:Koren:Protocol', 'The held operands are not complete finite binary64 arrays.');
  endif
unwind_protect_cleanup
  fclose(input);
end_unwind_protect
values = triode_koren_v1(theta, points(:, 1), points(:, 2));
if (!isa(values, 'double') || !isreal(values) || !isequal(size(values), [double(count), 1]) || ...
    any(!isfinite(values)) || any(values < 0))
  error('GXTXT:Koren:Result', 'The original evaluator returned an invalid current column.');
endif
output = fopen(fullfile(root, 'output.bin'), 'wb', 'ieee-le');
if (output < 0)
  error('GXTXT:Koren:Protocol', 'The result resource is unavailable.');
endif
unwind_protect
  if (fwrite(output, values, 'double') != count)
    error('GXTXT:Koren:Protocol', 'The result resource could not retain every current.');
  endif
unwind_protect_cleanup
  fclose(output);
end_unwind_protect
