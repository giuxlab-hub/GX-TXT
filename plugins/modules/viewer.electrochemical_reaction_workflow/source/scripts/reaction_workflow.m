% Native packaged Script Module entrypoint. No standalone producer route.
gxtxt_api_require('DATASET_PUBLICATION_API_v2@2');
gxtxt_api_require('DATASET_FILE_PUBLICATION_API_v1@1');
gxtxt_api_require('UNIT_REGISTRY_API_v1@1');
ctx=gxtxt_context();
% Installed legacy Analysis dispatch has no Supervisor Job. Refuse that route.
if strcmp(ctx.module_id,'analysis.electrochemical_reaction_workflow')
  error('Reaction:NativeModuleDispatchUnavailable','Legacy packaged Analysis execution lacks a Supervisor Job; use the complete source through the native registered Project/Runner while a module GUI Job adapter is pending');
endif
ctx.bundle_dir=fileparts(mfilename('fullpath'));
catalog=elec_reaction_catalog();
[model,p]=elec_reaction_plan(ctx,catalog);
% CORE snapshots and hashes the complete bundle before starting this source.
if !strcmp(hash('sha256',fileread(fullfile(ctx.bundle_dir,model.kernel_file))),model.kernel_sha256)
  error('Reaction:Source','Reviewed kernel identity differs');
endif
record=struct('schema','gxtxt.electrochemical_reaction_execution.v1','state','PREPARED','module_version','0.2.1','model',model,'parameters',p,'run_id',ctx.run_id,'script_sha256',ctx.script_sha256,'inputs',ctx.inputs,'scientific_status','Illustrative fixed models; no physical or assay validation');
reference_scope=true;keys=fieldnames(catalog.approved_parameters);
for k=1:numel(keys),key=keys{k};reference_scope=reference_scope&&isequal(p.(key),catalog.approved_parameters.(key));endfor
record.reference_parameter_scope=reference_scope;
if !reference_scope,record.verification_scope='User-changed parameters: outside retained reference-run verification; existing kernel checks still apply';else record.verification_scope='Reference nominal parameter preset; actual execution verification remains separate';endif
record_path=fullfile(ctx.output_dir,'reaction_workflow_receipt.json');
elec_reaction_receipt(record_path,record);
try
  feval(model.adapter,ctx,p);
  record.state='EXECUTED';
  record.execution_scope='Adapter returned after numerical checks and canonical publication; native Job terminal state remains CORE authority';
  elec_reaction_receipt(record_path,record);
catch err
  record.state='FAILED';record.error_identifier=err.identifier;record.error_message=err.message;
  elec_reaction_receipt(record_path,record);
  rethrow(err);
end_try_catch

% Bounded native Bridge result; scientific arrays stay canonical Dataset-owned.
receipt=struct('schema','gxtxt.viewer_bridge_result.v1','module_id',ctx.module_id,'run_id',ctx.run_id,'action','run','result',record);
elec_reaction_receipt(fullfile(ctx.output_dir,'viewer_bridge_result.json'),receipt);
