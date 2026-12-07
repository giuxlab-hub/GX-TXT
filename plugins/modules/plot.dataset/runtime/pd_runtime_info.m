function info=pd_runtime_info(cfg)
% Resolve the dedicated 3D source/bindings/metadata for plot.dataset.
% 2D scientific bindings are resolved exclusively through Graph Series API v1.
% SPDX-License-Identifier: GPL-3.0-or-later
  info=struct();
  [series,has_z]=pd_graph_series_defs(cfg,'plot.dataset.xyz');
  info.xyz_series=[];
  if(has_z)
    if(isempty(series)),error('plot.dataset: no enabled 3D series');endif
    for k=1:numel(series)
      if(isempty(series(k).z_variable_id)),error("plot.dataset: assign a Z variable to series '%s' or disable it",series(k).series_id);endif
    endfor
    info.xyz_series=series;
  endif
  info.session=strtrim(gxtxt_ini_get(cfg,'runtime.session',''));
  info.source_path=strtrim(gxtxt_ini_get(cfg,'analysis_source.primary.path',''));
  if(isempty(info.source_path)),info.source_path=strtrim(gxtxt_ini_get(cfg,'dataset.path',''));endif
  info.dataset_id=strtrim(gxtxt_ini_get(cfg,'analysis_source.primary.dataset_id',''));
  if(isempty(info.dataset_id)),info.dataset_id=strtrim(gxtxt_ini_get(cfg,'dataset.id',''));endif
  info.dataset_kind=strtrim(gxtxt_ini_get(cfg,'analysis_source.primary.kind',''));
  if(isempty(info.dataset_kind)),info.dataset_kind=strtrim(gxtxt_ini_get(cfg,'dataset.kind',''));endif
  % CORE 0.9.7.22 still requires a primary Analysis Source for the Standard
  % Module lifecycle. It is used here only by the current 3D binding model;
  % 2D data loading is driven by Graph Series Dataset IDs and Variable IDs.
  if(isempty(info.xyz_series)&&!isempty(info.source_path)&&exist(info.source_path,'file')!=2)
    error('plot.dataset: canonical primary source file is missing: %s',info.source_path);
  endif
  info.x=pd_binding(cfg,'x');info.y=pd_binding(cfg,'y');info.z=pd_binding(cfg,'z');
  info.family=pd_binding(cfg,'family');info.color=pd_binding(cfg,'color');
  info.x_meta=pd_meta(cfg,info.x);info.y_meta=pd_meta(cfg,info.y);info.z_meta=pd_meta(cfg,info.z);
  info.family_meta=pd_meta(cfg,info.family);info.color_meta=pd_meta(cfg,info.color);
  for role={'x','y','z','family','color'}
    name=role{1};meta=info.([name '_meta']);id='';
    if(isfield(meta,'variable_id')),id=meta.variable_id;endif
    info.([name '_variable_id'])=id;
  endfor
endfunction

function v=pd_binding(cfg,role)
  q=strtrim(gxtxt_ini_get(cfg,['bindings.' role],''));
  if(isempty(q)||strcmpi(q,'auto')||strcmpi(q,'none')),v='';return;endif
  dot=find(q=='.',1);
  if(!isempty(dot))
    src=q(1:dot-1);if(!strcmp(src,'primary')),error('plot.dataset: 3D binding %s must use primary source, got %s',role,q);endif
    v=q(dot+1:end);
  else v=q;endif
endfunction

function m=pd_meta(cfg,varname)
  m=struct('found',false,'source_id','primary','dataset_id','','name',varname,'unit','','semantic_role','','value_kind','','value_format','','time_reference','','time_origin','','original_header','','source_column','');
  if(isempty(varname)),return;endif
  try
    [u,r,q]=gxtxt_analysis_source_variable_meta(cfg,'primary',varname);m=q;m.unit=strtrim(u);m.semantic_role=strtrim(r);
  catch;m.name=varname;end_try_catch
  % Preserve the authoritative dimensional schema in this consumer projection.
  m.rank=1;m.shape=[];m.dimension_ids={};
  if(!isfield(m,'variable_id')),return;endif
  n=str2double(gxtxt_ini_get(cfg,'analysis_source.primary.variable_count','0'));
  for i=1:n
    prefix=sprintf('analysis_source.primary.variable.%d.',i);
    if(!strcmp(gxtxt_ini_get(cfg,[prefix 'variable_id'],''),m.variable_id)),continue;endif
    m.rank=str2double(gxtxt_ini_get(cfg,[prefix 'rank'],'1'));
    m.shape=str2double(strsplit(gxtxt_ini_get(cfg,[prefix 'shape'],''),';'));
    m.dimension_ids=strsplit(gxtxt_ini_get(cfg,[prefix 'dimension_ids'],''),';');break;
  endfor
endfunction
