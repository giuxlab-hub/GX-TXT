% Private supervised launcher for the original typed Numeric catalog.
% SPDX-License-Identifier: GPL-3.0-or-later
args = argv();
if (numel(args) != 7), error('GXTXT:Numeric:FiniteRuntime', 'Incomplete finite runtime request'); endif
module_dir = fileparts(fileparts(mfilename('fullpath')));
root = fullfile(module_dir, '..', '..', '..');
core_octave = fullfile(root, 'core', 'octave');
if (!strcmp(canonicalize_file_name(args{1}), canonicalize_file_name(fullfile(core_octave, 'gxtxt_scientific_provider_worker_v1.m'))) || ...
    !strcmp(args{2}, 'gxtxt_numeric_catalog_call_v1') || !strcmp(canonicalize_file_name(args{3}), module_dir))
    error('GXTXT:Numeric:FiniteRuntime', 'The fixed Numeric transport or catalog owner changed');
endif
addpath(core_octave, fullfile(core_octave, 'io'), fullfile(core_octave, 'units'), fullfile(module_dir, 'runtime'), fullfile(module_dir, 'api', 'octave'));
config = gxtxt_ini_read(args{6});
observation = gxtxt_numeric_retained_guard_v1('begin', config);
gxtxt_scientific_provider_worker_main_v1(args(2:5));
receipt = gxtxt_numeric_retained_guard_v1('finish', config, observation);
gxtxt_scientific_result_write_v1(args{7}, struct('gxtxt_retained_runtime', receipt), true);
