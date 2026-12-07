"""Public Numeric/CORE direct-curve parameter metadata regression.
SPDX-License-Identifier: GPL-3.0-or-later"""
from pathlib import Path
import os,sys,json,tkinter,traceback,hashlib,numpy as np
F=Path(sys.argv[1]).resolve();R=Path(sys.argv[2]).resolve();R.mkdir(parents=True,mode=0o700,exist_ok=False)
for key,name in {'HOME':'home','XDG_CONFIG_HOME':'config','XDG_CACHE_HOME':'cache','XDG_DATA_HOME':'data','XDG_STATE_HOME':'state','TMPDIR':'temp','GXTXT_JOB_ROOT':'jobs','GXTXT_RESOURCE_ROOT':'resources','GXTXT_RESOURCE_STORAGE':'resource_storage','GXTXT_INSTALLATION_ROOT':'installation'}.items():
 p=R/name;p.mkdir(mode=0o700);os.environ[key]=str(p)
os.environ['PYTHONDONTWRITEBYTECODE']='1';T=tkinter.Tcl();T.call('set','argv0','__SCI_GXCF011_BASELINE__');T.call('source',str(F/'gxtxt_pipeline.tcl'))
def C(n,*a):return T.call('::GX::'+n,*a)
def text(x):return str(T.call('format','%s',x))
def D(x):a=T.splitlist(text(x));return dict(zip(a[::2],a[1::2]))
def arr(x,shape=None):x=np.asarray(x);return C('ScientificTransportv1::array',tuple(shape or x.shape or(1,1)),tuple(x.reshape(-1,order='F').tolist()))
def string(x):return C('ScientificTransportv1::text',x)
def node(fields):return C('ScientificTransportv1::struct',tuple(z for k,v in fields.items()for z in[k,v]))
rows=[];out={'classification':'PUBLIC_COMPONENT_REGRESSION_NOT_GUI_OR_INDEPENDENT_ACCEPTANCE','source_framework':str(F),'rows':rows}
try:
 C('defaults');C('loadModuleCatalog');C('modulePublicApiActivate','math.numeric','NUMERIC_API_v1');C('modulePublicApiActivate','viewer.dataset_curve_fit','DATASET_CURVE_FIT_API_v1')
 for kind,order,orientation,units in [('fourier',1,'y_of_x',('s','V')),('fourier',2,'x_of_y',('s','V')),('fourier',64,'y_of_x',('s','V')),('quadratic_bezier',2,'parametric',('mm','mm')),('quadratic_bezier',2,'parametric',('mm','V'))]:
  if kind=='fourier':
   x=np.linspace(0,10,61)if order<64 else np.arange(129)*10/129
   expected=np.array([.4,.27,.82]if order==1 else([.4,.27,.82,-.15,.2]if order==2 else [.4]+[q for j in range(1,65)for q in [.001*j,-.0007*j]]));A=np.column_stack([np.ones(len(x))]+[z for j in range(1,order+1)for z in[np.cos(2*np.pi*j*x/10),np.sin(2*np.pi*j*x/10)]]);y=A@expected
   opts=node({'order':arr(order),'period':arr(10.)})
  else:
   t=np.linspace(0,1,41);B=np.column_stack([(1-t)**2,2*t*(1-t),t*t]);ctrl=np.array([[1.,0.],[2.,3.],[4.,2.]]);x=B@ctrl[:,0];y=B@ctrl[:,1];expected=ctrl.reshape(-1,order='F');opts=node({})
  raw=C('NumericAPIv1::callOperation','curve_model_fit',(string(kind),arr(x,(len(x),1)),arr(y,(len(y),1))),opts);r=D(raw);parameter_values=np.array([float(v)for v in T.splitlist(r['parameters'])]);record={'kind':kind,'order':order,'orientation':orientation,'source_units':units,'x':x.tolist(),'y':y.tolist(),'expected_parameters':expected.tolist(),'raw':text(raw)};rows.append(record)
  model={'model':string(kind),'parametric':arr(kind!='fourier')}
  if kind=='fourier':
   model.update({k:arr(float(r[k]))for k in ['order','period','origin','fundamental_angular_frequency']});model['coefficients']=arr(parameter_values,(len(parameter_values),1))
  else:model.update({'degree':arr(2),'control_points':arr(parameter_values,(3,2))})
  try:record['editable_state']=text(C('NumericAPIv1::callOperation','curve_model_parameter_state',(node(model),C('ScientificTransportv1::empty'))))
  except Exception as e:record['editable_error']=str(e)
  context=('orientation',orientation,'x_unit',units[0],'y_unit',units[1],'coefficient_space','translated_fit','sample_role','training')
  meaning=C('StatisticsV1::fromNumeric','math.numeric.'+kind,'curve_model_fit',raw,context,('n',len(x)),('producer','MAIN synthetic component probe'))
  record['statistics']=text(meaning);record['validation']=text(C('StatisticsV1::validate',meaning));record['parameters']=text(D(meaning)['parameters']);record['numeric_matches_oracle']=bool(np.allclose(parameter_values,expected,rtol=2e-12,atol=2e-12))
  parameter_rows=[D(v)for v in T.splitlist(D(meaning)['parameters'])];record['parameter_rows']=parameter_rows
  expected_ids=(['constant']+[q for k in range(1,order+1)for q in ['cos_'+str(k),'sin_'+str(k)]])if kind=='fourier'else[a+'_control_'+str(k)for a in ['x','y']for k in range(3)]
  expected_units=[units[0]if orientation=='x_of_y'else units[1]]*len(expected_ids)if kind=='fourier'else[units[0]]*3+[units[1]]*3
  assert [p['id']for p in parameter_rows]==expected_ids;assert [p['unit']for p in parameter_rows]==expected_units;assert record['numeric_matches_oracle']
  typed=C('nativeWorkspaceEncode',('named','statistical_result'),meaning);decoded=C('nativeWorkspaceShapeDecode',('named','statistical_result'),typed);C('StatisticsV1::validate',decoded);record['typed_roundtrip']=text(decoded)
  legacy=T.call('dict','remove',raw,'parameter_metadata');old=C('StatisticsV1::fromNumeric','math.numeric.'+kind,'curve_model_fit',legacy,context,('n',len(x)),('producer','MAIN constructed legacy metadata control'));C('StatisticsV1::validate',old);record['legacy_generic_parameters']=text(D(old)['parameters'])
  if kind=='fourier'and order>63:
   assert 'editable_error'in record and 'order1..63'in record['editable_error']
  else:
   declaration=D(record['editable_state']);assert list(T.splitlist(declaration['parameter_ids']))==expected_ids
   assert np.array_equal(np.array([float(v)for v in T.splitlist(declaration['parameters'])]),parameter_values)
  if kind=='quadratic_bezier'and units[0]!=units[1]:
   record['mixed_unit_residual_status']=text(T.call('dict','get',meaning,'quantities','rmse','status'));assert record['mixed_unit_residual_status']=='unavailable'
  record['negative_refusals']=[]
  meta=T.call('dict','get',raw,'parameter_metadata')
  for field,wrong in [('schema','unrecognized_metadata'),('model','pchip'),('parameter_labels',tuple(['FORGED']*len(expected_ids))),('unit_roles',tuple(['response']*len(expected_ids)))]:
   if field=='unit_roles'and kind=='fourier':wrong=tuple(['x_coordinate']*len(expected_ids))
   changed=T.call('dict','replace',raw,'parameter_metadata',T.call('dict','replace',meta,field,wrong))
   try:C('StatisticsV1::fromNumeric','math.numeric.'+kind,'curve_model_fit',changed,context,('n',len(x)),('producer','MAIN negative'))
   except tkinter.TclError as error:record['negative_refusals'].append({'field':field,'refused':str(error)})
   else:raise AssertionError('Forged metadata admitted: '+field)
  for field,wrong in [('parameter_ids',tuple(reversed(expected_ids))),('parameter_units',tuple(['FORGED']*len(expected_ids)))]:
   changed=T.call('dict','replace',raw,'model',T.call('dict','create',field,wrong))
   try:C('StatisticsV1::fromNumeric','math.numeric.'+kind,'curve_model_fit',changed,context,('n',len(x)),('producer','MAIN conflict negative'))
   except tkinter.TclError as error:record['negative_refusals'].append({'explicit_conflict':field,'refused':str(error)})
   else:raise AssertionError('Contradictory explicit metadata admitted: '+field)

 out['complete']=True
except Exception:out['error']=traceback.format_exc();out['tcl_error']=text(T.call('set','errorInfo'))
finally:
 if T.call('info','commands','::GX::apiCatalogClose'):C('apiCatalogClose')
(R/'result.json').write_text(json.dumps(out,indent=2)+'\n');print(json.dumps({'complete':out.get('complete'),'rows':len(rows),'error':out.get('error'),'numeric_oracles':[r.get('numeric_matches_oracle')for r in rows]}));sys.exit(0 if out.get('complete') else 1)
