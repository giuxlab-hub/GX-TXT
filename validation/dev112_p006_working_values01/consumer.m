% One normal public Octave consumer; opaque whole values are ordinary Structs.
1;
function emit_value(fid,row)
 fputs(fid,[jsonencode(row) sprintf('\n')]);fflush(fid);
endfunction
cases=jsondecode(fileread('__CASES__'));
assert(!exist('__OUTPUT__','file'));fid=fopen('__OUTPUT__','w');assert(fid>=0);
unwind_protect
 if(any(strcmp(cases(1).api,{'VIEWER_GUI_HOST_API_v1','VIEWER_COMPONENT_DEMO_API_v1'})))
  gxtxt_api_require({'VIEWER_GUI_HOST_API_v1@1:viewer_gui_host','VIEWER_COMPONENT_DEMO_API_v1@1:CORE'});
 else
 gxtxt_api_require({'MATHEMATICS_EXPLORER_API_v1@1:viewer.mathematics_explorer', ...
   'OCR_LAYOUT_API_v1@1:CORE','TABLE_EXTRACTOR_API_v1@1:CORE', ...
   'REPLICATE_VIEWER_API_v1@1:viewer.replicate_curve_analysis','SCIENTIFIC_RECIPE_API_v1@1:scientific_recipe'});
 endif
 emit_value(fid,struct('event','context','value',gxtxt_context()));
 for k=1:numel(cases)
  c=cases(k);emit_value(fid,struct('event','before','id',c.id));
  args=c.opaque_args;
  if(isempty(args)),args={};endif
  if(isstruct(args)),args=num2cell(args);endif
  try
   value=gxtxt_api_call(c.api,c.operation,args);
   row=struct('event','after','id',c.id,'ok',true);if(isfield(c,'result_kind')&&strcmp(c.result_kind,'bytes'))
    assert(isa(value,'uint8'));data=value(:);
    path=fullfile(fileparts('__OUTPUT__'),['m_' c.id '.bin']);assert(!exist(path,'file'));bf=fopen(path,'wb');assert(bf>=0);fwrite(bf,data,'uint8');fclose(bf);
    row.value=struct('sha256',hash('sha256',char(data.')),'byte_count',numel(data));
   elseif(ischar(value))
    row.value_utf8_hex=lower(reshape(dec2hex(unicode2native(value,'UTF-8'),2).',1,[]));
   else row.value=value;endif
   row.type=class(value);emit_value(fid,row);
  catch err
   emit_value(fid,struct('event','after','id',c.id,'ok',false,'identifier',err.identifier,'message',err.message));
  end_try_catch
 endfor
 emit_value(fid,struct('event','complete','cases',numel(cases)));
unwind_protect_cleanup
 fclose(fid);
end_unwind_protect
