function R=fast_diagnostics(p,R)
  % Prospective sampled diagnostics from fresh native computed checkpoints.
  % Unavailable target values use explicit availability flags and zero payloads.
  % No trajectory, regression, source observation or parameter is changed here.
  Nnom=p.initial_N_g_m3*p.volume_m3/p.M_N_g_mol;
  R.diagnostic_headers={'case_index','tau_s','time_s','formal_N_fraction_nominal','formal_B_mol','B_over_HB','chloride_mol','C_mol_s','b_mol_s','K_mol_s','C_over_K','C_over_K_available','loss_competition_ratio','loss_ratio_available','frozen_QSSA_available','Bq_frozen_mol','Bq_within_total_Cl_inventory','Bq_error_over_HB','Ndot_exact_rule_mol_s','Ndotq_mol_s','Ndot_error_over_nominal_rate','B_over_total_Cl','tauB_frozen_s','chord_error_over_Nnom'};
  R.descriptor_headers={'case_index','tau_s','final_N_fraction_nominal','final_B_mol','max_sampled_B_over_HB','low_B_at_all5_samples','max_sampled_QSSA_error_over_HB','QSSA_descriptor_available','QSSA_close_at_all5_samples','max_sampled_chord_error_over_Nnom','near_linear_at_all5_samples'};
  diagnostics=zeros(30,numel(R.diagnostic_headers));descriptors=zeros(6,numel(R.descriptor_headers));
  if numel(R.cases)!=6,error('Fast:Plan','Exactly six cases required');endif
  for ci=1:6
    a=R.cases{ci};cp=R.checkpoints(R.checkpoints(:,1)==ci & R.checkpoints(:,2)==3,:);
    if size(cp,1)!=6||!isequal(cp(:,3),[0;60;120;180;240;300]),error('Fast:Coverage','Exact six fine checkpoints required per case');endif
    final_N=cp(6,4);qerrors=zeros(5,1);available=false(5,1);bratios=zeros(5,1);chords=zeros(5,1);
    for j=1:5
      row=cp(j+1,:);t=row(3);N=row(4);B=row(5);L=row(6);
      C=a.fCER*a.I/(2*p.F_C_mol)*L/(L+a.HL);b=a.fCRR*a.I/(2*p.F_C_mol);K=b+1.5*N/a.tau;
      ck=0;ck_ok=K>0;if ck_ok,ck=C/K;endif
      loss=0;loss_ok=N>0;if loss_ok,loss=b/(1.5*N/a.tau);endif
      ok=K>C&&K>0;Bq=0;qe=0;Nq=0;ne=0;tauB=0;within=false;
      Nd=-(N/a.tau)*B/(B+a.HB);
      if ok
        Bq=a.HB*C/(K-C);Nq=-(N/a.tau)*C/K;qe=abs(B-Bq)/a.HB;
        ne=abs(Nd-Nq)/(Nnom/a.tau);tauB=(a.HB+Bq)^2/(K*a.HB);within=Bq>=0&&Bq<=L+B;
      endif
      chord=Nnom+(final_N-Nnom)*t/300;ce=abs(N-chord)/Nnom;
      if L+B<=0,error('Fast:Inventory','Positive total chlorine inventory required for sampled ratio');endif
      values=[ci,a.tau,t,N/Nnom,B,B/a.HB,L,C,b,K,ck,double(ck_ok),loss,double(loss_ok),double(ok),Bq,double(within),qe,Nd,Nq,ne,B/(L+B),tauB,ce];
      if any(!isfinite(values)),error('Fast:Finite','Every diagnostic value and available target must be finite');endif
      diagnostics((ci-1)*5+j,:)=values;qerrors(j)=qe;available(j)=ok;bratios(j)=B/a.HB;chords(j)=ce;
    endfor
    all_available=all(available);maxqe=0;if all_available,maxqe=max(qerrors);endif
    descriptors(ci,:)=[ci,a.tau,final_N/Nnom,cp(6,5),max(bratios),double(all(bratios<=.1)),maxqe,double(all_available),double(all_available&&all(qerrors<=.02)),max(chords),double(all(chords<=.02))];
  endfor
  if any(!isfinite(descriptors(:))),error('Fast:Finite','Finite descriptor values required');endif
  R.diagnostics=diagnostics;R.descriptors=descriptors;
  R.diagnostic_unavailable_policy='Zero payload is NOT a value when the corresponding availability flag is false. QSSA_descriptor_available guards its aggregate maximum. All descriptors refer only to five sampled positive times.';
endfunction
