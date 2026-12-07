% SPDX-License-Identifier: GPL-3.0-or-later
% Configuration adapter only: all data processing/publication is CORE-owned.
function dataset_transform_main(config_path,preview_path)
  if(nargin<2),preview_path='';endif
  cfg=gxtxt_ini_read(config_path);
  outdir=required(cfg,'runtime.output_dir');
  op=required(cfg,'config.operation');
  if(strcmp(op,'transpose_table'))
    transpose_table(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'split_intervals'))
    split_intervals(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'pivot_wide_long'))
    pivot_wide_long(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'pivot_long_wide'))
    pivot_long_wide(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'grouped_aggregation'))
    grouped_aggregation(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'group_rows'))
    group_rows(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'duplicate_rows'))
    duplicate_rows(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'missing_values'))
    missing_values(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'lag_lead'))
    lag_lead(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'add_identifiers'))
    add_identifiers(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'align_by_coordinate'))
    align_by_coordinate(cfg,outdir,preview_path);return;
  endif
  if(strcmp(op,'resample_grid'))
    resample_grid(cfg,outdir,preview_path);return;
  endif
  if(strcmp(op,'polar_coordinates'))
    polar_coordinates(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'smooth_curve'))
    smooth_curve(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'log_variables'))
    log_variables(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'baseline_correct'))
    baseline_correct(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'transform_xy'))
    transform_xy(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'calibrate_variables'))
    calibrate_variables(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'convert_units'))
    convert_units(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'combine_selection'))
    combine_selection(cfg,config_path,outdir,preview_path);return;
  endif
  if(any(strcmp(op,{'merge_columns','join_by_key'})))
    merge_columns(cfg,config_path,outdir,preview_path,op);return;
  endif
  if(any(strcmp(op,{'reverse_rows','reverse_range','reverse_sequence'})))
    reverse_rows(cfg,config_path,outdir,preview_path,op);return;
  endif
  if(strcmp(op,'sort_rows'))
    sort_rows(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'rename_reorder'))
    rename_reorder(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'subset_rows'))
    subset_rows(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'project_variables'))
    project_variables(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'concat_rows'))
    concat_rows(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'split_family'))
    split_family(cfg,config_path,outdir,preview_path);return;
  endif
  if(strcmp(op,'extract_family_member'))
    extract_family_member(cfg,config_path,outdir,preview_path);return;
  endif
  if(!any(strcmp(op,{'build_family','curve_bundle'}))), error('Unsupported Dataset Transform operation: %s',op); endif
  is_family=strcmp(op,'build_family'); axes={}; units=struct(); representation='long'; tolerance=0; contract='curve_family.table';
  if(is_family)
    a1=required(cfg,'config.axis1'); u1=required(cfg,'config.unit1');
    a2=read_value(cfg,'config.axis2'); u2=read_value(cfg,'config.unit2');
    axes={a1};
    if(!isvarname(a1)), error('Axis 1 must be an identifier'); endif
    units.(a1)=u1;
    if(!isempty(a2))
      if(!isvarname(a2)||strcmp(a1,a2)||isempty(u2)),error('Axis 2 requires a distinct identifier and explicit unit');endif
      axes{end+1}=a2; units.(a2)=u2;
    endif
    options=struct('family_axes',{axes},'family_units',units);
  else
    representation=required(cfg,'config.representation');
    if(!any(strcmp(representation,{'long','wide'}))),error('Curve Bundle representation must be long or wide');endif
    options=struct('representation',representation);
    if(strcmp(representation,'wide'))
      tolerance=finite_number(cfg,'config.x_tolerance');
      if(tolerance<0),error('Wide X tolerance must be nonnegative');endif
      options.x_tolerance=tolerance;
      % Native row lineage columns, even though only X/Y variables are selected.
      options.preserve_auxiliary=1;
      contract='table.generic';
    endif
  endif
  role_ids=strsplit(required(cfg,'analysis_sources.ids'),';');
  row_ids=strsplit(required(cfg,'repeatable_config.members.rows'),';');
  sources={};
  for i=1:numel(row_ids)
    row=strtrim(row_ids{i});if(isempty(row)),continue;endif
    p=['repeatable_config.members.' row '.'];
    role=required(cfg,[p 'source_role']);
    if(!any(strcmp(role,role_ids))),error('Member %s: unknown source role %s',row,role);endif
    ds=required(cfg,['analysis_source.' role '.dataset_id']);
    x=required(cfg,[p 'x_id']); y=required(cfg,[p 'y_id']);
    if(strcmp(x,y)),error('Member %s: X and Y must be different variables',row);endif
    s=struct('dataset_id',ds,'member_id',sprintf('member%d',i),'x_variable_id',x,'y_variable_id',y,'variable_ids',{{x,y}});
    if(is_family)
      coords=struct();coords.(a1)=finite_number(cfg,[p 'coord1']);
      if(!isempty(a2)),coords.(a2)=finite_number(cfg,[p 'coord2']);
      elseif(!isempty(read_value(cfg,[p 'coord2']))),error('Member %s: axis 2 coordinate supplied but axis 2 is disabled',row);endif
      s.family_coordinates=coords;
    endif
    fid=read_value(cfg,[p 'filter_id']); fv=read_value(cfg,[p 'filter_value']);
    if(!isempty(fid))
      s.row_filters={struct('filter_variable_id',fid,'predicate','exact_equal','value',fv)};
    elseif(!isempty(fv)),error('Member %s: filter value supplied without filter variable',row);endif
    sources{end+1}=s;
  endfor
  if(isempty(sources)),error('At least one curve member is required');endif
  output_id=required(cfg,'config.output_dataset_id');
  manifest=struct('api_version',1,'operation',op,'sources',{sources},'output',struct('dataset_id',output_id,'contract',contract,'storage','auto'),'options',options,'schema_policy',struct(),'metadata_policy','merge_common');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform',['Publishing ' op ' through CORE Dataset Transform'],'indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  rows=result.row_count;if(ischar(rows)),rows=str2double(rows);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=%s\noutput_dataset_id=%s\nrow_count=%d\nmember_count=%d\nfamily_axes=%s\ntransform_authority=DATASET_TRANSFORM_API_v1\ninterpolation=none\nsource_mutation=none\nprovenance=canonical transform.manifest and transform.effective\n',op,result.dataset_id,rows,numel(sources),strjoin(axes,','));
    fprintf(f,'representation=%s\noutput_contract=%s\n',representation,contract);
    if(strcmp(representation,'wide'))
      fprintf(f,'x_tolerance=%.17g\nshared_x_policy=first_member_x; other X values checked within tolerance; no interpolation\n',tolerance);
    endif
    fprintf(f,'Projection: only X/Y and native member/row lineage are published; auxiliary source variables remain in original datasets.\n');
    for i=1:numel(sources),fprintf(f,'member%d: %s\n',i,sources{i}.dataset_id);endfor
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction
function value=read_value(cfg,key)
  value=strtrim(gxtxt_ini_get(cfg,key,''));
endfunction
function value=required(cfg,key)
  value=read_value(cfg,key);if(isempty(value)),error('Missing required configuration %s',key);endif
endfunction
function value=finite_number(cfg,key)
  value=str2double(required(cfg,key));if(!isfinite(value)||!isreal(value)),error('Expected finite real coordinate: %s',key);endif
endfunction

function extract_family_member(cfg,config_path,outdir,preview_path)
  % Use exactly one canonical family source. Its native member_id is stable
  % and lets CORE restore the original per-member X/Y descriptors.
  ds=required(cfg,'analysis_source.primary.dataset_id');
  member=required(cfg,'config.extract_member_id');
  raw=read_value(cfg,'config.extract_variables');
  source=struct('dataset_id',ds);
  vars={};
  if(!isempty(raw))
    vars=strtrim(strsplit(raw,';','collapsedelimiters',false));
    if(any(cellfun(@isempty,vars))),error('Variables to retain must contain nonempty semicolon-separated IDs');endif
    if(numel(unique(vars))!=numel(vars)),error('Duplicate variable IDs in Variables to retain');endif
    source.variable_ids=vars;
  endif
  options=struct('member_variable_id','member_id','members',{{member}});
  output_id=required(cfg,'config.output_dataset_id');
  manifest=struct('api_version',1,'operation','extract_family_member','sources',{{source}},'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'),'options',options,'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Extracting family member through CORE Dataset Transform','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  rows=result.row_count;if(ischar(rows)),rows=str2double(rows);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=extract_family_member\noutput_dataset_id=%s\nrow_count=%d\nmember_count=1\nsource_dataset_id=%s\nmember_variable_id=member_id\nselected_member=%s\noutput_contract=table.generic\ntransform_authority=DATASET_TRANSFORM_API_v1\ninterpolation=none\nsource_mutation=none\nprovenance=canonical transform.manifest and transform.effective\n',result.dataset_id,rows,ds,member);
    if(isempty(vars)),fprintf(f,'variables_to_retain=all\n');else fprintf(f,'variables_to_retain=%s\n',strjoin(vars,';'));endif
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function split_family(cfg,config_path,outdir,preview_path)
  % One manifest and one CORE transaction for all requested members.
  ds=required(cfg,'analysis_source.primary.dataset_id');
  row_ids=strsplit(required(cfg,'repeatable_config.split_outputs.rows'),';');
  members={}; outputs={}; mapping=struct();
  for i=1:numel(row_ids)
    row=strtrim(row_ids{i});if(isempty(row)),continue;endif
    p=['repeatable_config.split_outputs.' row '.'];
    member=read_value(cfg,[p 'member_id']);output=read_value(cfg,[p 'dataset_id']);
    if(isempty(member)&&isempty(output)),continue;endif
    if(isempty(member)||isempty(output)),error('Each Split Family row requires both Member ID and New Dataset ID');endif
    if(any(strcmp(members,member))),error('Duplicate Split Family Member ID: %s',member);endif
    if(any(strcmp(outputs,output))),error('Duplicate Split Family output Dataset ID: %s',output);endif
    members{end+1}=member;outputs{end+1}=output;mapping.(member)=output;
  endfor
  if(isempty(members)),error('Add at least one complete Split Family mapping row');endif
  manifest=struct('api_version',1,'operation','split_family','sources',{{struct('dataset_id',ds)}},'output',struct('member_outputs',mapping,'contract','table.generic','storage','auto'),'options',struct('member_variable_id','member_id','members',{members}),'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Publishing family members in one CORE transaction','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  records=result.datasets;
  if(iscell(records)),records=[records{:}];endif
  if(!isstruct(records)||numel(records)!=numel(outputs)),error('Unexpected CORE Split Family publication receipt');endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Datasets committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=split_family\nsource_dataset_id=%s\nmember_variable_id=member_id\nmember_count=%d\noutput_contract=table.generic\ntransform_authority=DATASET_TRANSFORM_API_v1\npublication=single_CORE_transaction\ninterpolation=none\nsource_mutation=none\nprovenance=canonical transform.manifest and transform.effective\n',ds,numel(members));
    total=0;
    for i=1:numel(members)
      j=find(strcmp({records.dataset_id},outputs{i}));
      if(numel(j)!=1),error('CORE receipt lacks the exact requested output ID: %s',outputs{i});endif
      n=records(j).row_count;if(ischar(n)),n=str2double(n);endif
      if(!isscalar(n)||!isfinite(n)||n<1||n!=fix(n)),error('Invalid CORE output row count');endif
      fprintf(f,'member=%s output_dataset_id=%s row_count=%d\n',members{i},outputs{i},n);total+=n;
    endfor
    fprintf(f,'total_rows=%d\n',total);
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',sprintf('Published %d family members',numel(members)));
endfunction

function concat_rows(cfg,config_path,outdir,preview_path)
  % Ordered source map is the user-selected concatenation order. CORE owns
  % schema checking, row reads, lineage generation and atomic publication.
  roles=strtrim(strsplit(required(cfg,'analysis_sources.ids'),';','collapsedelimiters',false));
  if(numel(roles)<2||any(cellfun(@isempty,roles))),error('Concatenate Rows requires at least two Dataset sources');endif
  if(numel(unique(roles))!=numel(roles)),error('Duplicate source role in Concatenate Rows');endif
  raw=read_value(cfg,'config.concat_variables'); vars={};
  if(!isempty(raw))
    vars=strtrim(strsplit(raw,';','collapsedelimiters',false));
    if(any(cellfun(@isempty,vars))||numel(unique(vars))!=numel(vars)),error('Common variables must be distinct nonempty semicolon-separated IDs');endif
  endif
  policy=required(cfg,'config.concat_contract');
  if(!any(strcmp(policy,{'same_contract','table.generic'}))),error('Unknown Concatenate Rows output contract');endif
  lineage=required(cfg,'config.concat_lineage');
  if(!any(strcmp(lineage,{'yes','no'}))),error('Append row lineage must be yes or no');endif
  sources={}; contracts={};
  for i=1:numel(roles)
    section=['analysis_source.' roles{i} '.'];
    id=required(cfg,[section 'dataset_id']);
    kind=required(cfg,[section 'kind']);
    if(!any(strcmp(kind,{'table.generic','timeseries.table','curve_family.table','spectrum.table'}))),error('Concatenate Rows requires a supported canonical table: %s (%s)',id,kind);endif
    s=struct('dataset_id',id,'member_id',roles{i});
    if(!isempty(vars)),s.variable_ids=vars;endif
    sources{end+1}=s;contracts{end+1}=kind;
  endfor
  if(strcmp(policy,'same_contract'))
    if(!all(strcmp(contracts,contracts{1}))),error('Concat contracts differ; explicitly request table.generic');endif
    contract=contracts{1};
  else
    contract='table.generic';
  endif
  options=struct();prefix='';
  if(strcmp(lineage,'yes'))
    prefix=required(cfg,'config.concat_prefix');
    options.include_lineage=1;options.lineage_prefix=prefix;
  endif
  output_id=required(cfg,'config.output_dataset_id');
  manifest=struct('api_version',1,'operation','concat_rows','sources',{sources},'output',struct('dataset_id',output_id,'contract',contract,'storage','auto'),'options',options,'schema_policy',struct(),'metadata_policy','merge_common');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Concatenating compatible table rows through CORE Dataset Transform','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  rows=result.row_count;if(ischar(rows)),rows=str2double(rows);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=concat_rows\noutput_dataset_id=%s\nrow_count=%d\nsource_count=%d\noutput_contract=%s\ncontract_policy=%s\nappend_row_lineage=%s\nlineage_prefix=%s\ntransform_authority=DATASET_TRANSFORM_API_v1\ninterpolation=none\nsource_mutation=none\nrow_order=source_map_order_then_original_source_order\nprovenance=canonical transform.manifest and transform.effective\n',result.dataset_id,rows,numel(sources),result.contract,policy,lineage,prefix);
    if(isempty(vars)),fprintf(f,'common_variables=all\n');else fprintf(f,'common_variables=%s\n',strjoin(vars,';'));endif
    for i=1:numel(sources),fprintf(f,'source%d: role=%s dataset_id=%s contract=%s\n',i,roles{i},sources{i}.dataset_id,contracts{i});endfor
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function project_variables(cfg,config_path,outdir,preview_path)
  % Ordered column selection only. CORE owns schema, typed values, coordinate
  % references, statistical binding validity, and atomic publication.
  ds=required(cfg,'analysis_source.primary.dataset_id');
  raw=required(cfg,'config.project_variables');
  vars=strtrim(strsplit(raw,';','collapsedelimiters',false));
  if(any(cellfun(@isempty,vars))),error('Variables to retain must contain nonempty semicolon-separated IDs');endif
  if(numel(unique(vars))!=numel(vars)),error('Duplicate variable IDs in Variables to retain');endif
  output_id=required(cfg,'config.output_dataset_id');
  source=struct('dataset_id',ds,'variable_ids',{vars});
  manifest=struct('api_version',1,'operation','project_variables','sources',{{source}},'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'),'options',struct(),'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Projecting selected variables through CORE Dataset Transform','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  rows=result.row_count;if(ischar(rows)),rows=str2double(rows);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=project_variables\noutput_dataset_id=%s\nsource_dataset_id=%s\nrow_count=%d\nvariable_count=%d\nvariables_to_retain=%s\noutput_contract=table.generic\ntransform_authority=DATASET_TRANSFORM_API_v1\ninterpolation=none\nsource_mutation=none\nrow_order=original_source_order\nprovenance=canonical transform.manifest and transform.effective\n',result.dataset_id,ds,rows,numel(vars),strjoin(vars,';'));
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function subset_rows(cfg,config_path,outdir,preview_path)
  % Build one public manifest, never read or filter source payloads here.
  ds=required(cfg,'analysis_source.primary.dataset_id');
  mode=required(cfg,'config.subset_mode');source=struct('dataset_id',ds);
  switch mode
    case 'slice'
      source.start=subset_integer(required(cfg,'config.subset_start'),false,'Start row');
      source.count=subset_integer(required(cfg,'config.subset_count'),true,'Row count');
      if(source.count==0),error('Row count must be positive or -1');endif
    case {'keep_indices','exclude_indices'}
      items=strtrim(strsplit(required(cfg,'config.subset_indices'),';','collapsedelimiters',false));
      indices=cellfun(@(v) subset_integer(v,false,'Row index'),items);
      if(numel(unique(indices))!=numel(indices)),error('Duplicate row indices');endif
      source.rows=num2cell(indices);source.row_operation='keep';
      if(strcmp(mode,'exclude_indices')),source.row_operation='exclude';endif
    case {'keep_filters','exclude_filters'}
      row_ids=strsplit(required(cfg,'repeatable_config.subset_filters.rows'),';');filters={};
      for i=1:numel(row_ids)
        row=strtrim(row_ids{i});if(isempty(row)),continue;endif
        p=['repeatable_config.subset_filters.' row '.'];
        id=read_value(cfg,[p 'variable_id']);pred=read_value(cfg,[p 'predicate']);
        a=read_value(cfg,[p 'value']);b=read_value(cfg,[p 'upper']);
        if(isempty(id)&&isempty(a)&&isempty(b)&&any(strcmp(pred,{'','exact_equal'}))),continue;endif
        if(isempty(id)),error('Each active row predicate needs a Variable ID');endif
        if(isempty(pred)),error('Select a predicate for %s',id);endif
        dtype=subset_variable_dtype(cfg,id); numeric=!strcmp(dtype,'string');
        item=struct('filter_variable_id',id,'predicate',pred);
        switch pred
          case {'is_finite','is_nonfinite'}
            if(!numeric),error('Finite/nonfinite predicates require a numeric variable: %s',id);endif
            if(!isempty(a)||!isempty(b)),error('Finite/nonfinite predicates do not accept operands');endif
          case 'between_inclusive'
            if(!numeric),error('Between requires a numeric variable: %s',id);endif
            lo=subset_numeric(a);hi=subset_numeric(b);
            if(lo>hi),error('Lower bound must not exceed upper bound');endif
            item.lower=a;item.upper=b;
          case 'in_set'
            items=strtrim(strsplit(a,';','collapsedelimiters',false));
            if(any(cellfun(@isempty,items))),error('In-set requires nonempty semicolon-separated values');endif
            if(numeric),cellfun(@subset_numeric,items);endif
            item.values=items;
          case {'exact_equal','not_equal'}
            if(numeric),subset_numeric(a);endif
            item.value=a;
          case {'less_than','less_equal','greater_than','greater_equal'}
            if(!numeric),error('Numeric comparisons require a numeric variable: %s',id);endif
            subset_numeric(a);item.value=a;
          case {'contains','like'}
            if(numeric||isempty(a)),error('Contains/like require a text variable and a nonempty pattern');endif
            item.value=a;
          otherwise
            error('Unknown safe row predicate: %s',pred);
        endswitch
        if(!strcmp(pred,'between_inclusive')&&!isempty(b)),error('Upper is used only by between_inclusive');endif
        filters{end+1}=item;
      endfor
      if(isempty(filters)),error('Add at least one active row predicate');endif
      if(strcmp(mode,'keep_filters'))
        source.row_filters=filters;
      else
        % CORE complements the conjunction; not the predicates separately.
        source.selection_filters=filters;source.selection_operation='exclude';
      endif
    otherwise
      error('Unknown Subset Rows selection mode: %s',mode);
  endswitch
  lineage=required(cfg,'config.subset_lineage');prefix='';options=struct();
  if(!any(strcmp(lineage,{'yes','no'}))),error('Append row lineage must be yes or no');endif
  if(strcmp(lineage,'yes'))
    prefix=required(cfg,'config.subset_prefix');options.include_lineage=1;options.lineage_prefix=prefix;
  endif
  output_id=required(cfg,'config.output_dataset_id');
  manifest=struct('api_version',1,'operation','subset_rows','sources',{{source}},'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'),'options',options,'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Selecting complete rows through CORE Dataset Transform','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  rows=result.row_count;if(ischar(rows)),rows=str2double(rows);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=subset_rows\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\nselection_mode=%s\noutput_contract=table.generic\nappend_row_lineage=%s\nlineage_prefix=%s\nrow_order=original_source_order\ninterpolation=none\nsource_mutation=none\ntransform_authority=DATASET_TRANSFORM_API_v1\nprovenance=canonical transform.manifest and transform.effective\nselection_recipe_json=%s\n',ds,result.dataset_id,rows,mode,lineage,prefix,jsonencode(source));
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction
function n=subset_integer(value,allow_end,label)
  if(allow_end&&strcmp(value,'-1')),n=-1;return;endif
  if(isempty(regexp(value,'^[0-9]+$','once'))),error('%s must be a nonnegative integer',label);endif
  n=str2double(value);if(!isfinite(n)||n>flintmax||n!=fix(n)),error('%s exceeds the exactly representable integer range',label);endif
endfunction
function n=subset_numeric(value)
  n=str2double(value);if(isempty(value)||!isreal(n)||!isfinite(n)),error('Numeric predicates require finite real operands');endif
endfunction
function dtype=subset_variable_dtype(cfg,id)
  % Use framework-resolved source schema, not payload inspection.
  count=str2double(required(cfg,'analysis_source.primary.variable_count'));
  if(!isfinite(count)||count<1||count!=fix(count)),error('Missing or invalid primary source schema');endif
  for i=1:count
    p=sprintf('analysis_source.primary.variable.%d.',i);
    if(strcmp(read_value(cfg,[p 'variable_id']),id))
      dtype=required(cfg,[p 'dtype']);
      if(!strcmp(read_value(cfg,[p 'rank']),'1')),error('Filter variable is not tabular: %s',id);endif
      return;
    endif
  endfor
  error('Unknown filter variable: %s',id);
endfunction

function rename_reorder(cfg,config_path,outdir,preview_path)
  % Only adapt descriptor fields to the native CORE manifest. All schema
  % transformation, coordinate remapping and statistical binding are CORE-owned.
  ds=required(cfg,'analysis_source.primary.dataset_id');
  n=str2double(required(cfg,'analysis_source.primary.variable_count'));
  if(!isfinite(n)||n<1||n!=fix(n)),error('Missing or invalid primary source schema');endif
  original={};
  for i=1:n
    p=sprintf('analysis_source.primary.variable.%d.',i);
    if(strcmp(read_value(cfg,[p 'rank']),'1'))
      original{end+1}=required(cfg,[p 'variable_id']);
    endif
  endfor
  if(isempty(original)||numel(unique(original))!=numel(original)),error('Primary source has no unambiguous table variables');endif
  names=original;rename=struct();labels=struct();seen={};
  row_ids=strsplit(required(cfg,'repeatable_config.rename_mapping.rows'),';');
  for i=1:numel(row_ids)
    row=strtrim(row_ids{i});if(isempty(row)),continue;endif
    p=['repeatable_config.rename_mapping.' row '.'];
    old=read_value(cfg,[p 'old_id']);new=read_value(cfg,[p 'new_id']);label=read_value(cfg,[p 'display_label']);
    if(isempty(old)&&isempty(new)&&isempty(label)),continue;endif
    if(isempty(old)),error('Each active column change requires a Source Variable ID');endif
    j=find(strcmp(original,old));if(numel(j)!=1),error('Unknown source table Variable ID: %s',old);endif
    if(any(strcmp(seen,old))),error('Duplicate source Variable ID in column changes: %s',old);endif
    seen{end+1}=old;
    if(isempty(new)&&isempty(label)),error('Column change needs a new Variable ID or display label');endif
    if(!isempty(new))
      if(isempty(regexp(new,'^[A-Za-z][A-Za-z0-9_.-]*$','once'))),error('Invalid new Variable ID: %s',new);endif
      names{j}=new;rename.(old)=new;
    endif
    if(!isempty(label)),labels.(old)=label;endif
  endfor
  if(numel(unique(names))!=numel(names)),error('Renamed variable IDs collide');endif
  raw=read_value(cfg,'config.rename_order');order={};
  if(!isempty(raw))
    order=strtrim(strsplit(raw,';','collapsedelimiters',false));
    if(numel(order)!=numel(names)||numel(unique(order))!=numel(names)||!all(ismember(names,order))),error('Reorder must contain every final Variable ID exactly once');endif
  endif
  if(isempty(fieldnames(rename))&&isempty(fieldnames(labels))&&isempty(order)),error('Specify at least one column change or a complete output order');endif
  options=struct();
  if(!isempty(fieldnames(rename))),options.rename=rename;endif
  if(!isempty(fieldnames(labels))),options.display_labels=labels;endif
  if(!isempty(order)),options.reorder=order;endif
  source=struct('dataset_id',ds);
  output_id=required(cfg,'config.output_dataset_id');
  manifest=struct('api_version',1,'operation','rename_reorder','sources',{{source}},'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'),'options',options,'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Renaming and reordering complete columns through CORE Dataset Transform','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  rows=result.row_count;if(ischar(rows)),rows=str2double(rows);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=rename_reorder\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\nvariable_count=%d\noutput_contract=table.generic\nrow_order=original_source_order\ninterpolation=none\nsource_mutation=none\ntransform_authority=DATASET_TRANSFORM_API_v1\nprovenance=canonical transform.manifest and transform.effective\ncolumn_recipe_json=%s\n',ds,result.dataset_id,rows,numel(names),jsonencode(options));
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function sort_rows(cfg,config_path,outdir,preview_path)
  % Delegate stable tuple sorting, numeric precision, validation and
  % publication to the existing native CORE operation.
  ds=required(cfg,'analysis_source.primary.dataset_id');
  raw=required(cfg,'config.sort_keys');
  keys=strtrim(strsplit(raw,';','collapsedelimiters',false));
  if(any(cellfun(@isempty,keys))||numel(unique(keys))!=numel(keys)),error('Sort keys must be distinct nonempty semicolon-separated Variable IDs');endif
  direction=required(cfg,'config.sort_direction');
  if(!any(strcmp(direction,{'ascending','descending'}))),error('Unknown Sort Rows direction');endif
  options=struct('order_variable_ids',{keys},'descending',double(strcmp(direction,'descending')));
  lineage=required(cfg,'config.sort_lineage');prefix='';
  if(!any(strcmp(lineage,{'yes','no'}))),error('Append row lineage must be yes or no');endif
  if(strcmp(lineage,'yes'))
    prefix=required(cfg,'config.sort_prefix');options.include_lineage=1;options.lineage_prefix=prefix;
  endif
  output_id=required(cfg,'config.output_dataset_id');
  source=struct('dataset_id',ds);
  manifest=struct('api_version',1,'operation','sort_rows','sources',{{source}},'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'),'options',options,'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Sorting complete rows through CORE Dataset Transform','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  rows=result.row_count;if(ischar(rows)),rows=str2double(rows);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=sort_rows\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\nsort_keys=%s\ndirection=%s\nequal_key_order=original_source_order\noutput_contract=table.generic\nappend_row_lineage=%s\nlineage_prefix=%s\ninterpolation=none\nsource_mutation=none\ntransform_authority=DATASET_TRANSFORM_API_v1\nprovenance=canonical transform.manifest and transform.effective\n',ds,result.dataset_id,rows,strjoin(keys,';'),direction,lineage,prefix);
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function reverse_rows(cfg,config_path,outdir,preview_path,op)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  if(strcmp(op,'reverse_sequence')),scope='all_rows';else scope=required(cfg,'config.reverse_scope');endif
  options=struct();
  switch scope
    case 'all_rows'
    case 'selected_members'
      id=required(cfg,'config.reverse_member_variable');
      raw=required(cfg,'config.reverse_members');
      members=strtrim(strsplit(raw,';','collapsedelimiters',false));
      if(any(cellfun(@isempty,members))||numel(unique(members))!=numel(members)),error('Member values must be distinct nonempty semicolon-separated values');endif
      options.member_variable_id=id;options.members=members;
    otherwise
      error('Unknown Reverse Rows scope');
  endswitch
  if(any(strcmp(op,{'reverse_range','reverse_sequence'})))
    row_ids=strsplit(required(cfg,'repeatable_config.reverse_ranges.rows'),';');ranges={};
    for i=1:numel(row_ids)
      row=strtrim(row_ids{i});if(isempty(row)),continue;endif
      p=['repeatable_config.reverse_ranges.' row '.'];
      start=read_value(cfg,[p 'start']);count=read_value(cfg,[p 'count']);
      if(isempty(start)&&isempty(count)),continue;endif
      if(isempty(start)||isempty(count)),error('Each active range requires Start and Count');endif
      first=subset_integer(start,false,'Range Start');
      length=subset_integer(count,false,'Range Count');
      if(length<1),error('Range Count must be positive');endif
      if(length>flintmax-first),error('Range end exceeds the exactly representable integer range');endif
      ranges{end+1}={first,length};
    endfor
    if(isempty(ranges)),error('Add at least one complete Start / Count row');endif
    % Preserve the GUI row order exactly; CORE owns bounds, overlap rules
    % and the sequential permutation. No data manipulation in this adapter.
    if(strcmp(op,'reverse_sequence'))
      if(numel(ranges)>65536),error('Reverse Sequence requires at most 65536 steps');endif
      options.steps=ranges;
    else
      options.ranges=ranges;
    endif
  endif
  lineage=required(cfg,'config.reverse_lineage');prefix='';
  if(!any(strcmp(lineage,{'yes','no'}))),error('Append row lineage must be yes or no');endif
  if(strcmp(lineage,'yes'))
    prefix=required(cfg,'config.reverse_prefix');options.include_lineage=1;options.lineage_prefix=prefix;
  endif
  output_id=required(cfg,'config.output_dataset_id');
  manifest=struct('api_version',1,'operation',op,'sources',{{struct('dataset_id',ds)}},'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'),'options',options,'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Reversing complete rows, ranges or ordered steps through CORE Dataset Transform','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  rows=result.row_count;if(ischar(rows)),rows=str2double(rows);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=%s\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\nscope=%s\noutput_contract=table.generic\nappend_row_lineage=%s\nlineage_prefix=%s\ninterpolation=none\nsource_mutation=none\ntransform_authority=DATASET_TRANSFORM_API_v1\nprovenance=canonical transform.manifest and transform.effective\nrecipe_json=%s\n',op,ds,result.dataset_id,rows,scope,lineage,prefix,jsonencode(options));
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function merge_columns(cfg,config_path,outdir,preview_path,op)
  % Construct column selections and explicit alias maps; CORE owns all
  % row matching, schema compatibility and materialization.
  roles=strtrim(strsplit(required(cfg,'analysis_sources.ids'),';','collapsedelimiters',false));
  if(numel(roles)<2||any(cellfun(@isempty,roles))||numel(unique(roles))!=numel(roles)),error('Merge Columns requires at least two distinct source roles');endif
  is_join=strcmp(op,'join_by_key');
  if(is_join)
    mode='exact_key';
  else
    mode=required(cfg,'config.merge_mode');
    if(!any(strcmp(mode,{'row_index','exact_key'}))),error('Unknown Merge Columns mode');endif
  endif
  if(strcmp(mode,'exact_key')&&numel(roles)!=2),error('Exact-key merge requires exactly two sources');endif
  selected=cell(1,numel(roles));maps=cell(1,numel(roles));
  for j=1:numel(roles),selected{j}={};maps{j}=struct();endfor
  rows=strsplit(required(cfg,'repeatable_config.merge_columns.rows'),';');
  for i=1:numel(rows)
    row=strtrim(rows{i});if(isempty(row)),continue;endif
    p=['repeatable_config.merge_columns.' row '.'];
    role=read_value(cfg,[p 'source_role']);id=read_value(cfg,[p 'variable_id']);alias=read_value(cfg,[p 'output_id']);
    if(isempty(role)&&isempty(id)&&isempty(alias)),continue;endif
    if(isempty(role)||isempty(id)),error('Each active Merge column row requires Source role and Variable ID');endif
    j=find(strcmp(roles,role));
    if(numel(j)!=1),error('Unknown Merge source role: %s',role);endif
    if(any(strcmp(selected{j},id))),error('Duplicate selected Variable ID for role %s: %s',role,id);endif
    selected{j}{end+1}=id;
    if(!isempty(alias))
      if(isempty(regexp(alias,'^[A-Za-z][A-Za-z0-9_.-]*$','once'))),error('Invalid output Variable ID: %s',alias);endif
      maps{j}.(id)=alias;
    endif
  endfor
  sources={};
  for j=1:numel(roles)
    p=['analysis_source.' roles{j} '.'];
    id=required(cfg,[p 'dataset_id']);kind=required(cfg,[p 'kind']);
    if(!any(strcmp(kind,{'table.generic','timeseries.table','curve_family.table','spectrum.table'}))),error('Merge requires canonical table sources: %s',id);endif
    source=struct('dataset_id',id,'member_id',roles{j});
    if(!isempty(selected{j})),source.variable_ids=selected{j};endif
    if(!isempty(fieldnames(maps{j}))),source.variable_map=maps{j};endif
    sources{end+1}=source;
  endfor
  options=struct('mode',mode);
  if(strcmp(mode,'exact_key'))
    rows=strsplit(required(cfg,'repeatable_config.merge_keys.rows'),';');keys={};left={};right={};
    for i=1:numel(rows)
      row=strtrim(rows{i});if(isempty(row)),continue;endif
      p=['repeatable_config.merge_keys.' row '.'];
      a=read_value(cfg,[p 'left_id']);b=read_value(cfg,[p 'right_id']);
      if(isempty(a)&&isempty(b)),continue;endif
      if(isempty(a)||isempty(b)),error('Each active key pair requires both original Variable IDs');endif
      if(any(strcmp(left,a))||any(strcmp(right,b))),error('Exact keys must be distinct on each side');endif
      if((!isempty(selected{1})&&!any(strcmp(selected{1},a)))||(!isempty(selected{2})&&!any(strcmp(selected{2},b)))),error('Exact-key variables must be included in the selected columns');endif
      left{end+1}=a;right{end+1}=b;keys{end+1}={a,b};
    endfor
    if(isempty(keys)),error('Add at least one complete exact key pair');endif
    options.keys=keys;
    options.join='inner';options.duplicate_policy='error';
    if(is_join)
      options.join=required(cfg,'config.join_kind');
      options.duplicate_policy=required(cfg,'config.join_duplicates');
      if(!any(strcmp(options.join,{'inner','left'}))),error('Unknown Join by Key type');endif
      if(!any(strcmp(options.duplicate_policy,{'error','all'}))),error('Unknown duplicate key policy');endif
    endif
  endif
  output_id=required(cfg,'config.output_dataset_id');
  manifest=struct('api_version',1,'operation',op,'sources',{sources},'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'),'options',options,'schema_policy',struct(),'metadata_policy','merge_common');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Merging or joining columns through CORE Dataset Transform','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  n=result.row_count;if(ischar(n)),n=str2double(n);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=%s\noutput_dataset_id=%s\nrow_count=%d\nsource_count=%d\nmode=%s\noutput_contract=table.generic\ninterpolation=none\nsource_mutation=none\ntransform_authority=DATASET_TRANSFORM_API_v1\nprovenance=canonical transform.manifest and transform.effective\nrecipe_json=%s\n',op,result.dataset_id,n,numel(sources),mode,jsonencode(manifest));
    if(is_join)
      fprintf(f,'join=%s\nduplicate_policy=%s\nAlignment: exact keys, ordered by left and then right source.\n',options.join,options.duplicate_policy);
      if(strcmp(options.join,'left')),fprintf(f,'Unmatched right cells: numeric NaN, text empty; right numeric columns promoted to float64.\n');endif
      if(strcmp(options.duplicate_policy,'all')),fprintf(f,'Warning: repeated keys produce all matching pairs; row count may increase.\n');endif
    elseif(strcmp(mode,'row_index'))
      fprintf(f,'Alignment: row positions only; equal counts do not establish scientific correspondence.\n');
    else
      fprintf(f,'Alignment: complete equal unique exact key sets, ordered by left source.\n');
    endif
    fprintf(f,'Row lineage: only existing selected columns are carried; source fingerprints and variable mapping are recorded in canonical provenance.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function combine_selection(cfg,config_path,outdir,preview_path)
  mode=required(cfg,'config.combine_mode');
  cols=required(cfg,'config.combine_columns');
  if(!any(strcmp(cols,{'all','trace'}))),error('Unknown Combine Selection variable mode');endif
  prefix=required(cfg,'config.combine_prefix');
  if(isempty(regexp(prefix,'^[A-Za-z][A-Za-z0-9_.-]*$','once'))),error('Invalid Combine Selection lineage prefix');endif
  output_id=required(cfg,'config.output_dataset_id');
  options=struct('lineage_prefix',prefix,'preserve_auxiliary',double(strcmp(cols,'all')));
  manifest=struct('api_version',1,'operation','combine_selection','sources',{{}},'output',struct('dataset_id',output_id,'contract','auto','storage','auto'),'options',options,'schema_policy',struct(),'metadata_policy','merge_common');
  switch mode
    case 'saved_members'
      sid=required(cfg,'selection.combine_saved.id');
      if(!strcmp(read_value(cfg,'selection.combine_saved.type'),'members')),error('Choose a saved multi-member Graph Selection; legacy scalar regions can be entered directly or used in Dataset Extract');endif
      rows=required(cfg,'config.combine_saved_rows');
      if(!any(strcmp(rows,{'selected','unselected'}))),error('Unknown saved Selection row mode');endif
      manifest.selection_id=sid;
      manifest.selection_operation='keep';if(strcmp(rows,'unselected')),manifest.selection_operation='exclude';endif
      manifest.selection_trace=strcmp(cols,'trace');
      % The CORE transport resolves the saved resource, including original
      % per-series row filters and source-generation checks.
    case 'regions'
      roles=strtrim(strsplit(required(cfg,'analysis_sources.ids'),';','collapsedelimiters',false));
      ids=strsplit(required(cfg,'repeatable_config.combine_regions.rows'),';');sources={};
      for i=1:numel(ids)
        row=strtrim(ids{i});if(isempty(row)),continue;endif
        p=['repeatable_config.combine_regions.' row '.'];
        role=read_value(cfg,[p 'source_role']);x=read_value(cfg,[p 'x_id']);y=read_value(cfg,[p 'y_id']);xb=read_value(cfg,[p 'x_bounds']);yb=read_value(cfg,[p 'y_bounds']);keep=read_value(cfg,[p 'region_mode']);
        if(isempty(role)&&isempty(x)&&isempty(y)&&isempty(xb)&&isempty(yb)&&any(strcmp(keep,{'','keep'}))),continue;endif
        if(isempty(role)||isempty(x)||isempty(y)||strcmp(x,y)),error('Each active region requires a source role and distinct X/Y Variable IDs');endif
        if(!any(strcmp(roles,role))),error('Unknown Combine Selection source role: %s',role);endif
        if(!any(strcmp(keep,{'keep','exclude'}))),error('Unknown Combine Selection row policy');endif
        d=required(cfg,['analysis_source.' role '.dataset_id']);
        filters={};
        if(!isempty(xb)),filters{end+1}=combine_bound(x,xb);endif
        if(!isempty(yb)),filters{end+1}=combine_bound(y,yb);endif
        if(isempty(filters)&&strcmp(keep,'exclude')),error('Exclude requires at least one explicit bound');endif
        source=struct('dataset_id',d,'member_id',sprintf('member%d',numel(sources)+1),'x_variable_id',x,'y_variable_id',y);
        if(strcmp(cols,'trace')),source.variable_ids={x,y};endif
        if(!isempty(filters)),source.selection_filters=filters;source.selection_operation=keep;endif
        sources{end+1}=source;
      endfor
      if(isempty(sources)),error('Add at least one complete region');endif
      manifest.sources=sources;
    otherwise
      error('Unknown Combine Selection source mode');
  endswitch
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Combining independent Selection members through CORE Dataset Transform','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  n=result.row_count;if(ischar(n)),n=str2double(n);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=combine_selection\noutput_dataset_id=%s\nrow_count=%d\nselection_source=%s\nvariable_mode=%s\noutput_contract=%s\ntransform_authority=DATASET_TRANSFORM_API_v1\ninterpolation=none\nsource_mutation=none\nprovenance=canonical transform.manifest and transform.effective\nrecipe_json=%s\n',result.dataset_id,n,mode,cols,result.contract,jsonencode(manifest));
    fprintf(f,'CORE chooses compatible tuple concatenation or a heterogeneous long curve bundle. All mode requests native per-member auxiliary preservation in a bundle; member_present flags mark absent auxiliary values. Overlapping regions remain separate members.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function item=combine_bound(id,raw)
  parts=strtrim(strsplit(raw,';','collapsedelimiters',false));
  if(numel(parts)!=2||any(cellfun(@isempty,parts))),error('Region bounds require min;max in source units');endif
  a=subset_numeric(parts{1});b=subset_numeric(parts{2});
  if(a>b),error('Region lower bound must not exceed upper bound');endif
  item=struct('filter_variable_id',id,'predicate','between_inclusive','lower',parts{1},'upper',parts{2});
endfunction

function convert_units(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  row_ids=strsplit(required(cfg,'repeatable_config.unit_changes.rows'),';');
  targets=struct(); assumptions=struct(); seen={};
  n=str2double(required(cfg,'analysis_source.primary.variable_count'));
  if(!isfinite(n)||n<1||n!=fix(n)),error('Missing or invalid primary source schema');endif
  known=cell(1,n);for i=1:n,known{i}=required(cfg,sprintf('analysis_source.primary.variable.%d.variable_id',i));endfor
  for i=1:numel(row_ids)
    row=strtrim(row_ids{i});if(isempty(row)),continue;endif
    p=['repeatable_config.unit_changes.' row '.'];
    id=read_value(cfg,[p 'variable_id']); target=read_value(cfg,[p 'target_unit']); assumed=read_value(cfg,[p 'assumed_unit']);
    if(isempty(id)&&isempty(target)&&isempty(assumed)),continue;endif
    if(isempty(id)||isempty(target)),error('Each active unit change requires Variable ID and Target unit');endif
    j=find(strcmp(known,id));if(numel(j)!=1),error('Unknown source Variable ID: %s',id);endif
    if(any(strcmp(seen,id))),error('Duplicate unit change for Variable ID: %s',id);endif
    seen{end+1}=id;
    dtype=subset_variable_dtype(cfg,id);
    if(!any(strcmp(dtype,{'float16','float32','float64','int8','int16','int32','int64','uint8','uint16','uint32','uint64'}))),error('Convert Units requires a real numeric variable: %s',id);endif
    old=read_value(cfg,sprintf('analysis_source.primary.variable.%d.unit',j));
    if(isempty(old)&&isempty(assumed)),error('Variable %s has no declared unit; specify an explicit Assumed unit',id);endif
    if(!isempty(old)&&!isempty(assumed)),error('Cannot assume a unit for already declared %s',id);endif
    % Family row-unit fields carry member-specific semantics. Do not silently
    % normalize such coordinates with a single table-level conversion.
    if(any(strcmp(id,{'x','y'}))&&any(strcmp(known,[id '_unit']))&&(!strcmp(old,target)||!isempty(assumed)))
      error('Member-specific axis units require an explicitly normalized table; project or extract the intended member first: %s',id);
    endif
    targets.(id)=target;
    if(!isempty(assumed)),assumptions.(id)=assumed;endif
  endfor
  if(isempty(seen)),error('Add at least one complete Unit change row');endif
  source=struct('dataset_id',ds,'convert_units',targets);
  if(!isempty(fieldnames(assumptions))),source.assume_units=assumptions;endif
  output_id=required(cfg,'config.output_dataset_id');
  manifest=struct('api_version',1,'operation','convert_units','sources',{{source}},'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'),'options',struct(),'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Converting explicitly selected units through CORE Dataset Transform','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  rows=result.row_count;if(ischar(rows)),rows=str2double(rows);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=convert_units\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\noutput_contract=table.generic\ntransform_authority=DATASET_TRANSFORM_API_v1\nunit_authority=CORE Unit Registry\nrow_order=original_source_order\ninterpolation=none\nsource_mutation=none\nprovenance=canonical transform.manifest and transform.effective\nrecipe_json=%s\n',ds,result.dataset_id,rows,jsonencode(manifest));
    fprintf(f,'Only explicitly selected variables are converted; inspect related uncertainties, labels and coordinates separately.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function calibrate_variables(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  raw=required(cfg,'config.calibration_variables');
  ids=strtrim(strsplit(raw,';','collapsedelimiters',false));
  if(any(cellfun(@isempty,ids))||numel(unique(ids))!=numel(ids)),error('Calibration Variable IDs must be distinct and nonempty');endif
  revision=subset_integer(required(cfg,'config.calibration_revision'),false,'Expected saved coordinate revision');
  n=str2double(required(cfg,'analysis_source.primary.variable_count'));
  if(!isfinite(n)||n<1||n!=fix(n)),error('Missing or invalid primary source schema');endif
  known=cell(1,n);for i=1:n,known{i}=required(cfg,sprintf('analysis_source.primary.variable.%d.variable_id',i));endfor
  for i=1:numel(ids)
    id=ids{i};
    if(!any(strcmp(known,id))),error('Unknown calibration Variable ID: %s',id);endif
    dtype=subset_variable_dtype(cfg,id);
    if(!any(strcmp(dtype,{'float32','float64','int8','int16','int32','int64','uint8','uint16','uint32','uint64'}))),error('Calibration requires a real numeric variable: %s',id);endif
  endfor
  % The explicit revision binds the request to settings reviewed in the
  % native Dataset coordinates editor. CORE reads/validates coefficients
  % and consumes the selected settings atomically on the new Dataset.
  options=struct('calibration_variable_ids',{ids},'expected_coordinate_revision',revision);
  output_id=required(cfg,'config.output_dataset_id');
  manifest=struct('api_version',1,'operation','calibrate_variables','sources',{{struct('dataset_id',ds)}},'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'),'options',options,'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Materializing saved calibration through CORE Dataset Transform','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  rows=result.row_count;if(ischar(rows)),rows=str2double(rows);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=calibrate_variables\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\nexpected_coordinate_revision=%.0f\noutput_contract=table.generic\ntransform_authority=DATASET_TRANSFORM_API_v1\ncalibration_authority=CORE Dataset Metadata\nrow_order=original_source_order\ninterpolation=none\nsource_mutation=none\nprovenance=canonical transform.manifest and transform.effective.calibrations\nrecipe_json=%s\n',ds,result.dataset_id,rows,revision,jsonencode(manifest));
    fprintf(f,'Selected active calibration is consumed on the derived Dataset; compatible unselected coordinate settings are inherited. No display-unit conversion, view magnification or automatic uncertainty propagation.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function transform_xy(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  x=required(cfg,'config.xy_x');y=required(cfg,'config.xy_y');
  if(strcmp(x,y)),error('Transform XY requires distinct X and Y Variable IDs');endif
  ids={x,y};work={read_value(cfg,'config.xy_x_unit'),read_value(cfg,'config.xy_y_unit')};
  n=str2double(required(cfg,'analysis_source.primary.variable_count'));
  if(!isfinite(n)||n<1||n!=fix(n)),error('Missing or invalid primary source schema');endif
  known=cell(1,n);for i=1:n,known{i}=required(cfg,sprintf('analysis_source.primary.variable.%d.variable_id',i));endfor
  targets=struct();units=cell(1,2);
  for i=1:2
    id=ids{i};j=find(strcmp(known,id));
    if(numel(j)!=1),error('Unknown XY Variable ID: %s',id);endif
    dtype=subset_variable_dtype(cfg,id);
    if(!any(strcmp(dtype,{'float16','float32','float64','int8','int16','int32','int64','uint8','uint16','uint32','uint64'}))),error('Transform XY requires real numeric variables: %s',id);endif
    old=read_value(cfg,sprintf('analysis_source.primary.variable.%d.unit',j));units{i}=old;
    if(!isempty(work{i}))
      if(isempty(old)),error('Declare an assumed source unit using Convert Units before requesting a working unit: %s',id);endif
      targets.(id)=work{i};units{i}=work{i};
      if(any(strcmp(id,{'x','y'}))&&any(strcmp(known,[id '_unit']))&&!strcmp(old,work{i})),error('Member-specific axis units require explicit normalization before changing working units: %s',id);endif
    endif
  endfor
  keys={'xy_a','xy_b','xy_c','xy_d','xy_tx','xy_ty'};matrix=zeros(1,6);
  for i=1:6
    v=required(cfg,['config.' keys{i}]);
    a=str2double(v);
    if(!isreal(a)||!isfinite(a)),error('Transform XY matrix requires six finite real coefficients');endif
    matrix(i)=a;
  endfor
  % A physical cross-axis transform requires one declared working unit.
  % CORE validates conversion compatibility and executes the affine recipe.
  if(matrix(2)!=0||matrix(3)!=0)
    if(isempty(units{1})||isempty(units{2})),error('Mixed-axis affine transformation requires declared working units');endif
    if(!strcmp(units{1},units{2})),error('Mixed-axis affine transformation requires equal working units; use explicit compatible unit conversion');endif
    if((any(strcmp(x,{'x','y'}))&&any(strcmp(known,[x '_unit'])))||(any(strcmp(y,{'x','y'}))&&any(strcmp(known,[y '_unit'])))),error('Mixed-axis transformation of member-specific coordinates requires an explicitly normalized table');endif
  endif
  lineage=required(cfg,'config.xy_lineage');prefix='';
  if(!any(strcmp(lineage,{'yes','no'}))),error('Append row lineage must be yes or no');endif
  options=struct('x_variable_id',x,'y_variable_id',y,'matrix',matrix);
  if(strcmp(lineage,'yes'))
    prefix=required(cfg,'config.xy_prefix');options.include_lineage=1;options.lineage_prefix=prefix;
  endif
  source=struct('dataset_id',ds,'x_variable_id',x,'y_variable_id',y);
  if(!isempty(fieldnames(targets))),source.convert_units=targets;endif
  output_id=required(cfg,'config.output_dataset_id');
  manifest=struct('api_version',1,'operation','transform_xy','sources',{{source}},'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'),'options',options,'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Applying explicit XY matrix through CORE Dataset Transform','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  rows=result.row_count;if(ischar(rows)),rows=str2double(rows);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=transform_xy\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\noutput_contract=table.generic\nx_variable_id=%s\ny_variable_id=%s\nx_working_unit=%s\ny_working_unit=%s\nappend_row_lineage=%s\nlineage_prefix=%s\ntransform_authority=DATASET_TRANSFORM_API_v1\nunit_authority=CORE Unit Registry\ninterpolation=none\nsource_mutation=none\nprovenance=canonical transform.manifest and transform.effective\nrecipe_json=%s\n',ds,result.dataset_id,rows,x,y,units{1},units{2},lineage,prefix,jsonencode(manifest));
    fprintf(f,'Affine matrix operates on canonical values after requested unit conversions. No automatic calibration, related uncertainty propagation or recomputation of ancillary values.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function baseline_correct(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  x=required(cfg,'config.baseline_x');y=required(cfg,'config.baseline_y');
  if(strcmp(x,y)),error('Baseline Correction requires distinct X and Y Variable IDs');endif
  for id={x,y}
    dtype=subset_variable_dtype(cfg,id{1});
    if(!any(strcmp(dtype,{'float32','float64'}))),error('Baseline axes require float32 or float64: %s',id{1});endif
  endfor
  method=required(cfg,'config.baseline_method');
  nonfinite=required(cfg,'config.baseline_nonfinite');
  if(!any(strcmp(nonfinite,{'error','omit'}))),error('Unknown baseline nonfinite policy');endif
  opts=struct('method',method,'nonfinite',nonfinite);
  switch method
    case 'constant'
      mode=required(cfg,'config.baseline_constant');
      if(strcmp(mode,'explicit'))
        opts.value=baseline_number(cfg,'baseline_value');
      elseif(any(strcmp(mode,{'mean','median'})))
        opts.estimator=mode;
      else
        error('Unknown constant baseline mode');
      endif
    case 'linear'
    case 'polynomial'
      opts.degree=subset_integer(required(cfg,'config.baseline_degree'),false,'Polynomial degree');
    case 'asls'
      opts.lambda=baseline_number(cfg,'baseline_lambda');
      opts.p=baseline_number(cfg,'baseline_p');
      opts.max_iterations=subset_integer(required(cfg,'config.baseline_iterations'),false,'AsLS maximum iterations');
      opts.tolerance=baseline_number(cfg,'baseline_tolerance');
      opts.grid_policy=required(cfg,'config.baseline_grid');
      if(!any(strcmp(opts.grid_policy,{'uniform_x','sample_index'}))),error('Unknown AsLS grid policy');endif
    otherwise
      error('Unknown Baseline Correction method');
  endswitch
  % CORE validates method-specific domains and estimates the baseline.
  % No numerical computation, filtering or writing of Dataset payloads here.
  base_id=required(cfg,'config.baseline_base_id');
  corrected_id=required(cfg,'config.baseline_corrected_id');
  row_id=required(cfg,'config.baseline_row_id');
  if(numel(unique({base_id,corrected_id,row_id}))!=3),error('Baseline output Variable IDs must be distinct');endif
  options=struct('x_variable_id',x,'y_variable_id',y,'baseline_options',opts,'baseline_variable_id',base_id,'corrected_variable_id',corrected_id,'row_variable_id',row_id);
  output_id=required(cfg,'config.output_dataset_id');
  manifest=struct('api_version',1,'operation','baseline_correct','sources',{{struct('dataset_id',ds)}},'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'),'options',options,'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Estimating and publishing baseline through CORE Dataset Transform','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  rows=result.row_count;if(ischar(rows)),rows=str2double(rows);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=baseline_correct\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\noutput_contract=table.generic\nx_variable_id=%s\ny_variable_id=%s\nmethod=%s\nnonfinite=%s\nbaseline_variable_id=%s\ncorrected_variable_id=%s\nrow_variable_id=%s\ntransform_authority=DATASET_TRANSFORM_API_v1\nnumerical_authority=NUMERIC_API_v1\nsource_mutation=none\ninterpolation=none\nprovenance=canonical transform.effective.baseline_receipt and transform.baseline_lineage\nrecipe_json=%s\n',ds,result.dataset_id,rows,x,y,method,nonfinite,base_id,corrected_id,row_id,jsonencode(manifest));
    fprintf(f,'Original rows and variables are retained. The corrected response subtracts the estimated baseline. With omit, excluded pairs remain NaN in the generated response columns. Baseline estimation uncertainty is not propagated.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function v=baseline_number(cfg,key)
  v=str2double(required(cfg,['config.' key]));
  if(!isreal(v)||!isfinite(v)),error('Baseline numeric setting must be finite and real: %s',key);endif
endfunction

function log_variables(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  n=str2double(required(cfg,'analysis_source.primary.variable_count'));
  if(!isfinite(n)||n<1||n!=fix(n)),error('Missing or invalid primary source schema');endif
  known=cell(1,n);
  for i=1:n,known{i}=required(cfg,sprintf('analysis_source.primary.variable.%d.variable_id',i));endfor
  rowspec=strsplit(required(cfg,'repeatable_config.log_bindings.rows'),';');
  bindings={};names=known;
  for i=1:numel(rowspec)
    row=strtrim(rowspec{i});if(isempty(row)),continue;endif
    p=['repeatable_config.log_bindings.' row '.'];
    source=read_value(cfg,[p 'source_id']);output=read_value(cfg,[p 'output_id']);raw=read_value(cfg,[p 'reference']);
    if(isempty(source)&&isempty(output)&&isempty(raw)),continue;endif
    if(isempty(source)||isempty(output)||isempty(raw)),error('Each active logarithm requires Source Variable ID, New Variable ID and positive reference');endif
    dtype=subset_variable_dtype(cfg,source);
    if(!any(strcmp(dtype,{'float32','float64'}))),error('Logarithmic variables require float32 or float64: %s',source);endif
    % CORE long bundles clear the shared axis unit when members disagree.
    % A single extracted member or homogeneous family retains its actual unit.
    index=find(strcmp(known,source),1);
    unit=read_value(cfg,sprintf('analysis_source.primary.variable.%d.unit',index));
    if(any(strcmp(source,{'x','y'}))&&any(strcmp(known,[source '_unit']))&&isempty(unit)),error('Member-specific axis units require an explicitly normalized table before logarithmic transformation: %s',source);endif
    if(any(strcmp(names,output))),error('Logarithmic output Variable IDs must be distinct and new: %s',output);endif
    reference=str2double(raw);
    if(!isreal(reference)||!isfinite(reference)||reference<=0),error('Logarithmic reference must be finite and positive in source units');endif
    names{end+1}=output;
    bindings{end+1}=struct('source_variable_id',source,'output_variable_id',output,'reference',reference);
  endfor
  if(isempty(bindings)||numel(bindings)>16),error('Declare 1 to 16 complete logarithmic bindings');endif
  row_id=required(cfg,'config.log_row_id');
  if(any(strcmp(names,row_id))),error('Logarithmic source-row Variable ID must be new');endif
  options=struct('logarithms',{bindings},'row_variable_id',row_id);
  output_id=required(cfg,'config.output_dataset_id');
  manifest=struct('api_version',1,'operation','log_variables','sources',{{struct('dataset_id',ds)}},'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'),'options',options,'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Publishing dimensionless logarithmic columns through CORE Dataset Transform','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  count=result.row_count;if(ischar(count)),count=str2double(count);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=log_variables\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\noutput_contract=table.generic\nlogarithm_count=%d\nrow_variable_id=%s\nbase=natural\noutput_unit=1\ntransform_authority=DATASET_TRANSFORM_API_v1\nnumerical_authority=NUMERIC_API_v1\nsource_mutation=none\ninterpolation=none\nprovenance=canonical transform.effective.logarithm_receipt and transform.logarithm_lineage\nrecipe_json=%s\n',ds,result.dataset_id,count,numel(bindings),row_id,jsonencode(manifest));
    fprintf(f,'All original rows and variables are retained. The logarithm is ln(value/reference). Nonfinite or nonpositive selected values reject the complete request. No implied physical-space statistical interpretation or uncertainty propagation.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function smooth_curve(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  x=required(cfg,'config.smooth_x');y=required(cfg,'config.smooth_y');
  if(strcmp(x,y)),error('Smooth Curve requires distinct X and Y Variable IDs');endif
  for id={x,y}
    dtype=subset_variable_dtype(cfg,id{1});
    if(!any(strcmp(dtype,{'float32','float64'}))),error('Smoothing axes require float32 or float64: %s',id{1});endif
  endfor
  method=required(cfg,'config.smooth_method');
  if(!any(strcmp(method,{'moving_mean','moving_median','savitzky_golay','local_polynomial','lowess','loess'}))),error('Unknown smoothing method');endif
  window=subset_integer(required(cfg,'config.smooth_window'),false,'Smoothing window');
  if(window<1||mod(window,2)==0),error('Smoothing window must be a positive odd integer');endif
  nonfinite=required(cfg,'config.smooth_nonfinite');
  if(!any(strcmp(nonfinite,{'error','omit'}))),error('Unknown smoothing nonfinite policy');endif
  opts=struct('method',method,'window',window,'nonfinite',nonfinite);
  if(any(strcmp(method,{'savitzky_golay','local_polynomial','lowess','loess'})))
    raw=read_value(cfg,'config.smooth_degree');
    if(!isempty(raw)),opts.degree=subset_integer(raw,false,'Smoothing polynomial degree');endif
  endif
  if(any(strcmp(method,{'lowess','loess'})))
    opts.robust_iterations=subset_integer(required(cfg,'config.smooth_robust'),false,'Robust iterations');
  endif
  % The CORE owns grid checks, endpoint policy, missing pairs, estimation,
  % work bounds, residuals, row identity and atomic publication.
  value_id=required(cfg,'config.smooth_value_id');
  residual_id=required(cfg,'config.smooth_residual_id');
  row_id=required(cfg,'config.smooth_row_id');
  if(numel(unique({value_id,residual_id,row_id}))!=3),error('Smoothing output Variable IDs must be distinct');endif
  options=struct('x_variable_id',x,'y_variable_id',y,'smoothing_options',opts,'smoothed_variable_id',value_id,'residual_variable_id',residual_id,'row_variable_id',row_id);
  output_id=required(cfg,'config.output_dataset_id');
  manifest=struct('api_version',1,'operation','smooth_curve','sources',{{struct('dataset_id',ds)}},'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'),'options',options,'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Smoothing through CORE Dataset Transform and Numeric','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  count=result.row_count;if(ischar(count)),count=str2double(count);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=smooth_curve\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\noutput_contract=table.generic\nx_variable_id=%s\ny_variable_id=%s\nrequested_method=%s\nwindow=%d\nnonfinite=%s\nsmoothed_variable_id=%s\nresidual_variable_id=%s\nrow_variable_id=%s\ntransform_authority=DATASET_TRANSFORM_API_v1\nnumerical_authority=NUMERIC_API_v1\nsource_mutation=none\nprovenance=canonical transform.effective.smoothing_receipt and transform.smoothing_lineage\nrecipe_json=%s\n',ds,result.dataset_id,count,x,y,method,window,nonfinite,value_id,residual_id,row_id,jsonencode(manifest));
    fprintf(f,'Original rows and variables are retained. Residual = original Y - smoothed Y. Explicit omit preserves NaN at excluded positions; smoothing neighborhoods use retained samples and can cross gaps. Smoothing induces correlated errors; independent-error inference is not implied.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function polar_coordinates(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  x=required(cfg,'config.polar_x');y=required(cfg,'config.polar_y');
  if(strcmp(x,y)),error('Polar Coordinates requires distinct X and Y Variable IDs');endif
  n=str2double(required(cfg,'analysis_source.primary.variable_count'));
  if(!isfinite(n)||n<1||n!=fix(n)),error('Missing or invalid primary source schema');endif
  known=cell(1,n);for i=1:n,known{i}=required(cfg,sprintf('analysis_source.primary.variable.%d.variable_id',i));endfor
  units=cell(1,2);ids={x,y};unit=read_value(cfg,'config.polar_unit');
  source=struct('dataset_id',ds,'x_variable_id',x,'y_variable_id',y);
  targets=struct();
  for i=1:2
    id=ids{i};dtype=subset_variable_dtype(cfg,id);
    if(!any(strcmp(dtype,{'float32','float64'}))),error('Polar axes require float32 or float64: %s',id);endif
    j=find(strcmp(known,id),1);
    units{i}=read_value(cfg,sprintf('analysis_source.primary.variable.%d.unit',j));
    if(isempty(units{i})),error('Polar Coordinates requires declared source units: %s',id);endif
    if(any(strcmp(id,{'x','y'}))&&any(strcmp(known,[id '_unit']))&&!isempty(unit)&&!strcmp(units{i},unit))
      error('Normalize member-specific axis units before conversion: %s',id);
    endif
    if(!isempty(unit)&&!strcmp(units{i},unit)),targets.(id)=unit;endif
  endfor
  if(isempty(unit))
    if(!strcmp(units{1},units{2})),error('Polar Coordinates requires equal source units or an explicit compatible common working unit');endif
    unit=units{1};
  endif
  if(!isempty(fieldnames(targets))),source.convert_units=targets;endif
  representation=required(cfg,'config.polar_representation');
  direction=required(cfg,'config.polar_direction');angle_unit=required(cfg,'config.polar_angle_unit');
  if(!any(strcmp(representation,{'both','polar'}))||!any(strcmp(direction,{'counterclockwise','clockwise'}))||!any(strcmp(angle_unit,{'rad','deg'}))),error('Invalid polar representation or angle convention');endif
  ox=subset_numeric(required(cfg,'config.polar_origin_x'));
  oy=subset_numeric(required(cfg,'config.polar_origin_y'));
  zero=subset_numeric(required(cfg,'config.polar_zero'));
  % Native frame stores theta_zero in radians, as in the Native2D host UI.
  % Only adapt the configuration unit; Native2D owns Cartesian conversion.
  frame=struct('origin',[ox oy],'theta_zero',zero*(pi/180),'clockwise',double(strcmp(direction,'clockwise')),'degrees',double(strcmp(angle_unit,'deg')));
  theta=required(cfg,'config.polar_theta_id');radius=required(cfg,'config.polar_radius_id');defined=required(cfg,'config.polar_defined_id');
  if(numel(unique({theta,radius,defined}))!=3||any(ismember({theta,radius,defined},known))),error('Polar output Variable IDs must be distinct and new');endif
  polar=struct('representation',representation,'frame',frame,'x_variable_id',x,'y_variable_id',y,'theta_variable_id',theta,'radius_variable_id',radius,'angle_defined_variable_id',defined);
  options=struct('polar_output',polar);
  lineage=required(cfg,'config.polar_lineage');
  if(!any(strcmp(lineage,{'yes','no'}))),error('Append row lineage must be yes or no');endif
  if(strcmp(lineage,'yes'))
    options.include_lineage=1;options.lineage_prefix=required(cfg,'config.polar_prefix');
  endif
  output_id=required(cfg,'config.output_dataset_id');
  % polar_output is a public option, not a new CORE operation. Projection
  % retains all enabled table variables and remaps coordinate references.
  manifest=struct('api_version',1,'operation','project_variables','sources',{{source}},'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'),'options',options,'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Converting Cartesian coordinates through CORE Native2D','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  count=result.row_count;if(ischar(count)),count=str2double(count);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=polar_coordinates\ncore_operation=project_variables with polar_output\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\noutput_contract=table.generic\nx_variable_id=%s\ny_variable_id=%s\nworking_unit=%s\nrepresentation=%s\nangle_unit=%s\ndirection=%s\norigin_angle_policy=zero_placeholder_with_explicit_angle_defined0\ntransform_authority=DATASET_TRANSFORM_API_v1\ngeometry_authority=Native2D\nsource_mutation=none\nrecipe_json=%s\n',ds,result.dataset_id,count,x,y,unit,representation,angle_unit,direction,jsonencode(manifest));
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function resample_grid(cfg,outdir,preview_path)
  module_id='analysis.dataset_transform';version='1.0.0';
  ds=required(cfg,'analysis_source.primary.dataset_id');
  session=required(cfg,'runtime.session');
  x=required(cfg,'config.resample_x');y=required(cfg,'config.resample_y');
  if(strcmp(x,y)),error('Resample Grid requires distinct X and Y Variable IDs');endif
  [xu,~,xm]=gxtxt_analysis_source_variable_meta(cfg,'primary',x);
  [yu,~,ym]=gxtxt_analysis_source_variable_meta(cfg,'primary',y);
  if(!xm.found||!ym.found||!strcmp(xm.variable_id,x)||!strcmp(ym.variable_id,y)),error('Use canonical source Variable IDs for Resample Grid');endif
  for id={x,y}
    if(!any(strcmp(subset_variable_dtype(cfg,id{1}),{'float32','float64'}))),error('Resample Grid requires real float32 or float64 variables: %s',id{1});endif
  endfor
  if(!strcmp(xm.value_kind,'number')||!strcmp(ym.value_kind,'number')||!isempty(xm.time_origin)||!isempty(ym.time_origin)),error('Resample Grid requires ordinary numeric coordinates; time-reference alignment is a separate operation');endif
  if(isempty(xu)||isempty(yu)),error('Resample Grid requires declared source units (use 1 for dimensionless)');endif
  n=str2double(required(cfg,'analysis_source.primary.row_count'));
  limit=1000000;
  if(!isfinite(n)||n!=fix(n)||n<2||n>limit),error('Resample Grid requires a known source size of 2 to 1000000 rows');endif
  pin=gxtxt_table_stream_v3_decode(required(cfg,'analysis_source.primary.revision_base64'));
  mode=required(cfg,'config.resample_grid');method=required(cfg,'config.resample_method');
  extrap=required(cfg,'config.resample_extrapolation');missing=required(cfg,'config.resample_nonfinite');
  if(!any(strcmp(method,{'nearest','linear','cubic','spline','pchip'}))||!any(strcmp(extrap,{'error','nan','nearest','linear','method'}))||!any(strcmp(missing,{'error','omit'}))),error('Invalid resampling method or policy');endif
  opts=struct('method',method,'extrapolation',extrap,'nonfinite',missing,'chunk_rows',65536);
  recipe=struct('schema','gxtxt.dataset_transform.resample_grid.v1','source_dataset_id',ds,'source_revision_sha256',hash('sha256',pin),'source_x_variable_id',x,'source_y_variable_id',y,'x_unit',xu,'y_unit',yu,'grid_kind',mode,'method',method,'extrapolation',extrap,'nonfinite',missing,'source_row_count',n,'uncertainty_policy','interpolated_values_are_derived_not_independent_measurements_no_uncertainty_propagation','row_identity','new_grid_no_original_row_ordinal');
  if(strcmp(mode,'uniform'))
    start=finite_number(cfg,'config.resample_start');stop=finite_number(cfg,'config.resample_stop');step=finite_number(cfg,'config.resample_step');
    if(step<=0||stop<start),error('Uniform grid requires positive step and stop >= start');endif
    % Capacity guard only: Numeric owns the actual grid, including endpoint
    % tolerance. Conservative bound accounts for Numeric's documented tolerance.
    span=stop-start;tol=64*eps(max([1 abs(start) abs(stop) abs(step)]));
    if(!isfinite(span)||!isfinite((span+tol)/step)||(span+tol)/step>=limit),error('Requested uniform grid exceeds 1000000 output rows');endif
    opts.start=start;opts.stop=stop;
    recipe.start=start;recipe.stop_requested=stop;recipe.step=step;
    numeric_op='dataset_resample_uniform';target=step;
  elseif(strcmp(mode,'explicit'))
    raw=required(cfg,'config.resample_points');
    if(numel(raw)>32768),error('Explicit grid text exceeds 32768 characters');endif
    parts=strsplit(raw,';','collapsedelimiters',false);
    if(numel(parts)>4096),error('Explicit grid exceeds 4096 points');endif
    target=zeros(numel(parts),1);
    for j=1:numel(parts),target(j)=subset_numeric(strtrim(parts{j}));endfor
    if(numel(target)>1)
      g=gxtxt_analysis_numeric_call('validate_monotonic',target,struct());
      if(!g.strict_monotonic||!strcmp(g.direction,'increasing')),error('Explicit target coordinates must be strictly increasing and unique');endif
    endif
    recipe.target_count=numel(target);
    recipe.target_grid_sha256=hash('sha256',sprintf('%.17g;',target));
    numeric_op='dataset_resample';
  else error('Unknown Resample Grid mode');
  endif
  xid=required(cfg,'config.resample_output_x');yid=required(cfg,'config.resample_output_y');
  if(strcmp(xid,yid)),error('Resample Grid output Variable IDs must be distinct');endif
  output_id=required(cfg,'config.output_dataset_id');
  if(strcmp(ds,output_id)),error('Resample Grid requires a new Dataset ID');endif
  recipe.numeric_operation=numeric_op;recipe.output_x_variable_id=xid;recipe.output_y_variable_id=yid;
  gxtxt_progress_start('transform','Resampling canonical source coordinates through Numeric','indeterminate');
  result=gxtxt_analysis_numeric_call(numeric_op,session,ds,x,y,target,opts);
  count=result.n_output;
  if(count<1||count>limit||numel(result.x)!=count||numel(result.y)!=count||!strcmp(result.x_unit,xu)||!strcmp(result.y_unit,yu)||result.n_source>n),error('Numeric resampling receipt does not match the prepared source and grid');endif
  if(count>1)
    g=gxtxt_analysis_numeric_call('validate_monotonic',result.x,struct());
    if(!g.strict_monotonic||!strcmp(g.direction,'increasing')),error('Generated grid must be strictly increasing; increase step or revise grid');endif
  endif
  if(any(!isfinite(result.x(:)))||any(isinf(result.y(:)))||(!strcmp(extrap,'nan')&&any(isnan(result.y(:))))),error('Resampling returned nonfinite output outside the requested policy');endif
  recipe.retained_source_pairs=result.n_source;recipe.omitted_source_pairs=n-result.n_source;
  recipe.output_row_count=count;recipe.nonfinite_output_count=sum(!isfinite(result.y(:)));
  recipe.first_x=result.x(1);recipe.last_x=result.x(end);
  if(strcmp(mode,'uniform')),recipe.stop_actual=result.stop_actual;endif
  recipe.output_grid_sha256=hash('sha256',sprintf('%.17g;',result.x(:)));
  provenance=jsonencode(recipe);
  notes=['Resampled derived XY only. No original row ordinals or auxiliary columns. Interpolated samples are not independent measurements; covariance and source statistical bindings are not transferred. Omit may bridge gaps. Recipe: ' provenance];
  pubopts=struct('storage','auto','replace_owned',false,'producer_version',version,'source','GX-TXT Dataset Transform / Resample Grid','provenance',provenance,'notes',notes);
  pubopts.source_dataset_ids={ds};pubopts.source_variable_ids={x,y};pubopts.expected_source_revisions={ds,pin};
  specs={struct('dtype','float64','dimension_ids','row','name','Resampled coordinate','unit',xu,'coordinate_role','coordinate','semantic_role','coordinate'), ...
    struct('dtype','float64','dimension_ids','row','name','Interpolated response','unit',yu,'coordinate_role','data','semantic_role','derived','coordinate_variable_ids',xid)};
  preview_ids={xid,yid};preview_values={result.x,result.y};
  if(!isempty(preview_path))
    write_prepared_preview(preview_path,'resample_grid','NUMERIC_API_v1',output_id,preview_ids,specs,preview_values,recipe);
    return;
  endif
  % Public guarded writer owns schema, namespace and grouped report commit.
  P=struct();opened=false;
  try
    gxtxt_progress_stage('publish','Publishing new derived grid with source revision guard','indeterminate');
    P=gxtxt_publication_v2_open(session,module_id,output_id,'table.generic',pubopts);opened=true;
    P=gxtxt_publication_v2_stage_reports(P,outdir);
    P=gxtxt_publication_v2_declare_dimension(P,'row',0,true);
    for j=1:numel(preview_ids),P=gxtxt_publication_v2_declare_variable(P,preview_ids{j},specs{j});endfor
    for first=1:65536:count
      last=min(count,first+65535);
      P=gxtxt_publication_v2_append(P,'row',{preview_ids{1},preview_values{1}(first:last);preview_ids{2},preview_values{2}(first:last)});
    endfor
    f=fopen(fullfile(P.report_stage,'transform_report.txt'),'w');if(f<0),error('Cannot stage Resample Grid report');endif
    unwind_protect
      fprintf(f,'Dataset Transform %s\noperation=resample_grid\nnumerical_authority=NUMERIC_API_v1\npublication_authority=DATASET_PUBLICATION_API_v2\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\nprovider=%s\nrecipe_json=%s\n',version,ds,output_id,count,P.provider,provenance);
      if(strcmp(mode,'explicit')),fprintf(f,'explicit_target_x=%.17g',target(1));fprintf(f,';%.17g',target(2:end));fprintf(f,'\n');endif
      fprintf(f,'No original row identity or ancillary values are assigned to new grid points. No uncertainty propagation. Omit may bridge gaps.\n');
    unwind_protect_cleanup
      fclose(f);
    end_unwind_protect
    [P,published]=gxtxt_publication_v2_finalize(P);opened=false;
  catch err
    if(opened),try P=gxtxt_publication_v2_abort(P);catch;end_try_catch,endif
    rethrow(err);
  end_try_catch
  gxtxt_progress_complete('done',['Published ' output_id]);
endfunction

function align_by_coordinate(cfg,outdir,preview_path)
  module_id='analysis.dataset_transform';version='1.0.0';
  session=required(cfg,'runtime.session');
  right=required(cfg,'config.align_right_role');
  roles=strtrim(strsplit(required(cfg,'analysis_sources.ids'),';','collapsedelimiters',false));
  if(strcmp(right,'primary')||!any(strcmp(roles,right))),error('Choose an existing right source role other than primary');endif
  req=struct('left_role','primary','right_role',right, ...
    'left_x',required(cfg,'config.align_left_x'),'right_x',required(cfg,'config.align_right_x'),'right_y',required(cfg,'config.align_right_y'), ...
    'left_group',read_value(cfg,'config.align_left_group'),'right_group',read_value(cfg,'config.align_right_group'), ...
    'coordinate_mode',required(cfg,'config.align_coordinate_mode'),'time_origin_policy',required(cfg,'config.align_time_origin'), ...
    'method',required(cfg,'config.align_method'),'extrapolation',required(cfg,'config.align_extrapolation'),'nonfinite',required(cfg,'config.align_nonfinite'));
  raw=read_value(cfg,'config.align_tolerance');req.tolerance=[];
  if(!isempty(raw)),req.tolerance=subset_numeric(raw);endif
  xid=required(cfg,'config.align_output_x');yid=required(cfg,'config.align_output_y');
  ids={xid,yid,'target_row_ordinal','source_row_a','source_row_b','match_status','match_reason'};
  grouped=!isempty(req.left_group)||!isempty(req.right_group);if(grouped),ids{end+1}='target_group';endif
  if(numel(unique(ids))!=numel(ids)),error('Alignment output Variable IDs must be distinct from each other and reserved provenance IDs');endif
  output_id=required(cfg,'config.output_dataset_id');
  gxtxt_progress_start('transform','Aligning prepared canonical sources through CORE','indeterminate');
  A=gxtxt_analysis_align_sources_v1(cfg,req);
  if(any(strcmp(A.source_dataset_ids,output_id))),error('Alignment requires a new Dataset ID');endif
  receipt=A.receipt;receipt.output_x_variable_id=xid;receipt.output_y_variable_id=yid;receipt.output_row_count=numel(A.x);
  provenance=jsonencode(receipt);
  opts=struct('storage','auto','replace_owned',false,'producer_version',version,'source','GX-TXT Dataset Transform / Align by Coordinate / Time','provenance',provenance,'notes',['Target order retained; aligned values derived. No independent observation or uncertainty propagation. ' provenance]);
  opts.source_dataset_ids=A.source_dataset_ids;
  sv={req.left_x,req.right_x,req.right_y};if(grouped),sv=[sv,{req.left_group,req.right_group}];endif
  opts.source_variable_ids=unique(sv,'stable');opts.expected_source_revisions=A.expected_source_revisions;
  xrole='coordinate';if(strcmp(req.coordinate_mode,'elapsed_time')),xrole='elapsed_time';endif
  specs={struct('dtype','float64','dimension_ids','row','name','Target coordinate','unit',A.x_unit,'coordinate_role','coordinate','semantic_role',xrole), ...
    struct('dtype','float64','dimension_ids','row','name','Aligned response','unit',A.y_unit,'coordinate_role','data','semantic_role','derived','coordinate_variable_ids',xid)};
  for id={'target_row_ordinal','source_row_a','source_row_b'}
    dtype='int64';if(strcmp(id{1},'target_row_ordinal')),dtype='uint64';endif
    specs{end+1}=struct('dtype',dtype,'dimension_ids','row','name',id{1},'unit','','semantic_role','index');
  endfor
  for id={'match_status','match_reason'}
    specs{end+1}=struct('dtype','string','dimension_ids','row','name',id{1},'unit','','semantic_role','label');
  endfor
  values={A.x,A.y,A.target_row_ordinal,A.source_row_a,A.source_row_b,A.status,A.reason};
  if(grouped)
    specs{end+1}=struct('dtype',A.group_dtype,'dimension_ids','row','name','Target group','unit',A.group_unit,'semantic_role','label');
    values{end+1}=A.group;
  endif
  if(!isempty(preview_path))
    write_prepared_preview(preview_path,'align_by_coordinate','SCIENTIFIC_ANALYSIS_DEFINITION_API_v1',output_id,ids,specs,values,receipt);
    return;
  endif
  P=struct();opened=false;
  try
    gxtxt_progress_stage('publish','Publishing aligned response, status and row identities','indeterminate');
    P=gxtxt_publication_v2_open(session,module_id,output_id,'table.generic',opts);opened=true;
    P=gxtxt_publication_v2_stage_reports(P,outdir);P=gxtxt_publication_v2_declare_dimension(P,'row',0,true);
    for j=1:numel(ids),P=gxtxt_publication_v2_declare_variable(P,ids{j},specs{j});endfor
    n=numel(A.x);
    for first=1:65536:n
      ii=first:min(n,first+65535);
      items=cell(numel(ids),2);
      for j=1:numel(ids),items(j,:)={ids{j},values{j}(ii)};endfor
      P=gxtxt_publication_v2_append(P,'row',items);
    endfor
    f=fopen(fullfile(P.report_stage,'transform_report.txt'),'w');if(f<0),error('Cannot stage alignment report');endif
    unwind_protect
      fprintf(f,'Dataset Transform %s\noperation=align_by_coordinate\nnumerical_authority=SCIENTIFIC_ANALYSIS_DEFINITION_API_v1 canonical alignment\npublication_authority=DATASET_PUBLICATION_API_v2\noutput_dataset_id=%s\nrow_count=%d\nprovider=%s\nvalid=%d\nwarning=%d\nunavailable=%d\nrecipe_json=%s\n',version,output_id,n,P.provider,receipt.valid_rows,receipt.warning_rows,receipt.unavailable_rows,provenance);
      fprintf(f,'Every target row is retained in order; source indices are zero-based, -1 denotes absent. No automatic uncertainty propagation.\n');
    unwind_protect_cleanup
      fclose(f);
    end_unwind_protect
    [P,published]=gxtxt_publication_v2_finalize(P);opened=false;
  catch err
    if(opened),try P=gxtxt_publication_v2_abort(P);catch;end_try_catch,endif
    rethrow(err);
  end_try_catch
  gxtxt_progress_complete('done',['Published ' output_id]);
endfunction

function add_identifiers(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  mode=read_value(cfg,'config.identifier_mode');
  if(isempty(mode)),mode='native_lineage';endif
  contract=required(cfg,'config.identifier_contract');
  if(strcmp(contract,'preserve')),contract='auto';elseif(!strcmp(contract,'table.generic')),error('Unknown Add Identifiers output contract');endif
  output_id=required(cfg,'config.output_dataset_id');
  if(strcmp(ds,output_id)),error('Add Identifiers requires a new Dataset ID');endif
  if(strcmp(mode,'native_lineage'))
    prefix=required(cfg,'config.identifier_prefix');
    options=struct('include_lineage',1,'lineage_prefix',prefix);
    index_id=[prefix 'source_row_ordinal'];base='0';dtype='int64';
    detail='Native lineage includes six columns. Source axis IDs are blank for this complete-table operation.';
  elseif(strcmp(mode,'row_index'))
    prefix='';
    index_id=required(cfg,'config.identifier_index_id');
    base=required(cfg,'config.identifier_base');
    if(!any(strcmp(base,{'0','1'}))),error('Row index base must be 0 or 1');endif
    options=struct('row_index',struct('variable_id',index_id,'base',str2double(base)));
    dtype='uint64';
    detail='One dimensionless auxiliary index column, relative to the immediate source revision. Original columns and order retained.';
  else
    error('Unknown Add Identifiers mode');
  endif
  manifest=struct('api_version',1,'operation','project_variables','sources',{{struct('dataset_id',ds)}}, ...
    'output',struct('dataset_id',output_id,'contract',contract,'storage','auto'), ...
    'options',options,'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Appending CORE row identifiers','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  count=result.row_count;if(ischar(count)),count=str2double(count);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=add_identifiers\ncore_operation=project_variables\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\noutput_contract=%s\nidentifier_mode=%s\nidentifier_prefix=%s\nrow_index_variable_id=%s\nindex_base=%s\nindex_dtype=%s\nrow_order=original_source_order\ntransform_authority=DATASET_TRANSFORM_API_v1\nsource_mutation=none\nrecipe_json=%s\n',ds,result.dataset_id,count,result.contract,mode,prefix,index_id,base,dtype,jsonencode(manifest));
    fprintf(f,'%s\n',detail);
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function lag_lead(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  raw=required(cfg,'config.lag_offset');
  if(isempty(regexp(raw,'^-?[1-9][0-9]*$','once'))),error('Lag/Lead offset must be a nonzero signed integer');endif
  offset=str2double(raw);if(!isfinite(offset)||abs(offset)>2147483647),error('Lag/Lead offset outside supported range');endif
  scope=required(cfg,'config.lag_scope');group='';
  if(strcmp(scope,'by_group')),group=required(cfg,'config.lag_group');elseif(!strcmp(scope,'global')),error('Unknown Lag/Lead scope');endif
  policy=required(cfg,'config.lag_boundary');
  opt=struct('source_variable_id',required(cfg,'config.lag_source'),'offset',offset,'scope',scope,'group_variable_id',group, ...
     'boundary_policy',policy,'output_variable_id',required(cfg,'config.lag_value_id'), ...
     'valid_variable_id',required(cfg,'config.lag_valid_id'),'source_row_variable_id',required(cfg,'config.lag_row_id'));
  output_id=required(cfg,'config.output_dataset_id');
  if(strcmp(ds,output_id)),error('Lag/Lead requires a new Dataset ID');endif
  manifest=struct('api_version',1,'operation','project_variables','sources',{{struct('dataset_id',ds)}}, ...
    'output',struct('dataset_id',output_id,'contract','auto','storage','auto'), ...
    'options',struct('lag_lead',opt),'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Appending CORE Lag/Lead column','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  count=result.row_count;if(ischar(count)),count=str2double(count);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=lag_lead\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\noutput_contract=%s\nsource_variable_id=%s\noffset=%s\nscope=%s\ngroup_variable_id=%s\nboundary_policy=%s\nshifted_value_variable_id=%s\nrow_exists_variable_id=%s\nsource_row_ordinal_variable_id=%s\nrow_order=original_source_order\nwrap=none\ntransform_authority=DATASET_TRANSFORM_API_v1\nsource_mutation=none\nrecipe_json=%s\n',ds,result.dataset_id,count,result.contract,opt.source_variable_id,raw,scope,group,policy,opt.output_variable_id,opt.valid_variable_id,opt.source_row_variable_id,jsonencode(manifest));
    fprintf(f,'Row exists is false for out-of-range shifted rows. Float NaN, string empty and integer/boolean zero are invalid boundary placeholders. True certifies a source row exists, not a finite value.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function missing_values(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  action=required(cfg,'config.missing_action');policy=required(cfg,'config.missing_policy');
  source_id=required(cfg,'config.missing_source');mask='';replacement='';filled='';flag='';
  if(strcmp(policy,'mask_false')),mask=required(cfg,'config.missing_mask');endif
  if(any(strcmp(action,{'drop_missing','keep_missing'})))
    operation='subset_rows';contract='table.generic';
  elseif(any(strcmp(action,{'flag','fill_constant'})))
    operation='project_variables';contract='auto';flag=required(cfg,'config.missing_flag');
  else
    error('Unknown Missing Values action');
  endif
  if(strcmp(action,'fill_constant'))
    replacement=required(cfg,'config.missing_replacement');
    filled=required(cfg,'config.missing_output');
  endif
  opt=struct('action',action,'policy',policy,'source_variable_id',source_id,'mask_variable_id',mask, ...
     'replacement',replacement,'output_variable_id',filled,'flag_variable_id',flag, ...
     'source_row_variable_id',required(cfg,'config.missing_row_id'));
  output_id=required(cfg,'config.output_dataset_id');
  if(strcmp(ds,output_id)),error('Missing Values requires a new Dataset ID');endif
  manifest=struct('api_version',1,'operation',operation,'sources',{{struct('dataset_id',ds)}}, ...
    'output',struct('dataset_id',output_id,'contract',contract,'storage','auto'), ...
    'options',struct('missing_values',opt),'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Applying explicit CORE Missing Values policy','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  count=result.row_count;if(ischar(count)),count=str2double(count);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=missing_values\ncore_operation=%s\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\noutput_contract=%s\nsource_variable_id=%s\naction=%s\npolicy=%s\nmask_variable_id=%s\nreplacement=%s\nfilled_variable_id=%s\nmissing_flag_variable_id=%s\nsource_row_ordinal_variable_id=%s\nrow_order=original_source_order\ntransform_authority=DATASET_TRANSFORM_API_v1\nsource_mutation=none\nrecipe_json=%s\n',operation,ds,result.dataset_id,count,result.contract,source_id,action,policy,mask,replacement,filled,flag,opt.source_row_variable_id,jsonencode(manifest));
    fprintf(f,'Flag true means the selected policy matched. The original source column is never overwritten. No implicit imputation, unit conversion or sorting.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function duplicate_rows(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  mode=required(cfg,'config.duplicate_key_mode');keys={};
  if(strcmp(mode,'selected_keys'))
    keys=strtrim(strsplit(required(cfg,'config.duplicate_keys'),';','collapsedelimiters',false));
    if(any(cellfun(@isempty,keys))),error('Duplicate Rows key IDs must be nonempty');endif
  elseif(!strcmp(mode,'all_columns'))
    error('Unknown Duplicate Rows key mode');
  endif
  retention=required(cfg,'config.duplicate_retention');
  missing=required(cfg,'config.duplicate_missing');
  opt=struct('key_mode',mode,'key_variable_ids',{keys},'retention',retention,'missing_policy',missing, ...
      'count_variable_id',required(cfg,'config.duplicate_count'), ...
      'source_row_variable_id',required(cfg,'config.duplicate_row_id'));
  output_id=required(cfg,'config.output_dataset_id');
  if(strcmp(ds,output_id)),error('Duplicate Rows requires a new Dataset ID');endif
  manifest=struct('api_version',1,'operation','subset_rows','sources',{{struct('dataset_id',ds)}}, ...
    'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'), ...
    'options',struct('duplicate_rows',opt),'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Selecting complete tuples through CORE Duplicate Rows','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  count=result.row_count;if(ischar(count)),count=str2double(count);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=duplicate_rows\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\noutput_contract=%s\nkey_mode=%s\nkey_variable_ids=%s\nretention=%s\nmissing_policy=%s\nkey_count_variable_id=%s\nsource_row_ordinal_variable_id=%s\nrow_order=ascending_retained_original_ordinal\ntransform_authority=DATASET_TRANSFORM_API_v1\nsource_mutation=none\nrecipe_json=%s\n',ds,result.dataset_id,count,result.contract,mode,strjoin(keys,';'),retention,missing,opt.count_variable_id,opt.source_row_variable_id,jsonencode(manifest));
    fprintf(f,'Multiplicity includes the retained row; no averaging or merging of values. See canonical effective options for resolved key IDs and counts.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function group_rows(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  keys=strtrim(strsplit(required(cfg,'config.group_keys'),';','collapsedelimiters',false));
  if(any(cellfun(@isempty,keys))),error('Group Rows key IDs must be nonempty');endif
  missing=required(cfg,'config.group_missing');order=required(cfg,'config.group_order');
  opt=struct('key_variable_ids',{keys},'missing_policy',missing,'order',order, ...
      'group_variable_id',required(cfg,'config.group_id'),'count_variable_id',required(cfg,'config.group_count'), ...
      'source_row_variable_id',required(cfg,'config.group_row_id'));
  output_id=required(cfg,'config.output_dataset_id');
  if(strcmp(ds,output_id)),error('Group Rows requires a new Dataset ID');endif
  manifest=struct('api_version',1,'operation','project_variables','sources',{{struct('dataset_id',ds)}}, ...
    'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'), ...
    'options',struct('group_rows',opt),'schema_policy',struct(),'metadata_policy','inherit_single_source');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Assigning exact CORE row groups','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  count=result.row_count;if(ischar(count)),count=str2double(count);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=group_rows\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\noutput_contract=%s\nkey_variable_ids=%s\nmissing_policy=%s\nrow_order=%s\ngroup_variable_id=%s\ngroup_size_variable_id=%s\nsource_row_ordinal_variable_id=%s\ntransform_authority=DATASET_TRANSFORM_API_v1\nsource_mutation=none\nrecipe_json=%s\n',ds,result.dataset_id,count,result.contract,strjoin(keys,';'),missing,order,opt.group_variable_id,opt.count_variable_id,opt.source_row_variable_id,jsonencode(manifest));
    fprintf(f,'Group IDs are zero based in first-occurrence order; group sizes repeat on every member. No rows dropped or statistical aggregation. See canonical effective options for counts.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function grouped_aggregation(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  keys=strtrim(strsplit(required(cfg,'config.aggregation_keys'),';','collapsedelimiters',false));
  if(any(cellfun(@isempty,keys))),error('Grouped Aggregation key IDs must be nonempty');endif
  value_id=required(cfg,'config.aggregation_value');
  missing=required(cfg,'config.aggregation_missing');nonfinite=required(cfg,'config.aggregation_nonfinite');
  prefix=required(cfg,'config.aggregation_prefix');
  opt=struct('key_variable_ids',{keys},'value_variable_id',value_id,'missing_policy',missing,'nonfinite_policy',nonfinite,'prefix',prefix);
  output_id=required(cfg,'config.output_dataset_id');
  if(strcmp(ds,output_id)),error('Grouped Aggregation requires a new Dataset ID');endif
  manifest=struct('api_version',1,'operation','project_variables','sources',{{struct('dataset_id',ds)}}, ...
    'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'), ...
    'options',struct('grouped_aggregation',opt),'schema_policy',struct(),'metadata_policy','explicit');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Reducing exact CORE groups through Numeric and Statistical Semantics','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  count=result.row_count;if(ischar(count)),count=str2double(count);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=grouped_aggregation\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\noutput_contract=%s\nkey_variable_ids=%s\nvalue_variable_id=%s\nmissing_policy=%s\nnonfinite_policy=%s\nprefix=%s\ntransform_authority=DATASET_TRANSFORM_API_v1\nnumerical_authority=NUMERIC_API_v1\nsemantics_authority=STATISTICAL_RESULT_SEMANTICS_API_v1\nsource_mutation=none\nrecipe_json=%s\n',ds,result.dataset_id,count,result.contract,strjoin(keys,';'),value_id,missing,nonfinite,prefix,jsonencode(manifest));
    fprintf(f,'One row per group; finite observation counts, sum/mean with defined flags. No inference or sampling error. See canonical effective options for counts and physical units.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function pivot_long_wide(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  rk=strtrim(strsplit(required(cfg,'config.pivot_row_keys'),';','collapsedelimiters',false));
  ck=strtrim(strsplit(required(cfg,'config.pivot_column_keys'),';','collapsedelimiters',false));
  if(any(cellfun(@isempty,[rk ck]))),error('Pivot key IDs must be nonempty');endif
  vid=required(cfg,'config.pivot_value');
  absent=required(cfg,'config.pivot_absent');prefix=required(cfg,'config.pivot_prefix');
  opt=struct('row_key_ids',{rk},'column_key_ids',{ck},'value_variable_id',vid,'absent_policy',absent,'prefix',prefix);
  output_id=required(cfg,'config.output_dataset_id');
  if(strcmp(ds,output_id)),error('Pivot Long Wide requires a new Dataset ID');endif
  manifest=struct('api_version',1,'operation','project_variables','sources',{{struct('dataset_id',ds)}}, ...
    'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'), ...
    'options',struct('pivot_long_wide',opt),'schema_policy',struct(),'metadata_policy','explicit');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Pivoting exact CORE row and column key tuples','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  count=result.row_count;if(ischar(count)),count=str2double(count);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=pivot_long_wide\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\noutput_contract=%s\nrow_key_ids=%s\ncolumn_key_ids=%s\nvalue_variable_id=%s\nabsent_policy=%s\nprefix=%s\nmissing_key_policy=reject\nduplicate_cell_policy=error\ntransform_authority=DATASET_TRANSFORM_API_v1\nsource_mutation=none\nrecipe_json=%s\n',ds,result.dataset_id,count,result.contract,strjoin(rk,';'),strjoin(ck,';'),vid,absent,prefix,jsonencode(manifest));
    fprintf(f,'First-appearance row/category order. Typed values with exists and source-row columns. Exact category mapping in canonical effective options; no aggregation.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function pivot_wide_long(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  mode=required(cfg,'config.unpivot_mode');rk={};values={};cat='';vid='';
  if(strcmp(mode,'explicit_columns'))
    rk=strtrim(strsplit(required(cfg,'config.unpivot_row_keys'),';','collapsedelimiters',false));
    values=strtrim(strsplit(required(cfg,'config.unpivot_value_ids'),';','collapsedelimiters',false));
    if(any(cellfun(@isempty,[rk values]))),error('Wide to Long input IDs must be nonempty');endif
    cat=required(cfg,'config.unpivot_category_id');vid=required(cfg,'config.unpivot_value_id');
  elseif(!strcmp(mode,'restore_pivot'))
    error('Unknown Wide to Long mode');
  endif
  prefix=required(cfg,'config.unpivot_lineage_prefix');
  opt=struct('mode',mode,'row_key_ids',{rk},'wide_value_ids',{values},'category_variable_id',cat,'value_variable_id',vid,'lineage_prefix',prefix);
  output_id=required(cfg,'config.output_dataset_id');
  if(strcmp(ds,output_id)),error('Pivot Wide Long requires a new Dataset ID');endif
  manifest=struct('api_version',1,'operation','project_variables','sources',{{struct('dataset_id',ds)}}, ...
    'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'), ...
    'options',struct('pivot_wide_long',opt),'schema_policy',struct(),'metadata_policy','explicit');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Unpivoting typed CORE columns','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  count=result.row_count;if(ischar(count)),count=str2double(count);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=pivot_wide_long\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\noutput_contract=%s\nmode=%s\nrow_key_ids=%s\nwide_value_ids=%s\ncategory_variable_id=%s\nvalue_variable_id=%s\nlineage_prefix=%s\ntransform_authority=DATASET_TRANSFORM_API_v1\nsource_mutation=none\nrecipe_json=%s\n',ds,result.dataset_id,count,result.contract,mode,strjoin(rk,';'),strjoin(values,';'),cat,vid,prefix,jsonencode(manifest));
    fprintf(f,'Explicit mode retains all selected cells in row-major order. Restore mode uses direct CORE pivot metadata and original ordinal; skips only absent cells. No unit or dtype conversion.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

function split_intervals(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  mode=required(cfg,'config.interval_mode');axis='';sid='';intervals={};boundary='half_open';nonfinite='error';
  if(strcmp(mode,'coordinate'))
    axis=required(cfg,'config.interval_axis');
    rows=strsplit(required(cfg,'config.interval_bounds'),';','collapsedelimiters',false);
    for i=1:numel(rows)
      pair=strtrim(strsplit(rows{i},',','collapsedelimiters',false));
      if(numel(pair)!=2||any(cellfun(@isempty,pair))),error('Each interval requires start,end');endif
      intervals{end+1}=struct('start',pair{1},'end',pair{2});
    endfor
    boundary=required(cfg,'config.interval_boundary');nonfinite=required(cfg,'config.interval_nonfinite');
  elseif(strcmp(mode,'temporal_set'))
    sid=required(cfg,'config.interval_temporal_set');
  else
    error('Unknown Split by Intervals mode');
  endif
  prefix=required(cfg,'config.interval_prefix');
  opt=struct('mode',mode,'axis_variable_id',axis,'intervals',{intervals},'boundary_policy',boundary, ...
    'overlap_policy',required(cfg,'config.interval_overlap'),'nonfinite_policy',nonfinite,'prefix',prefix, ...
    'row_variable_id',required(cfg,'config.interval_row_id'),'temporal_set_id',sid);
  manifest=struct('api_version',1,'operation','split_intervals','sources',{{struct('dataset_id',ds)}}, ...
    'output',struct('contract','table.generic','storage','auto'),'options',struct('split_intervals',opt), ...
    'schema_policy',struct(),'metadata_policy','explicit');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Publishing all CORE interval parts atomically','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  records=result.datasets;if(iscell(records)),records=[records{:}];endif
  if(!isstruct(records)||isempty(records)),error('Unexpected CORE interval publication receipt');endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Datasets committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=split_intervals\nsource_dataset_id=%s\nmode=%s\naxis_variable_id=%s\ntemporal_set_id=%s\nboundary_policy=%s\noverlap_policy=%s\nnonfinite_policy=%s\nprefix=%s\nrow_variable_id=%s\ntransform_authority=DATASET_TRANSFORM_API_v1\npublication=single_CORE_transaction\nrecipe_json=%s\n',ds,mode,axis,sid,boundary,opt.overlap_policy,nonfinite,prefix,opt.row_variable_id,jsonencode(manifest));
    total=0;
    for i=1:numel(records)
      n=records(i).row_count;if(ischar(n)),n=str2double(n);endif
      fprintf(f,'part=%d output_dataset_id=%s row_count=%d\n',i,records(i).dataset_id,n);total+=n;
    endfor
    fprintf(f,'part_count=%d\ntotal_assignments=%d\n',numel(records),total);
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',sprintf('Published %d interval parts',numel(records)));
endfunction

function transpose_table(cfg,config_path,outdir,preview_path)
  ds=required(cfg,'analysis_source.primary.dataset_id');
  values=strtrim(strsplit(required(cfg,'config.transpose_values'),';','collapsedelimiters',false));
  if(any(cellfun(@isempty,values))),error('Transpose value IDs must be nonempty');endif
  label=read_value(cfg,'config.transpose_label');
  policy=required(cfg,'config.transpose_id_policy');prefix='';
  if(strcmp(policy,'ordinal'))
    prefix=required(cfg,'config.transpose_prefix');
  elseif(!strcmp(policy,'label_ids'))
    error('Unknown Transpose Table ID policy');
  endif
  rowid=required(cfg,'config.transpose_row_id');
  opt=struct('value_variable_ids',{values},'row_label_id',label,'id_policy',policy,'prefix',prefix,'output_row_id',rowid);
  output_id=required(cfg,'config.output_dataset_id');
  if(strcmp(ds,output_id)),error('Transpose Table requires a new Dataset ID');endif
  manifest=struct('api_version',1,'operation','project_variables','sources',{{struct('dataset_id',ds)}}, ...
    'output',struct('dataset_id',output_id,'contract','table.generic','storage','auto'), ...
    'options',struct('transpose_table',opt),'schema_policy',struct(),'metadata_policy','explicit');
  if(!isempty(preview_path)),gxtxt_dataset_transform_execute(config_path,manifest,preview_path);return;endif
  gxtxt_progress_start('transform','Transposing through Numeric foundation tensor transpose','indeterminate');
  result=gxtxt_dataset_transform_execute(config_path,manifest);
  count=result.row_count;if(ischar(count)),count=str2double(count);endif
  f=fopen(fullfile(outdir,'transform_report.txt'),'w');if(f<0),error('Dataset committed, but report could not be opened');endif
  unwind_protect
    fprintf(f,'Dataset Transform 1.0.0\noperation=transpose_table\nsource_dataset_id=%s\noutput_dataset_id=%s\nrow_count=%d\noutput_contract=%s\nvalue_variable_ids=%s\nrow_label_id=%s\nid_policy=%s\nprefix=%s\noutput_row_id=%s\ntransform_authority=DATASET_TRANSFORM_API_v1\nnumerical_authority=NUMERIC_API_v1 foundation tensor transpose\nsource_mutation=none\nrecipe_json=%s\n',ds,result.dataset_id,count,result.contract,strjoin(values,';'),label,policy,prefix,rowid,jsonencode(manifest));
    fprintf(f,'Original value Variables become rows; original rows become numeric columns. See canonical effective row/column maps; no implicit numerical conversion or coordinate inference.\n');
  unwind_protect_cleanup
    fclose(f);
  end_unwind_protect
  gxtxt_progress_complete('done',['Published ' result.dataset_id]);
endfunction

% For the two numerical preparations that already own their complete arrays,
% preview and publication consume the same typed descriptors and same values.
function write_prepared_preview(path,op,authority,target,ids,specs,values,recipe)
  n=numel(values{1});sample=min(n,20);schema={};cols={};
  if(n<1||numel(ids)!=numel(specs)||numel(ids)!=numel(values)),error('Invalid prepared preview dimensions');endif
  for j=1:numel(ids)
    spec=specs{j};v=values{j};
    if(numel(v)!=n),error('Prepared preview column length differs');endif
    schema{j}=struct('id',ids{j},'label',spec.name,'dtype',spec.dtype,'unit',spec.unit);
    data=cell(1,sample);
    for i=1:sample
      if(iscell(v)),x=v{i};else x=v(i);endif
      if(ischar(x)),t=x;
      elseif(isinteger(x)),if(strncmp(class(x),'uint',4)),t=sprintf('%u',x);else t=sprintf('%d',x);endif
      elseif(islogical(x)),t=sprintf('%d',x);
      else t=sprintf('%.17g',x);endif
      if(numel(t)>120),t=[t(1:120) '...'];endif
      data{i}=t;
    endfor
    cols{j}=data;
  endfor
  part=struct('dataset_id',target,'row_count',n,'sample_count',sample,'sample_columns',{cols});
  packet=struct('format','gxtxt.analysis.preview.v1','operation',op,'authority',authority, ...
    'contract','table.generic','column_count',numel(ids),'schema',{schema},'sample_ids',{ids}, ...
    'part_count',1,'parts',{{part}},'total_rows',n,'recipe',jsonencode(recipe), ...
    'note','Computed from the complete source; displayed cells are a bounded sample. Long text may be shortened. No Dataset published.');
  fid=fopen(path,'w');if(fid<0),error('Cannot create preview result');endif
  unwind_protect
    fprintf(fid,'%s',jsonencode(packet));
  unwind_protect_cleanup
    fclose(fid);
  end_unwind_protect
endfunction
