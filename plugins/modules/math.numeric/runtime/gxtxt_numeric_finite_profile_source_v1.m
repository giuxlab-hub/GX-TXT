% Resolve source-labelled Octave profiler entries for the fixed typed finite launcher.
% The existing runtime observer verifies these paths and their full file bytes.
% SPDX-License-Identifier: GPL-3.0-or-later
function actual = gxtxt_numeric_finite_profile_source_v1(functions, index)
  actual = '';
  name = functions(index).FunctionName;
  anonymous = regexp(name, '^anonymous@(/[^\r\n]+):[0-9]+:[0-9]+$', 'tokens', 'once');
  if (!isempty(anonymous))
    actual = canonicalize_file_name(anonymous{1});
    return;
  endif
  parents = {functions(functions(index).Parents).FunctionName};
  if (strcmp(name, 'validsetargs'))
    for k = 1:numel(parents)
      owner = parents{k};
      if (any(strcmp(owner, {'union', 'intersect', 'setdiff', 'setxor', 'ismember'})))
        candidate = canonicalize_file_name(fullfile(fileparts(which(owner)), 'private', 'validsetargs.m'));
        if (!isempty(candidate))
          if (!isempty(actual) && !strcmp(actual, candidate))
            error('GXTXT:Numeric:RetainedRuntime', 'Ambiguous executed source for the Octave private set helper');
          endif
          actual = candidate;
        endif
      endif
    endfor
  elseif (strcmp(name, 'base64encode') && isequal(parents, {'gxtxt_scientific_result_write_v1>write_node'}))
    actual = canonicalize_file_name(which('matlab.net.base64encode'));
  endif
endfunction
