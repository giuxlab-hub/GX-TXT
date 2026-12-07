"""Focused actual Tk window reproduction and performance check."""
import argparse, json, os, pathlib, time, tkinter, traceback, subprocess
p=argparse.ArgumentParser();p.add_argument('output');p.add_argument('--framework');p.add_argument('--baseline',action='store_true');p.add_argument('--jobs-only',action='store_true');p.add_argument('--width-case',action='store_true');p.add_argument('--case',choices=['tamper','session','close'],required=True);a=p.parse_args()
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

# These are adversarial lifecycle fixtures against actual native selection.
# Every file and Session below belongs to this fresh disposable test tree.
call('scriptRegistrySave','user','prior','Prior source','print("prior")\n',dct(language='Python'))
project=call('scriptRegistryProjectSave','user','target','Target project','Python','main.py',dct(**{'main.py':'import helper\nprint(helper.value)\n','helper.py':'value = 3\n'}))
source=pathlib.Path(txt(get(project,'source_path')));original=source.read_bytes()
source_mode=source.stat().st_mode & 0o7777
def write_fixture(value):
 source.chmod(source_mode|0o200)
 try:source.write_bytes(value)
 finally:source.chmod(source_mode)
call('launchGui');pump(.3)
window=txt(call('scriptLibraryOpen'))
deadline=time.monotonic()+120
while time.monotonic()<deadline:
 pump(.03)
 bindings=t.tk.call('set','::GX::ScriptLibraryHost::bindings')
 if int(t.tk.call('dict','size',bindings)) and txt(get(t.tk.call('set','::GX::ViewerDevelopment::windows'),window,'status'))=='COMPLETED':break
else:raise RuntimeError('Library did not become ready')
key=t.tk.call('dict','keys',bindings)[0]
binding=get(bindings,key);context=get(binding,'context');tree=call('uiFieldComponentTableWidget',get(context,'components','records'))
rowmap=get(binding,'row_references')
def select(reference):
 row=next(r for r in t.tk.call('dict','keys',rowmap) if txt(get(rowmap,r))==reference)
 t.tk.call(tree,'selection','set',row)
select('user:prior');pump(1)
assert txt(get(t.tk.call('set','::GX::ScriptLibraryHost::bindings'),key,'selected'))=='user:prior'
prior=get(t.tk.call('set','::GX::ScriptLibraryHost::bindings'),key)
prior_relative=txt(get(prior,'active_file'))
previous_code=txt(call('sourceSurfaceGet',get(prior,'sources',prior_relative,'text')))
armed=False;injected=[];callback_context=[]
def inject():
 callback_context.append(txt(t.tk.call('set','::GX::DatasetPrivate::activeContext')))
 if a.case=='tamper':write_fixture(original+b'# modified during verification\n')
 elif a.case=='session':t.tk.call('set','::GX::currentSession','')
 else:t.tk.call('destroy',window)
 injected.append(a.case)
def arm(*args):
 global armed
 if not armed:
  armed=True;t.after(10,inject)
 return ''
t.tk.createcommand('P007_arm_read',arm)
t.tk.call('trace','add','execution','::GX::_scriptLibraryHostReadProcess','enter','P007_arm_read')
try:
 select('user:target');pump(2)
 present=bool(int(t.tk.call('winfo','exists',window)))
 bindings=t.tk.call('set','::GX::ScriptLibraryHost::bindings')
 selected=txt(get(bindings,key,'selected')) if int(t.tk.call('dict','exists',bindings,key)) else None
 assert injected==[a.case],injected
 assert callback_context==[''],callback_context
 if a.case!='close':
  assert present and selected=='user:prior',(present,selected)
  current=get(bindings,key)
  assert txt(call('sourceSurfaceGet',get(current,'sources',prior_relative,'text')))==previous_code
 else:assert not present
 assert not errors,errors
 assert int(t.tk.call('dict','size',t.tk.call('set','::GX::ScriptLibraryHost::readRequests')))==0
 save('RESULT.json',{'result':'PASS','case':a.case,'prior_draft_retained':a.case!='close','no_stale_adoption':True,'no_managed_read_requests':True,'unrelated_callback_module_context':callback_context,'background_errors':errors,'modals':modals})
finally:
 write_fixture(original)
 t.destroy()
