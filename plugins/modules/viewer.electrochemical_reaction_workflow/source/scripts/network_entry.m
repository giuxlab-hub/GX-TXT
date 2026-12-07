% Generic data-only network workflow. Actual Viewer Bridge admits native Jobs.
gxtxt_api_require('NUMERIC_API_v1@1');
gxtxt_api_require('DOCUMENT_SOURCE_API_v1@1');
gxtxt_api_require('DATASET_PUBLICATION_API_v2@2');
gxtxt_api_require('TABLE_STREAM_API_v3@3');
gxtxt_api_require('DATASET_VIEWER_API_v1@1');
ctx=gxtxt_context();q=ctx.parameters;source_receipt=struct();
if strcmp(q.mode,'import')
  if !isfield(ctx.inputs,'network'),error('Network:Source','Bind a canonical network text Dataset');endif
  source_receipt=gxtxt_api_call('DOCUMENT_SOURCE_API_v1','read',{struct('dataset_id',ctx.inputs.network.dataset_id,'limit',262144)});
  if !source_receipt.complete,error('Network:Source','Truncated network JSON cannot be imported');endif
  q.network_json=source_receipt.source;
endif
if numel(q.network_json)>262144,error('Network:Size','Network JSON exceeds 256 KiB');endif
network=jsondecode(q.network_json,'makeValidName',false);frozen={};
if !isfield(network,'forcings')||isempty(network.forcings)
  model=reaction_network('validate',network);
elseif strcmp(q.mode,'import')
  % Import preserves logical references; it does not invent source samples.
  model=struct('composition_status','IMPORTED_REQUIRES_FORCING_REVIEW_AND_VALIDATION');
else
  [frozen,network]=network_forcings(network,ctx.inputs,strcmp(q.mode,'review_forcings'));
  if strcmp(q.mode,'review_forcings'),model=struct('composition_status','FORCINGS_REVIEWED_NETWORK_VALIDATION_PENDING');else model=reaction_network('validate',network,frozen);endif
  save('-binary',fullfile(ctx.output_dir,'FROZEN_FORCING_INPUTS.mat'),'frozen');
  % Octave JSON decoding collapses a one-element object array to a scalar
  % struct. The editor and exported model use arrays, including one-row lists.
  wire_network=network;
  for name={'species','parameters','reactions','forcings'}
    rows=network.(name{1});
    if isstruct(rows),rows=num2cell(rows);elseif isempty(rows),rows={};endif
    wire_network.(name{1})=rows;
  endfor
  q.network_json=jsonencode(wire_network);
endif
record=struct('schema','gxtxt.reaction_network_execution.v1','module_version','0.2.7',...
  'mode',q.mode,'run_id',ctx.run_id,'script_sha256',ctx.script_sha256,...
  'network_sha256',hash('sha256',q.network_json),'network_json',q.network_json,...
  'source_receipt',source_receipt,'input_bindings',ctx.inputs,...
  'composition_status',model.composition_status,'scientific_status','User-defined network; no physical validation claimed');
if !isempty(frozen)
  summaries={};for k=1:numel(frozen)
    f=frozen{k};summaries{end+1}=struct('id',f.id,'source',f.source,'unit',f.unit,'row_count',numel(f.time_s),'time_start_s',f.time_s(1),'time_end_s',f.time_s(end),'time_values_sha256',f.time_values_sha256,'forcing_values_sha256',f.forcing_values_sha256,'clock',f.clock,'method',f.method,'extrapolation',f.extrapolation);
  endfor
  captured_path=fullfile(ctx.output_dir,'FROZEN_FORCING_INPUTS.json');fid=fopen(captured_path,'w');if fid<0,error('Network:Forcing','Cannot retain frozen input artifact');endif
  unwind_protect,fprintf(fid,'%s\n',jsonencode(struct('schema','gxtxt.network_forcing_inputs.v1','inputs',{frozen})));unwind_protect_cleanup,fclose(fid);end_unwind_protect
  record.forcing_snapshots=summaries;record.forcing_input_artifact='FROZEN_FORCING_INPUTS.json';record.forcing_input_artifact_sha256=hash('sha256',fileread(captured_path));
  record.forcing_capture_policy='ONE_START_CAPTURE_PUBLIC_DATASET_GUARDS_NO_RHS_SOURCE_READ';
endif
publishes_model=any(strcmp(q.mode,{'save_model','solve'}));
if publishes_model&&isempty(regexp(q.output_prefix,'^[A-Za-z][A-Za-z0-9_.-]{0,100}$','once'))
  error('Network:Prefix','A fresh bounded output prefix is required');
endif
if strcmp(q.mode,'solve')
  result=reaction_network('solve',network,frozen);
  if !result.valid_trajectory
    % Failed raw trajectory is a Job artifact, never an accepted canonical curve.
    save('-binary',fullfile(ctx.output_dir,'FAILED_RAW_NETWORK_TRAJECTORY.mat'),'result','network');
    if strcmp(result.numerical_domain_status,'FAILED_NONFINITE_COMPUTED_QUANTITIES')
      error('Network:NumericalDomain','Computed publication quantities are nonfinite (%s); raw failure retained only as Job artifact',strjoin(result.numerical_domain_failures,','));
    endif
    error('Network:Positivity','Accepted amount exceeds its declared negative tolerance; raw failure retained only as Job artifact');
  endif
endif
% Failed integrations leave their diagnostics in the Job without publishing a model.
if publishes_model
  description=gxtxt_api_call('DOCUMENT_SOURCE_API_v1','describe',{struct()});
  record.model_publication=gxtxt_api_call('DOCUMENT_SOURCE_API_v1','write',{struct('mode','new','dataset_id',[q.output_prefix '.network'],'text',[q.network_json sprintf('\n')],'expected_session',description.session)});
endif
if strcmp(q.mode,'solve')
  record.solver=struct('requested_method',result.solver.method,'actual_backend',result.solver.backend_method,'integration_protocol',result.solver.integration_protocol,'returned_solver_rows',numel(result.solver.time),'retained_rows',numel(result.time_s));
  record.solver.requested_time_s=result.requested_time_s;record.solver.actual_time_s=result.time_s;
  record.solver.state_timestamp_policy=result.solver.state_timestamp_policy;
  record.publications=network_publish(ctx,q.output_prefix,network,result,record.module_version);
  record.accepted_state_positivity=result.accepted_state_positivity;
  record.positivity_scope=result.positivity_scope;
  record.numerical_domain_status=result.numerical_domain_status;
endif
record.state='EXECUTED';
fid=fopen(fullfile(ctx.output_dir,'viewer_bridge_result.json'),'w');
if fid<0,error('Network:Receipt','Cannot create native Job receipt');endif
unwind_protect
  fprintf(fid,'%s\n',jsonencode(struct('schema','gxtxt.viewer_bridge_result.v1','module_id',ctx.module_id,'run_id',ctx.run_id,'action','run','result',record)));
unwind_protect_cleanup,fclose(fid);end_unwind_protect
