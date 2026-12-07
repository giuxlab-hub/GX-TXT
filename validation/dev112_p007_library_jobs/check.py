"""Focused actual Tk window reproduction and performance check."""
import argparse, json, os, pathlib, time, tkinter, traceback, subprocess
p=argparse.ArgumentParser();p.add_argument('output');p.add_argument('--framework');p.add_argument('--baseline',action='store_true');p.add_argument('--jobs-only',action='store_true');p.add_argument('--width-case',action='store_true');a=p.parse_args()
out=pathlib.Path(a.output).resolve();out.mkdir(mode=0o700)
root=pathlib.Path(a.framework).resolve() if a.framework else pathlib.Path(__file__).resolve().parents[2]
for k,v in {'XDG_CONFIG_HOME':'config','XDG_CACHE_HOME':'cache','XDG_DATA_HOME':'data','XDG_STATE_HOME':'state','TMPDIR':'tmp','GXTXT_JOB_ROOT':'jobs','GXTXT_RESOURCE_ROOT':'resources','GXTXT_RESOURCE_STORAGE':'resource_storage'}.items():
 d=out/v;d.mkdir(mode=0o700);os.environ[k]=str(d)
os.environ['PYTHONDONTWRITEBYTECODE']='1'
t=tkinter.Tk();t.tk.call('set','argv0','__p007_library_jobs_check__');t.tk.call('source',str(root/'gxtxt_pipeline.tcl'))
def call(name,*args): return t.tk.call('::GX::'+name,*args)
def txt(v): return str(t.tk.call('format','%s',v))
def dct(**kw): return t.tk.call('dict','create',*[x for kv in kw.items() for x in kv])
def get(v,*keys): return t.tk.call('dict','get',v,*keys)
def save(name,v): (out/name).write_text(json.dumps(v,indent=2)+'\n')
errors=[]
def bgerror(message): errors.append(txt(message));return ''
t.tk.createcommand('bgerror',bgerror)
fields={'storage.cache_dir':str(out/'product_cache'),'storage.temp_dir':str(out/'product_tmp'),'storage.session_root':str(out/'sessions'),'scripts.user_root':str(out/'scripts'),'diagnostics.stderr_log_directory':str(out/'diagnostics')}
for key,value in fields.items():
 pathlib.Path(value).mkdir(mode=0o700);call('configurationRegister',key,('group','P007 test','label',key,'type','path','default',value,'scope','user'));call('configurationSet',key,value)
call('configurationSave',tuple(fields),0);call('defaults');call('configurationSave',tuple(fields),1);call('loadModuleCatalog')
session=txt(call('createNewSession','P007_library_jobs','',0));save('context.json',{'framework':str(root),'session':session,'fields':fields})
# Keep modal error text observable while allowing the reproduction to proceed.
modals=[]
t.tk.eval('rename tk_messageBox __original_messageBox')
def messagebox(*args): modals.append([txt(x) for x in args]);return 'ok'
t.tk.createcommand('tk_messageBox',messagebox)
def pump(seconds=.1):
 end=time.monotonic()+seconds
 while time.monotonic()<end: t.update();time.sleep(.005)
try:
 call('scriptRegistrySave','user','long_job','Long closure job','import time\nprint("started", flush=True)\ntime.sleep(3)\nprint("completed", flush=True)\n',dct(language='Python'))
 job=call('scriptJobSubmit','user:long_job','')
 save('jobs_submission.json',txt(job))
 call('scriptJobsDialog');pump(.6)
 jobs=t.tk.call('.gxtxtScriptJobs.jobs','children','')
 if jobs:
  t.tk.call('.gxtxtScriptJobs.jobs','selection','set',jobs[0]);call('scriptJobsSelection')
 if a.width_case:
  tree='.gxtxtScriptJobs.jobs';x=int(t.tk.call('winfo','rootx',tree))+int(t.tk.call(tree,'column','#0','-width'));y=int(t.tk.call('winfo','rooty',tree))+8
  subprocess.run(['xdotool','mousemove',str(x),str(y),'mousedown','1'],check=True);pump(.05)
  subprocess.run(['xdotool','mousemove',str(x+3100),str(y)],check=True);pump(.05)
  subprocess.run(['xdotool','mouseup','1'],check=True);pump(.05)
  save('jobs_drag.json',{'width':int(t.tk.call(tree,'column','#0','-width')),'pointer_start':[x,y],'pointer_end':[x+3100,y]})
 try: call('scriptJobsSetScope','current')
 except Exception: save('jobs_scope_failure.json',{'exception':traceback.format_exc(),'error_info':txt(t.tk.call('set','errorInfo'))})
 try:
  view=call('scriptJobsCaptureView');save('jobs_view.json',txt(view))
 except Exception: save('jobs_capture_failure.json',{'exception':traceback.format_exc(),'error_info':txt(t.tk.call('set','errorInfo'))})
 call('scriptJobsClose');pump(.1)
 save('jobs_reproduction.json',{'closed':not bool(int(t.tk.call('winfo','exists','.gxtxtScriptJobs'))),'background_errors':errors,'modals':modals})
 if not a.baseline:
  cycles=[]
  for index in range(5):
   call('scriptJobsDialog');pump(.08)
   for menu in ['history','workspace']:
    assert int(t.tk.call('winfo','exists','.gxtxtScriptJobs.actions.'+menu+'.menu'))
   call('scriptJobsWorkspaceAction','new')
   wid=txt(call('scriptJobWorkspaceSave','','Closure layout',call('scriptJobsCaptureView')))
   call('scriptJobWorkspaceRename',wid,'Renamed layout')
   t.tk.call('set','::GX::scriptJobsUi(workspace)',wid)
   call('scriptJobsWorkspaceAction','save');call('scriptJobsWorkspaceManager');pump(.02);t.tk.call('destroy','.gxtxtScriptJobs.workspaces')
   call('scriptJobsClose');pump(.05)
   prefs=call('scriptJobPresentationGet');assert txt(get(prefs,'current_id'))==wid
   assert not int(t.tk.call('winfo','exists','.gxtxtScriptJobs'))
   call('scriptJobWorkspaceDelete',wid)
   cycles.append({'index':index,'closed':True,'job_state':txt(get(call('scriptJobDescribe',get(job,'id')),'state'))})
  terminal=call('scriptJobWait',get(job,'id'),20)
  assert txt(get(terminal,'state'))=='COMPLETED'
  log=call('scriptJobLogRead',get(job,'id'));assert 'completed' in txt(get(log,'content'))
  call('scriptJobHistoryHide',(get(job,'id'),));assert txt(get(job,'id')) in txt(get(call('scriptJobPresentationGet'),'hidden_ids'))
  call('scriptJobHistoryRestore',(get(job,'id'),));assert txt(get(job,'id')) not in txt(get(call('scriptJobPresentationGet'),'hidden_ids'))
  call('scriptJobsDialog');pump(.1);call('scriptJobsClose');pump(.05)
  save('jobs_cycles.json',{'cycles':cycles,'final_state':txt(get(terminal,'state')),'log_preserved':True,'history_hide_restore':True,'background_errors':errors,'modals':modals})
except Exception:
 save('jobs_failure.json',{'exception':traceback.format_exc(),'error_info':txt(t.tk.call('set','errorInfo')),'background_errors':errors,'modals':modals})
if a.jobs_only:
 save('final.json',{'background_errors':errors,'modals':modals});t.destroy();raise SystemExit
try:
 records=[]
 for i in range(8):
  language='Python' if i%2==0 else 'Octave';code='print("disposable")\n' if language=='Python' else 'disp("disposable");\n'
  records.append(call('scriptRegistrySave','user',f'case_{i}',f'Case {i}',code,dct(language=language)))
 project=call('scriptRegistryProjectSave','user','project','Project','Python','main.py',dct(**{'main.py':'import helper\nprint(helper.value)\n','helper.py':'value = 3\n'}));records.append(project)
 call('launchGui');pump(.5)
 window=txt(call('scriptLibraryOpen'));save('library_open.json',{'window':window})
 deadline=time.monotonic()+120
 while time.monotonic()<deadline:
  pump(.05)
  bindings=t.tk.call('set','::GX::ScriptLibraryHost::bindings')
  if int(t.tk.call('dict','size',bindings)) and txt(get(t.tk.call('set','::GX::ViewerDevelopment::windows'),window,'status'))=='COMPLETED': break
 else: raise RuntimeError('Library did not become ready')
 save('library_bindings.json',txt(bindings));save('library_native.json',txt(get(t.tk.call('set','::GX::ViewerDevelopment::windows'),window)))
 key=t.tk.call('dict','keys',bindings)[0];form=t.tk.splitlist(key)[1]
 counters={};t.tk.eval('namespace eval ::P007 {variable counts {}}; proc ::P007::count {name command operation} {dict incr ::P007::counts $name}')
 for name in ['scriptRegistryList','scriptRegistryRead','scriptRegistryDescribe','scriptRegistryHash','scriptRegistryHashBytes','scriptRegistryProvidedApiInventory','_scriptLibraryHostRefreshBound','sourceSurfaceCreate']:
  t.tk.call('trace','add','execution','::GX::'+name,'enter',('::P007::count',name))
 rows=[];beats=[];running=True
 def heartbeat():
  if running: beats.append(time.monotonic());t.after(10,heartbeat)
 heartbeat()
 for ref in ['user:case_0','user:case_1','user:project']*3:
  pump(.03);binding=get(t.tk.call('set','::GX::ScriptLibraryHost::bindings'),key)
  pins=get(binding,'inventory_pins',ref)
  context=get(binding,'context');tree=get(context,'components','records');tree=call('uiFieldComponentTableWidget',tree)
  rowmap=get(binding,'row_references');row=next(r for r in t.tk.call('dict','keys',rowmap) if txt(get(rowmap,r))==ref)
  t.tk.call('set','::P007::counts','');start=time.monotonic()
  t.tk.call(tree,'selection','set',row)
  deadline=time.monotonic()+30
  while time.monotonic()<deadline:
   pump(.01);native=get(t.tk.call('set','::GX::ViewerDevelopment::windows'),window)
   current=get(t.tk.call('set','::GX::ScriptLibraryHost::bindings'),key)
   if txt(get(current,'selected'))==ref and txt(get(native,'status'))=='COMPLETED' and txt(get(native,'busy'))=='':break
   if txt(get(native,'status')) in ['FAILED','REJECTED','SOURCE_CHANGED']:raise RuntimeError(txt(native))
  else: raise RuntimeError('Selection did not complete: '+ref)
  elapsed=time.monotonic()-start;pump(.03)
  counts=t.tk.call('set','::P007::counts');names=t.tk.call('dict','keys',counts)
  rows.append({'reference':ref,'seconds':elapsed,'status':txt(get(native,'status')),'counts':{txt(n):int(get(counts,n)) for n in names}})
 running=False
 save('selection.json',{'rows':rows,'max_heartbeat_gap_seconds':max(b-a for a,b in zip(beats,beats[1:])),'background_errors':errors,'modals':modals})

except Exception:
 save('library_failure.json',{'exception':traceback.format_exc(),'error_info':txt(t.tk.call('set','errorInfo')),'background_errors':errors,'modals':modals})
save('final.json',{'background_errors':errors,'modals':modals})
t.destroy()
assert not errors
assert not list(out.glob('*failure.json')), 'Inspect preserved failure evidence'
assert a.baseline or not modals
