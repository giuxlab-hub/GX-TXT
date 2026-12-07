function [model,p]=elec_reaction_plan(ctx,catalog)
% Pure configuration validation; this function never evaluates mathematics.
  if !isstruct(ctx)||!all(isfield(ctx,{'module_id','run_id','script_sha256','parameters','inputs','output_dir','bundle_dir'}))
    error('Reaction:Context','Actual packaged native context required');
  endif
  if !any(strcmp(ctx.module_id,{'viewer.electrochemical_reaction_workflow','analysis.octave_script'}))||isempty(ctx.run_id)||isempty(ctx.script_sha256)
    error('Reaction:Context','Native module identity required');
  endif
  if !strcmp(catalog.schema,'gxtxt.electrochemical_reaction_catalog.v1')
    error('Reaction:Catalog','Unsupported catalogue schema');
  endif
  q=ctx.parameters;
  if !all(isfield(q,{'model_id','case_set','output_prefix'})),error('Reaction:Parameters','Model, case set and fresh prefix required');endif
  models=catalog.models;
  if iscell(models),models=[models{:}];endif
  selected=find(strcmp({models.id},q.model_id));
  if numel(selected)!=1,error('Reaction:Model','Choose one declared model');endif
  model=models(selected);
  if !strcmp(q.case_set,model.case_set),error('Reaction:Cases','Only the complete reviewed case batch is admitted');endif
  if isempty(regexp(q.output_prefix,'^[A-Za-z][A-Za-z0-9_.-]{0,100}$','once'))
    error('Reaction:Prefix','A bounded fresh output prefix is required');
  endif
  keys=fieldnames(catalog.approved_parameters);p=struct();
  for k=1:numel(keys)
    key=keys{k};
    if !isfield(q,key)||!isnumeric(q.(key))||!isscalar(q.(key))||!isfinite(q.(key))||q.(key)<0
      error('Reaction:ParameterDomain','The existing kernel requires a finite nonnegative scalar %s',key);
    endif
    p.(key)=q.(key);
  endfor
  if any([p.volume_m3,p.F_C_mol,p.M_N_g_mol,p.initial_N_g_m3]<=0),error('Reaction:ParameterDomain','Volume, Faraday constant, nitrogen molar mass and nominal nitrogen must be positive');endif
  if !isstruct(ctx.inputs)||!isfield(ctx.inputs,'primary')||!isfield(ctx.inputs.primary,'dataset_id')||isempty(ctx.inputs.primary.dataset_id)
    error('Reaction:Paper','Bind the authentic paper under primary');
  endif
  p.source_dataset_id=ctx.inputs.primary.dataset_id;
  p.output_prefix=q.output_prefix;p.specification_sha256=model.specification_sha256;
  if model.requires_baseline
    if !isfield(ctx.inputs,'baseline')||!isfield(ctx.inputs.baseline,'dataset_id')||isempty(ctx.inputs.baseline.dataset_id)
      error('Reaction:Baseline','Bind the verified fresh native reduced checkpoints Dataset');
    endif
    p.baseline_dataset_id=ctx.inputs.baseline.dataset_id;
    if strcmp(p.baseline_dataset_id,p.source_dataset_id),error('Reaction:Baseline','Baseline and paper must be distinct canonical Datasets');endif
  endif
endfunction
