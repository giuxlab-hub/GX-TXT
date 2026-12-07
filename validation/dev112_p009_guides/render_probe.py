"""Inspect native presentation state through the normal private Help host."""
import json, os
from pathlib import Path
import re, subprocess, sys, time, tkinter
check=Path(sys.argv[1]).resolve();out=Path(sys.argv[2]).resolve();out.mkdir()
for k,v in {'XDG_CONFIG_HOME':'config','XDG_CACHE_HOME':'cache','XDG_DATA_HOME':'data','XDG_STATE_HOME':'state','TMPDIR':'tmp','GXTXT_JOB_ROOT':'jobs','GXTXT_RESOURCE_ROOT':'resources','GXTXT_RESOURCE_STORAGE':'resource_storage','GXTXT_INSTALLATION_ROOT':'installation'}.items():os.environ[k]=str(check/v)
t=tkinter.Tk();tk=t.tk;tk.call('set','argv0','__p009_render_probe__');tk.call('source',str(check/'framework/gxtxt_pipeline.tcl'))
def c(n,*a):return tk.call('::GX::'+n,*a)
def pump(s):
 end=time.monotonic()+s
 while time.monotonic()<end:t.update();time.sleep(.01)
c('defaults');c('loadModuleCatalog');c('launchGui');pump(.5)
tk.call('.top.nb','select','.top.nb.help');c('documentationBrowserMainGuideShow','content:validation.guide.one');pump(5)
instances=tk.call('set','::GX::HTMLViewer::instances');(out/'instances.txt').write_text(str(instances))
tree=subprocess.check_output(['xwininfo','-tree','-root'],text=True);(out/'windows.txt').write_text(tree)
ids=re.findall(r'^\s+(0x[0-9a-f]+) "gxtxt_html_runtime": \("gxtxt_html_runtime"',tree,re.M)
for i,wid in enumerate(ids):(out/f'native{i}.txt').write_text(subprocess.check_output(['xwininfo','-all','-id',wid],text=True))
surface=next(iter(tk.call('dict','keys',instances)))
parent=str(tk.call('dict','get',instances,surface,'parent'))
x=int(tk.call('winfo','rootx',parent))+50;y=int(tk.call('winfo','rooty',parent))+60
subprocess.run(['xdotool','mousemove','--sync',str(x),str(y),'click','1'],check=True);pump(.3)
subprocess.run(['xdotool','key','--clearmodifiers','ctrl+a','ctrl+c'],check=True);pump(.5)
try:(out/'copied.txt').write_text(str(tk.call('clipboard','get')))
except tkinter.TclError:(out/'copied.txt').write_text('NO_CLIPBOARD')
subprocess.run(['import','-window','root',str(out/'screen.png')],check=True)
print(json.dumps({'native_windows':ids}));t.destroy()
