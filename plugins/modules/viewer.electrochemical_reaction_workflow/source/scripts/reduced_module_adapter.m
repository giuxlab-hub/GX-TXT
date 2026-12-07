function reduced_module_adapter(ctx,p)
% Engineering adapter; unchanged scientific evaluator; publisher adds only elapsed-time metadata.
if !all(isfield(ctx,{'output_dir','run_id','script_sha256','inputs'})),error('Reduced:Context','Actual registered native context required');endif
try
  todo={ctx.inputs};bound={};
  while !isempty(todo)
    value=todo{end};todo(end)=[];
    if isstruct(value)
      for j=1:numel(value)
        if isfield(value(j),'dataset_id')&&ischar(value(j).dataset_id),bound{end+1}=value(j).dataset_id;endif
        names=fieldnames(value(j));for k=1:numel(names),v=value(j).(names{k});if isstruct(v)||iscell(v),todo{end+1}=v;endif;endfor
      endfor
    elseif iscell(value),todo=[todo,value(:)'];endif
  endwhile
  if !any(strcmp(bound,p.source_dataset_id)),error('Reduced:Binding','Actual bound HAL PDF required');endif
  cv=gxtxt_api_call('UNIT_REGISTRY_API_v1','convert',{1,'mm','m'});
  if !isscalar(cv)||!isfinite(cv)||abs(cv-.001)>1e-13,error('Reduced:Unit','Native mm-to-m conversion failed');endif
  R=reduced_evaluate(p);
  % Preserve complete fresh numerical evidence before scientific checks can fail.
  diagnostics_path=fullfile(ctx.output_dir,'reduced_diagnostics.mat');
  save('-mat7-binary',diagnostics_path,'R');
  report=struct('schema','elec.reduced.illustrative.v1','source_version','1.0.3','run_id',ctx.run_id,'project_sha256',ctx.script_sha256,'module_id',ctx.module_id, ...
    'parameters',p,'input_bindings',ctx.inputs,'runtime',struct('octave_version',version(),'architecture',computer(),'OMP_NUM_THREADS',getenv('OMP_NUM_THREADS'),'OPENBLAS_NUM_THREADS',getenv('OPENBLAS_NUM_THREADS')), ...
    'legacy_reference_experiment_id','experiment-20261117T171059Z-846242-1794935459579080-1','validation_status',R.validation_status, ...
    'arithmetic_checks_passed',R.arithmetic_checks_passed,'convergence_verified',R.convergence_verified,'convergence_rows_assessed',R.convergence_rows_assessed,'convergence_rows_total',R.convergence_rows_total, ...
    'required_checks_passed',R.passed,'diagnostics_artifact','reduced_diagnostics.mat','diagnostics_format','MATLAB-v7 binary via Octave -mat7-binary', ...
    'complete_evaluation_returned',true,'completed_case_levels',size(R.summary,1),'retained_state_rows',size(R.states,1),'retained_balance_rows',size(R.balances,1),'retained_checkpoint_rows',size(R.checkpoints,1), ...
    'elemental_scale_convention','initial absolute elemental amounts plus abs(E)*abs(nu)*cumulative_extents; both consumed and produced species contributions', ...
    'total_steps',R.total_steps,'cases',{R.cases},'checks',R.checks,'implicit_residual_by_level',R.implicit_residual_by_level, ...
    'scope','Shared illustrative production/loss alternatives only; no RPM fit, no physical pH, no assay/N2 validation; zero stripping explicit');
  reportpath=fullfile(ctx.output_dir,'reduced_report.json');fid=fopen(reportpath,'w');if fid<0,error('Reduced:Output','Cannot write owned diagnostic');endif
  unwind_protect
    fprintf(fid,'%s\n',jsonencode(report));
  unwind_protect_cleanup
    fclose(fid);
  end_unwind_protect
  if !R.passed,error('Reduced:Checks','Required checks/coverage incomplete; owned report retained, no PASS publication');endif
  receipts=reduced_publish(ctx,p,R);
  request=struct('dataset_id',[p.output_prefix '.report'],'contract','document.text','format','json','source_file',reportpath,'storage_kind','text','media_type','application/json','producer_version','1.0.3','source_dataset_ids',{{p.source_dataset_id}},'source','Illustrative reduced native Project','provenance',['Actual run ' ctx.run_id '; Project SHA ' ctx.script_sha256],'notes','Numerical verification only; no mechanistic/assay/physical validation.');
  receipt=gxtxt_api_call('DATASET_FILE_PUBLICATION_API_v1','publish',{request});fprintf('CANONICAL_RECEIPT %s\n',jsonencode(receipt));
  fid=fopen(fullfile(ctx.output_dir,'reduced_publication_receipts.json'),'w');if fid<0,error('Reduced:Output','Cannot write owned diagnostic');endif
  unwind_protect
    fprintf(fid,'%s\n',jsonencode(struct('tables',{receipts},'report',receipt)));
  unwind_protect_cleanup
    fclose(fid);
  end_unwind_protect
catch err
  failure=struct('schema','elec.reduced.failure.v1','run_id',ctx.run_id,'project_sha256',ctx.script_sha256,'parameters',p,'complete_evaluation_returned',exist('R','var')==1,'diagnostics_artifact_if_written','reduced_diagnostics.mat','early_guard_scope','If evaluator did not return, no complete69integration evidence is claimed; retained guard message/stack only', ...
    'identifier',err.identifier,'message',err.message,'stack',err.stack);
  fid=fopen(fullfile(ctx.output_dir,'reduced_failure.json'),'w');
  if fid>=0
    unwind_protect
      fprintf(fid,'%s\n',jsonencode(failure));
    unwind_protect_cleanup
      fclose(fid);
    end_unwind_protect
  endif
  rethrow(err);
end_try_catch

endfunction
