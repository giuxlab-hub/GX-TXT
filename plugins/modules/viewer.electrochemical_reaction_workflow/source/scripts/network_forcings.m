function [frozen,net]=network_forcings(net,inputs,review)
% One Job-start capture through existing admitted public Dataset owners.
% No source read occurs inside a rate/ODE callback. No interpolation is owned here.
  frozen={};if !isfield(net,'forcings')||isempty(net.forcings),return;endif
  specs=entries(net.forcings);if numel(specs)>8,error('Network:Forcing','At most eight named forcings are supported');endif
  updated=specs;ids={};
  for k=1:numel(specs)
    s=specs{k};fields(s,{'id','dataset_id','time_variable_id','value_variable_id','namespace','row_start','row_count','method','extrapolation','clock'});
    if !ischar(s.id)||isempty(regexp(s.id,'^[A-Za-z][A-Za-z0-9_]{0,47}$','once'))||any(strcmp(s.id,[ids,{'t','V','pi','e'}])),error('Network:Forcing','Invalid, duplicate or reserved forcing symbol');endif;ids{end+1}=s.id;
    for q={'dataset_id','time_variable_id','value_variable_id'},v=s.(q{1});if !ischar(v)||isempty(v)||numel(v)>512||any(v<32),error('Network:Forcing','Bounded logical Dataset and Variable IDs are required');endif;endfor
    if strcmp(s.time_variable_id,s.value_variable_id),error('Network:Forcing','Time and forcing value must be distinct Variables');endif
    if !ischar(s.namespace)||numel(s.namespace)>512||any(s.namespace<32),error('Network:Forcing','Invalid logical namespace');endif
    integer(s.row_start,0,flintmax,'source row start');integer(s.row_count,2,65536,'source row count');
    if !strcmp(s.method,'linear')||!strcmp(s.extrapolation,'error')||!strcmp(s.clock,'elapsed'),error('Network:Forcing','Forcings require explicit linear interpolation, domain error and unchanged elapsed clock');endif
    alias=['forcing_' s.id];if !isfield(inputs,alias),error('Network:Forcing','Forcing requires its actual admitted Dataset input alias');endif
    b=inputs.(alias);fields(b,{'dataset_id','namespace','revision'});
    if !strcmp(b.dataset_id,s.dataset_id)||(!isempty(s.namespace)&&!strcmp(b.namespace,s.namespace)),error('Network:Forcing','Admitted source identity/namespace differs from the selected forcing');endif
    live_revision=hash('sha256',b.revision);
    binding=struct('id',s.id,'dataset_id',s.dataset_id,'time_variable_id',s.time_variable_id,'value_variable_id',s.value_variable_id,'namespace',b.namespace,'row_start',s.row_start,'row_count',s.row_count,'method',s.method,'extrapolation',s.extrapolation,'clock',s.clock);binding_sha=hash('sha256',jsonencode(binding));
    if !review
      if !isfield(s,'source_pin'),error('Network:ForcingReview','Review Dataset inputs and read the completed Job result before integrating');endif
      fields(s.source_pin,{'review_revision_sha256','canonical_sha256','schema_sha256','value_unit','binding_sha256'});
      if !strcmp(s.source_pin.review_revision_sha256,live_revision)||!strcmp(s.source_pin.binding_sha256,binding_sha),error('Network:ForcingStale','Forcing source changed or Session carrier moved; explicitly rebind and review it');endif
    endif
    before=gxtxt_api_call('DATASET_VIEWER_API_v1','reference',{struct('dataset_id',s.dataset_id)});
    token=gxtxt_api_call('TABLE_STREAM_API_v3','open_dataset',{s.dataset_id,{s.time_variable_id,s.value_variable_id},min(4096,s.row_count),struct('start',s.row_start,'count',s.row_count)});
    unwind_protect
      meta=gxtxt_api_call('TABLE_STREAM_API_v3','metadata',{token});vars=entries(meta.variables);
      tx=variable(vars,s.time_variable_id);vy=variable(vars,s.value_variable_id);
      numeric_schema(tx);numeric_schema(vy);
      if !strcmp(tx.semantic_role,'elapsed_time')||!strcmp(tx.time_reference,'elapsed')||!isempty(tx.time_origin),error('Network:ForcingClock','Time Variable must explicitly declare elapsed_time, elapsed reference and no origin; no clock shift is inferred');endif
      if !isequal(tx.dimension_ids,vy.dimension_ids),error('Network:Forcing','Time/value Variables must share the same row dimension');endif
      x=[];y=[];
      while true
        c=gxtxt_api_call('TABLE_STREAM_API_v3','next',{token});
        % Public Tcl scalar metadata may travel as text; numeric arrays remain typed.
        c.nrows=wire_integer(c.nrows,0,min(4096,s.row_count),'chunk row count');c.eof=wire_integer(c.eof,0,1,'chunk eof');
        if c.nrows==0&&!c.eof,error('Network:Forcing','Nonterminal empty source chunk is invalid');endif
        if c.nrows>0
          xx=c.values.(s.time_variable_id);yy=c.values.(s.value_variable_id);
          if !isnumeric(xx)||!isnumeric(yy)||!isreal(xx)||!isreal(yy)||numel(xx)!=c.nrows||numel(yy)!=c.nrows||any(!isfinite(double(xx(:))))||any(!isfinite(double(yy(:)))),error('Network:Forcing','Forcing rows must contain finite real scalar values without missing data');endif
          if (isinteger(xx)&&any(abs(double(xx(:)))>=2^53))||(isinteger(yy)&&any(abs(double(yy(:)))>=2^53)),error('Network:Forcing','Integer input cannot be represented exactly as binary64');endif
          if isfield(c,'columns'),for col=entries(c.columns),v=col{1};if isfield(v,'missing_mask')&&any(v.missing_mask(:)),error('Network:Forcing','Missing forcing observations are not supported');endif;endfor;endif
          x=[x;double(xx(:))];y=[y;double(yy(:))];
          if numel(x)>s.row_count,error('Network:Forcing','Source exceeded its declared bounded row window');endif
        endif
        if c.eof,break;endif
      endwhile
    unwind_protect_cleanup
      gxtxt_api_call('TABLE_STREAM_API_v3','close',{token});
    end_unwind_protect
    if numel(x)!=s.row_count||numel(y)!=s.row_count,error('Network:Forcing','Complete declared source row window is required');endif
    converted=network_numeric('expression_evaluate','a',struct('a',x),struct('a',tx.unit),struct('output_unit','s'));x=converted.values(:);
    % Parse/check response units while preserving their declared numeric basis.
    converted=network_numeric('expression_evaluate','a',struct('a',y),struct('a',vy.unit),struct('output_unit',vy.unit));y=converted.values(:);
    if any(diff(x)<=0),error('Network:Forcing','Elapsed source times must be strictly increasing; sorting/rounding/deduplication is forbidden');endif
    after=gxtxt_api_call('DATASET_VIEWER_API_v1','reference',{struct('dataset_id',s.dataset_id)});
    if !strcmp(before.sha256,after.sha256)||!strcmp(before.dataset_id,s.dataset_id),error('Network:ForcingStale','Source payload changed during forcing capture');endif
    schema=struct('time',tx,'value',vy);schema_sha=hash('sha256',jsonencode(schema));
    if !review&&(!strcmp(s.source_pin.canonical_sha256,before.sha256)||!strcmp(s.source_pin.schema_sha256,schema_sha)||!strcmp(s.source_pin.value_unit,vy.unit)),error('Network:ForcingStale','Source payload/schema differs from the reviewed forcing');endif
    pin=struct('review_revision_sha256',live_revision,'canonical_sha256',before.sha256,'schema_sha256',schema_sha,'value_unit',vy.unit,'binding_sha256',binding_sha);
    s.namespace=b.namespace;s.source_pin=pin;updated{k}=s;
    snapshot=struct('id',s.id,'time_s',x,'values',y,'unit',vy.unit,'source',s,'admitted_revision',b.revision,'namespace',b.namespace,'time_schema',tx,'value_schema',vy,'method','linear','extrapolation','error','clock','elapsed','row_mapping','original_zero_based_contiguous_rows_no_alignment',...
      'time_values_sha256',array_sha(x),'forcing_values_sha256',array_sha(y));
    frozen{end+1}=snapshot;
  endfor
  net.forcings=updated;
endfunction
function out=entries(x),if iscell(x),out=x;elseif isstruct(x),out=arrayfun(@(q)q,x,'UniformOutput',false);elseif isempty(x),out={};else,error('Network:Forcing','Forcings/schema must be structured arrays');endif;endfunction
function fields(x,names),if !isstruct(x)||numel(x)!=1,error('Network:Forcing','Forcing binding must be one object');endif;for n=names,if !isfield(x,n{1}),error('Network:Forcing','Missing forcing field %s',n{1});endif;endfor;endfunction
function integer(x,lo,hi,label),if !isnumeric(x)||!isscalar(x)||!isfinite(x)||x<lo||x>hi||x!=fix(x),error('Network:Forcing','Invalid exact %s',label);endif;endfunction
function v=variable(vars,id),found={};for q=vars,if strcmp(q{1}.variable_id,id),found{end+1}=q{1};endif;endfor;if numel(found)!=1,error('Network:Forcing','Stable Variable ID is absent or ambiguous');endif;v=found{1};endfunction
function numeric_schema(v)
  fields(v,{'variable_id','unit','value_kind','dtype','dimension_ids','time_reference','time_origin','semantic_role','value_format'});
  if !strcmp(v.value_kind,'number')||!any(strcmp(v.dtype,{'float64','float32','int8','int16','int32','int64','uint8','uint16','uint32','uint64'}))||isempty(v.unit)||!isempty(v.value_format),error('Network:Forcing','Ordinary numeric scalar row Variables with explicit linear units are required');endif
endfunction
function h=array_sha(x),h=hash('sha256',reshape(num2hex(double(x(:))).',1,[]));endfunction

function v=wire_integer(v,lo,hi,label),if ischar(v),v=str2double(v);endif;integer(v,lo,hi,label);endfunction
