import os, sys, json, time, hashlib, pathlib, tkinter as tk, subprocess
framework=pathlib.Path(sys.argv[1]).resolve(); out=pathlib.Path(sys.argv[2]).resolve(); out.mkdir(mode=0o700)
os.umask(0o077)
for key in ('HOME','XDG_CONFIG_HOME','XDG_CACHE_HOME','XDG_DATA_HOME','XDG_RUNTIME_DIR','XDG_STATE_HOME','TMPDIR','GXTXT_INSTALLATION_ROOT','GXTXT_JOB_ROOT','GXTXT_RESOURCE_ROOT','GXTXT_RESOURCE_STORAGE'):
 p=out/key.lower();p.mkdir(mode=0o700);os.environ[key]=str(p)
archives=pathlib.Path('/srv/gxtxt/agents/scratch/DEV112-P012-MAIN/development/namespace_archive01/unit06')
proof={'archive_sha256':{name:hashlib.sha256((archives/name).read_bytes()).hexdigest() for name in ('empty.zip','namespace.zip')}}
assert proof['archive_sha256']=={'empty.zip':'8eda391e0bc8dbf6b3b6832cbc57cd424bd10d9d78621cd804eefe03d1734cbe', 'namespace.zip':'0bf77b88768fb3e5deb77f8e7cc9a1e15e11dee2ac3a2b6092bac4760ffb5a97'}
root=tk.Tk(); c=root.tk.call

def gx(name,*args): return c('::GX::'+name,*args)
def text(x): return str(c('format','%s',x))
def field(x,*keys): return c('dict','get',x,*keys)
def wait(predicate,secs=90):
 end=time.monotonic()+secs
 while time.monotonic()<end:
  root.update();time.sleep(.05)
  if predicate(): return
 raise RuntimeError('timeout: '+str(c('array','get','::GX::NamespaceGui::state')))
def shot(name,window='.gxNamespaceZip'):
 root.update();subprocess.run(['import','-window',text(c('winfo','id',window)),str(out/(name+'.png'))],check=True,timeout=10)
def save(): (out/'RESULT.json').write_text(json.dumps(proof,indent=2)+'\n')
def session_digest(path):
 digest=hashlib.sha256()
 for item in sorted(path.rglob('*')):
  if item.is_file():
   digest.update(str(item.relative_to(path)).encode()+b'\0')
   digest.update(hashlib.sha256(item.read_bytes()).digest())
 return digest.hexdigest()
def select_zip(name): c('proc','::GX::workspaceOpenFile','args',f'return {{{archives/name}}}')
def open_action(label):
 gx('datasetPageActionsMenuRefresh'); m='.top.nb.channels.bar.actionsMenu'; end=int(c(m,'index','end'))
 for i in range(end+1):
  if c(m,'type',i)=='command' and text(c(m,'entrycget',i,'-label'))==label:
   c(m,'invoke',i);return
 raise RuntimeError('missing action '+label)
def done(): return not int(c('info','exists','::GX::NamespaceGui::state(request)'))
def msg_answer(answer='ok'):
 for name in ('.__tk__messagebox','.gxNamespaceZip.__tk__messagebox','.top.__tk__messagebox'):
  if c('winfo','exists',name) and c('winfo','ismapped',name):
   proof.setdefault('dialogs',[]).append(text(c(name+'.msg','cget','-text')))
   c(name+'.'+answer,'invoke');return
 root.after(50,lambda:msg_answer(answer))
try:
 c('set','argv0','__namespace_gui_test__');c('set','argv',());c('source',str(framework/'gxtxt_pipeline.tcl'));gx('main')
 sessions=out/'sessions';sessions.mkdir();gx('configurationSet','storage.session_root',str(sessions));c('set','::GX::cfg(output_root)',str(sessions))
 session=pathlib.Path(text(gx('createNewSession','Namespace_GUI','',0)));proof['session']=str(session)
 c('wm','geometry','.','920x650');root.update();gx('refreshNativeVariablesGui');root.update()
 select_zip('empty.zip');open_action('Import Namespace ZIP…');wait(done)
 assert c('winfo','exists','.gxNamespaceZip.details'),text(c('.gxNamespaceZip.status','cget','-text'))
 proof['empty_review']=text(c('.gxNamespaceZip.details','get','1.0','end-1c'));shot('EMPTY_REVIEW')
 root.after(100,msg_answer);c('.gxNamespaceZip.actions.next','invoke');proof['import_grab']=text(c('grab','current'));assert proof['import_grab']=='.gxNamespaceZip';wait(done);wait(lambda:not c('winfo','exists','.gxNamespaceZip'))
 before=text(c('set','::GX::cfg(dataset_namespace_created)'));proof['created_after_import']=before
 gx('sessionPersistenceCommit');proof['manifest_after_save']=(session/'metadata/manifest.ini').read_text()
 assert 'name=single/empty' in proof['manifest_after_save'], 'ordinary Save lost imported empty Namespace'
 assert 'single/empty' in before
 select_zip('namespace.zip');open_action('Import Namespace ZIP…');wait(done)
 assert c('winfo','exists','.gxNamespaceZip.details'),text(c('.gxNamespaceZip.status','cget','-text'))
 proof['namespace_review']=text(c('.gxNamespaceZip.details','get','1.0','end-1c'));shot('NAMESPACE_REVIEW')
 proof['review']=text(c('set','::GX::NamespaceGui::state(review)'))
 assert 'missing' in proof['namespace_review'] and 'other' in proof['namespace_review']
 root.after(100,msg_answer);c('.gxNamespaceZip.actions.next','invoke');wait(done);wait(lambda:not c('winfo','exists','.gxNamespaceZip'))
 gx('sessionPersistenceCommit');assert 'name=run/first/empty' in (session/'metadata/manifest.ini').read_text()
 select_zip('namespace.zip');open_action('Import Namespace ZIP…');wait(done)
 review=c('set','::GX::NamespaceGui::state(review)'); collisions=field(review,'collisions'); ids=c('dict','keys',collisions)
 proof['collision_ids']=[text(x) for x in root.tk.splitlist(ids)];assert proof['collision_ids']
 c('wm','geometry','.gxNamespaceZip','600x420');root.update();shot('COLLISION_REVIEW')
 for id in proof['collision_ids']: c('set','::GX::NamespaceGui::decisions('+id+')','replace')
 before_manifest=hashlib.sha256((session/'metadata/manifest.ini').read_bytes()).hexdigest();before_session=session_digest(session)
 root.after(100,lambda:msg_answer('no'));c('.gxNamespaceZip.actions.next','invoke');root.update()
 assert c('winfo','exists','.gxNamespaceZip') and done()
 assert before_manifest==hashlib.sha256((session/'metadata/manifest.ini').read_bytes()).hexdigest()
 proof['decline_session_sha256']=[before_session,session_digest(session)];assert proof['decline_session_sha256'][0]==proof['decline_session_sha256'][1]
 proof['declined_replace_unchanged']=True;shot('DECLINED_REPLACEMENT')
 for id in proof['collision_ids']: c('set','::GX::NamespaceGui::decisions('+id+')','keep_both')
 root.after(100,msg_answer);c('.gxNamespaceZip.actions.next','invoke');wait(done);wait(lambda:not c('winfo','exists','.gxNamespaceZip'))
 gx('sessionPersistenceCommit');gx('openSessionPath',str(session));root.update()
 proof['created_after_reopen']=text(c('set','::GX::cfg(dataset_namespace_created)'))
 assert 'single/empty' in proof['created_after_reopen'] and 'run/first/empty' in proof['created_after_reopen']
 c('.top.nb','select','.top.nb.channels');gx('datasetBrowserForceRefresh');root.update();time.sleep(1);root.update()
 tree='.top.nb.channels.browser.tree';node=text(gx('datasetBrowserNode','namespace','single/empty'))
 wait(lambda: bool(c(tree,'exists',node)))
 parent=text(c(tree,'parent',node));c(tree,'item',parent,'-open',1);c(tree,'see',node);root.update()
 box=root.tk.splitlist(c(tree,'bbox',node));assert len(box)==4,box
 x,y,w,h=map(int,box);gx('datasetBrowserContext',x+2,y+h//2,20,20)
 menu='.top.datasetBrowserMenu'; labels=[text(c(menu,'entrycget',i,'-label')) for i in range(int(c(menu,'index','end'))+1) if c(menu,'type',i)=='command']
 assert 'Export Namespace ZIP…' in labels and 'Import Namespace ZIP…' in labels,labels
 proof['browser_context_labels']=labels;shot('BROWSER_CONTEXT',menu);c('unpost',menu) if False else c(menu,'unpost')
 open_action('Export Namespace ZIP…');wait(done); assert c('winfo','exists','.gxNamespaceZip.names')
 names=[text(c('.gxNamespaceZip.names','get',i)) for i in range(int(c('.gxNamespaceZip.names','size')))]
 assert 'single/empty' in names,names
 c('.gxNamespaceZip.names','selection','set',names.index('single/empty'));c('.gxNamespaceZip.actions.next','invoke');wait(done)
 shot('EXPORT_REVIEW');destination=out/'export.zip'
 c('proc','::GX::workspaceSaveFile','args',f'return {{{destination}}}')
 root.after(100,msg_answer);c('.gxNamespaceZip.actions.next','invoke');wait(done);wait(lambda:not c('winfo','exists','.gxNamespaceZip'))
 assert destination.is_file();proof['export_sha256']=hashlib.sha256(destination.read_bytes()).hexdigest()
 proof['verdict']='PASS'
except Exception as e:
 proof['error']=repr(e);raise
finally: save();root.destroy()
