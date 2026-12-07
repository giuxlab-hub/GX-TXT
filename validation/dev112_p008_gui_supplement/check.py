"""P007 baseline and P008 author checks in the actual private Tk application."""
import argparse, json, os, pathlib, subprocess, time, tkinter, traceback
p=argparse.ArgumentParser();p.add_argument('framework');p.add_argument('output');p.add_argument('--baseline',action='store_true');p.add_argument('--cases',default='');a=p.parse_args()
out=pathlib.Path(a.output).resolve();out.mkdir(mode=0o700)
root=pathlib.Path(a.framework).resolve()
for key,value in {'XDG_CONFIG_HOME':'config','XDG_CACHE_HOME':'cache','XDG_DATA_HOME':'data','XDG_STATE_HOME':'state','TMPDIR':'tmp','GXTXT_JOB_ROOT':'jobs','GXTXT_RESOURCE_ROOT':'resources','GXTXT_RESOURCE_STORAGE':'resource_storage','GXTXT_INSTALLATION_ROOT':'installation'}.items():
 d=out/value;d.mkdir(mode=0o700);os.environ[key]=str(d)
os.environ['PYTHONDONTWRITEBYTECODE']='1'
t=tkinter.Tk();t.tk.call('set','argv0','__p008_supplement_gui__');t.tk.call('source',str(root/'gxtxt_pipeline.tcl'))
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
first=txt(call('createNewSession','P008_SUPPLEMENT','',0))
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
call('writeManifest',str(pathlib.Path(first)/'metadata'/'manifest.ini'))
try:call('launchGui');pump(.5)
except Exception:
 save('startup_failure.json',{'exception':traceback.format_exc(),'tcl_error':txt(t.tk.call('set','errorInfo'))});t.destroy();raise
results={}
def check(issue,action):
 if a.cases and issue not in a.cases.split(','):return
 try:results[issue]=action()
 except Exception:results[issue]={'exception':traceback.format_exc(),'tcl_error':txt(t.tk.call('set','errorInfo'))}
 save('results.json',results)
def descendants(w):
 result=[]
 for c in t.tk.call('winfo','children',w):result.append(txt(c));result.extend(descendants(c))
 return result
def labels(w):
 result={}
 for c in [w]+descendants(w):
  try:result[c]=txt(t.tk.call(c,'cget','-text'))
  except tkinter.TclError:pass
 return result
def documentation_case():
 tabs={txt(w):txt(t.tk.call('.top.nb','tab',w,'-text')) for w in t.tk.call('.top.nb','tabs')}
 guides={p.name:p.read_text() for p in (root/'docs/help').glob('*.md')}
 return {'tabs':tabs,'getting_started':guides['getting_started.md'],'scripting_prefix':guides['scripting.md'][:180]}
check('013',documentation_case)
def layout_case():
 t.tk.call('.top.nb','select','.top.nb.sessionfiles');call('sessionPageSelect','files');t.tk.call('wm','geometry','.','1100x760');pump(.25)
 f='.top.nb.sessionfiles';tree=var('ui(sessionFileTree)');text=var('ui(sessionFileText)')
 result={'window_width':int(t.tk.call('winfo','width','.')),'tree_width':int(t.tk.call('winfo','width',tree)),'text_width':int(t.tk.call('winfo','width',text)),'column_width':int(t.tk.call(tree,'column','#0','-width')),'column_stretch':txt(t.tk.call(tree,'column','#0','-stretch')),'left_width':int(t.tk.call('winfo','width',f+'.left')),'right_width':int(t.tk.call('winfo','width',f+'.right'))}
 t.tk.call('focus','-force',tree);pump(.03);subprocess.run(['xdotool','key','Tab'],check=True);pump(.05);result['native_tab_focus']=txt(t.tk.call('focus'));result['native_tab_mapped']=bool(int(t.tk.call('winfo','ismapped',result['native_tab_focus'])))
 t.tk.call('wm','geometry','.','900x700');pump(.1);result['compact_width']=int(t.tk.call('winfo','width','.'));result['compact_text_width']=int(t.tk.call('winfo','width',text));result['compact_tree_width']=int(t.tk.call('winfo','width',tree));t.tk.call('wm','geometry','.','1100x760');pump(.1)
 subprocess.run(['import','-window',str(t.tk.call('winfo','id','.')),str(out/'session_files.png')],check=False);return result
check('045',layout_case)
def raw_case():
 path=pathlib.Path(first)/'metadata/manifest.ini';original=path.read_bytes()
 try:
  with path.open('ab') as f:f.write(b'\n[p008_parser_probe]\nlong_value='+b'W'*350+b'\nduplicate=first\nduplicate=last\nthis line is not INI\n')
  call('sessionPageSelect','config');t.tk.call('.top.nb.sessionfiles.config.pages','select','.top.nb.sessionfiles.config.pages.raw');pump(.15)
  raw='.top.nb.sessionfiles.config.pages.raw.text';t.tk.call(raw,'xview','moveto',1);pump(.02)
  return {'raw_wrap':txt(t.tk.call(raw,'cget','-wrap')),'horizontal_scroll_command':txt(t.tk.call(raw,'cget','-xscrollcommand')),'xview':txt(t.tk.call(raw,'xview')),'status':txt(var('sessionsUi(configStatus)')),'parsed_duplicate':txt(get(call('parseIni',str(path)),'p008_parser_probe.duplicate')),'raw_has_invalid_line':'this line is not INI' in txt(t.tk.call(raw,'get','1.0','end-1c'))}
 finally:path.write_bytes(original);call('sessionConfigRefresh')
check('047',raw_case)
def parameter_case():
 call('sessionPageSelect','parameters');f='.top.nb.sessionfiles.parameters'
 var('ParameterEditor::ui('+f+',name)','base');var('ParameterEditor::ui('+f+',formula)','2');call('parameterEditorAction',f,'save')
 var('ParameterEditor::ui('+f+',name)','dependent');var('ParameterEditor::ui('+f+',formula)','base+1');call('parameterEditorAction',f,'save')
 var('ParameterEditor::ui('+f+',name)','base');call('parameterEditorAction',f,'delete')
 return {'status':txt(var('ParameterEditor::ui('+f+',status)')),'definitions':txt(call('parameterSessionDefinitions')),'help':txt(t.tk.call(f+'.help','cget','-text'))}
check('048',parameter_case)
def date_case():
 call('sessionPageSelect','experiment');before=txt(var('cfg(experiment_date)'));var('cfg(experiment_date)','not-a-date');call('writeManifest',str(pathlib.Path(first)/'metadata/manifest.ini'));stored=txt(get(call('parseIni',str(pathlib.Path(first)/'metadata/manifest.ini')),'experiment.date'));var('cfg(experiment_date)',before);call('writeManifest',str(pathlib.Path(first)/'metadata/manifest.ini'))
 return {'labels':labels('.top.nb.exp'),'stored_free_text':stored}
check('049',date_case)
def index_case():
 call('documentationBrowserRefresh');ids=[txt(get(e,'id')) for e in call('documentationBrowserList') if txt(get(e,'id')).startswith('core:')]
 new_views={}
 for identity in ['core:projects','core:storage_profiles','core:script_module_builder']:
  if identity in ids:
   call('documentationBrowserShow',identity);new_views[identity]=txt(t.tk.call('.top.nb.help.right.text','get','1.0','1.end'))
 call('documentationRegistryDialog');pump(.1)
 return {'guide_files':sorted(p.stem for p in (root/'docs/help').glob('*.md')),'indexed_core_ids':ids,'opened_new_guides':new_views,'registry_labels':labels('.documentationRegistry') if int(t.tk.call('winfo','exists','.documentationRegistry')) else {w:labels(txt(w)) for w in t.tk.call('winfo','children','.') if 'doc' in txt(w).lower()}}
check('054',index_case)
def editors_case():
 var('variableDatasetChoice',call('datasetInspectionImportedChoice','P008_TABLE'));call('refreshNativeVariablesGui');t.tk.call('.top.nb','select','.top.nb.channels');result={}
 for section,widget in [('metadata','.top.nb.channels.metadata.head.edit'),('notes','.top.nb.channels.notes.edit'),('temporal','.top.nb.channels.temporalSets.open')]:
  t.tk.call('.top.nb.channels.views','select','.top.nb.channels.views.'+section);pump(.05);button='.top.nb.channels.browser.tools.edit';result[section]={'secondary_manager':txt(t.tk.call('winfo','manager',widget)),'pencil_mapped':int(t.tk.call('winfo','ismapped',button)),'pencil_state':txt(t.tk.call(button,'state')),'pencil_tooltip_binding':txt(t.tk.call('bind',button,'<Enter>')),'secondary_command':txt(t.tk.call(widget,'cget','-command'))};t.tk.call(button,'invoke');pump(.03);result[section]['editor_active']=bool(int(t.tk.call('dict','exists',var('datasetPageEditors'),section)));call('datasetPageEditorEnd',section)
 return result
check('056',editors_case)
def unmanaged_case():
 image=tkinter.PhotoImage(width=10,height=10);image.put('red',to=(0,0,10,10));path=pathlib.Path(first)/'analysis'/'p008_unmanaged.png';image.write(str(path),format='png');call('refreshGraphs');tree=var('ui(graphTree)');row=next(txt(r) for r in t.tk.call(tree,'children','') if txt(var('ui(graphPath,'+txt(r)+')'))==str(path));t.tk.call(tree,'selection','set',row);call('toggleGraph');off=txt(t.tk.call(tree,'item',row,'-values'));call('writeManifest',str(pathlib.Path(first)/'metadata/manifest.ini'));call('loadManifestV2',str(pathlib.Path(first)/'metadata/manifest.ini'));call('refreshGraphs');row=next(txt(r) for r in t.tk.call(tree,'children','') if txt(var('ui(graphPath,'+txt(r)+')'))==str(path))
 clone=txt(call('PlotClone::captureRendered',str(path)));call('PlotClone::setUse',clone,0);second=txt(call('createNewSession','P008_SWITCH_TARGET','',0));call('openSessionPath',first);call('refreshGraphs');pump(.1);row=next(txt(r) for r in t.tk.call(tree,'children','') if txt(var('ui(graphPath,'+txt(r)+')'))==str(path))
 return {'clone_use_after_reentry':txt(call('PlotClone::useForPath',clone)),'identity':txt(call('graphUseIdentityForPath',str(path))),'off_values':off,'after_reload_values':txt(t.tk.call(tree,'item',row,'-values')),'plots_labels':labels('.top.nb.graphs') if int(t.tk.call('winfo','exists','.top.nb.graphs')) else labels(txt(t.tk.call('winfo','parent',tree)))}
check('033',unmanaged_case)
def immediate_case():
 result={};before=bool(int(call('coreUiSurfaceVisible','script_workspace')));var('configurationUi(features.script_workspace)',not before);call('coreUiSurfaceGuiChanged','script_workspace');result['surface_saved']=bool(int(call('coreUiSurfaceVisible','script_workspace')));result['surface_labels']=labels('.top.nb.modules.surfaces') if int(t.tk.call('winfo','exists','.top.nb.modules.surfaces')) else {};call('coreUiSurfaceSet','script_workspace',before)
 var('configurationUi(sourceScheme)','P008 disposable immediate scheme');call('sourceSurfaceScheme','save');result['scheme_saved']=txt(var('configurationUi(sourcePreviewStatus)'));result['scheme_present_after_save']=bool(int(t.tk.call('dict','exists',call('configurationGet','source.schemes'),'P008 disposable immediate scheme')));call('sourceSurfaceScheme','delete');result['scheme_deleted']=txt(var('configurationUi(sourcePreviewStatus)'))
 choices=[]
 for module in ['plot.dataset','analysis.curve_family_fit','analysis.welch_spectrum']:
  for graph in call('moduleGraphIds',module):
   if int(call('plotVariantSupports',module,graph)):choices.append((module,txt(graph)))
 if choices:
  module,graph=choices[0];call('plotVariantManager',module,graph);w='.plotVariants';result['manager_candidates']={txt(c):labels(txt(c)) for c in t.tk.call('winfo','children','.') if 'variant' in txt(c).lower()};call('plotVariantManagerAction','.plotvariants',module,graph,'new');vid=txt(call('plotVariantIds',module,graph)[-1]);result['editor_labels']=labels('.plotvariantedit');t.tk.call('destroy','.plotvariantedit');result['variant_exists_before_editor_save']=bool(int(call('plotVariantExists',module,graph,vid)));result['variant_id']=vid;call('plotVariantDelete',module,graph,vid)
 return result
check('035',immediate_case)
def print_case():
 t.tk.call('.top.nb','select','.top.nb.print');call('printStudioNew');call('printStudioPosterInsert','heading');call('printStudioPreview');deadline=time.monotonic()+75
 while time.monotonic()<deadline:
  pump(.06)
  if txt(call('printStudioDocumentReady'))=='1':break
 else:raise RuntimeError('PDF preparation did not complete: '+txt(var('ui(printStatus)')))
 call('cancelPrinterRequests');pump(.05)
 return {'document_ready':txt(call('printStudioDocumentReady')),'verified':txt(var('PrintStudio::state(verified)')),'print_enabled':txt(call('printStudioEnabled','print')),'export_enabled':txt(call('printStudioEnabled','export')),'cups_status':txt(var('ui(cupsStatus)')),'submission_state':txt(call('printCupsState','submission'))}
check('042',print_case)
save('final.json',{'framework':str(root),'background_errors':errors,'modals':modals});t.destroy()
assert not errors,errors
assert not any('exception' in r for r in results.values()),results

if not a.baseline:
 if '013' in results:assert '**Dataset**' in results['013']['getting_started'] and '**Datasets**' not in results['013']['getting_started']
 if '033' in results:
  assert results['033']['identity']=='' and results['033']['clone_use_after_reentry']=='0'
  assert results['033']['after_reload_values'].startswith('YES ')
  assert 'Use is temporary' in results['033']['plots_labels']['.top.nb.graphs.actionNote']
 if '035' in results:
  r=results['035'];assert r['scheme_present_after_save'] and 'immediately' in r['scheme_saved'] and 'immediately' in r['scheme_deleted']
  assert 'saved immediately' in r['surface_labels']['.top.nb.modules.surfaces'] and r['variant_exists_before_editor_save']
  assert 'create identities immediately' in r['manager_candidates']['.plotvariants']['.plotvariants.h']
 if '042' in results:assert results['042']['document_ready']=='1' and results['042']['verified']=='0' and results['042']['print_enabled']=='0' and results['042']['export_enabled']=='1'
 if '045' in results:assert results['045']['text_width']>=300 and results['045']['tree_width']>=250 and results['045']['compact_text_width']>=250 and results['045']['native_tab_focus'] and results['045']['native_tab_mapped']
 if '047' in results:assert results['047']['horizontal_scroll_command'] and 'last duplicate key wins' in results['047']['status'] and results['047']['parsed_duplicate']=='last' and results['047']['raw_has_invalid_line']
 if '048' in results:assert 'still references' in results['048']['status'] and 'base {formula 2}' in results['048']['definitions']
 if '049' in results:assert 'YYYY-MM-DD recommended' in results['049']['labels']['.top.nb.exp.l2'] and results['049']['stored_free_text']=='not-a-date'
 if '054' in results:assert len(results['054']['opened_new_guides'])==3 and all('core:'+name in results['054']['indexed_core_ids'] for name in results['054']['guide_files']) and 'v0.8.5' not in results['054']['registry_labels']['.documentationRegistry.note']
 if '056' in results:assert all(r['pencil_mapped'] and 'disabled' not in r['pencil_state'] and r['editor_active'] for r in results['056'].values())
