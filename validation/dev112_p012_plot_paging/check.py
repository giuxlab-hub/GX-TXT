import csv,hashlib,json,os,pathlib,resource,sys,time,tkinter as tk,traceback
framework,out=map(lambda x:pathlib.Path(x).resolve(),sys.argv[1:3]);mode=sys.argv[3];assert mode in ('baseline','candidate')
out.mkdir(mode=0o700);os.umask(0o077)
for key in ('HOME','XDG_CONFIG_HOME','XDG_CACHE_HOME','XDG_DATA_HOME','XDG_RUNTIME_DIR','XDG_STATE_HOME','TMPDIR','GXTXT_INSTALLATION_ROOT','GXTXT_JOB_ROOT','GXTXT_RESOURCE_ROOT','GXTXT_RESOURCE_STORAGE'):
 p=out/key.lower();p.mkdir(mode=0o700);os.environ[key]=str(p)
os.environ.update(PYTHONDONTWRITEBYTECODE='1',PYTHONPYCACHEPREFIX=str(out/'pycache'),OMP_NUM_THREADS='1',OPENBLAS_NUM_THREADS='1')
root=tk.Tk();t=root.tk.call;proof={'mode':mode,'cases':{}}
def gx(name,*args):return t('::GX::'+name,*args)
def api(name,*args):return gx('PlotDatasetAPIv4::'+name,*args)
def td(*items):return t('dict','create',*items)
def text(v):return str(t('format','%s',v))
def vdict(v,k):return t('dict','get',v,k)
def rss():
 data=pathlib.Path('/proc/self/status').read_text();return {k:int(next(x for x in data.splitlines() if x.startswith(k+':')).split()[1]) for k in ('VmRSS','VmHWM')}
try:
 fixture=pathlib.Path('/srv/gxtxt/agents/scratch/DEV112-P012-MAIN/owner_evidence_gui_090_095_20261121/092_curve_viewer_chunk_rows_native3d/dense_3d.csv')
 proof['fixture_sha256']=hashlib.sha256(fixture.read_bytes()).hexdigest()
 with fixture.open(newline='') as f:rows=list(csv.DictReader(f))
 assert len(rows)==1200
 t('set','argv0','__native3d_page_probe__');t('set','argv',());t('source',str(framework/'gxtxt_pipeline.tcl'));gx('main')
 sessions=out/'sessions';sessions.mkdir();gx('configurationSet','storage.session_root',str(sessions));t('set','::GX::cfg(output_root)',str(sessions));session=text(gx('createNewSession','Paging_1200','',0));proof['session']=session
 gx('datasetPublicationV2PublishSeries',session,'math.numeric',td('dataset_id','dense','contract','table.generic','storage','csv','x_values',tuple(r['x'] for r in rows),'y_values',tuple(r['y'] for r in rows),'x_variable',td('variable_id','x','name','x','unit','1'),'y_variable',td('variable_id','y','name','y','unit','1'),'extra_variables',(td('descriptor',td('variable_id','z','name','z','unit','1'),'values',tuple(r['z'] for r in rows)),)))
 plan=gx('datasetPublicationV2Prepare',session,'math.numeric',td('dataset_id','grid','contract','table.generic','storage','hdf5'));writer=gx('datasetPublicationV2OpenWriter',plan)
 gx('datasetPublicationV2DeclareDimension',writer,'x_dim',600);gx('datasetPublicationV2DeclareDimension',writer,'y_dim',2)
 for name,dims,role in (('x',('x_dim',),'coordinate'),('y',('y_dim',),'coordinate'),('z',('y_dim','x_dim'),'data')):
  gx('datasetPublicationV2DeclareVariable',writer,name,td('dtype','float64','dimension_ids',';'.join(dims),'coordinate_role',role,'unit','1'))
 gx('datasetPublicationV2WriteVariable',writer,'x',tuple(range(600)));gx('datasetPublicationV2WriteVariable',writer,'y',(0,1));gx('datasetPublicationV2WriteVariable',writer,'z',tuple(float(i) for i in range(1200)));gx('datasetPublicationV2Finalize',writer)
 gx('modulePublicApiActivate','plot.dataset','PLOT_DATASET_API_v4')
 if mode=='candidate':
  base=td('config',td('chunk_rows',111),'native_presentation',td('plot_config',td('chunk_rows',222)))
  assert int(vdict(api('_3dDisplayConfig',base),'chunk_rows'))==222
  t('set','::GX::moduleCfg(plot.dataset,chunk_rows)',321)
  inherit=td('config',td('chunk_rows',111),'native_presentation',td('plot_config',td('chunk_rows','inherit')))
  captured=api('_3dCapturedSpec',inherit);assert int(t('dict','get',captured,'native_presentation','plot_config','chunk_rows'))==321
  t('set','::GX::moduleCfg(plot.dataset,chunk_rows)',654)
  assert int(vdict(api('_3dDisplayConfig',captured),'chunk_rows'))==321
  for value,expected in ((-1000,100),(0,100),(1,100),(50,100),(99.9,100),(100.49,100),(100.5,101),(65535.9,65536),(65536,65536),(65537,65536),(100000,65536),(1e100,65536)):
   declared=vdict(api('_3dDisplayConfig',td('native_presentation',td('plot_config',td('chunk_rows',value)))),'chunk_rows')
   assert float(declared)==float(value) and int(api('_3dEffectiveChunkRows',declared))==expected,(value,declared,expected)
  for value in ('not-a-number','NaN','Inf','-Inf'):
   try:api('_3dDisplayConfig',td('native_presentation',td('plot_config',td('chunk_rows',value))))
   except tk.TclError:continue
   raise AssertionError('invalid chunk accepted: '+str(value))
  for value in (1,50,65537,100000):
   t('set','::GX::moduleCfg(plot.dataset,chunk_rows)',value)
   spec=td('native_presentation',td('plot_config',td('chunk_rows','inherit')))
   captured=api('_3dCapturedSpec',spec)
   assert int(t('dict','get',captured,'native_presentation','plot_config','chunk_rows'))==value
   t('set','::GX::moduleCfg(plot.dataset,chunk_rows)',321)
   assert int(vdict(api('_3dDisplayConfig',captured),'chunk_rows'))==value
  proof['resolution_and_effective_budget']='PASS'
 t('eval',r'''
set ::pageTrace {}
rename ::GX::tableStreamOpenDataset ::GX::pageProbeOpen
proc ::GX::tableStreamOpenDataset {session id vars size {options {}}} {lappend ::pageTrace [list open $id $size];tailcall ::GX::pageProbeOpen $session $id $vars $size $options}
rename ::GX::tableStreamNext ::GX::pageProbeNext
proc ::GX::tableStreamNext {stream} {set result [::GX::pageProbeNext $stream];lappend ::pageTrace [list next [dict get $result row_count]];return $result}
rename ::GX::PlotDatasetAPIv4::_gridValues ::GX::PlotDatasetAPIv4::_pageProbeGridValues
proc ::GX::PlotDatasetAPIv4::_gridValues {handle id starts counts context target} {lappend ::pageTrace [list grid $id $starts $counts];tailcall ::GX::PlotDatasetAPIv4::_pageProbeGridValues $handle $id $starts $counts $context $target}
''')
 for dataset,kind in (('dense','scatter3'),('grid','surface')):
  for size in ((100,500) if mode=='baseline' else (1,50,100,500,65537,100000)):
   np=td('schema','GXTXT_NATIVE_GRAPH_PRESENTATION_v1','plot_config',td('chunk_rows',size,'reduction_mode','none'))
   spec=td('schema','PLOT_DATASET_PLOTSPEC_v2','graph_type','cartesian_3d','graph_id','plot.dataset.xyz','dataset_id',dataset,'x_variable_id','x','y_variable_id','y','z_variable_id','z','title','Paging measurement','config',td('plot_type',kind),'native_presentation',np)
   t('set','::pageTrace',());before=rss();start=time.monotonic();result=api('_3dGeometry',spec,str(out/f'{dataset}_{size}'));elapsed=time.monotonic()-start;after=rss()
   trace=[[text(x) for x in root.tk.splitlist(v)] for v in root.tk.splitlist(t('set','::pageTrace'))]
   assert int(vdict(result,'source_rows'))==1200
   layer=root.tk.splitlist(vdict(result,'layers'))[0]
   assert int(vdict(layer,'points'))==1200 and text(vdict(layer,'point_identity_kind'))=='source_row'
   vtp=pathlib.Path(text(vdict(layer,'path')));geometry_hash=hashlib.sha256(vtp.read_bytes()).hexdigest()
   expected_hash={'dense':'64fac51aa76ff82001f996d6a1206eb4cf50840e30716e5e80bbe9f1f742e9eb','grid':'5866242e688d409653a1131f6f94e8f6226714b52a34cddf1a797e6a95d47b6a'}[dataset]
   assert geometry_hash==expected_hash,(dataset,size,geometry_hash)
   proof['cases'][f'{dataset}_{size}']={'elapsed_seconds':elapsed,'memory_before_kib':before,'memory_after_kib':after,'trace':trace,'geometry_sha256':geometry_hash,'geometry':text(result)}
   (out/'RESULT.json').write_text(json.dumps(proof,indent=2)+'\n')
   opens=[int(v[2]) for v in trace if v[0]=='open'];grids=[v for v in trace if v[0]=='grid'];expected=4096 if mode=='baseline' else max(100,min(65536,size))
   if dataset=='dense':
    assert opens==[expected],opens
    counts=[int(v[1]) for v in trace if v[0]=='next'];assert sum(counts)==1200 and max(counts)<=expected
   else:
    counts=[int(root.tk.splitlist(v[3])[-1]) for v in grids];assert max(counts)==min(expected,600),counts
 if mode=='candidate':
  # Inject admission and read failures through the actual table-stream boundary.
  failure_spec=td('schema','PLOT_DATASET_PLOTSPEC_v2','graph_type','cartesian_3d','graph_id','plot.dataset.xyz','dataset_id','dense','x_variable_id','x','y_variable_id','y','z_variable_id','z','title','Failure cleanup','config',td('plot_type','scatter3'),'native_presentation',td('schema','GXTXT_NATIVE_GRAPH_PRESENTATION_v1','plot_config',td('chunk_rows',100,'reduction_mode','none')))
  t('eval',r'''
rename ::GX::tableStreamOpenDataset ::GX::pageTracedOpen
rename ::GX::tableStreamNext ::GX::pageTracedNext
rename ::GX::tableStreamClose ::GX::pageTracedClose
set ::failureMode {}
set ::closedStreams 0
proc ::GX::tableStreamOpenDataset {args} {if {$::failureMode eq {open}} {error {injected open failure}};tailcall ::GX::pageTracedOpen {*}$args}
proc ::GX::tableStreamNext {args} {if {$::failureMode eq {read}} {error {injected read failure}};tailcall ::GX::pageTracedNext {*}$args}
proc ::GX::tableStreamClose {args} {incr ::closedStreams;tailcall ::GX::pageTracedClose {*}$args}
''')
  for failure in ('open','read'):
   directory=out/('failure_'+failure);directory.mkdir()
   channels=set(root.tk.splitlist(t('chan','names')));t('set','::failureMode',failure);t('set','::closedStreams',0)
   try:api('_3dGeometry',failure_spec,str(directory));raise AssertionError('failure not propagated')
   except tk.TclError as e:assert 'injected '+failure+' failure' in str(e),str(e)
   assert set(root.tk.splitlist(t('chan','names')))==channels
   assert not list(directory.glob('.xyz_source_*.tsv'))
   assert int(t('set','::closedStreams'))==(failure=='read')
  t('set','::failureMode','');proof['stream_failure_cleanup']='PASS'
  source_before=text(gx('curveSourceDatasetIdentity',session,'dense'))
  for reduction in ('stride','minmax'):
   hashes=[];counts=[]
   for size in (100,500):
    spec=td('schema','PLOT_DATASET_PLOTSPEC_v2','graph_type','cartesian_3d','graph_id','plot.dataset.xyz','dataset_id','dense','x_variable_id','x','y_variable_id','y','z_variable_id','z','title','Reduction parity','config',td('plot_type','scatter3'),'native_presentation',td('schema','GXTXT_NATIVE_GRAPH_PRESENTATION_v1','plot_config',td('chunk_rows',size,'reduction_mode',reduction,'target_points',100)))
    result=api('_3dGeometry',spec,str(out/f'{reduction}_{size}'));layer=root.tk.splitlist(vdict(result,'layers'))[0]
    hashes.append(hashlib.sha256(pathlib.Path(text(vdict(layer,'path'))).read_bytes()).hexdigest());counts.append(int(vdict(layer,'points')))
   assert hashes[0]==hashes[1] and counts[0]==counts[1],(reduction,hashes,counts)
   proof.setdefault('reduction',{})[reduction]={'sha256':hashes[0],'points':counts[0]}
  assert text(gx('curveSourceDatasetIdentity',session,'dense'))==source_before
  # Exercise the original managed Native3D preparation owner and its release.
  t('ttk::frame','.paging_cancel');t('pack','.paging_cancel');root.update()
  cancel_spec=td('schema','PLOT_DATASET_PLOTSPEC_v2','graph_type','cartesian_3d','graph_id','plot.dataset.xyz','dataset_id','dense','x_variable_id','x','y_variable_id','y','z_variable_id','z','title','Cancellation','config',td('plot_type','scatter3'),'native_presentation',td('schema','GXTXT_NATIVE_GRAPH_PRESENTATION_v1','plot_config',td('chunk_rows',100,'reduction_mode','none')))
  host=text(api('previewSpecAcquire','.paging_cancel',cancel_spec,td('controls_visible',0)))
  assert t('info','exists',f'::GX::DatasetViewer::state({host},preparePipe)')
  pipe=t('set',f'::GX::DatasetViewer::state({host},preparePipe)');pids=tuple(int(v) for v in root.tk.splitlist(t('pid',pipe)))
  api('previewSpecRelease','.paging_cancel');root.update()
  assert not t('info','exists',f'::GX::DatasetViewer::state({host},preparePipe)')
  assert text(gx('curveSourceDatasetIdentity',session,'dense'))==source_before
  deadline=time.monotonic()+10
  while time.monotonic()<deadline and any(pathlib.Path('/proc',str(pid)).exists() for pid in pids):root.update();time.sleep(.05)
  assert all(not pathlib.Path('/proc',str(pid)).exists() for pid in pids),pids
  proof['original_preview_cancellation']={'status':'PASS','worker_pids':pids,'source_identity_unchanged':True}

 proof['status']='PASS'
except BaseException:
 proof['status']='FAIL';proof['error']=traceback.format_exc();raise
finally:
 (out/'RESULT.json').write_text(json.dumps(proof,indent=2)+'\n');root.destroy()
