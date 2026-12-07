"""P008 focused actual-Tk baseline and author regression checks."""
import argparse, hashlib, json, os, pathlib, subprocess, time, traceback
p=argparse.ArgumentParser();p.add_argument('framework');p.add_argument('output');p.add_argument('--baseline',action='store_true');a=p.parse_args()
r=pathlib.Path(a.framework).resolve();out=pathlib.Path(a.output).resolve();out.mkdir(mode=0o700)
for k,v in {'XDG_CONFIG_HOME':'config','XDG_CACHE_HOME':'cache','XDG_DATA_HOME':'data','XDG_STATE_HOME':'state','TMPDIR':'tmp','GXTXT_JOB_ROOT':'jobs','GXTXT_RESOURCE_ROOT':'resources','GXTXT_RESOURCE_STORAGE':'resource_storage'}.items():
 d=out/v;d.mkdir(mode=0o700);os.environ[k]=str(d)
os.environ['PYTHONDONTWRITEBYTECODE']='1'
import tkinter
root=tkinter.Tk();tk=root.tk;tk.call('set','argv0','__p008_author_check__');tk.call('source',str(r/'gxtxt_pipeline.tcl'))
def c(n,*v):return tk.call('::GX::'+n,*v)
def txt(v):return str(tk.call('format','%s',v))
def d(**v):return tk.call('dict','create',*[x for pair in v.items() for x in pair])
def get(v,*k):return tk.call('dict','get',v,*k)
def var(n,*v):return tk.call('set','::GX::'+n,*v)
def descendants(w):
 for child in tk.call('winfo','children',w):yield child;yield from descendants(child)
def pump(sec=.1):
 end=time.monotonic()+sec
 while time.monotonic()<end:root.update();time.sleep(.005)
errors=[];modals=[];tk.createcommand('bgerror',lambda m:errors.append(txt(m)) or '')
tk.eval('rename tk_messageBox __p008_messagebox');tk.createcommand('tk_messageBox',lambda *args:modals.append([txt(v) for v in args]) or 'ok')
fields={'storage.cache_dir':'product_cache','storage.temp_dir':'product_tmp','storage.session_root':'sessions','storage.export_dir':'exports','scripts.user_root':'scripts','diagnostics.stderr_log_directory':'diagnostics'}
for k,v in fields.items():
 path=out/v;path.mkdir();c('configurationRegister',k,d(group='P008 check',label=k,type='path',default=str(path),scope='user'));c('configurationSet',k,str(path))
c('configurationSave',tuple(fields),0);c('defaults');c('configurationSave',tuple(fields),1);c('configurationSet','runtime.magick','/usr/bin/magick');c('configurationSave',('runtime.magick',),1);c('loadModuleCatalog');session=txt(c('createNewSession','P008_fixture','',0));c('launchGui');pump(.3)
results={}
def check(id,fn):
 try:results[id]=fn()
 except Exception:results[id]={'error':traceback.format_exc(),'error_info':txt(tk.call('set','errorInfo'))}
 (out/'RESULT.json').write_text(json.dumps({'baseline':a.baseline,'framework':str(r),'results':results,'background_errors':errors,'modals':modals},indent=2)+'\n')
def storage():
 before={role:txt(c('workspaceInitialDir',role)) for role in ('session_root','export_dir')}
 private={}
 for role in before:
  path=out/('private_'+role);path.mkdir();private[role]=str(path)
 c('sessionStorageProfileSave','Private',d(**private));c('sessionStorageProfileApply','Private')
 active={role:txt(c('workspaceInitialDir',role)) for role in before};c('sessionStorageProfileApply','')
 after={role:txt(c('workspaceInitialDir',role)) for role in before}
 c('storageProfilesRefresh','.top.nb.sessionfiles.config.pages.storage','private')
 return {'before':before,'private':active,'after_clear':after,'cfg':{key:txt(var('cfg('+key+')')) for key in ('output_root','export_dir')},'correct':after==before}
check('P007-GUI-002',storage)
def backup():
 c('frameworkMaintenanceSelect','backup');parent=txt(var('MaintenanceUI::ui(frame)'))+'.content';report=txt(var('MaintenanceUI::ui(report)'))
 tk.call(report,'configure','-state','normal');tk.call(report,'delete','1.0','end');tk.call(report,'insert','end','Preview for include policy');tk.call(report,'configure','-state','disabled')
 var('MaintenanceUI::ui(backup_preview)','disposable_probe_token');tk.call(parent+'.actions.export','state','!disabled')
 tk.call(parent+'.policy.exclude','invoke')
 return {'preview_token_exists':bool(int(tk.call('info','exists','::GX::MaintenanceUI::ui(backup_preview)'))),'export_state':txt(tk.call(parent+'.actions.export','state')),'status':txt(var('MaintenanceUI::ui(status)')),'report':txt(tk.call(report,'get','1.0','end-1c'))}
check('P007-GUI-025',backup)
def ready():
 c('moduleSetEnabled','plot.dataset',1);var('moduleCfg(plot.dataset,run_selected)',1)
 entries=c('runPlanEntries');row=next(e for e in entries if txt(get(e,'id'))=='plot.dataset')
 valid=tk.call('catch',('::GX::analysisSourceValidateModule','plot.dataset'),'::p008_error')
 return {'row':txt(row),'canonical_validation_rejects':bool(int(valid)),'validation_error':txt(tk.call('set','::p008_error'))}
check('P007-GUI-028',ready)
def module_graphics():
 c('moduleGraphicsDialog','plot.dataset');pump(.1);before=txt(var('moduleGraphicsOverride(plot.dataset,enabled)'));button=next(w for w in descendants('.modulegfx') if txt(tk.call('winfo','class',w))=='TCheckbutton' and 'Override global graphics' in txt(tk.call(w,'cget','-text')));tk.call(button,'invoke');during=txt(var('moduleGraphicsOverride(plot.dataset,enabled)'));tk.call('.modulegfx.b.cancel','invoke');after=txt(var('moduleGraphicsOverride(plot.dataset,enabled)'))
 return {'before':before,'during_draft':during,'after_cancel':after,'correct':before==after and (a.baseline or during==before)}
check('P007-GUI-030',module_graphics)
def pagination():
 epoch=int(var('ResultsView::epoch'));response=d(ok=1,result=d(records=(),total=500,offset=500));var('ResultsView::offset',500);c('resultsInventoryReady',epoch,session,response);pump(.8)
 return {'next_state':txt(tk.call('.top.nb.results.pages.next','state')),'label':txt(var('ResultsView::status')),'offset':int(var('ResultsView::offset'))}
check('P007-GUI-032',pagination)
def global_graphics():
 before=txt(var('cfg(plot_width_px)'));c('globalGraphicsDialog');pump(.1)
 # Use the real bound Entry, rather than changing the Configuration owner.
 entry=next(w for w in descendants('.globalgfx') if txt(tk.call('winfo','class',w)) in ('TEntry','Entry') and 'plot_width_px' in txt(tk.call(w,'cget','-textvariable')))
 tk.call(entry,'delete',0,'end');tk.call(entry,'insert',0,'1608');tk.call('.globalgfx.buttons.cancel','invoke')
 return {'before':before,'after_close':txt(var('cfg(plot_width_px)')),'correct':txt(var('cfg(plot_width_px)'))==before}
check('P007-GUI-034',global_graphics)
def notes():
 var('instruments(1,module_id)','instrument.generic');var('instruments(1,field,notes)','');var('instrumentNoteSummary(1,notes)','Old summary')
 c('instrumentNoteSave',1,'notes','P008 saved instrument note')
 return {'summary':txt(var('instrumentNoteSummary(1,notes)')),'text':txt(var('instruments(1,field,notes)')),'correct':'P008 saved' in txt(var('instrumentNoteSummary(1,notes)'))}
check('P007-GUI-050',notes)
def provenance():
 runtime=r/'plugins/modules/plot.dataset/runtime'
 expression="addpath('"+str(r/'core/octave/io')+"');addpath('"+str(runtime)+"');info=struct('dataset_id','probe','source_path','probe.csv','x','','y','','z','','family','','color','');opts=struct('reduction_mode','none','target_points',100,'auto_reduce_threshold',100,'chunk_rows',10);M=struct('prepared_3d',false);meta=struct('module_version','3.18.0');pd_write_summary('"+str(out/'plot_summary.txt')+"',info,opts,M,{},meta);"
 done=subprocess.run(['octave-cli','--quiet','--no-gui','--eval',expression],capture_output=True,text=True,timeout=45)
 return {'returncode':done.returncode,'stderr':done.stderr,'summary':(out/'plot_summary.txt').read_text() if (out/'plot_summary.txt').exists() else '', 'installed_version':txt(c('moduleField','plot.dataset','version',''))}
check('P007-GUI-055',provenance)
if not a.baseline:
 def package():
  c('pluginManagerDialog');value=txt(c('configurationGet','plugins.package_chooser_directory'));var('ui(pluginManagerPackageDirectory)',str(out/'exports'));tk.call('.gxPluginManager.buttons.close','invoke');c('pluginManagerDialog');reopened=txt(var('ui(pluginManagerPackageDirectory)'));var('ui(pluginManagerPackageDirectory)',str(out/'exports'));c('pluginManagerPackageSave');saved=txt(c('configurationGet','plugins.package_chooser_directory'));tk.call('.gxPluginManager.buttons.close','invoke');c('pluginManagerDialog');return {'before':value,'cancel_reopen':reopened,'saved':saved,'saved_reopen':txt(var('ui(pluginManagerPackageDirectory)')),'old_editor_exists':bool(int(tk.call('winfo','exists','.top.nb.configuration.sections.modules.value_plugins_package_chooser_directory'))),'correct':reopened==value and saved==str(out/'exports')}
 check('P007-GUI-017',package)
 def viewers():
  parent='.top.nb.configuration.sections.modules.kinds.viewers';tree=parent+'.tree';allrows=tuple(tk.call(tree,'children',''));before=txt(var('configurationValues'));tk.call(tree,'selection','set',allrows[0]);var('ui(viewerManagerQuery,'+parent+')','no_viewers_match_this_query');pump(.05)
  hidden=tuple(tk.call(tree,'selection'));empty=tuple(tk.call(tree,'children',''));c('viewerManagerSet',parent,0);c('viewerManagerRefresh',parent);still_empty=tuple(tk.call(tree,'children',''));c('viewerManagerResetFilter',parent);restored=tuple(tk.call(tree,'children',''))
  return {'all_count':len(allrows),'empty_count':len(empty),'hidden_selection':hidden,'refresh_empty_count':len(still_empty),'restored_count':len(restored),'configuration_preserved':before==txt(var('configurationValues')),'correct':not empty and not hidden and not still_empty and allrows==restored and before==txt(var('configurationValues'))}
 check('P007-GUI-018',viewers)
root.destroy()
print(json.dumps(results,indent=2))
if not a.baseline:
 assert not errors, errors
 assert not any('error' in v for v in results.values()), results
 for id in ['P007-GUI-002','P007-GUI-030','P007-GUI-034','P007-GUI-050','P007-GUI-017','P007-GUI-018']:assert results[id]['correct'], (id,results[id])
 assert results['P007-GUI-055']['returncode']==0 and results['P007-GUI-055']['installed_version'] in results['P007-GUI-055']['summary'], results['P007-GUI-055']
 assert 'status BLOCKED' in results['P007-GUI-028']['row'], results['P007-GUI-028']
 assert 'disabled' in results['P007-GUI-032']['next_state'], results['P007-GUI-032']
