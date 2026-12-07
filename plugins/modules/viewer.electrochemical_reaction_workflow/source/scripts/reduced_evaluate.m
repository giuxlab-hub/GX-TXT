function R=reduced_evaluate(p)
  % SOURCE ONLY: illustrative reduced kinetics, no assay or physical pH model.
  spec='2961766955c2b471fcc2c58b48a4f65730ef9fa89a999b630e626534810b89f4';
  if !strcmp(p.specification_sha256,spec),error('Reduced:Spec','Exact reviewed specification04 required');endif
  positive={'volume_m3','F_C_mol','M_N_g_mol'};
  nonnegative={'current_A','initial_N_g_m3','background_NaCl_mol_m3'};
  for k=1:numel(positive),input_guard(p,positive{k},true);endfor
  for k=1:numel(nonnegative),input_guard(p,nonnegative{k},false);endfor
  % Normalization and stored controls require nominal positive N inventory.
  if p.initial_N_g_m3<=0,error('Reduced:Input','initial_N_g_m3 must be >0; chlorine-only controls are generated explicitly');endif
  R.species={'formal_NH3','formal_HOCl_equivalent','chloride','exported_Cl2','stipulated_N2','signed_acid','water_reservoir_delta','O2_cumulative','H2_cumulative','electron_reservoir_delta','Na_spectator'};
  R.reactions={'CER','OER','CRR','HER','formal_N2_endpoint','formal_Cl2_export'};
  R.elements={'N','Cl','H','O','Na','formal_charge'};
  E=[1 0 0 0 2 0 0 0 0 0 0;0 1 1 2 0 0 0 0 0 0 0;3 1 0 0 0 1 2 0 2 0 0;0 1 0 0 0 0 1 2 0 0 0;0 0 0 0 0 0 0 0 0 0 1;0 0 -1 0 0 1 0 0 0 -1 1];
  nu=[0 0 0 0 -2 0;1 0 -1 0 -3 -1;-1 0 1 0 3 -1;0 0 0 0 0 1;0 0 0 0 1 0;1 4 -1 -2 3 -1;-1 -2 1 0 3 1;0 1 0 0 0 0;0 0 0 1 0 0;2 4 -2 -2 0 0;0 0 0 0 0 0];
  R.element_matrix=E;R.reaction_matrix=nu;
  C=struct('name',{},'actual',{},'limit',{},'unit',{},'comparison',{},'pass',{});
  C=check(C,'integer_element_charge_nullspace',max(abs((E*nu)(:))),0,'1');
  Nnom=p.initial_N_g_m3*p.volume_m3/p.M_N_g_mol;Na=p.background_NaCl_mol_m3*p.volume_m3;
  if !all(isfinite([Nnom,Na]))||Nnom<=0,error('Reduced:Input','Derived N/Na amounts invalid: %s mol',jsonencode([Nnom,Na]));endif
  base=struct('label','L_m0_common_P_pH7p5','family','common','m',0,'pH_ext',7.5,'fCER',.6,'fCRR',.15,'tau',600,'HB',.1*p.volume_m3,'HL',p.volume_m3,'I',p.current_A,'N0',Nnom,'Na0',Na,'B0',0,'reference_kind','none');
  cases={base};
  for m=[1,2,4],a=base;a.label=sprintf('L_m%d',m);a.family='loss';a.m=m;a.fCRR=.15+.45*m/(1+m);cases{end+1}=a;endfor
  for ph=[6,7,8.4,9,11],a=base;a.label=['P_pH' strrep(num2str(ph),'.','p')];a.family='imposed_selectivity';a.pH_ext=ph;a.fCER=.6+.4*(1/(1+10^(ph-7.5))-.5);cases{end+1}=a;endfor
  for scale=[.5,2],a=base;a.label=['sensitivity_tau_' strrep(num2str(scale),'.','p')];a.family='sensitivity';a.tau=600*scale;cases{end+1}=a;endfor
  for scale=[.5,2],a=base;a.label=['sensitivity_HB_' strrep(num2str(scale),'.','p')];a.family='sensitivity';a.HB=base.HB*scale;cases{end+1}=a;endfor
  for scale=[.5,1.5],a=cases{3};a.label=['sensitivity_loss_contrast_' strrep(num2str(scale),'.','p')];a.family='sensitivity';a.fCRR=.15+.45*scale*2/3;cases{end+1}=a;endfor
  for scale=[.5,1.5],a=cases{8};a.label=['sensitivity_selectivity_contrast_' strrep(num2str(scale),'.','p')];a.family='sensitivity';a.fCER=.6+.4*scale*(1/(1+10^(9-7.5))-.5);cases{end+1}=a;endfor
  for index=[1,4,9],a=cases{index};a.label=['chlorine_only_' a.label];a.family='chlorine_only';a.N0=0;cases{end+1}=a;endfor
  for kind={'zero_oxidant','kappa_zero','kappa_positive'}
    a=base;a.label=['current_off_' kind{1}];a.family='current_off';a.reference_kind=kind{1};a.I=0;a.fCER=0;a.fCRR=0;
    if strcmp(kind{1},'kappa_zero'),a.B0=1.5*Nnom;elseif strcmp(kind{1},'kappa_positive'),a.B0=3*Nnom;endif
    cases{end+1}=a;
  endfor
  if numel(cases)!=23,error('Reduced:Plan','Fixed23case plan violated');endif
  R.cases=cases;R.state_headers=[{'case_index','level','step','time_s','dt_s'},R.species,strcat('extent_',R.reactions),strcat('rate_used_',R.reactions),{'I_CER_A','I_OER_A','I_CRR_A','I_HER_A','Q_C','Q_CER_C','Q_OER_C','Q_CRR_C','Q_HER_C','tiny_negative_flag','dt_limiter_code'}];
  R.checkpoint_headers=[{'case_index','level','time_s'},R.species,strcat('extent_',R.reactions),{'Q_C'}];
  R.balance_headers={'case_index','level','step','time_s','N_residual','N_limit','Cl_residual','Cl_limit','oxidant_residual','oxidant_limit','acid_Cl_residual','acid_Cl_limit','Na_residual','Na_limit','formal_charge','formal_charge_limit','anode_Q_residual','Q_limit','cathode_Q_residual','N_ceiling_excess','N_ceiling_limit','min_stock','stock_lower_bound','element_scaled_max','kappa_residual','kappa_limit'};
  R.summary_headers={'case_index','level','dt_max_s','accepted_steps','final_N_atoms_mol','final_oxidant_mol','t50_s','t50_reached','t90_s','t90_reached','implicit_time_residual_max','stationary_error_max'};
  states={};balances={};checkpoints={};summary=[];sampled=cell(23,3);totalsteps=0;implicit=zeros(23,3);
  for ci=1:23
    a=cases{ci};
    if any(!isfinite([a.fCER,a.fCRR,a.tau,a.HB,a.HL,a.I,a.N0,a.Na0,a.B0]))||any([a.fCER,a.fCRR]<0)||any([a.fCER,a.fCRR]>1)||min([a.tau,a.HB,a.HL])<=0||min([a.I,a.N0,a.Na0,a.B0])<0,error('Reduced:Case','Invalid fixed case %s',a.label);endif
    y0=[a.N0;a.B0;a.Na0+a.N0;0;0;a.N0;0;0;0;0;a.Na0];
    for level=1:3
      dtmax=[2,1,.5](level);t=0;y=y0;x=zeros(6,1);step=0;next_time=60;
      ss=zeros(20001,numel(R.state_headers));bb=zeros(20001,numel(R.balance_headers));cp=zeros(21,numel(R.checkpoint_headers));ns=1;nc=1;
      rates=rate(a,y,p.F_C_mol);ss(1,:)=state_row(ci,level,0,t,0,y,x,rates,a.I,p.F_C_mol);
      bb(1,:)=balance_row(ci,level,0,t,y,y0,x,a,E,nu,p.F_C_mol);cp(1,:)=[ci,level,0,y',x',0];
      imax=0;smax=0;t50=0;t90=0;hit50=false;hit90=false;
      while t<1200
        rates=rate(a,y,p.F_C_mol);dt=min(dtmax,next_time-t);limiter=1;if next_time-t<dtmax,limiter=2;endif
        sinks=[2*rates(5),rates(3)+3*rates(5),rates(1)];stock=[y(1),y(2),y(3)];
        for q=1:3,if sinks(q)>0,bound=.5*stock(q)/sinks(q);if bound<dt,dt=bound;limiter=q+2;endif;endif;endfor
        if !isfinite(dt)||dt<=0||t+dt<=t,error('Reduced:Step','Invalid dt at case%d level%d step%d: %s',ci,level,step,jsonencode(struct('dt_s',dt,'stocks_mol',stock,'sinks_mol_s',sinks)));endif
        yn=y+nu*(dt*rates);xn=x+dt*rates;tn=t+dt;
        if any(!isfinite([yn;xn]))||min(yn([1:5,8:9,11]))<0,error('Reduced:Stock','No clipping; case%d level%d step%d actual=%s mol lower_bound=0 (amount tolerance1e-14mol; any negative retained here and stops evaluation)',ci,level,step+1,jsonencode(yn'));endif
        if !hit50&&a.N0>0&&yn(1)<=.5*a.N0,t50=t+dt*(y(1)-.5*a.N0)/(y(1)-yn(1));hit50=true;endif
        if !hit90&&a.N0>0&&yn(1)<=.1*a.N0,t90=t+dt*(y(1)-.1*a.N0)/(y(1)-yn(1));hit90=true;endif
        t=tn;y=yn;x=xn;step+=1;totalsteps+=1;
        if step>20000||totalsteps>500000,error('Reduced:Budget','Fixed step budget exceeded case%d level%d count%d total%d',ci,level,step,totalsteps);endif
        ns+=1;ss(ns,:)=state_row(ci,level,step,t,dt,y,x,rates,a.I,p.F_C_mol,limiter);
        bb(ns,:)=balance_row(ci,level,step,t,y,y0,x,a,E,nu,p.F_C_mol);
        if strcmp(a.reference_kind,'zero_oxidant'),smax=max(smax,max(abs(y-y0)));endif
        if t==next_time
          nc+=1;cp(nc,:)=[ci,level,t,y',x',a.I*t];
          if any(strcmp(a.reference_kind,{'kappa_zero','kappa_positive'}))
            lrN=log1p((y(1)-a.N0)/a.N0);
            if strcmp(a.reference_kind,'kappa_zero')
              rhs=-lrN+(2*a.HB/3)*(1/y(1)-1/a.N0);
            else
              kappa=a.B0-1.5*a.N0;lrB=log1p((y(2)-a.B0)/a.B0);rhs=-lrN-(a.HB/kappa)*(lrN-lrB);
            endif
            residual=abs(a.tau*rhs-t)/1200;
            if !isfinite(residual),error('Reduced:Reference','Nonfinite declared current-off reference case%d level%d',ci,level);endif
            imax=max(imax,residual);
          endif
          next_time=min(1200,next_time+60);
        endif
      endwhile
      if nc!=21,error('Reduced:Checkpoint','Exact21checkpoint schedule required');endif
      states{end+1}=ss(1:ns,:);balances{end+1}=bb(1:ns,:);checkpoints{end+1}=cp;
      % Retain all actual/limit pairs per step; summary checks aggregate normalized ratios.
      diag=bb(1:ns,:);ratios=[abs(diag(:,5))./diag(:,6),abs(diag(:,7))./diag(:,8),abs(diag(:,9))./diag(:,10),abs(diag(:,11))./diag(:,12),abs(diag(:,13))./diag(:,14),abs(diag(:,15))./diag(:,16),abs(diag(:,17))./diag(:,18),abs(diag(:,19))./diag(:,18),max(0,diag(:,20))./diag(:,21),diag(:,24),abs(diag(:,25))./diag(:,26)];
      labels={'N','Cl','oxidant','acid_Cl','Na','formal_charge','anode_Q','cathode_Q','N_ceiling','all_elements','kappa'};
      for z=1:numel(labels),C=check(C,sprintf('%s_level%d_%s_all_steps',a.label,level,labels{z}),max(ratios(:,z)),1,'1');endfor
      C=check(C,sprintf('%s_level%d_instant_anode',a.label,level),max(abs(ss(1:ns,29)+ss(1:ns,30)-a.I)),1e-12+1e-10*a.I,'A');
      C=check(C,sprintf('%s_level%d_instant_cathode',a.label,level),max(abs(ss(1:ns,31)+ss(1:ns,32)-a.I)),1e-12+1e-10*a.I,'A');
      C=check(C,sprintf('%s_level%d_initial_state',a.label,level),max(abs(ss(1,6:16)'-y0)),0,'mol');
      C=check(C,sprintf('%s_level%d_nonnegative_stocks',a.label,level),max(0,-min(diag(:,22))),1e-14,'mol');
      if a.N0==0,C=check(C,sprintf('%s_level%d_zero_N',a.label,level),max(abs([ss(1:ns,6);ss(1:ns,10)])),0,'mol');endif
      if strcmp(a.reference_kind,'zero_oxidant'),C=check(C,sprintf('%s_level%d_stationary',a.label,level),smax,0,'mol');endif
      if level==3&&any(strcmp(a.reference_kind,{'kappa_zero','kappa_positive'})),C=check(C,[a.label '_fine_implicit_time'],imax,.01,'1');endif
      summary(end+1,:)=[ci,level,dtmax,step,y(1),y(2),t50,double(hit50),t90,double(hit90),imax,smax];implicit(ci,level)=imax;
      Bscale=max([a.B0+a.I*1200/(2*p.F_C_mol),Nnom,a.HB]);
      sampled{ci,level}=[cp(:,4)/Nnom,cp(:,5)/Bscale,cp(:,19)/Nnom,cp(:,15)/Bscale,cp(:,17)/Bscale,cp(:,16)/Bscale,cp(:,18)/Bscale];
    endfor
  endfor
  R.states=vertcat(states{:});R.balances=vertcat(balances{:});R.checkpoints=vertcat(checkpoints{:});R.summary=summary;
  R.refinement_headers={'case_index','E21','E10','order','order_assessed','stationary_exempt','error_floor','order_lower','order_upper','difference_limit'};
  conv=[];convlabels={};assessed=0;required=0;
  for ci=1:23
    e21=max(abs(sampled{ci,1}(:)-sampled{ci,2}(:)));e10=max(abs(sampled{ci,2}(:)-sampled{ci,3}(:)));order=0;available=false;exempt=strcmp(cases{ci}.reference_kind,'zero_oxidant');
    C=check(C,[cases{ci}.label '_fine_difference'],e10,.01,'1');
    if exempt,status='EXACT_STATIONARY_EXEMPT';else
      required+=1;
      if e21>1e-9&&e10>1e-9
        order=log2(e21/e10);available=true;assessed+=1;status='ASSESSED';C=check(C,[cases{ci}.label '_order_lower'],.7-order,0,'1');C=check(C,[cases{ci}.label '_order_upper'],order-1.3,0,'1');
      else status='NOT_ASSESSED_ERROR_FLOOR';endif
    endif
    conv(end+1,:)=[ci,e21,e10,order,double(available),double(exempt),1e-9,.7,1.3,.01];convlabels{end+1,1}=status;
  endfor
  ph=[6;7;7.5;8.4;9;11];aa=1./(1+10.^(9.3-ph));bb=1./(1+10.^(ph-7.5));g=aa.*bb;
  C=check(C,'dimensionless_prefactor_derivative_at_mean_pKa',abs(log(10)*g(4)*(bb(4)-aa(4))),1e-14,'1');
  C=check(C,'dimensionless_prefactor_declared_grid_maximum',max(g)-g(4),1e-14,'1');
  R.refinement=conv;R.refinement_labels=convlabels;R.checks=C;R.arithmetic_checks_passed=all([C.pass]);R.convergence_rows_assessed=assessed;R.convergence_rows_total=required;R.convergence_verified=assessed==required;
  R.passed=R.arithmetic_checks_passed&&R.convergence_verified;
  if !R.arithmetic_checks_passed,R.validation_status='FAILED_CHECK';elseif !R.convergence_verified,R.validation_status='PARTIAL_ERROR_FLOOR';else R.validation_status='VERIFIED_NUMERICS_ILLUSTRATIVE_ONLY';endif
  R.prefactor=[ph,aa,bb,g];
  R.prefactor_headers={'external_pH_label','alpha_NH3','alpha_HOCl','dimensionless_formation_prefactor'};
  R.total_steps=totalsteps;R.implicit_residual_by_level=implicit;
endfunction
function r=rate(a,y,F)
  cer=a.fCER*a.I/(2*F)*y(3)/(y(3)+a.HL);crr=a.fCRR*a.I/(2*F)*y(2)/(y(2)+a.HB);n2=y(1)/(2*a.tau)*y(2)/(y(2)+a.HB);
  r=[cer;(a.I-2*F*cer)/(4*F);crr;(a.I-2*F*crr)/(2*F);n2;0];
  if any(!isfinite(r))||any(r<0),error('Reduced:Rate','Invalid rate vector actual=%s mol/s lower0',jsonencode(r'));endif
endfunction
function row=state_row(ci,level,step,t,dt,y,x,r,I,F,limiter)
  if nargin<11,limiter=0;endif
  row=[ci,level,step,t,dt,y',x',r',2*F*r(1),4*F*r(2),2*F*r(3),2*F*r(4),I*t,2*F*x(1),4*F*x(2),2*F*x(3),2*F*x(4),double(any(y([1:5,8:9,11])<0)),limiter];
  if any(!isfinite(row)),error('Reduced:Finite','Entire state row must be finite');endif
endfunction
function row=balance_row(ci,level,step,t,y,y0,x,a,E,nu,F)
  atol=1e-14;rtol=1e-10;Q=a.I*t;
  nr=y(1)+2*x(5)-a.N0;nl=atol+rtol*(a.N0+2*x(5));cl=y(3)+y(2)+2*x(6)-(y0(3)+a.B0);cll=atol+rtol*(y0(3)+a.B0+x(1)+x(3)+3*x(5)+2*x(6));
  ox=y(2)+x(6)+3*x(5)+x(3)-(a.B0+x(1));ol=atol+rtol*(a.B0+x(1)+x(3)+3*x(5)+x(6));acid=y(6)-y(3)-(y0(6)-y0(3));al=atol+rtol*(abs(y0(6))+abs(y0(3))+sum(abs(y-y0)));
  nar=y(11)-a.Na0;nal=atol+rtol*a.Na0;z=y(6)-y(3)+y(11)-y(10);ql=1e-9+rtol*abs(Q);
  % Gross integrated species transfers count both consumed and produced
  % stoichiometric contributions, without cancellation of net stock changes.
  scale=atol+rtol*(abs(E)*abs(y0)+abs(E)*abs(nu)*x);element_residual=E*(y-y0);
  if any(!isfinite(scale))||any(scale<=0)||any(!isfinite(element_residual)),error('Reduced:ElementFinite','Finite positive elemental limits and finite residuals required; actual_scale=%s mol actual_residual=%s mol',mat2str(scale'),mat2str(element_residual'));endif
  elem=max(abs(element_residual)./scale);
  cap=min(a.N0,2*a.B0/3+Q/(3*F));capl=atol+rtol*(a.N0+a.B0+Q/(3*F));kr=0;kl=atol+rtol*(a.B0+1.5*a.N0);
  if a.I==0,kr=(y(2)-1.5*y(1))-(a.B0-1.5*a.N0);endif
  row=[ci,level,step,t,nr,nl,cl,cll,ox,ol,acid,al,nar,nal,z,al,2*F*x(1)+4*F*x(2)-Q,ql,2*F*x(3)+2*F*x(4)-Q,2*x(5)-cap,capl,min(y([1:5,8:9,11])),-atol,elem,kr,kl];
  if any(!isfinite(row))||any([nl,cll,ol,al,nal,ql,capl,kl]<=0),error('Reduced:Finite','Balance actuals and finite positive bounds required');endif
endfunction
function C=check(C,name,actual,limit,unit)
  pass=isnumeric(actual)&&isscalar(actual)&&isfinite(actual)&&isnumeric(limit)&&isscalar(limit)&&isfinite(limit)&&actual<=limit;
  C(end+1)=struct('name',name,'actual',full(actual),'limit',full(limit),'unit',unit,'comparison','le','pass',pass);
endfunction
function input_guard(p,name,positive)
  if !isfield(p,name)||!isnumeric(p.(name))||!isscalar(p.(name))||!isreal(p.(name))||!isfinite(p.(name)),error('Reduced:Input','Finite real scalar required: %s',name);endif
  if (positive&&p.(name)<=0)||(!positive&&p.(name)<0),error('Reduced:Input','Invalid %s actual=%s bound0 positive=%d',name,jsonencode(p.(name)),positive);endif
endfunction
