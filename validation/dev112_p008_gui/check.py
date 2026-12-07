"""P007 baseline and P008 author checks in the actual private Tk application."""
import argparse, json, os, pathlib, subprocess, time, tkinter, traceback
p=argparse.ArgumentParser();p.add_argument('output');p.add_argument('--baseline',action='store_true');p.add_argument('--framework');p.add_argument('--export-case',action='store_true');a=p.parse_args()
out=pathlib.Path(a.output).resolve();out.mkdir(mode=0o700)
root=pathlib.Path(a.framework).resolve() if a.framework else pathlib.Path(__file__).resolve().parents[2]
for key,value in {'XDG_CONFIG_HOME':'config','XDG_CACHE_HOME':'cache','XDG_DATA_HOME':'data','XDG_STATE_HOME':'state','TMPDIR':'tmp','GXTXT_JOB_ROOT':'jobs','GXTXT_RESOURCE_ROOT':'resources','GXTXT_RESOURCE_STORAGE':'resource_storage','GXTXT_INSTALLATION_ROOT':'installation'}.items():
 d=out/value;d.mkdir(mode=0o700);os.environ[key]=str(d)
os.environ['PYTHONDONTWRITEBYTECODE']='1'
t=tkinter.Tk();t.tk.call('set','argv0','__p008_assigned_gui__');t.tk.call('source',str(root/'gxtxt_pipeline.tcl'))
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
first=txt(call('createNewSession','P008_FIRST','',0))
t.tk.eval('''
set publication [::GX::datasetPublicationV2Prepare $::GX::currentSession math.numeric {dataset_id P008_TABLE contract table.generic storage csv}]
set writer [::GX::datasetPublicationV2OpenWriter $publication]
::GX::datasetPublicationV2DeclareDimension $writer rows 0 {extendible 1}
::GX::datasetPublicationV2DeclareVariable $writer x {dtype float64 dimension_ids rows unit s semantic_role x}
::GX::datasetPublicationV2DeclareVariable $writer y {dtype float64 dimension_ids rows unit V semantic_role y}
::GX::datasetPublicationV2Append $writer rows {x {1 2} y {3 4}}
::GX::datasetPublicationV2Finalize $writer
''')
note=pathlib.Path(first)/'notes'/'p008-private.md';note.parent.mkdir(exist_ok=True);note.write_text('# P008 private first Session\n\nFIRST_SESSION_SENTINEL\n')
call('writeManifest',str(pathlib.Path(first)/'metadata'/'manifest.ini'));call('launchGui');pump(.5)
results={}
def check(issue,action):
 try:results[issue]=action()
 except Exception:results[issue]={'exception':traceback.format_exc(),'tcl_error':txt(t.tk.call('set','errorInfo'))}
 save('results.json',results)
def file_open():
 call('sessionPageSelect','files');call('sessionFileExplorerPopulate');tree=var('ui(sessionFileTree)');t.tk.call(tree,'selection','set','f:notes/p008-private.md');call('sessionFileExplorerOpenSelected');pump()
def file_text():return txt(t.tk.call(var('ui(sessionFileText)'),'get','1.0','end-1c'))
def refresh_case():
 file_open();before=file_text();t.tk.call('.top.nb.sessionfiles.bar.refresh','invoke');pump()
 return {'before':before,'after':file_text(),'selection':txt(t.tk.call(var('ui(sessionFileTree)'),'selection')),'copy_state':txt(t.tk.call('.top.nb.sessionfiles.bar.copy','state'))}
check('043',refresh_case)
def raw_case():
 file_open();call('sessionPageSelect','config');t.tk.call('.top.nb.sessionfiles.config.pages','select','.top.nb.sessionfiles.config.pages.raw');t.tk.call('.top.nb','select','.top.nb.sessionfiles');pump()
 raw=txt(t.tk.call('.top.nb.sessionfiles.config.pages.raw.text','get','1.0','end-1c'));t.tk.call('.top.nb.sessionfiles.bar.copy','invoke');copied=txt(t.tk.call('clipboard','get'))
 return {'matches_raw':copied==raw,'copied':copied[:200],'raw':raw[:200],'label':txt(t.tk.call('.top.nb.sessionfiles.bar.copy','cget','-text')),'readonly':txt(t.tk.call('.top.nb.sessionfiles.config.pages.raw.text','cget','-state'))}
check('046',raw_case)
def help_case(identity):
 read=txt(call('documentationBrowserRead',identity));call('documentationBrowserShow',identity)
 return {'read_prefix':read[:120],'shown_prefix':txt(t.tk.call('.top.nb.help.right.text','get','1.0','end-1c'))[:120]}
check('052',lambda:help_case('core:about'));check('053',lambda:help_case('core:license'))
def dataset_help_case():
 var('variableDatasetChoice',call('datasetInspectionImportedChoice','P008_TABLE'));call('refreshNativeVariablesGui');t.tk.call('.top.nb','select','.top.nb.channels');t.tk.call('.top.nb.channels.views','select','.top.nb.channels.views.help');pump()
 result={'export_state':txt(t.tk.call('.top.nb.channels.browser.tools.print.menu','entrycget',1,'-state'))}
 try:call('datasetPageExportCurrent','text')
 except tkinter.TclError as error:result['callback_error']=str(error)
 return result
check('057',dataset_help_case)
def hidden_case():
 t.tk.call('.top.nb','select','.top.nb.print');call('printStudioCatalogRefresh');tree=var('ui(printContentTree)');t.tk.call(tree,'selection','set','dataset:P008_TABLE');call('printStudioSourceSelect');pump(.2)
 before=bool(int(call('printStudioEnabled','add')));var('PrintStudio::state(query)','NO_MATCH_P008');call('printStudioCatalogRefresh');pump()
 result={'before_enabled':before,'visible_selection':txt(t.tk.call(tree,'selection')),'selected_source':txt(var('PrintStudio::state(selectedSource)')),'after_enabled':bool(int(call('printStudioEnabled','add')))}
 var('PrintStudio::state(query)','');call('printStudioCatalogRefresh');return result
check('036',hidden_case)
def setup_case():
 call('printStudioNew');paper=txt(var('ui(printPaper)'));field=paper.rsplit('.',1)[0];initial=txt(get(var('UiField::widgets'),field,'committed'));recipe=var('PrintStudio::state(recipe)');target='A4' if initial=='A3' else 'A3';recipe=t.tk.call('dict','replace',recipe,'page',t.tk.call('dict','replace',get(recipe,'page'),'paper',target,'orientation','landscape'));call('printStudioEdit',recipe,'Private setup fixture')
 programmed={'display':txt(t.tk.call(paper,'get')),'committed':txt(get(var('UiField::widgets'),field,'committed'))};var('cfg(print_page)',initial);t.tk.call('event','generate',paper,'<<ComboboxSelected>>');pump()
 return {'initial':initial,'programmatic':programmed,'chosen':txt(t.tk.call(paper,'get')),'effective':txt(get(var('PrintStudio::state(recipe)'),'page','paper'))}
check('039',setup_case)
def export_fixture():
 if not a.export_case:
  var('cfg(print_output_pdf)',str(out/'FIRST-private.pdf'));var('PrintStudio::state(outputLabel)',str(out/'FIRST-private.pdf'));return
 call('printStudioPreview')
 deadline=time.monotonic()+75
 while time.monotonic()<deadline:
  pump(.05)
  ready=call('printStudioDocumentReady');save('export_readiness.json',{'value':txt(ready),'type':type(ready).__name__,'status':txt(var('ui(printStatus)'))})
  if txt(ready)=='1':break
 else:raise RuntimeError('Document preparation did not finish: '+txt(var('ui(printStatus)')))
 destination=str(out/'FIRST-private.pdf')
 t.tk.eval('rename ::GX::workspaceSaveFile ::GX::__p008_workspaceSaveFile')
 t.tk.createcommand('::GX::workspaceSaveFile',lambda *args:destination)
 try:call('printStudioExport')
 finally:
  t.tk.deletecommand('::GX::workspaceSaveFile');t.tk.eval('rename ::GX::__p008_workspaceSaveFile ::GX::workspaceSaveFile')
 deadline=time.monotonic()+75
 while time.monotonic()<deadline:
  pump(.05)
  if pathlib.Path(destination).is_file() and txt(var('PrintStudio::state(outputLabel)'))==destination:break
 else:raise RuntimeError('PDF export did not finish: '+txt(var('ui(printStatus)')))
 save('actual_export.json',{'path':destination,'bytes':pathlib.Path(destination).stat().st_size,'label':txt(var('PrintStudio::state(outputLabel)'))})
def session_cases():
 call('printStudioPosterInsert','heading');queue=var('ui(printQueue)');before_rows=txt(t.tk.call(queue,'children',''));export_fixture();file_open();second=txt(call('createNewSession','P008_SECOND','',0));pump(.3);switched_text=file_text();call('printStudioNew');pump();recipe=var('PrintStudio::state(recipe)');rows=txt(t.tk.call(queue,'children',''))
 results['044']={'after_session_switch_text':switched_text,'copy_state':txt(t.tk.call('.top.nb.sessionfiles.bar.copy','state')),'session':second};results['037']={'before_rows':before_rows,'after_rows':rows,'effective_items':txt(get(recipe,'items'))};results['038']={k:{'display':txt(var('cfg('+k+')')),'effective':txt(get(recipe,'page',f))} for k,f in [('print_page','paper'),('print_orientation','orientation'),('print_rows','rows'),('print_cols','columns')]};results['041']={'effective_destination':txt(var('cfg(print_output_pdf)')),'destination_label':txt(var('PrintStudio::state(outputLabel)'))};return {'second_session':second}
check('session_setup',session_cases)
def continuity_case():
 # Save/History remains owned by the existing Print recipe and typed UI fields.
 call('printStudioNew');paper=txt(var('ui(printPaper)'));field=paper.rsplit('.',1)[0]
 initial=txt(get(var('PrintStudio::state(recipe)'),'page','paper'));target='A4' if initial=='A3' else 'A3'
 recipe=var('PrintStudio::state(recipe)');recipe=t.tk.call('dict','replace',recipe,'page',t.tk.call('dict','replace',get(recipe,'page'),'paper',target));call('printStudioEdit',recipe,'Private continuity edit')
 history=txt(var('PrintStudio::state(history)'));call('printStudioQueueRefresh');assert txt(var('PrintStudio::state(history)'))==history
 call('printStudioSave');doc=call('printRecipeDocumentRead',var('PrintStudio::state(id)'));assert txt(get(doc,'payload','recipe'))==txt(var('PrintStudio::state(recipe)'))
 call('printStudioNavigate','undo');effective=txt(get(var('PrintStudio::state(recipe)'),'page','paper'));assert txt(t.tk.call(paper,'get'))==effective;assert txt(get(var('UiField::widgets'),field,'committed'))==effective
 call('printStudioNavigate','redo');assert txt(t.tk.call(paper,'get'))==target;assert txt(get(var('UiField::widgets'),field,'committed'))==target
 # Supported sections stay available; unsupported presentation-only sections do not.
 call('openSessionPath',first);pump(.2);var('variableDatasetChoice',call('datasetInspectionImportedChoice','P008_TABLE'));call('refreshNativeVariablesGui');supported={}
 for section in ['variables','metadata','technical','notes','temporal','help','preview']:
  t.tk.call('.top.nb.channels.views','select','.top.nb.channels.views.'+section);pump(.03);call('_datasetPageExportMenuRefresh');state=txt(t.tk.call('.top.nb.channels.browser.tools.print.menu','entrycget',1,'-state'));supported[section]=state
 # File Copy follows the active surface and ordinary read-only Ctrl+C survives.
 file_open();call('sessionFileExplorerCopy');assert txt(t.tk.call('clipboard','get'))==file_text()
 text=var('ui(sessionFileText)');t.tk.call(text,'tag','add','sel','1.0','1.4');t.tk.call('event','generate',text,'<<Copy>>');pump(.03);assert txt(t.tk.call('clipboard','get'))=='P008'
 tree=var('ui(sessionFileTree)');t.tk.call(tree,'selection','set','d:notes');call('sessionFileExplorerOpenSelected');assert file_text()=='';assert 'disabled' in txt(t.tk.call('.top.nb.sessionfiles.bar.copy','state'))
 call('sessionPageSelect','config');t.tk.call('.top.nb.sessionfiles.config.pages','select','.top.nb.sessionfiles.config.pages.structured');pump(.03);assert 'disabled' in txt(t.tk.call('.top.nb.sessionfiles.bar.copy','state'))
 t.tk.call('.top.nb.sessionfiles.config.pages','select','.top.nb.sessionfiles.config.pages.raw');pump(.03);call('sessionFileExplorerCopy');assert txt(t.tk.call('clipboard','get'))==txt(t.tk.call('.top.nb.sessionfiles.config.pages.raw.text','get','1.0','end-1c'))
 # Markdown documents still acquire their authenticated navigation context.
 call('documentationBrowserShow','core:getting_started');shown=call('_markupNavigationView','.top.nb.help.right.text');assert txt(get(shown,'context','kind'))=='documentation'
 try:call('_markdownNavigationResolve',get(shown,'context'),'../../outside.md')
 except tkinter.TclError:pass
 else:raise AssertionError('Documentation traversal was accepted')
 refused=[]
 for identity in ['core:about','core:license']:
  try:call('markdownNavigationContext','documentation',identity)
  except tkinter.TclError:refused.append(identity)
 assert len(refused)==2
 call('documentationBrowserShow','core:license');license_text=txt(t.tk.call('.top.nb.help.right.text','get','1.0','end-1c'));assert license_text==txt(call('documentationBrowserRead','core:license'))
 return {'saved_id':txt(get(doc,'id')),'refresh_history_unchanged':True,'undo_redo_binding':True,'file_copy_and_ctrl_c':True,'directory_clear':True,'structured_raw_copy':True,'navigation_refusals':refused,'license_exact':True,'dataset_menu_states':supported}
if not a.baseline:check('continuity',continuity_case)
save('context.json',{'framework':str(root),'commit':subprocess.check_output(['git','rev-parse','HEAD'],cwd=pathlib.Path(__file__).resolve().parents[2],text=True).strip(),'first_session':first,'fields':fields});save('final.json',{'background_errors':errors,'modals':modals});subprocess.run(['import','-window',str(t.tk.call('winfo','id','.')),str(out/'application.png')],check=False);t.destroy()
if not a.baseline:
 assert not errors,errors
 assert not any('exception' in r for r in results.values()),results
 assert results['036']['before_enabled'] and not results['036']['after_enabled']
 assert results['037']['after_rows']==results['037']['effective_items']==''
 assert all(v['display']==v['effective'] for v in results['038'].values())
 assert results['039']['programmatic']['display']==results['039']['programmatic']['committed']
 assert results['039']['chosen']==results['039']['effective']
 assert results['041']['effective_destination']=='' and 'FIRST-private' not in results['041']['destination_label']
 assert results['043']['after']=='' and 'disabled' in results['043']['copy_state']
 assert results['044']['after_session_switch_text']==''
 assert results['046']['matches_raw'] and results['046']['readonly']=='disabled'
 assert results['052']['shown_prefix'] and results['053']['shown_prefix']
 assert results['057']['export_state']=='disabled'
 assert all(results['continuity']['dataset_menu_states'][k]=='normal' for k in ['variables','metadata','technical','notes','temporal'])
 assert all(results['continuity']['dataset_menu_states'][k]=='disabled' for k in ['help','preview'])
