function receipts=network_publish(ctx,prefix,network,R,producer_version)
% Public canonical Dataset ownership and standard Curve Viewer consumption.
  % Whole-bundle validation must finish BEFORE the first numeric writer exists.
  if !isfield(R,'valid_trajectory')||!R.valid_trajectory,error('Network:Publication','A failed trajectory cannot be published as numeric canonical data');endif
  fields={'time_s','requested_time_s','amounts_mol','concentrations_mol_m3','rates_mol_s','extents_mol',...
    'balance_totals_mol','external_exchange_mol','balance_residual_mol','kinematic_residual_mol',...
    'minimum_amount_mol','negative_amount_count','retained_negative_amount_count'};
  for f=fields
    v=R.(f{1});if !isnumeric(v)||!isreal(v)||any(!isfinite(v(:))),error('Network:NumericalDomain','Numeric publication refused: nonfinite or nonreal computed field %s',f{1});endif
  endfor
  def=struct('contract','table.generic','storage','auto','replace_owned',false,'producer_version',producer_version,...
    'source_dataset_ids',{{[prefix '.network']}},'source','User-defined reaction network',...
    'provenance',['Native Job ' ctx.run_id '; source bundle ' ctx.script_sha256 '; requested solver ' R.solver.method '; actual backend ' R.solver.backend_method '; integration protocol ' R.solver.integration_protocol],...
    'notes',['dn/dt=S*r; amount basis mol; explicit constant volume; directed channels. ' R.scientific_status '. Composition: ' R.composition_status '. Positivity checks provider-returned states and retained endpoints; no continuous-time proof. Integration restarts on adjacent requested endpoints and retains every provider-returned row. Missing composition means partial declared-element totals only, never verified chemical conservation. Formal-charge ledger is mol of elementary-charge equivalents, not coulombs. Negative counts refer to returned solver rows; retained-grid counts are separate. No experimental uncertainty estimated; numerical negatives are never clipped.']);
  receipts={};
  specs={'amounts','amounts_mol','mol','species_ids';'concentrations','concentrations_mol_m3','mol/m^3','species_ids';...
    'rates','rates_mol_s','mol/s','reaction_ids';'extents','extents_mol','mol','reaction_ids';...
    'balance_totals','balance_totals_mol','mol','balance_labels';'external_exchange','external_exchange_mol','mol','balance_labels';...
    'balance_residual','balance_residual_mol','mol','balance_labels';'kinematic_residual','kinematic_residual_mol','mol','species_ids'};
  for i=1:rows(specs)
    labels=R.(specs{i,4});matrix=R.(specs{i,2});cols=struct('time_s',R.time_s,'requested_time_s',R.requested_time_s);units=struct('time_s','s','requested_time_s','s');
    for j=1:numel(labels),key=['v_' labels{j}];cols.(key)=matrix(:,j);units.(key)=specs{i,3};endfor
    def.dataset_id=[prefix '.' specs{i,1}];receipts{end+1}=publish(def,cols,units);
  endfor
  cols=struct();units=struct();
  for k=1:numel(R.species_ids)
    key=['minimum_' R.species_ids{k}];cols.(key)=R.minimum_amount_mol(k);units.(key)='mol';
    key=['negative_count_' R.species_ids{k}];cols.(key)=R.negative_amount_count(k);units.(key)='1';
    key=['retained_negative_count_' R.species_ids{k}];cols.(key)=R.retained_negative_amount_count(k);units.(key)='1';
  endfor
  def.dataset_id=[prefix '.diagnostics'];receipts{end+1}=publish(def,cols,units);
endfunction
function receipt=publish(def,cols,units)
  keys=fieldnames(cols);count=numel(cols.(keys{1}));writer=gxtxt_api_call('DATASET_PUBLICATION_API_v2','begin',{def});
  try
    gxtxt_api_call('DATASET_PUBLICATION_API_v2','declare_dimension',{writer,'row',count,struct('extendible',false)});
    for k=1:numel(keys)
      key=keys{k};value=cols.(key);
      schema=struct('dtype','float64','value_kind','number','rank',1,'dimension_ids',{{'row'}},'name',key,'unit',units.(key),'coordinate_role','data','axis_kind','explicit');
      schema=elec_reaction_time_schema(key,schema);
      if strcmp(key,'time_s'),schema.semantic_reason='Actual provider-returned state timestamp carried through declared segmented integration';endif
      if strcmp(key,'requested_time_s')
        schema.display_label='Requested endpoint [s]';
        schema.semantic_role='data';
      endif
      if isfield(cols,'time_s')&&!strcmp(key,'time_s'),schema.coordinate_variable_ids='time_s';endif
      gxtxt_api_call('DATASET_PUBLICATION_API_v2','declare_variable',{writer,key,schema});
      gxtxt_api_call('DATASET_PUBLICATION_API_v2','write_variable',{writer,key,value,count});
    endfor
    receipt=gxtxt_api_call('DATASET_PUBLICATION_API_v2','finalize',{writer});
  catch err
    try gxtxt_api_call('DATASET_PUBLICATION_API_v2','abort',{writer});catch,end_try_catch
    rethrow(err);
  end_try_catch
endfunction
