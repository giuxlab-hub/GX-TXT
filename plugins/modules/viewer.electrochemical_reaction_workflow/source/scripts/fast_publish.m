function receipts=fast_publish(ctx,p,R)
  % Public create-only tables; no direct canonical storage/registry access.
  if isempty(regexp(p.output_prefix,'^[A-Za-z][A-Za-z0-9_.-]{0,100}$','once')),error('Reduced:ID','New bounded output prefix required');endif
  def=struct('contract','table.generic','storage','auto','replace_owned',false,'producer_version','1.0.0', ...
    'source_dataset_ids',{{p.source_dataset_id,p.baseline_dataset_id}},'source','Illustrative conservative reduced model', ...
    'provenance',['Actual run ' ctx.run_id '; Project SHA ' ctx.script_sha256 '; reviewed spec ' p.specification_sha256], ...
    'notes','Formal NH3/HOCl-equivalent bookkeeping with NH4Cl counterion and Na spectator; no free-H+/physical pH or TNT830/DPD observation model. No RPM fit. Prescribed pH is a scenario label. N2/O2/H2/export are cumulative stipulated product ledgers. Stripping is explicitly zero. Units mol for chemical amounts retain distinct elemental/oxidant/product bases in variable names; they must not be pooled as one observable.');
  receipts={};
  keys=fieldnames(p);values=cell(numel(keys),1);refs=values;status=values;units=values;
  nominal=struct('volume_m3',.0002,'current_A',.12,'initial_N_g_m3',10,'background_NaCl_mol_m3',84,'F_C_mol',96485.33212,'M_N_g_mol',14.0067);
  for k=1:numel(keys)
    key=keys{k};values{k}=jsonencode(p.(key));refs{k}='';status{k}='execution_or_source_label';units{k}='1';
    if isfield(nominal,key)
      refs{k}=jsonencode(nominal.(key));
      if any(strcmp(key,{'F_C_mol','M_N_g_mol'})),status{k}='adopted_physical_constant';else status{k}='source_reported_nominal';endif
      if !isequal(p.(key),nominal.(key)),status{k}=['explicit_override_of_' status{k}];endif
    endif
    switch key
      case 'volume_m3',units{k}='m^3';case 'current_A',units{k}='A';case 'initial_N_g_m3',units{k}='g/m^3';case 'background_NaCl_mol_m3',units{k}='mol/m^3';case 'F_C_mol',units{k}='A*s/mol';case 'M_N_g_mol',units{k}='g/mol';
    endswitch
  endfor
  cols=struct('parameter',{keys},'actual_literal',{values},'nominal_reference_literal',{refs},'unit_label',{units},'status',{status});
  receipts=commit(receipts,[p.output_prefix '.inputs'],cols,struct(),def);
  c=R.cases;n=numel(c);cols=struct('case_index',(1:n)');
  text={'label','family','reference_kind'};num={'m','pH_ext','fCER','fCRR','tau','HB','HL','I','N0','Na0','B0'};
  for k=1:numel(text),v=cell(n,1);for j=1:n,v{j}=c{j}.(text{k});endfor;cols.(text{k})=v;endfor
  um=struct('tau','s','HB','mol','HL','mol','I','A','N0','mol','Na0','mol','B0','mol');
  for k=1:numel(num),v=zeros(n,1);for j=1:n,v(j)=c{j}.(num{k});endfor;cols.(num{k})=v;endfor
  cols.parameter_status=repmat({'illustrative_programmed_scenario_not_fitted'},n,1);
  receipts=commit(receipts,[p.output_prefix '.cases'],cols,um,def);
  descriptions={'states','state_headers';'balances','balance_headers';'checkpoints','checkpoint_headers';'summary','summary_headers';'refinement','refinement_headers';'prefactor','prefactor_headers';'diagnostics','diagnostic_headers';'descriptors','descriptor_headers'};
  for d=1:size(descriptions,1)
    key=descriptions{d,1};headers=R.(descriptions{d,2});matrix=R.(key);
    if size(matrix,2)!=numel(headers),error('Reduced:Shape','Header mismatch %s',key);endif
    cols=struct();um=struct();
    for k=1:numel(headers),cols.(headers{k})=matrix(:,k);um.(headers{k})=unit_for(key,headers{k});endfor
    % V9 publication-only unit conversions from this Job's computed states.
    % 1 g/m^3 equals 1 mg/L. This is formal remaining N, not an assay model.
    if any(strcmp(key,{'states','checkpoints'}))
      cols.time_min=cols.time_s/60;um.time_min='min';
      cols.formal_N_mgN_L=cols.formal_NH3*p.M_N_g_mol/p.volume_m3;um.formal_N_mgN_L='mg/L';
      nominal_N=p.initial_N_g_m3*p.volume_m3/p.M_N_g_mol;
      cols.formal_N_fraction_nominal=cols.formal_NH3/nominal_N;um.formal_N_fraction_nominal='1';
      labels=cell(size(matrix,1),1);
      for row=1:size(matrix,1)
        index=cols.case_index(row);
        if index!=fix(index)||index<1||index>numel(R.cases),error('Reduced:Case','Invalid publication case index');endif
        labels{row}=R.cases{index}.label;
      endfor
      cols.case_label=labels;
      cols.observation_scope=repmat({'illustrative_formal_N_not_validated_TNT830_assay'},size(matrix,1),1);
    endif
    if any(strcmp(key,{'diagnostics','descriptors'}))
      labels=cell(size(matrix,1),1);
      for row=1:size(matrix,1),labels{row}=R.cases{cols.case_index(row)}.label;endfor
      cols.case_label=labels;
      cols.description_scope=repmat({'ONLY_60_120_180_240_300_seconds_not_entire_trajectory_or_assay_validation'},size(matrix,1),1);
    endif
    if strcmp(key,'refinement'),cols.order_status=R.refinement_labels;endif
    receipts=commit(receipts,[p.output_prefix '.' key],cols,um,def);
  endfor
  species={};reactions={};v=[];
  for j=1:numel(R.species),for k=1:numel(R.reactions),species{end+1,1}=R.species{j};reactions{end+1,1}=R.reactions{k};v(end+1,1)=R.reaction_matrix(j,k);endfor;endfor
  receipts=commit(receipts,[p.output_prefix '.stoichiometry'],struct('species',{species},'reaction',{reactions},'integer_coefficient',v),struct(),def);
  species={};elements={};v=[];
  for j=1:numel(R.species),for k=1:numel(R.elements),species{end+1,1}=R.species{j};elements{end+1,1}=R.elements{k};v(end+1,1)=R.element_matrix(k,j);endfor;endfor
  receipts=commit(receipts,[p.output_prefix '.elements'],struct('species',{species},'element_or_formal_charge',{elements},'integer_coefficient',v),struct(),def);
  C=R.checks;cols=struct('check_name',{{C.name}'},'actual',[C.actual]','limit',[C.limit]','unit_label',{{C.unit}'},'comparison',{{C.comparison}'},'passed',double([C.pass]'));
  receipts=commit(receipts,[p.output_prefix '.checks'],cols,struct(),def);
endfunction
function unit=unit_for(table,key)
  unit='1';
  if strcmp(table,'states')
    if any(strcmp(key,{'time_s','dt_s'})),unit='s';elseif strncmp(key,'rate_used_',10),unit='mol/s';elseif strncmp(key,'I_',2),unit='A';elseif strncmp(key,'Q_',2),unit='A*s';elseif !any(strcmp(key,{'case_index','level','step','tiny_negative_flag','dt_limiter_code'})),unit='mol';endif
  elseif strcmp(table,'checkpoints')
    if strcmp(key,'time_s'),unit='s';elseif strcmp(key,'Q_C'),unit='A*s';elseif !any(strcmp(key,{'case_index','level'})),unit='mol';endif
  elseif strcmp(table,'balances')
    if strcmp(key,'time_s'),unit='s';elseif any(strcmp(key,{'anode_Q_residual','Q_limit','cathode_Q_residual'})),unit='A*s';elseif !any(strcmp(key,{'case_index','level','step','element_scaled_max'})),unit='mol';endif
  elseif strcmp(table,'diagnostics')
    if any(strcmp(key,{'time_s','tau_s','tauB_frozen_s'})),unit='s';elseif any(strcmp(key,{'formal_B_mol','chloride_mol','Bq_frozen_mol'})),unit='mol';elseif any(strcmp(key,{'C_mol_s','b_mol_s','K_mol_s','Ndot_exact_rule_mol_s','Ndotq_mol_s'})),unit='mol/s';endif
  elseif strcmp(table,'descriptors')
    if strcmp(key,'tau_s'),unit='s';elseif strcmp(key,'final_B_mol'),unit='mol';endif
  elseif strcmp(table,'summary')
    if any(strcmp(key,{'dt_max_s','t50_s','t90_s'})),unit='s';elseif any(strcmp(key,{'final_N_atoms_mol','final_oxidant_mol','stationary_error_max'})),unit='mol';endif
  endif
endfunction
function receipts=commit(receipts,id,cols,units,def)
  def.dataset_id=id;keys=fieldnames(cols);count=numel(cols.(keys{1}));writer=gxtxt_api_call('DATASET_PUBLICATION_API_v2','begin',{def});
  try
    gxtxt_api_call('DATASET_PUBLICATION_API_v2','declare_dimension',{writer,'row',count,struct('extendible',false)});
    for k=1:numel(keys)
      key=keys{k};v=cols.(key);unit='1';if isfield(units,key),unit=units.(key);endif
      if numel(v)!=count,error('Reduced:Shape','Column mismatch %s',key);endif
      if iscell(v),dtype='string';kind='text';else
        v=full(v);if !isreal(v)||any(!isfinite(v(:))),error('Reduced:Finite','Finite real dense publication column required: %s',key);endif
        dtype='float64';kind='number';
      endif
      schema=struct('dtype',dtype,'value_kind',kind,'rank',1,'dimension_ids',{{'row'}},'name',key,'unit',unit,'coordinate_role','data','axis_kind','explicit');
      schema=elec_reaction_time_schema(key,schema);
      gxtxt_api_call('DATASET_PUBLICATION_API_v2','declare_variable',{writer,key,schema});
      gxtxt_api_call('DATASET_PUBLICATION_API_v2','write_variable',{writer,key,v,count});
    endfor
    receipt=gxtxt_api_call('DATASET_PUBLICATION_API_v2','finalize',{writer});receipts{end+1}=receipt;fprintf('CANONICAL_RECEIPT %s\n',jsonencode(receipt));
  catch err
    try gxtxt_api_call('DATASET_PUBLICATION_API_v2','abort',{writer});catch,end_try_catch
    rethrow(err);
  end_try_catch
endfunction
