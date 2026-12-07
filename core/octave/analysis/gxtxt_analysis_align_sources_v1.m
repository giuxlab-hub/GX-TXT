% SPDX-License-Identifier: GPL-3.0-or-later
% Public Scientific Analysis Definition API v1 canonical-source alignment.
% This adapter owns source reading, units and strict policy. It delegates the
% actual matches and interpolation to the existing shared alignment kernel.
function A=gxtxt_analysis_align_sources_v1(cfg,request)
  if(ischar(cfg)),cfg=gxtxt_ini_read(cfg);endif
  if(!isstruct(request)||numel(request)!=1),error('GXTXT:AnalysisAlign','Alignment request must be a scalar struct');endif
  addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))),'units'));
  left=req(request,'left_role');right=req(request,'right_role');
  if(strcmp(left,right)),error('GXTXT:AnalysisAlign','Choose two distinct source roles');endif
  lx=req(request,'left_x');rx=req(request,'right_x');ry=req(request,'right_y');
  if(strcmp(rx,ry)),error('GXTXT:AnalysisAlign','Right coordinate and response must be distinct');endif
  lg=opt(request,'left_group','');rg=opt(request,'right_group','');
  grouped=!isempty(lg)||!isempty(rg);
  if(grouped&&(isempty(lg)||isempty(rg)||strcmp(lg,lx)||any(strcmp(rg,{rx,ry})))),error('GXTXT:AnalysisAlign','Supply two distinct group bindings or neither');endif
  ld=runtime_required(cfg,['analysis_source.' left '.dataset_id']);
  rd=runtime_required(cfg,['analysis_source.' right '.dataset_id']);
  if(strcmp(ld,rd)),error('GXTXT:AnalysisAlign','Choose two distinct canonical Datasets');endif
  lp=gxtxt_table_stream_v3_decode(runtime_required(cfg,['analysis_source.' left '.revision_base64']));
  rp=gxtxt_table_stream_v3_decode(runtime_required(cfg,['analysis_source.' right '.revision_base64']));
  nl=source_count(cfg,left);nr=source_count(cfg,right);
  if(nl*nr>50000000),error('GXTXT:AnalysisAlign','Alignment work budget exceeded (left rows * right rows > 50000000)');endif
  method=req(request,'method');extrap=req(request,'extrapolation');missing=req(request,'nonfinite');
  tol=opt(request,'tolerance',[]);
  if(!any(strcmp(method,{'exact','nearest','linear'}))||!any(strcmp(extrap,{'forbid','nearest','linear'}))||!any(strcmp(missing,{'error','omit'}))),error('GXTXT:AnalysisAlign','Invalid alignment method or policy');endif
  if((strcmp(method,'exact')&&!strcmp(extrap,'forbid'))||(strcmp(method,'nearest')&&strcmp(extrap,'linear'))),error('GXTXT:AnalysisAlign','Extrapolation policy is incompatible with alignment method');endif
  if(!isempty(tol)&&(!isnumeric(tol)||!isreal(tol)||!isscalar(tol)||!isfinite(tol)||tol<0)),error('GXTXT:AnalysisAlign','Tolerance must be finite and nonnegative or empty');endif
  lm=variable_meta(cfg,left,lx);rm=variable_meta(cfg,right,rx);ym=variable_meta(cfg,right,ry);
  require_coordinate(lm);require_coordinate(rm);
  if(!any(strcmp(ym.dtype,{'float32','float64'}))||!strcmp(ym.value_kind,'number')||!strcmp(ym.time_reference,'elapsed')||!isempty(ym.time_origin)||isempty(ym.unit)),error('GXTXT:AnalysisAlign','Right response requires an ordinary real floating-point variable with a declared unit');endif
  coordmode=req(request,'coordinate_mode');origin_policy=req(request,'time_origin_policy');
  if(!any(strcmp(coordmode,{'coordinate','elapsed_time'}))||!any(strcmp(origin_policy,{'require_common_origin','confirm_shared_zero'}))),error('GXTXT:AnalysisAlign','Invalid coordinate or time-origin policy');endif
  li={lx};ri={rx,ry};
  if(grouped)
    lgm=variable_meta(cfg,left,lg);rgm=variable_meta(cfg,right,rg);
    if(!strcmp(lgm.dtype,rgm.dtype)||!strcmp(lgm.unit,rgm.unit)||!strcmp(lgm.value_kind,rgm.value_kind)),error('GXTXT:AnalysisAlign','Group bindings must have identical dtype, unit and value kind');endif
    if(!any(strcmp(lgm.dtype,{'string','bool','int8','int16','int32','int64','uint8','uint16','uint32','uint64','float32','float64'}))),error('GXTXT:AnalysisAlign','Unsupported group dtype');endif
    li{end+1}=lg;ri{end+1}=rg;
  endif
  L=read_columns(cfg,left,li,nl);R=read_columns(cfg,right,ri,nr);
  tx=double(L{1}(:));sx=double(R{1}(:));sy=double(R{2}(:));
  % Canonical elapsed_time values from Table Stream are already seconds.
  lu=lm.unit;ru=rm.unit;common_origin='';
  if(strcmp(coordmode,'elapsed_time'))
    if(!strcmp(lm.time_reference,'elapsed')||!strcmp(rm.time_reference,'elapsed')||strcmp(lm.semantic_role,'absolute_time')||strcmp(rm.semantic_role,'absolute_time')),error('GXTXT:AnalysisAlign','Absolute time references require prior explicit normalization');endif
    if(!gxtxt_unit_compatible(lu,'s')||!gxtxt_unit_compatible(ru,'s')),error('GXTXT:AnalysisAlign','Elapsed-time alignment requires time-compatible units');endif
    if(strcmp(lm.value_kind,'elapsed_time')),lu='s';endif
    if(strcmp(rm.value_kind,'elapsed_time')),ru='s';endif
    if(!isempty(lm.time_origin)&&strcmp(lm.time_origin,rm.time_origin))
      common_origin=lm.time_origin;
    elseif(isempty(lm.time_origin)&&isempty(rm.time_origin)&&strcmp(origin_policy,'confirm_shared_zero'))
      common_origin='user_confirmed_common_zero';
    else
      error('GXTXT:AnalysisAlign','Elapsed-time origins differ or are undeclared; normalize explicitly or confirm a shared zero only when both origins are absent');
    endif
    work='s';
  else
    if(!strcmp(lm.value_kind,'number')||!strcmp(rm.value_kind,'number')||!strcmp(lm.time_reference,'elapsed')||!strcmp(rm.time_reference,'elapsed')||!isempty(lm.time_origin)||!isempty(rm.time_origin)||any(strcmp(lm.semantic_role,{'elapsed_time','absolute_time'}))||any(strcmp(rm.semantic_role,{'elapsed_time','absolute_time'}))),error('GXTXT:AnalysisAlign','Use elapsed-time mode for temporal coordinates; absolute references are not normalized implicitly');endif
    work=lu;
  endif
  if(!gxtxt_unit_compatible(lu,work)||!gxtxt_unit_compatible(ru,work)),error('GXTXT:AnalysisAlign','Coordinate units are incompatible: %s and %s',lu,ru);endif
  original_target_finite=isfinite(tx);original_source_finite=isfinite(sx);
  tx=gxtxt_unit_convert(tx,lu,work);sx=gxtxt_unit_convert(sx,ru,work);
  if(any(original_target_finite&!isfinite(tx))||any(original_source_finite&!isfinite(sx))),error('GXTXT:AnalysisAlign','Coordinate conversion overflow');endif
  good=isfinite(sx)&isfinite(sy);
  if(strcmp(missing,'error')&&any(!good)),error('GXTXT:AnalysisAlign','Right coordinates or response contain nonfinite values; choose omit explicitly');endif
  if(strcmp(missing,'error')&&any(!isfinite(tx))),error('GXTXT:AnalysisAlign','Left coordinates contain nonfinite values; choose omit explicitly');endif
  tg=[];sg=[];
  if(grouped)
    tg=L{2};sg=R{3};validate_groups(tg);validate_groups(sg);
    if(double(numel(unique(tg)))*nl+double(numel(unique(sg)))*nr>50000000),error('GXTXT:AnalysisAlign','Alignment group work budget exceeded');endif
  endif
  % Strict option is opt-in. The legacy executor still calls with eight args.
  k=gxtxt_analysis_op_align(tx,sx,sy,method,tol,extrap,tg,sg,true);
  a=int64(-ones(nl,1));b=a;
  hit=isfinite(k.source_indices(:,1));a(hit)=int64(k.source_indices(hit,1)-1);
  hit=isfinite(k.source_indices(:,2));b(hit)=int64(k.source_indices(hit,2)-1);
  A=struct('api_version',1,'x',tx,'y',k.values,'status',{k.status},'reason',{k.reason},'target_row_ordinal',uint64((0:nl-1)'), ...
    'source_row_a',a,'source_row_b',b,'source_dataset_ids',{{ld,rd}},'expected_source_revisions',{{ld,lp;rd,rp}},'x_unit',work,'y_unit',ym.unit);
  if(grouped),A.group=tg;A.group_dtype=lgm.dtype;A.group_unit=lgm.unit;endif
  A.receipt=struct('schema','gxtxt.analysis.align_sources.v1','left_dataset_id',ld,'right_dataset_id',rd,'left_revision_sha256',hash('sha256',lp),'right_revision_sha256',hash('sha256',rp), ...
    'left_x',lx,'right_x',rx,'right_y',ry,'left_group',lg,'right_group',rg,'grouped',grouped,'method',method,'tolerance',tol,'extrapolation',extrap,'nonfinite',missing, ...
    'coordinate_mode',coordmode,'time_origin_policy',origin_policy,'common_time_origin',common_origin,'left_declared_unit',lm.unit,'right_declared_unit',rm.unit,'left_numeric_unit',lu,'right_numeric_unit',ru,'working_unit',work,'response_unit',ym.unit, ...
    'left_rows',nl,'right_rows',nr,'right_omitted_pairs',sum(!good),'invalid_left_coordinates',sum(!isfinite(tx)),'valid_rows',sum(strcmp(k.status,'valid')),'warning_rows',sum(strcmp(k.status,'warning')),'unavailable_rows',sum(strcmp(k.status,'unavailable')), ...
    'row_identity','zero_based_original_rows_minus_one_unavailable','uncertainty_policy','aligned_response_is_derived_no_independence_or_uncertainty_propagation');
endfunction

function v=opt(s,k,d),v=d;if(isfield(s,k)),v=s.(k);endif;endfunction
function v=req(s,k),v=opt(s,k,'');if(!ischar(v)||isempty(strtrim(v))),error('GXTXT:AnalysisAlign','Missing alignment setting %s',k);endif;v=strtrim(v);endfunction
function v=runtime_required(cfg,k),v=strtrim(gxtxt_ini_get(cfg,k,''));if(isempty(v)),error('GXTXT:AnalysisAlign','Missing prepared source field %s',k);endif;endfunction
function n=source_count(cfg,role)
  n=str2double(runtime_required(cfg,['analysis_source.' role '.row_count']));
  if(!isfinite(n)||n!=fix(n)||n<1||n>1000000),error('GXTXT:AnalysisAlign','Each source requires 1 to 1000000 known rows');endif
endfunction
function m=variable_meta(cfg,role,id)
  n=str2double(runtime_required(cfg,['analysis_source.' role '.variable_count']));
  for i=1:n
    p=sprintf('analysis_source.%s.variable.%d.',role,i);
    if(strcmp(gxtxt_ini_get(cfg,[p 'variable_id'],''),id))
      m=struct();
      for k={'dtype','unit','value_kind','semantic_role','time_origin','time_reference'}
        m.(k{1})=strtrim(gxtxt_ini_get(cfg,[p k{1}],''));
      endfor
      if(isempty(m.time_reference)),m.time_reference='elapsed';endif
      return;
    endif
  endfor
  error('GXTXT:AnalysisAlign','Unknown canonical Variable ID %s.%s',role,id);
endfunction
function require_coordinate(m)
  if(!any(strcmp(m.dtype,{'float32','float64'}))||!any(strcmp(m.value_kind,{'number','elapsed_time'}))||isempty(m.unit)),error('GXTXT:AnalysisAlign','Coordinates require real float32/64 with declared units');endif
endfunction
function vals=read_columns(cfg,role,ids,n)
  S=gxtxt_table_stream_open_source(cfg,role,ids,65536,struct('numeric_transport','auto'));
  blocks=cell(1,numel(ids));for j=1:numel(ids),blocks{j}={};endfor
  count=0;
  unwind_protect
    if(S.row_count!=n),error('GXTXT:AnalysisAlign','Source size differs from prepared runtime');endif
    while(!S.eof)
      [S,C]=gxtxt_table_stream_next(S);
      if(C.nrows<1),continue;endif
      count+=C.nrows;if(count>n),error('GXTXT:AnalysisAlign','Source size changed during read');endif
      for j=1:numel(ids),blocks{j}{end+1}=C.values{j}(:);endfor
    endwhile
  unwind_protect_cleanup
    S=gxtxt_table_stream_close(S);
  end_unwind_protect
  if(count!=n),error('GXTXT:AnalysisAlign','Incomplete source read');endif
  vals=cell(1,numel(ids));for j=1:numel(ids),vals{j}=vertcat(blocks{j}{:});endfor
endfunction
function validate_groups(v)
  if(iscell(v))
    if(any(!cellfun(@ischar,v))||any(cellfun(@isempty,v))),error('GXTXT:AnalysisAlign','Empty or invalid group identity');endif
  elseif(isnumeric(v)||islogical(v))
    if(!isreal(v)||any(!isfinite(v))),error('GXTXT:AnalysisAlign','Nonfinite group identity');endif
  else error('GXTXT:AnalysisAlign','Unsupported group values');
  endif
endfunction
