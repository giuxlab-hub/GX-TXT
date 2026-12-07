function out=reaction_network(action,net,varargin)
% Data-driven homogeneous/boundary amount network; public Numeric owns maths.
% No ELEC constants, cases, equations or reaction identities are built in.
  captured={};if !isempty(varargin)&&iscell(varargin{1}),captured=varargin{1};varargin=varargin(2:end);endif
  if strcmp(action,'validate'),out=prepare(net,captured);return;endif
  model=prepare(net,captured);
  if strcmp(action,'rates'),out=rates(model,varargin{1},varargin{2});return;endif
  if !strcmp(action,'solve'),error('Network:Action','Unknown network action');endif
  grid=linspace(net.time.start_s,net.time.end_s,net.time.samples)';
  % Retain/check all provider-returned adaptive/refined rows on each two-point
  % span. dense_times merges grids and hides internal rows; never use it.
  ns=numel(model.n0);nr=numel(model.reactions);
  rhs=@(t,y) derivative(model,t,y,ns);
  state=zeros(numel(grid),ns+nr);state(1,:)=[model.n0;zeros(nr,1)]';
  retained_time=grid;accepted_time=grid(1);accepted_state=state(1,:);segments={};backends={};
  for interval=1:numel(grid)-1
    segment=network_numeric('foundation','ode','solve',rhs,[retained_time(interval);grid(interval+1)],state(interval,:)',net.solver);
    if !segment.success||segment.cancelled||segment.terminated_by_event||numel(segment.time)<2||any(!isfinite(segment.time))||any(diff(segment.time)<0)||segment.time(end)<=retained_time(interval)||any(segment.state_imaginary(:)!=0)
      error('Network:Integration','Public ODE segment did not complete the requested real endpoint');
    endif
    if rows(segment.state_real)!=numel(segment.time)||columns(segment.state_real)!=ns+nr||any(!isfinite(segment.state_real(:)))
      error('Network:Integration','Public ODE returned an invalid state trajectory');
    endif
    state(interval+1,:)=segment.state_real(end,:);
    % Public completion can return a terminal time differing by floating
    % representation. Carry/publish the ACTUAL time; never relabel its state.
    retained_time(interval+1)=segment.time(end);
    accepted_time=[accepted_time;segment.time(2:end)];
    accepted_state=[accepted_state;segment.state_real(2:end,:)];
    segments{end+1}=segment;backends{end+1}=segment.backend_method;
  endfor
  result=struct('method',net.solver.method,'backend_method',strjoin(unique(backends,'stable'),','),...
    'integration_protocol','ADJACENT_TWO_POINT_SPANS_WITH_FULL_RETURNED_STATE_CHECK',...
    'time',accepted_time,'state_real',accepted_state,'segments',{segments},'success',true,...
    'retained_time',retained_time,'requested_time',grid,'retained_state_real',state,...
    'state_timestamp_policy','ACTUAL_PROVIDER_TERMINAL_TIMES_CARRIED_FORWARD');
  amounts=state(:,1:ns);extents=state(:,ns+1:end);accepted_amounts=accepted_state(:,1:ns);
  rr=zeros(rows(amounts),nr);
  for k=1:rows(amounts),rr(k,:)=rates(model,retained_time(k),amounts(k,:)')';endfor
  exchange=extents(:,model.boundary)*(model.composition*model.S(:,model.boundary))';
  totals=amounts*model.composition';initial=model.composition*model.n0;
  out=struct('time_s',retained_time,'requested_time_s',grid,'amounts_mol',amounts,'concentrations_mol_m3',amounts/net.volume_m3,...
    'rates_mol_s',rr,'extents_mol',extents,'balance_totals_mol',totals,...
    'external_exchange_mol',exchange,'balance_residual_mol',totals-repmat(initial',rows(amounts),1)-exchange,...
    'kinematic_residual_mol',amounts-repmat(model.n0',rows(amounts),1)-extents*model.S',...
    'minimum_amount_mol',min([accepted_amounts;amounts]),'negative_amount_count',sum(accepted_amounts<0),...
    'accepted_minimum_amount_mol',min(accepted_amounts),'retained_minimum_amount_mol',min(amounts),...
    'retained_negative_amount_count',sum(amounts<0),...
    'composition_status',model.composition_status,'balance_labels',{model.balance_labels},...
    'species_ids',{model.species_ids},'reaction_ids',{model.reaction_ids},'solver',result,...
    'scientific_status','User-defined network; numerical execution is not physical validation');
  out.accepted_state_positivity='PASS_DECLARED_AMOUNT_TOLERANCES';
  out.positivity_scope='PROVIDER_RETURNED_STATES_AND_RETAINED_ENDPOINTS_NOT_CONTINUOUS_TIME_PROOF';
  out.numerical_domain_status='PASS_FINITE_COMPUTED_QUANTITIES';out.numerical_domain_failures={};
  fields={'time_s','requested_time_s','amounts_mol','concentrations_mol_m3','rates_mol_s','extents_mol',...
    'balance_totals_mol','external_exchange_mol','balance_residual_mol','kinematic_residual_mol',...
    'minimum_amount_mol','negative_amount_count','accepted_minimum_amount_mol','retained_minimum_amount_mol','retained_negative_amount_count'};
  for f=fields
    v=out.(f{1});
    if !isnumeric(v)||!isreal(v)||any(!isfinite(v(:))),out.numerical_domain_failures{end+1}=f{1};endif
  endfor
  out.valid_trajectory=isempty(out.numerical_domain_failures);
  if !out.valid_trajectory,out.numerical_domain_status='FAILED_NONFINITE_COMPUTED_QUANTITIES';endif
  for k=1:ns
    if !model.species{k}.signed_reservoir&&any([accepted_amounts(:,k);amounts(:,k)]<-model.species{k}.absolute_tolerance_mol)
      out.valid_trajectory=false;out.accepted_state_positivity='FAILED_AMOUNT_BELOW_DECLARED_TOLERANCE';
    endif
  endfor
endfunction

function m=prepare(n,captured)
  required(n,{'schema','id','volume_m3','species','parameters','reactions','time','solver'});
  if !strcmp(n.schema,'gxtxt.reaction_network.v1'),error('Network:Schema','Unsupported network schema');endif
  identity(n.id);positive(n.volume_m3,'Constant volume m^3');
  required(n.time,{'start_s','end_s','samples'});required(n.solver,{'method','reltol','abstol','max_step'});
  finite_scalar(n.time.end_s,'End time');finite_scalar(n.time.samples,'Time samples');
  positive(n.solver.reltol,'Solver relative tolerance');positive(n.solver.abstol,'Solver absolute tolerance');positive(n.solver.max_step,'Maximum solver step');
  if !any(strcmp(n.solver.method,{'ode45','ode15s'})),error('Network:Solver','Choose public Numeric ode45 or ode15s');endif
  if !all(ismember(fieldnames(n.solver),{'method','reltol','abstol','max_step'})),error('Network:Solver','Unsupported solver setting');endif
  positive(n.time.end_s-n.time.start_s,'Time interval');finite_scalar(n.time.start_s,'Start time');
  if n.time.samples<2||n.time.samples>10001||n.time.samples!=fix(n.time.samples),error('Network:Size','Time samples must be an integer from 2 to 10001');endif
  species=items(n.species);parameters=items(n.parameters);rx=items(n.reactions);
  ns=numel(species);nr=numel(rx);
  if ns<1||ns>48||nr<1||nr>128||numel(parameters)>14||ns+numel(parameters)+2>64,error('Network:Size','Network exceeds 48 species, 128 reactions, 14 parameters or 64 expression symbols');endif
  ids={};n0=zeros(ns,1);elements={};element_known=false(1,ns);charge_known=false(1,ns);symbols=struct('t',n.time.start_s,'V',n.volume_m3);units=struct('t','s','V','m^3');
  for k=1:ns
    s=species{k};required(s,{'id','formula','elements','charge','initial_value','unit','signed_reservoir','absolute_tolerance_mol','initial_basis'});identity(s.id);
    positive(s.absolute_tolerance_mol,'Accepted-state absolute amount tolerance mol');
    if !ischar(s.formula)||numel(s.formula)>1024,error('Network:Formula','Formula label must be bounded text; explicit composition governs balance');endif
    if any(strcmp(s.id,[ids,{'t','V','pi','e'}])),error('Network:Identity','Species IDs must be unique and not reserved');endif
    ids{end+1}=s.id;finite_scalar(s.initial_value,'Initial amount');
    if !islogical(s.signed_reservoir)||!isscalar(s.signed_reservoir),error('Network:Reservoir','signed_reservoir must be a boolean');endif
    if s.initial_value<0&&!s.signed_reservoir,error('Network:Amount','Negative initial amount requires explicit signed bookkeeping reservoir');endif
    target='mol';if strcmp(s.initial_basis,'concentration'),target='mol/m^3';elseif !strcmp(s.initial_basis,'amount'),error('Network:Basis','Initial basis must be amount or concentration');endif
    conversion=network_numeric('expression_evaluate','a',struct('a',s.initial_value),struct('a',s.unit),struct('output_unit',target));
    n0(k)=conversion.values;if strcmp(s.initial_basis,'concentration'),n0(k)*=n.volume_m3;endif;
    computed_finite(n0(k),'Converted initial amount');symbols.(s.id)=n0(k);units.(s.id)='mol';
    if !isstruct(s.elements)||numel(s.elements)!=1,error('Network:Elements','Element composition must be an element-to-count object');endif
    for e=fieldnames(s.elements)'
      if isempty(regexp(e{1},'^[A-Z][a-z]?$','once')),error('Network:Elements','Element keys must be chemical element symbols');endif
      v=s.elements.(e{1});finite_scalar(v,'Element count');
      if v<0||v!=fix(v)||v>flintmax,error('Network:Elements','Element counts must be exact nonnegative integers within binary64 range');endif
      elements=union(elements,e);element_known(k)=element_known(k)||v>0;
    endfor
    if !isempty(s.charge),finite_scalar(s.charge,'Formal species charge');charge_known(k)=true;endif
  endfor
  pids={};
  for k=1:numel(parameters)
    p=parameters{k};required(p,{'id','value','unit'});identity(p.id);finite_scalar(p.value,'Parameter value');
    if any(strcmp(p.id,[ids,pids,{'t','V','pi','e'}])),error('Network:Identity','Parameter IDs must be unique and not reserved');endif
    % Parse/convert each declared unit through the public expression owner.
    network_numeric('expression_evaluate','a',struct('a',p.value),struct('a',p.unit));
    pids{end+1}=p.id;symbols.(p.id)=p.value;units.(p.id)=p.unit;
  endfor
  forcing_specs={};if isfield(n,'forcings'),forcing_specs=items(n.forcings);endif
  if numel(forcing_specs)!=numel(captured)||numel(captured)>8,error('Network:Forcing','Capture/review every named forcing before validation or integration');endif
  if ns+numel(parameters)+numel(captured)+2>64,error('Network:Size','Species, parameters and forcing symbols exceed the expression bound');endif
  fids={};
  for k=1:numel(captured)
    f=captured{k};required(f,{'id','time_s','values','unit','method','extrapolation','clock','source'});identity(f.id);
    if any(strcmp(f.id,[ids,pids,fids,{'t','V','pi','e'}]))||!strcmp(f.id,forcing_specs{k}.id),error('Network:Identity','Forcing symbols must be unique and distinct from species, parameters and reserved names');endif
    if !strcmp(f.method,'linear')||!strcmp(f.extrapolation,'error')||!strcmp(f.clock,'elapsed'),error('Network:Forcing','Unsupported forcing interpolation/clock policy');endif
    if !isnumeric(f.time_s)||!isreal(f.time_s)||!isnumeric(f.values)||!isreal(f.values)||!isvector(f.time_s)||!isvector(f.values)||numel(f.time_s)<2||numel(f.time_s)>65536||numel(f.time_s)!=numel(f.values)||any(!isfinite(f.time_s(:)))||any(!isfinite(f.values(:)))||any(diff(f.time_s(:))<=0),error('Network:Forcing','Frozen forcing requires finite paired strictly increasing original elapsed times');endif
    if n.time.start_s<f.time_s(1)||n.time.end_s>f.time_s(end),error('Network:ForcingDomain','Complete model elapsed interval must lie inside every forcing domain; no extrapolation or clock shift');endif
    fids{end+1}=f.id;symbols.(f.id)=f.values(1);units.(f.id)=f.unit;
    network_numeric('expression_evaluate','a',struct('a',f.values(1)),struct('a',f.unit),struct('output_unit',f.unit));
  endfor
  C=zeros(numel(elements)+1,ns);labels=[elements,{'formal_charge'}];
  for k=1:ns
    for j=1:numel(elements),if isfield(species{k}.elements,elements{j}),C(j,k)=species{k}.elements.(elements{j});endif,endfor
    if !isempty(species{k}.charge),C(end,k)=species{k}.charge;endif
  endfor
  computed_finite(n0/n.volume_m3,'Initial concentrations');
  computed_finite(C*n0,'Initial declared element/charge totals');
  S=zeros(ns,nr);rids={};boundary=false(1,nr);
  for j=1:nr
    r=rx{j};required(r,{'id','kind','stoichiometry','rate_type','rate_basis'});identity(r.id);
    if any(strcmp(r.id,rids)),error('Network:Identity','Reaction IDs must be unique');endif;rids{end+1}=r.id;
    if !any(strcmp(r.kind,{'homogeneous','boundary'})),error('Network:Boundary','Reaction kind must be homogeneous or boundary');endif
    boundary(j)=strcmp(r.kind,'boundary');
    if !any(strcmp(r.rate_basis,{'amount','concentration'})),error('Network:Basis','Rate basis must be amount or concentration');endif
    if !isstruct(r.stoichiometry)||numel(r.stoichiometry)!=1,error('Network:Stoichiometry','Stoichiometry must be an ID-to-number object');endif
    for q=fieldnames(r.stoichiometry)'
      k=find(strcmp(q{1},ids));if isempty(k),error('Network:Species','Unknown stoichiometric species');endif
      finite_scalar(r.stoichiometry.(q{1}),'Stoichiometric coefficient');S(k,j)=r.stoichiometry.(q{1});
    endfor
    if !any(S(:,j)),error('Network:Stoichiometry','A reaction requires nonzero stoichiometry');endif
    if strcmp(r.kind,'homogeneous')
      involved=find(S(:,j)!=0);
      verified_rows=[repmat(all(element_known(involved)),numel(elements),1);all(charge_known(involved))];
      verify_balance(C(verified_rows,:),S(:,j));
    endif
    if strcmp(r.rate_type,'mass_action')
      required(r,{'rate_constant','orders'});
      if !isstruct(r.orders)||numel(r.orders)!=1,error('Network:Order','Kinetic orders must be an ID-to-number object');endif
      if !any(strcmp(r.rate_constant,pids)),error('Network:Parameter','Mass-action constant must reference a declared parameter');endif
      expr=r.rate_constant;
      for q=fieldnames(r.orders)'
        if !any(strcmp(q{1},ids)),error('Network:Species','Unknown kinetic-order species');endif
        v=r.orders.(q{1});finite_scalar(v,'Kinetic order');if v<0,error('Network:Order','Mass-action kinetic orders must be nonnegative');endif
        expr=[expr '*' q{1} '^(' sprintf('%.17g',v) ')'];
      endfor
    elseif strcmp(r.rate_type,'expression')
      required(r,{'expression'});expr=r.expression;
    else error('Network:Rate','Rate type must be mass_action or expression');endif
    if !ischar(expr)||numel(expr)>8192,error('Network:Rate','Rate expression must be bounded text');endif
    u=units;target='mol/s';
    if strcmp(r.rate_basis,'concentration'),target='mol/m^3/s';for k=1:ns,u.(ids{k})='mol/m^3';endfor,endif
    % Shared public grammar/dimensional checker admits no code evaluation.
    network_numeric('expression_dimensions',expr,u,target);
    rx{j}.compiled_expression=expr;rx{j}.symbol_units=u;rx{j}.output_unit=target;
  endfor
  known=all(element_known)&&all(charge_known);
  status='CONSISTENT_DECLARED_COMPOSITION_TO_ARITHMETIC_PRECISION';if !known,status='UNVERIFIED_MISSING_COMPOSITION_OR_CHARGE';endif
  m=struct('network',n,'species', {species},'species_ids',{ids},'reaction_ids',{rids},'reactions',{rx},'n0',n0,'S',S,...
    'composition',C,'element_composition_known',element_known,'charge_known',charge_known,'composition_status',status,'balance_labels',{labels},'symbols',symbols,'units',units,'boundary',boundary,'forcings',{captured});
  % Validate initial numeric rate domains separately from dimensions.
  rates(m,n.time.start_s,n0);
endfunction

function out=rates(m,t,n)
  symbols=m.symbols;symbols.t=t;out=zeros(numel(m.reactions),1);
  for k=1:numel(m.forcings)
    f=m.forcings{k};q=network_numeric('interpolate',f.time_s,f.values,t,struct('method','linear','extrapolation','error'));symbols.(f.id)=q.yq;
  endfor
  for j=1:numel(m.reactions)
    r=m.reactions{j};
    for k=1:numel(n)
      symbols.(m.species_ids{k})=n(k);
      if strcmp(r.rate_basis,'concentration'),symbols.(m.species_ids{k})/=m.network.volume_m3;endif
    endfor
    result=network_numeric('expression_evaluate',r.compiled_expression,symbols,r.symbol_units,struct('output_unit',r.output_unit));
    v=result.values;if !isscalar(v)||!isreal(v)||!isfinite(v)||v<0,error('Network:RateDomain','Directed channel rate must be one finite nonnegative real value; solver trial domain errors are not accepted-state positivity checks');endif
    if strcmp(r.rate_basis,'concentration'),v*=m.network.volume_m3;endif
    if !isfinite(v)||!isreal(v)||v<0,error('Network:RateDomain','Directed amount rate is not finite nonnegative after physical volume conversion');endif
    out(j)=v;
  endfor
endfunction
function out=derivative(m,t,y,ns),r=rates(m,t,y(1:ns));out=[m.S*r;r];endfunction
function out=items(v),if isempty(v),out={};elseif iscell(v),out=v(:)';elseif isstruct(v),out=num2cell(v);else error('Network:Schema','Expected an array of objects');endif,endfunction
function required(v,fields),if !isstruct(v)||!all(isfield(v,fields)),error('Network:Schema','Network object lacks required fields');endif,endfunction
function identity(s),if !ischar(s)||isempty(regexp(s,'^[A-Za-z][A-Za-z0-9_]{0,47}$','once')),error('Network:Identity','IDs must be bounded stable ASCII identifiers');endif,endfunction
function finite_scalar(v,label),if !isnumeric(v)||!isscalar(v)||!isreal(v)||!isfinite(v),error('Network:Domain','%s must be finite real scalar',label);endif,endfunction
function positive(v,label),finite_scalar(v,label);if v<=0,error('Network:Domain','%s must be positive',label);endif,endfunction
function computed_finite(v,label),if !isnumeric(v)||!isreal(v)||any(!isfinite(v(:))),error('Network:NumericalDomain','%s cannot be represented as finite real computed values',label);endif,endfunction

function verify_balance(C,s)
% Floating dot-product roundoff envelope, not a chemical acceptance tolerance.
  terms=C.*repmat(s',rows(C),1);scale=sum(abs(terms),2);residual=sum(terms,2);
  operations=2*numel(s);gamma=operations*eps/(1-operations*eps);bound=gamma*scale;
  if any(!isfinite(terms(:)))||any(!isfinite(scale))||any(!isfinite(residual))||any(!isfinite(bound))
    error('Network:Balance','Declared balance arithmetic is not finite');
  endif
  if any(((C!=0)&repmat(s'!=0,rows(C),1)&(terms==0))(:))
    error('Network:Balance','Declared balance product underflows binary64 representation');
  endif
  if any(abs(residual)>bound),error('Network:Balance','Known homogeneous channel is inconsistent with declared element/charge balance to arithmetic precision');endif
endfunction
