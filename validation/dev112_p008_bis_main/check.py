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
def record(id,fn):
 try:results[id]=fn()
 except Exception:results[id]={'error':traceback.format_exc(),'error_info':txt(tk.call('set','errorInfo'))}
 (out/'RESULT.json').write_text(json.dumps({'baseline':a.baseline,'framework':str(r),'results':results,'errors':errors,'modals':modals},indent=2)+'\n')
def label(w):return txt(tk.call(w,'cget','-text'))
def geometry(w):return {k:int(tk.call('winfo',k,w)) for k in ['x','y','width','height','ismapped']}
def storage():
 c('configurationOpenPage','storage');tk.call('wm','geometry','.', '900x650');pump(.15);c('storageDefaultsToggle');pump(.15)
 prefix='.top.nb.configuration.sections.storage';body=prefix+'.viewport.body' if int(tk.call('winfo','exists',prefix+'.viewport.body')) else prefix
 return {'expanded':True,'profile':geometry(body+'.profiles'),'actions':geometry(body+'.profiles.actions'),'scrolling':bool(int(tk.call('winfo','exists',prefix+'.vertical'))),'page':geometry(prefix)}
record('P007-GUI-001',storage)
def contracts():
 page='.top.nb.configuration.sections.runtime.pages.contracts';c('configurationOpenPage','runtime');tk.call('.top.nb.configuration.sections.runtime.pages','select',page);pump(.1)
 output={'intro':label(page+'.intro'),'contracts':{}}
 for id in ['document.text','document.uml']:
  tree=page+'.split.list.tree'
  if int(tk.call(tree,'exists',id)):
   tk.call(tree,'selection','set',id);c('configurationContractsSelect',page)
   detail=page+'.split.detail.viewport.scroll.content';output['contracts'][id]={key:label(detail+'.'+key) for key in ['identity','openReason','previewReason']}
 return output
record('P007-GUI-004',contracts);record('P007-GUI-014',contracts)
record('P007-GUI-005',lambda:{'button':label('.top.nb.configuration.sections.execution.nodes.actions.test'),'probe_calls_save_first':'if {![_computeNodeSave $f]} return' in txt(tk.call('info','body','::GX::_computeNodeProbe'))})
def library():
 key='libraries.scientific_root';before=txt(c('configurationGet',key));draft=str(out/'future_library_root');var('configurationUi('+key+')',draft);pump(.05)
 return {'saved_owner':txt(c('configurationGet',key)),'prior':before,'draft':draft,'label':txt(var('configurationUi(libraries.registry_path)')),'draft_legal':txt(c('configurationValidate',key,draft))==draft}
record('P007-GUI-006',library)
def module_detail(category,id):
 path='.top.nb.configuration.sections.modules.kinds.'+category+'.browser.split.list.tree';c('configurationModulesRefresh',category);row=next(row for row in tk.call(path,'children','') if id in txt(tk.call(path,'item',row,'-text')));tk.call(path,'selection','set',row);c('configurationModulesSelect',category)
 panel='.top.nb.configuration.sections.modules.kinds.'+category+'.browser.split.detail.viewport.content'
 return {'identity':label(panel+'.identity'),'module_state':txt(c('moduleOperationalState',id))}
record('P007-GUI-012',lambda:module_detail('services','analysis.octave_script'))
record('P007-GUI-020',lambda:module_detail('library_importers','source.mouser'))
def viewer_states():
 page='.top.nb.configuration.sections.modules.kinds.viewers';tree=page+'.tree';rows=[]
 for id in tk.call(tree,'children',''):
  if 'python_script' in id or 'octave_script' in id:rows.append({'id':id,'values':txt(tk.call(tree,'item',id,'-values'))})
 return {'note':label(page+'.tools.note'),'rows':rows}
record('P007-GUI-021',viewer_states)
def incomplete():
 # Controlled existing callback ordering: failed observation, then final
 # inventory succeeds with zero registered resources. No owner/files changed.
 tk.eval('rename ::GX::resourceManagementAsync ::GX::__p008_resourceAsync; proc ::GX::resourceManagementAsync {args} {return fixture_request}')
 var('CacheStorage::pending',());var('CacheStorage::ui(rescan)',1)
 if not a.baseline:var('CacheStorage::ui(scanWarnings)',())
 c('cacheStoragePanelNextObservation',1,'Permission check refused a private fixture root; scan incomplete')
 before=txt(var('CacheStorage::ui(status)'))
 c('cacheStoragePanelLoaded',0,d(resources=(),summary=d(categories=d(),resources=0,count=0,bytes=0,reclaimable_bytes=0),root=str(out/'resources')))
 after=txt(var('CacheStorage::ui(status)'));summary=txt(var('CacheStorage::ui(summary)'))
 tk.eval('rename ::GX::resourceManagementAsync {}; rename ::GX::__p008_resourceAsync ::GX::resourceManagementAsync')
 return {'warning_before':before,'status_after':after,'summary_after':summary}
record('P007-GUI-022',incomplete)
def embedded_scan_error():
 path=str(out/'absent_observation');c('resourceManagementObserve',path,'fixture')
 inventory=c('resourceManagementInventory',1);var('CacheStorage::ui(scanWarnings)',());c('cacheStoragePanelLoaded',0,inventory)
 return {'status':txt(var('CacheStorage::ui(status)')),'summary':txt(var('CacheStorage::ui(summary)')),'inventory':txt(inventory)}
record('P007-GUI-022-embedded',embedded_scan_error)
def logs():
 c('frameworkMaintenanceSelect','diagnostics');parent=txt(var('MaintenanceUI::ui(frame)'))+'.content';return {'label':label(parent+'.filter.label'),'read_limit':100}
record('P007-GUI-024',logs)
def pending():
 csv=out/'pending.csv';csv.write_text('x,y\n1,2\n3,4\n');row=int(c('genericCsvBatchAdd',str(csv)));c('genericCsvBatchEnsureVariables',row)
 choice=c('datasetInspectionPendingChoice',row);var('variableDatasetChoice',choice);var('csvPreviewDatasetChoice',choice)
 before=txt(c('datasetPreviewCacheSignature'));var('genericCsvBatchVar('+str(row)+',2,enabled)',0);after=txt(c('datasetPreviewCacheSignature'))
 return {'signature_changed':before!=after,'use':txt(var('genericCsvBatchVar('+str(row)+',2,enabled)')),'mapping':txt(c('datasetInspectionMappingRows','pending',row))}
record('P007-GUI-027',pending)
def integer():
 tk.call('ttk::frame','.p008integer');c('standardConfigWidget','.p008integer','plot.dataset','target_points',0);w='.p008integer.w0';managed=bool(int(tk.call('dict','exists',var('UiField::widgets'),w)));target=w+'.entry' if int(tk.call('winfo','exists',w+'.entry')) else w
 tk.call(target,'delete',0,'end');tk.call(target,'insert',0,'7000.5')
 valid=tk.call('catch',('::GX::uiFieldNormalize',d(type='integer'),'7000.5'),'::integer_error')
 committed=c('uiFieldCommit',w) if managed else 'not_managed'
 return {'managed_by_existing_UIField':managed,'public_rejects_fraction':bool(int(valid)),'commit':txt(committed),'error':txt(var('UiField::errors('+w+')')) if managed else '', 'class':txt(tk.call('winfo','class',target))}
record('P007-GUI-029',integer)
def tile_search():
 var('ui(viewerQuery)','analysis.python_script');c('viewerGuiRefresh');pump(.05)
 buttons=[w for w in descendants('.top.nb.viewers.viewport.content') if txt(tk.call('winfo','class',w))=='TButton']
 return {'query':'analysis.python_script','visible_tiles':len(buttons),'titles':[label(w) for w in buttons]}
record('P007-GUI-051',tile_search)
root.destroy();print(json.dumps(results,indent=2))
assert not any('error_info' in v for v in results.values()),results
if not a.baseline:
 assert results['P007-GUI-001']['scrolling']
 assert 'Save' in results['P007-GUI-005']['button']
 assert 'unsaved draft' in results['P007-GUI-006']['label']
 assert 'Read-through' in results['P007-GUI-020']['identity']
 assert 'incomplete' in results['P007-GUI-022']['status_after'].lower()
 assert 'incomplete' in results['P007-GUI-022-embedded']['status'].lower()
 assert results['P007-GUI-027']['signature_changed']
 assert results['P007-GUI-029']['managed_by_existing_UIField'] and results['P007-GUI-029']['commit']=='0'
 assert results['P007-GUI-051']['visible_tiles']>0
