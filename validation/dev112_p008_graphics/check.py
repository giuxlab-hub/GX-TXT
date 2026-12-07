"""P008 isolated actual-Tk graphics author checks; not independent acceptance."""
import argparse,ctypes,ctypes.util,hashlib,json,os,pathlib,subprocess,time,tkinter,traceback
p=argparse.ArgumentParser();p.add_argument('framework');p.add_argument('output');p.add_argument('--baseline',action='store_true');a=p.parse_args()
root=pathlib.Path(a.framework).resolve();out=pathlib.Path(a.output).resolve();out.mkdir(mode=0o700)
for k,v in {'XDG_CONFIG_HOME':'config','XDG_CACHE_HOME':'cache','XDG_DATA_HOME':'data','XDG_STATE_HOME':'state','TMPDIR':'tmp','GXTXT_JOB_ROOT':'jobs','GXTXT_RESOURCE_ROOT':'resources','GXTXT_RESOURCE_STORAGE':'resource_storage'}.items():
 d=out/v;d.mkdir(mode=0o700);os.environ[k]=str(d)
t=tkinter.Tk();t.tk.call('set','argv0','__p008_graphics_check__');t.tk.call('source',str(root/'gxtxt_pipeline.tcl'))
def call(n,*args):return t.tk.call('::GX::'+n,*args)
def txt(v):return str(t.tk.call('format','%s',v))
def get(n):return txt(t.tk.call('set',n))
def pump(s=.1):
 end=time.monotonic()+s
 while time.monotonic()<end:t.update();time.sleep(.005)
def children(w):
 for c in t.tk.splitlist(t.tk.call('winfo','children',w)):
  yield c;yield from children(c)
def field(w,suffix):
 for c in children(w):
  try:v=txt(t.tk.call(c,'cget','-textvariable'))
  except tkinter.TclError:continue
  if v.endswith(suffix):return c
 raise AssertionError('Missing field '+suffix)
def click(w):
 t.tk.call('raise','.'+w.split('.')[1]);pump()
 x=int(t.tk.call('winfo','rootx',w))+int(t.tk.call('winfo','width',w))//2;y=int(t.tk.call('winfo','rooty',w))+int(t.tk.call('winfo','height',w))//2
 subprocess.run(['xdotool','mousemove',str(x),str(y),'click','1'],check=True);pump()
def entry(w,value):
 t.tk.call('focus','-force',w);pump()
 click(w);subprocess.run(['xdotool','key','Home','shift+End','type','--clearmodifiers',str(value)],check=True);pump()
def snap(name):
 pump();subprocess.run(['import','-window','root',str(out/(name+'.png'))],check=True)
def setv(n,v):t.tk.call('set',n,v)
def array(n):
 raw=t.tk.splitlist(t.tk.call('array','get',n));return {txt(raw[i]):txt(raw[i+1]) for i in range(0,len(raw),2)}
def bound(w,v):setv(txt(t.tk.call(w,'cget','-textvariable')),v)
def combo(w,v):bound(w,v);t.tk.call('event','generate',w,'<<ComboboxSelected>>');pump()
def exists(w):return bool(int(t.tk.call('winfo','exists',w)))
def wm_close(w):
 # Deliver the same X11 client message as a window manager Close button.
 class Data(ctypes.Union):_fields_=[('b',ctypes.c_char*20),('s',ctypes.c_short*10),('l',ctypes.c_long*5)]
 class Client(ctypes.Structure):_fields_=[('type',ctypes.c_int),('serial',ctypes.c_ulong),('send_event',ctypes.c_int),('display',ctypes.c_void_p),('window',ctypes.c_ulong),('message_type',ctypes.c_ulong),('format',ctypes.c_int),('data',Data)]
 class Event(ctypes.Union):_fields_=[('client',Client),('pad',ctypes.c_long*24)]
 x=ctypes.CDLL(ctypes.util.find_library('X11'));x.XOpenDisplay.restype=ctypes.c_void_p;x.XOpenDisplay.argtypes=[ctypes.c_char_p];d=x.XOpenDisplay(None);assert d
 x.XInternAtom.restype=ctypes.c_ulong;x.XInternAtom.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_int];x.XSendEvent.argtypes=[ctypes.c_void_p,ctypes.c_ulong,ctypes.c_int,ctypes.c_long,ctypes.POINTER(Event)];x.XFlush.argtypes=[ctypes.c_void_p];x.XCloseDisplay.argtypes=[ctypes.c_void_p]
 wid=int(t.tk.call('wm','frame',w),16);e=Event();e.client.type=33;e.client.send_event=1;e.client.display=d;e.client.window=wid;e.client.message_type=x.XInternAtom(d,b'WM_PROTOCOLS',0);e.client.format=32;e.client.data.l[0]=x.XInternAtom(d,b'WM_DELETE_WINDOW',0)
 assert x.XSendEvent(d,wid,0,0,ctypes.byref(e));x.XFlush(d);pump();x.XCloseDisplay(d);assert not exists(w)
def close(w,method):
 if method=='escape':
  t.tk.call('focus','-force',w);pump();subprocess.run(['xdotool','key','Escape'],check=True);pump()
 elif method=='destroy':t.tk.call('destroy',w);pump()
 elif method=='wm':wm_close(w)
 elif method=='reopen':
  call('moduleGraphicsDialog','plot.dataset') if w=='.modulegfx' else call('globalGraphicsDialog');pump()
 else:raise ValueError(method)
errors=[];modals=[];rows={'source_sha256':{n:hashlib.sha256((root/n).read_bytes()).hexdigest() for n in ['app/graph_dialogs.tcl','app/plot_runtime.tcl','core/tcl/module_api_v1.tcl','core/tcl/scientific_plot_framework_api_v1.tcl']},'home':os.environ['HOME']}
t.tk.createcommand('bgerror',lambda msg:errors.append(txt(msg)))
fields={'storage.cache_dir':str(out/'product_cache'),'storage.temp_dir':str(out/'product_tmp'),'storage.session_root':str(out/'sessions'),'scripts.user_root':str(out/'scripts'),'diagnostics.stderr_log_directory':str(out/'diagnostics')}
for key,value in fields.items():
 pathlib.Path(value).mkdir(mode=0o700);call('configurationRegister',key,('group','P008 test','label',key,'type','path','default',value,'scope','user'));call('configurationSet',key,value)
call('configurationSave',tuple(fields),0);call('defaults');call('configurationSave',tuple(fields),1);call('loadModuleCatalog')
session=txt(call('createNewSession','P008_graphics','',0));call('launchGui');pump(.7)
t.tk.eval('rename tk_messageBox __original_messageBox');t.tk.createcommand('tk_messageBox',lambda *args:modals.append([txt(x) for x in args]) or 'ok')
try:
 id='plot.dataset';call('moduleGraphicsEnsure',id)
 before=get('::GX::moduleGraphicsOverride('+id+',enabled)');call('moduleGraphicsDialog',id);pump()
 en=next(c for c in children('.modulegfx') if txt(t.tk.call('winfo','class',c))=='TCheckbutton');click(en);snap('030_draft')
 rows['030']={'before':before,'during':get('::GX::moduleGraphicsOverride('+id+',enabled)')}
 # The P007 footer is outside the display; invoke its existing Cancel action after recording geometry.
 rows['030']['footer_y']=int(t.tk.call('winfo','rooty','.modulegfx.b.cancel'))
 if a.baseline:t.tk.call('.modulegfx.b.cancel','invoke')
 else:click('.modulegfx.b.cancel')
 pump();rows['030']['after']=get('::GX::moduleGraphicsOverride('+id+',enabled)');call('moduleGraphicsDialog',id);pump();rows['030']['reopen']=get('::GX::moduleGraphicsOverride('+id+',enabled)');t.tk.call('destroy','.modulegfx')
 before=get('::GX::cfg(plot_width_px)');call('globalGraphicsDialog');pump();entry(field('.globalgfx','plot_width_px)'),1608);snap('034_draft');rows['034']={'before':before,'during':get('::GX::cfg(plot_width_px)')};click('.globalgfx.buttons.cancel');rows['034']['after']=get('::GX::cfg(plot_width_px)')
 if not a.baseline:
  assert rows['030']['during']==rows['030']['after']==rows['030']['before'];assert rows['034']['during']==rows['034']['after']==before
  checks=[]
  for method in ['escape','wm','destroy','reopen']:
   committed=array('::GX::moduleGraphicsOverride');call('moduleGraphicsDialog',id);pump();click('.modulegfx.viewport.canvas.body.en');entry(field('.modulegfx',',width_px)'),1789);close('.modulegfx',method)
   assert array('::GX::moduleGraphicsOverride')==committed
   if exists('.modulegfx'):t.tk.call('destroy','.modulegfx')
   call('moduleGraphicsDialog',id);pump();assert get('::GX::moduleGraphicsDraft('+id+',width_px)')==committed[id+',width_px'];t.tk.call('destroy','.modulegfx')
   committed=array('::GX::cfg');call('globalGraphicsDialog');pump();entry(field('.globalgfx','plot_width_px)'),1789);close('.globalgfx',method);assert array('::GX::cfg')==committed
   if exists('.globalgfx'):t.tk.call('destroy','.globalgfx')
   call('globalGraphicsDialog');pump();assert get('::GX::globalGraphicsDraft(plot_width_px)')==committed['plot_width_px'];t.tk.call('destroy','.globalgfx');checks.append(method)
  rows['discard_paths']=checks
  call('moduleGraphicsDialog',id);pump();committed=array('::GX::moduleGraphicsOverride');click('.modulegfx.viewport.canvas.body.en');bound(field('.modulegfx',',aspect_mode)'),'inherit')
  for key,bad,good in [('width_px','0','1800'),('aspect_mode','manual','inherit'),('view_azimuth','bad',''),('color_min','2','')]:
   bound(field('.modulegfx',','+key+')'),bad)
   if key=='color_min':bound(field('.modulegfx',',color_max)'),'1')
   count=len(modals);click('.modulegfx.b.save');assert exists('.modulegfx') and len(modals)==count+1;assert any(key in part or (key=='aspect_mode' and 'Manual 3D aspect' in part) for part in modals[-1]);assert array('::GX::moduleGraphicsOverride')==committed
   bound(field('.modulegfx',','+key+')'),good)
  bound(field('.modulegfx',',color_max)'),'');click('.modulegfx.b.save');assert not exists('.modulegfx');assert get('::GX::moduleGraphicsOverride('+id+',enabled)')=='1';assert get('::GX::moduleGraphicsOverride('+id+',width_px)')=='1800'
  call('moduleGraphicsDialog',id);pump();assert get('::GX::moduleGraphicsDraft('+id+',width_px)')=='1800';t.tk.call('wm','geometry','.modulegfx','600x450');pump();last=field('.modulegfx',',color_max)');t.tk.call('focus','-force',last);pump();snap('030_compact_last_field')
  footer_y=int(t.tk.call('winfo','rooty','.modulegfx.b.save'));assert footer_y+int(t.tk.call('winfo','height','.modulegfx.b.save'))<=int(t.tk.call('winfo','rooty','.modulegfx'))+int(t.tk.call('winfo','height','.modulegfx'));click('.modulegfx.b.cancel');rows['module_save']={'valid_width':'1800','invalid_rejections':4,'compact_footer_y':footer_y}
  call('globalGraphicsDialog');pump();committed=array('::GX::cfg')
  for key,bad in [('plot_width_px','0'),('analysis_png_dpi','1'),('plot_grid_color','invalid'),('plot_3d_aspect_mode','manual'),('plot_3d_azimuth','bad'),('plot_color_min','2')]:
   w=field('.globalgfx',key+')');good=get(txt(t.tk.call(w,'cget','-textvariable')));bound(w,bad)
   if key=='plot_color_min':bound(field('.globalgfx','plot_color_max)'),'1')
   count=len(modals);click('.globalgfx.buttons.apply');assert exists('.globalgfx') and len(modals)==count+1;assert array('::GX::cfg')==committed;bound(w,good)
  bound(field('.globalgfx','plot_color_max)'),'');entry(field('.globalgfx','plot_width_px)'),1700);click('.globalgfx.buttons.apply');assert not exists('.globalgfx');assert get('::GX::cfg(plot_width_px)')=='1700';rows['global_apply']={'valid_width':'1700','invalid_rejections':6}
  # Exercise original font/grid helpers through real controls and draft bindings.
  setv('::GX::cfg(plot_font_unit)','px');setv('::GX::cfg(plot_font_size)',20);setv('::GX::cfg(plot_legend_font_size)',30);setv('::GX::cfg(plot_legend_font_unit)','inherit');setv('::GX::cfg(analysis_png_dpi)',200)
  graphs=t.tk.splitlist(call('moduleGraphIds',id));assert graphs;g=graphs[0];setv('::GX::moduleGraphicsOverride('+id+',legend_font_unit)','pt')
  for graph,unit in [('draft_inherited','inherit'),('draft_explicit','pt'),(g,'inherit')]:setv('::GX::legendOverride('+graph+',font_size)',40);setv('::GX::legendOverride('+graph+',font_unit)',unit)
  committed=array('::GX::cfg');legends=array('::GX::legendOverride');call('globalGraphicsDialog');pump();combo(field('.globalgfx','plot_font_unit)'),'pt');assert get('::GX::globalGraphicsDraft(plot_font_size)')=='7.2';assert array('::GX::cfg')==committed and array('::GX::legendOverride')==legends
  close('.globalgfx','escape');assert array('::GX::cfg')==committed and array('::GX::legendOverride')==legends
  call('globalGraphicsDialog');pump();combo(field('.globalgfx','plot_font_unit)'),'pt');setv('::GX::legendOverride(draft_inherited,font_size)',50);click('.globalgfx.viewport.canvas.body.grid.enabled');assert get('::GX::globalGraphicsDraft(plot_grid_mode)')=='none';assert get('::GX::cfg(plot_grid_mode)')==committed['plot_grid_mode']
  combo(field('.globalgfx','plot_grid_mode)'),'vertical');assert get('::GX::globalGraphicsDraft(plot_grid)')=='1';combo(field('.globalgfx','plot_legend_font_unit)'),'px');assert float(get('::GX::globalGraphicsDraft(plot_legend_font_size)'))==30
  # A bounded chooser stub verifies the existing picker callback targets draft state.
  t.tk.eval('rename tk_chooseColor __original_chooseColor; proc tk_chooseColor {args} {return #123abc}')
  click('.globalgfx.viewport.canvas.body.grid.pick');assert get('::GX::globalGraphicsDraft(plot_grid_color)')=='#123ABC';assert array('::GX::cfg')==committed
  click('.globalgfx.buttons.apply');assert get('::GX::cfg(plot_font_unit)')=='pt';assert get('::GX::cfg(plot_font_size)')=='7.2';assert get('::GX::cfg(plot_grid_mode)')=='vertical';assert get('::GX::cfg(plot_grid_color)')=='#123ABC';assert get('::GX::legendOverride(draft_inherited,font_size)')=='18';assert get('::GX::legendOverride(draft_explicit,font_size)')=='40';assert get('::GX::legendOverride('+g+',font_size)')=='40'
  rows['conversion']={'global_font':'7.2','concurrent_inherited_legend':'18','explicit_legend':'40','module_explicit_parent_legend':'40','grid':'vertical','color':'#123ABC','color_picker':'stubbed return; real callback'}
  call('globalGraphicsDialog');pump();t.tk.call('wm','geometry','.globalgfx','600x450');pump();t.tk.call('.globalgfx.viewport.canvas','yview','moveto',1);pump();last=field('.globalgfx','plot_3d_aspect_ratio)');t.tk.call('focus','-force',last);pump();snap('034_compact_last_field');click('.globalgfx.buttons.cancel')
  # Original public callbacks still operate on the authoritative settings.
  setv('::GX::cfg(plot_font_unit)','px');call('plotFontUnitChanged');assert get('::GX::cfg(plot_font_size)')=='20';call('validatePlotSettings')
  rows['public_callbacks']='original zero-argument font conversion and validation passed'
  signatures={'plotFontUnitChanged':(), 'legendFontUnitChanged':(), 'globalGridEnabledChanged':(), 'globalGridModeChanged':(), 'globalGraphicsDialog':(), 'globalGraphicsApply':('rerender',), 'moduleGraphicsDialog':('id',), 'moduleGraphicsSave':('w','id'), 'validatePlotSettings':()}
  rows['public_signatures']={name:list(t.tk.splitlist(t.tk.call('info','args','::GX::'+name))) for name in signatures}
  assert all(tuple(rows['public_signatures'][name])==args for name,args in signatures.items())

  rows['draft_cleanup']={name:int(t.tk.call('array','size','::GX::'+name)) for name in ['globalGraphicsDraft','globalGraphicsDraftState','globalGraphicsDraftLegends','moduleGraphicsDraft']};assert not any(rows['draft_cleanup'].values())

except Exception:rows['failure']=traceback.format_exc();rows['error_info']=get('errorInfo')
rows.update(background_errors=errors,modals=modals,session=session,baseline=a.baseline)
(out/'RESULT.json').write_text(json.dumps(rows,indent=2)+'\n')
os._exit(1 if 'failure' in rows or errors else 0)
