% math.numeric private one-shot worker used by NUMERIC_API_v1 Tcl binding.
% SPDX-License-Identifier: GPL-3.0-or-later
this_file=mfilename('fullpath');
runtime_dir=fileparts(this_file);
module_dir=fileparts(runtime_dir);
modules_dir=fileparts(module_dir);
plugins_dir=fileparts(modules_dir);
package_root=fileparts(plugins_dir);
addpath(runtime_dir);
addpath(fullfile(module_dir,'api','octave'));
addpath(fullfile(package_root,'core','octave'));
addpath(fullfile(package_root,'core','octave','analysis'));
addpath(fullfile(package_root,'core','octave','io'));
addpath(fullfile(package_root,'core','octave','units'));
addpath(fullfile(package_root,'core','octave','util'));
args=argv();
if (isequal(args, {'--array-session'}))
  % Host-owned data-only protocol. A request still uses the original INI
  % decoder, dispatcher, numerical provider and response writer.
  fprintf(1,'GXTXT_ARRAY_SESSION_V1 READY\n');fflush(stdout);
  while (true)
    % Octave line reads on a pipe may block until EOF. Read an exact
    % byte count instead; the frame is bounded and contains only data paths.
    header=fread(stdin,8,'*char').';
    if (isempty(header)),break;endif
    if (numel(header)!=8||isempty(regexp(header,'^[0-9a-f]{8}$','once'))),exit(2);endif
    count=hex2dec(header);
    if (count<1||count>16384),exit(2);endif
    bytes=fread(stdin,count,'*uint8');
    if (numel(bytes)!=count),exit(2);endif
    fields=strsplit(native2unicode(bytes.','UTF-8'),sprintf('\n'),'collapsedelimiters',false);
    if (numel(fields)!=3),exit(2);endif
    serial=fields{1};request=fields{2};response=fields{3};
    if (isempty(request)||isempty(response)||isempty(regexp(serial,'^[1-9][0-9]*$','once'))),exit(2);endif
    status=gxtxt_numeric_worker_main({'--request',request,'--response',response},true);
    fprintf(1,'GXTXT_ARRAY_SESSION_V1 %s %d\n',serial,status);fflush(stdout);
  endwhile
else
  gxtxt_numeric_worker_main(args);
endif
