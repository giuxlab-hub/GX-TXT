# GXCF-009 public returned-state objective regression.
# SPDX-License-Identifier: GPL-3.0-or-later
from pathlib import Path
import json,os,sys,hashlib,tkinter,csv,traceback,math
source=Path(sys.argv[1]).resolve();root=Path(sys.argv[2]).resolve();fixture=Path(__file__).resolve().parent/'fixtures/gxcf009_gaussian_boundary.csv';root.mkdir(mode=0o700,parents=True,exist_ok=False)
for key,n in {'HOME':'home','XDG_CONFIG_HOME':'config','XDG_CACHE_HOME':'cache','XDG_DATA_HOME':'data','XDG_STATE_HOME':'state','TMPDIR':'temp','GXTXT_JOB_ROOT':'jobs','GXTXT_RESOURCE_ROOT':'resources','GXTXT_RESOURCE_STORAGE':'resource_storage','GXTXT_INSTALLATION_ROOT':'installation'}.items():
 p=root/n;p.mkdir(mode=0o700);os.environ[key]=str(p)
os.environ['PYTHONDONTWRITEBYTECODE']='1';t=tkinter.Tcl();t.call('set','argv0','__MAIN_GXCF009_PUBLIC_NUMERIC__');t.call('source',str(source/'gxtxt_pipeline.tcl'))
def c(n,*args):return t.call('::GX::'+n,*args)
def text(v):return str(t.call('format','%s',v))
def array(v):return c('ScientificTransportv1::array',(len(v),1),tuple(v))
rows=list(csv.DictReader(fixture.read_text().splitlines()));x=[float(r['time_s'])for r in rows];y=[float(r['voltage_v'])for r in rows];a={'scope':'Public Numeric/CORE returned-state cost regression; original synthetic C10 observations. Does not certify GUI or independent acceptance.','source_framework':str(source),'input_sha256':hashlib.sha256(fixture.read_bytes()).hexdigest(),'x':x,'y':y,'units':['s','V'],'initial':[1.55,4.8,1.25,.1],'policy':{'solver':'auto','strategy':'levenberg_marquardt','loss':'linear','max_iterations':1800,'max_seconds':120,'function_tolerance':1e-12,'gradient_tolerance':1e-12,'parameter_tolerance':1e-12,'lower_bounds':[.5,4,.7,0],'upper_bounds':[3,4.9,3,.5],'fixed_mask':[0,0,0,0]}}
case=os.environ.get('P011_OBJECTIVE_CASE','linear');a['case']=case
if case=='huber':a['policy'].update(loss='huber',loss_scale=.03)
if case=='odr':a['policy'].update(fit_geometry='orthogonal_xy',sigma_x=[.05]*21,sigma=[.1]*21)
if case=='multistart':a['policy'].update(multistart_mode='explicit',multistart_count=3,multistart_max_seconds=60,multistart_initials=[[1.7,4.9,1.4,.12],[1.6,4.3,1.6,.2]],threads=1)
try:
 assert a['input_sha256']=='d9475c5a8b06a4d1368b145a2db086448d5eb678fea26d898b44a6ee06d4a2ed';c('defaults');c('loadModuleCatalog');c('modulePublicApiActivate','math.numeric','NUMERIC_API_v1');model=c('ScientificTransportv1::struct',('kind',c('ScientificTransportv1::text','gaussian')));options=[]
 for k,v in a['policy'].items():
  if isinstance(v,str):node=c('ScientificTransportv1::text',v)
  elif isinstance(v,list) and v and isinstance(v[0],list):node=c('ScientificTransportv1::array',(len(v),len(v[0])),tuple(v[row][col] for col in range(len(v[0]))for row in range(len(v))))
  else:node=array(v if isinstance(v,list)else[v])
  options.extend([k,node])
 result=c('NumericAPIv1::callModelOperation','nonlinear_fit',model,(array(x),array(y),array(a['initial'])),c('ScientificTransportv1::struct',tuple(options)));a['raw']=text(result)
 meaning=c('StatisticsV1::fromNumeric','math.numeric.gaussian','nonlinear_fit',result,('orientation','y_of_x','x_unit','s','y_unit','V'))
 c('StatisticsV1::validate',meaning);a['statistics']=text(meaning);a['solver_report']=text(c('StatisticsV1::solverReport',meaning,1))
 encoded=c('nativeWorkspaceEncode',('named','statistical_result'),meaning);decoded=c('nativeWorkspaceShapeDecode',('named','statistical_result'),encoded);c('StatisticsV1::validate',decoded);a['typed_roundtrip']=text(decoded)
 receipt=t.call('dict','get',result,'solver_receipt');objective=float(t.call('dict','get',receipt,'solver_objective'));raw_sse=float(t.call('dict','get',result,'sse'));a['objective_vs_sse']=dict(objective=objective,sse=raw_sse,relative_error=abs(objective-raw_sse)/raw_sse)
 if case=='huber':
  residuals=[float(v)for v in t.splitlist(t.call('dict','get',result,'residuals'))];scale=a['policy']['loss_scale'];expected=sum(v*v if abs(v)<=scale else 2*scale*abs(v)-scale*scale for v in residuals);a['independent_robust_objective']=expected;assert abs(expected-objective)<1e-12
 else:assert abs(objective-raw_sse)<1e-12
 if case=='multistart':
  multi=t.call('dict','get',receipt,'multistart');oracles=[]
  for trial in t.splitlist(t.call('dict','get',multi,'trials')):
   params=[float(v)for v in t.splitlist(t.call('dict','get',trial,'parameters'))];expected=sum((params[0]*math.exp(-.5*((v-params[1])/params[2])**2)+params[3]-observed)**2 for v,observed in zip(x,y));actual=float(t.call('dict','get',trial,'solver_receipt','solver_objective'));assert abs(expected-actual)<1e-12;oracles.append(dict(index=int(t.call('dict','get',trial,'index')),sse=expected,objective=actual,converged=int(t.call('dict','get',trial,'solver_receipt','converged'))))
  eligible=[r for r in oracles if r['converged']]or oracles;best=min(eligible,key=lambda r:r['objective']);assert int(t.call('dict','get',multi,'selected_index'))==best['index'];a['independent_trial_oracles']=oracles
 # Optional trio is atomic; genuine old receipts remain valid and unlabelled.
 fields=('solver_objective_convention','backend_summary_objective','backend_summary_objective_convention')
 diagnostics=t.call('dict','get',meaning,'solver','diagnostics');negative=[]
 for mask in range(1,7):
  partial=diagnostics
  for index,field in enumerate(fields):
   if not mask&(1<<index):partial=t.call('dict','remove',partial,field)
  specimen=t.call('dict','replace',result,'solver_receipt',partial)
  try:c('StatisticsV1::fromNumeric','math.numeric.gaussian','nonlinear_fit',specimen,('orientation','y_of_x','x_unit','s','y_unit','V'))
  except tkinter.TclError as e:negative.append({'partial_mask':mask,'refused':str(e)})
  else:raise AssertionError('Partial objective extension admitted')
 legacy=t.call('dict','remove',diagnostics,*fields)
 if case=='multistart':
  legacy_multi=t.call('dict','get',legacy,'multistart');legacy_trials=[]
  for trial in t.splitlist(t.call('dict','get',legacy_multi,'trials')):
   if str(t.call('dict','get',trial,'status'))=='completed':
    trial=t.call('dict','replace',trial,'solver_receipt',t.call('dict','remove',t.call('dict','get',trial,'solver_receipt'),*fields))
   legacy_trials.append(trial)
  legacy_multi=t.call('dict','replace',legacy_multi,'trials',tuple(legacy_trials));legacy=t.call('dict','replace',legacy,'multistart',legacy_multi)
 legacy_result=t.call('dict','replace',result,'solver_receipt',legacy)
 specimen=c('StatisticsV1::fromNumeric','math.numeric.gaussian','nonlinear_fit',legacy_result,('orientation','y_of_x','x_unit','s','y_unit','V'))
 c('StatisticsV1::validate',specimen);a['legacy_solver_report']=text(c('StatisticsV1::solverReport',specimen,1));a['partial_extension_refusals']=negative
 for field in ('solver_objective_convention','backend_summary_objective_convention'):
  tampered=t.call('dict','replace',diagnostics,field,'unrecognized_cost_convention')
  specimen=t.call('dict','replace',result,'solver_receipt',tampered)
  try:c('StatisticsV1::fromNumeric','math.numeric.gaussian','nonlinear_fit',specimen,('orientation','y_of_x','x_unit','s','y_unit','V'))
  except tkinter.TclError as e:negative.append({'unknown_convention':field,'refused':str(e)})
  else:raise AssertionError('Unknown objective convention admitted')
 a['complete']=True
except Exception:a['error']=traceback.format_exc();a['tcl_error']=text(t.call('set','errorInfo'))
(root/'result.json').write_text(json.dumps(a,indent=2)+'\n');print(json.dumps({'complete':a.get('complete'),'error':a.get('error')}));sys.exit(0 if a.get('complete')else 1)
