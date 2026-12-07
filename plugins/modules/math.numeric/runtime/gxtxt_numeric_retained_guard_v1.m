% Private original-Numeric observation; no alternate numerical evaluator.
% SPDX-License-Identifier: GPL-3.0-or-later
function out = gxtxt_numeric_retained_guard_v1(action, cfg, previous)
  if (nargin < 3), previous = struct(); endif
  switch (action)
    case 'begin'
      expected_json = gxtxt_ini_get(cfg, 'retained_profile_guard.expected_functions', '');
      expected = jsondecode(expected_json);
      initial = observe('before', cfg, {}, expected);
      % Record actual executed owners in this original one-shot child.
      profile('clear');
      profile('on');
      out = struct('initial', initial, 'expected', expected, 'pid', getpid());
    case 'finish'
      profile('off');
      information = profile('info');
      if (numel(information.FunctionTable) > 4096)
        error('GXTXT:Numeric:RetainedRuntimeBudget', 'Executed-source observation exceeds its bound');
      endif
      executed = {};
      for k = 1:numel(information.FunctionTable)
        name = information.FunctionTable(k).FunctionName;
        % Operator labels originate in the engine profiler, never source data.
        if (!isempty(regexp(name, '^(binary|prefix|postfix) ', 'once'))), continue; endif
        % Numeric indexing's end token is an engine operation, not a file
        % function. Retained inputs contain no user-defined object classes.
        if (strcmp(name, 'end')), continue; endif
        owner = regexp(name, '^[^>]+', 'match', 'once');
        if (exist(owner, 'builtin') == 5), continue; endif
        if (strcmp(gxtxt_ini_get(cfg, 'retained_profile_guard.finite_typed', ''), '1'))
          actual = gxtxt_numeric_finite_profile_source_v1(information.FunctionTable, k);
          if (!isempty(actual)), executed{end+1} = actual; continue; endif
        endif
        located = which(owner);
        actual = canonicalize_file_name(located);
        if (isempty(actual))
          error('GXTXT:Numeric:RetainedRuntime', 'Executed function has no admitted source: %s', name);
        endif
        executed{end+1} = actual;
      endfor
      current = observe('after', cfg, sort(unique(executed)), previous.expected);
      if (getpid() != previous.pid || !strcmp(previous.initial.backend_sha256, current.backend_sha256))
        error('GXTXT:Numeric:RetainedRuntime', 'Original child/profile identity changed');
      endif
      out = struct('schema', 'gxtxt.numeric.retained-runtime-receipt.v1',
                   'backend_sha256', current.backend_sha256, 'child_pid', getpid(),
                   'before_sha256', previous.initial.observation_sha256,
                   'after_sha256', current.observation_sha256,
                   'executed_source_count', current.executed_source_count,
                   'loaded_library_count', current.loaded_library_count,
                   'actual_child_runtime_checked', true);
    otherwise
      error('GXTXT:Numeric:RetainedRuntime', 'Unsupported private runtime observation');
  endswitch
endfunction

function result = observe(phase, cfg, executed, expected)
  python = gxtxt_ini_get(cfg, 'retained_profile_guard.python_executable', '');
  backend = gxtxt_ini_get(cfg, 'retained_profile_guard.backend_path', '');
  backend_sha = gxtxt_ini_get(cfg, 'retained_profile_guard.backend_sha256', '');
  control = gxtxt_ini_get(cfg, 'retained_profile_guard.control_path', '');
  if (isempty(python) || isempty(backend) || isempty(control) ||
      isempty(regexp(backend_sha, '^[a-f0-9]{64}$', 'once')))
    error('GXTXT:Numeric:RetainedRuntime', 'Missing original-owner runtime observation controls');
  endif
  actual = struct();
  names = fieldnames(expected);
  for k = 1:numel(names)
    name = names{k};
    actual.(name) = canonicalize_file_name(which(name));
    if (strncmp(expected.(name), 'external:octave:', 16))
      [~, base, ~] = fileparts(actual.(name));
      if (isempty(actual.(name)) || !strcmp(base, name))
        error('GXTXT:Numeric:RetainedRuntime', 'External Octave function is unavailable: %s', name);
      endif
    elseif (!strcmp(actual.(name), expected.(name)))
      error('GXTXT:Numeric:RetainedRuntime', 'Original function resolves to another owner: %s', name);
    endif
  endfor
  request = struct('schema', 'gxtxt.numeric.runtime-observation.v1', 'phase', phase,
                   'resolved_files', {executed}, 'expected_functions', actual,
                   'working_directory', pwd(), 'search_path', path(), 'target_pid', getpid());
  encoded = jsonencode(request);
  if (numel(encoded) > 1048576)
    error('GXTXT:Numeric:RetainedRuntimeBudget', 'Original runtime control exceeds its bound');
  endif
  % This path belongs to the original Numeric invocation's temporary resources.
  channel = fopen(control, 'wb');
  if (channel < 0), error('GXTXT:Numeric:RetainedRuntime', 'Runtime control is unavailable'); endif
  unwind_protect
    fwrite(channel, encoded, 'char');
  unwind_protect_cleanup
    fclose(channel);
  end_unwind_protect
  root = fileparts(fileparts(fileparts(fileparts(fileparts(mfilename('fullpath'))))));
  observer = fullfile(root, 'core', 'python', 'gxtxt_numeric_runtime_observer_v1.py');
  % exec keeps the fixed observer's parent equal to this waiting Numeric child.
  command = ['exec ' quoted(python) ' -I -B ' quoted(observer) ' --pid ' num2str(getpid()) ...
             ' --backend ' quoted(backend) ' --sha256 ' quoted(backend_sha) ...
             ' --control ' quoted(control)];
  [status, response] = system(command);
  if (numel(response) > 65536)
    error('GXTXT:Numeric:RetainedRuntimeBudget', 'Original runtime response exceeds its bound');
  endif
  result = jsondecode(response);
  if (status != 0 || !result.ok || result.target_pid != getpid() ||
      !strcmp(result.backend_sha256, backend_sha) || !result.actual_child_runtime_checked)
    error('GXTXT:Numeric:RetainedRuntime', 'Original child runtime observation was refused');
  endif
endfunction

function out = quoted(value)
  % POSIX single-quote escaping for fixed original-owner paths, not user code.
  out = [char(39) strrep(value, char(39), [char(39) char(34) char(39) char(34) char(39)]) char(39)];
endfunction
