"""P007 baseline and P008 author checks in the actual private Tk application."""
import argparse, json, os, pathlib, subprocess, time, tkinter, traceback
p=argparse.ArgumentParser();p.add_argument('output');p.add_argument('--baseline',action='store_true');a=p.parse_args()
out=pathlib.Path(a.output).resolve();out.mkdir(mode=0o700)
root=pathlib.Path(__file__).resolve().parents[2]
for key,value in {'XDG_CONFIG_HOME':'config','XDG_CACHE_HOME':'cache','XDG_DATA_HOME':'data','XDG_STATE_HOME':'state','TMPDIR':'tmp','GXTXT_JOB_ROOT':'jobs','GXTXT_RESOURCE_ROOT':'resources','GXTXT_RESOURCE_STORAGE':'resource_storage','GXTXT_INSTALLATION_ROOT':'installation'}.items():
 d=out/value;d.mkdir(mode=0o700);os.environ[key]=str(d)
os.environ['PYTHONDONTWRITEBYTECODE']='1'
t=tkinter.Tk();t.tk.call('set','argv0','__p008_compact_followup__');t.tk.call('source',str(root/'gxtxt_pipeline.tcl'))
def call(n,*args):return t.tk.call('::GX::'+n,*args)
def txt(v):return str(t.tk.call('format','%s',v))
def get(v,*k):return t.tk.call('dict','get',v,*k)
def var(n,*v):return t.tk.call('set','::GX::'+n,*v)
def pump(seconds=.12):
 end=time.monotonic()+seconds
 while time.monotonic()<end:t.update();time.sleep(.005)
def save(n,v):(out/n).write_text(json.dumps(v,indent=2)+'\n')
errors=[];t.tk.createcommand('bgerror',lambda message:errors.append(txt(message)) or '')
modals=[];t.tk.eval('rename tk_messageBox __p008_original_messageBox');t.tk.createcommand('tk_messageBox',lambda *args:modals.append([txt(x) for x in args]) or 'no')
fields={'storage.cache_dir':'product_cache','storage.temp_dir':'product_tmp','storage.session_root':'sessions','scripts.user_root':'scripts','diagnostics.stderr_log_directory':'diagnostics'}
for key,value in fields.items():
 d=out/value;d.mkdir(mode=0o700);fields[key]=str(d);call('configurationRegister',key,('group','P008 check','label',key,'type','path','default',str(d),'scope','user'));call('configurationSet',key,str(d))
call('configurationSave',tuple(fields),0);call('defaults');call('configurationSave',tuple(fields),1);call('loadModuleCatalog')
first=txt(call('createNewSession','P008_COMPACT_FOLLOWUP','',0))
note=pathlib.Path(first)/'notes'/'p008-private.md';note.parent.mkdir(exist_ok=True);note.write_text('# P008 private first Session\n\nFIRST_SESSION_SENTINEL\n')
call('writeManifest',str(pathlib.Path(first)/'metadata'/'manifest.ini'))
try:call('launchGui');pump(.5)
except Exception:
 save('startup_failure.json',{'exception':traceback.format_exc(),'tcl_error':txt(t.tk.call('set','errorInfo'))});t.destroy();raise

results={}
try:
 t.tk.call('wm','minsize','.',1,1)
 t.tk.call('.top.nb','select','.top.nb.sessionfiles');call('sessionPageSelect','files');pump(.2);call('sessionFileExplorerPopulate');pump(.1)
 tree=var('ui(sessionFileTree)');text=var('ui(sessionFileText)');bar='.top.nb.sessionfiles.bar';button=bar+'.copy'
 t.tk.call(tree,'selection','set','f:notes/p008-private.md');t.tk.call('event','generate',tree,'<<TreeviewSelect>>');pump(.15)
 t.tk.call('wm','geometry','.','900x650+0+0');pump(.2)
 expected=txt(t.tk.call(text,'get','1.0','end-1c'))
 def geometry(w):
  return {'mapped':bool(int(t.tk.call('winfo','ismapped',w))),'x':int(t.tk.call('winfo','rootx',w)),'y':int(t.tk.call('winfo','rooty',w)),'width':int(t.tk.call('winfo','width',w)),'height':int(t.tk.call('winfo','height',w))}
 actions=['projectHome','session','instruments','configuration','tools','refresh','copy','editnote','jobDetails']
 results['compact']={'window':geometry('.'),'tree':geometry(tree),'preview':geometry(text),'copy_state':txt(t.tk.call(button,'state')),'controls':{name:geometry(bar+'.'+name) for name in actions}}
 subprocess.run(['import','-window',str(t.tk.call('winfo','id','.')),str(out/'compact.png')],check=False)
 t.tk.call('clipboard','clear');t.tk.call('clipboard','append','P008_CLIPBOARD_SENTINEL');t.tk.call('focus','-force',bar+'.refresh');pump(.03);subprocess.run(['xdotool','key','--clearmodifiers','Tab'],check=True);pump(.06);results['tab_focus']=txt(t.tk.call('focus'))
 subprocess.run(['xdotool','key','--clearmodifiers','space'],check=True);pump(.06);results['native_copy_matches_preview']=txt(t.tk.call('clipboard','get'))==expected and bool(expected)
 call('sessionActionGuiRefresh');pump(.1);results['tools_refresh_copy_mapped']=geometry(button)['mapped']
 t.tk.call('wm','geometry','.','1280x800+0+0');pump(.15);results['ordinary']={'window':geometry('.'),'copy':geometry(button),'preview':geometry(text)}
 guide=(root/'docs/guides/GENERIC_CSV_MULTI_IMPORT.md').read_text();results['013']={'stale_channels_variables':'Channels/Variables' in guide,'current_dataset_variables':'Dataset → Variables' in guide,'guide_path':'docs/guides/GENERIC_CSV_MULTI_IMPORT.md'}
 save('results.json',results);save('final.json',{'background_errors':errors,'modals':modals})
except Exception:
 save('failure.json',{'exception':traceback.format_exc(),'tcl_error':txt(t.tk.call('set','errorInfo')),'results':results});raise
finally:t.destroy()
if not a.baseline:
 assert not errors,errors
 assert results['compact']['window']['width']==900
 assert all(v['mapped'] for v in results['compact']['controls'].values())
 window=results['compact']['window']
 assert all(v['x']>=window['x'] and v['x']+v['width']<=window['x']+window['width'] for v in results['compact']['controls'].values())
 assert results['compact']['preview']['width']>=300
 assert results['tab_focus']=='.top.nb.sessionfiles.bar.copy' and results['native_copy_matches_preview']
 assert results['tools_refresh_copy_mapped'] and results['ordinary']['copy']['mapped']
 assert not results['013']['stale_channels_variables'] and results['013']['current_dataset_variables']
