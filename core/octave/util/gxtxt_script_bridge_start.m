function gxtxt_script_bridge_start(runtime_config_path, execution_metadata)
% Start OCTAVE_SCRIPT_BRIDGE_API_v1 for one module runner execution.
% SPDX-License-Identifier: GPL-3.0-or-later
  % Official module launchers can admit the util directory without its parent.
  % The Bridge owns its installed CORE codecs; never depend on a user's
  % .octaverc or an incidental path left by another module.
  core_directory = fileparts(fileparts(mfilename('fullpath')));
  if (exist(fullfile(core_directory, 'gxtxt_string_wire_v1.m'), 'file') != 2)
    error('GXTXT:ScriptBridge:Dependency', ...
      'The installed CORE String wire codec gxtxt_string_wire_v1.m is missing');
  endif
  addpath(core_directory);
  gxtxt_script_bridge_internal('start',runtime_config_path,execution_metadata);
endfunction
