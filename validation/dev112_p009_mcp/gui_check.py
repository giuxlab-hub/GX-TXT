"""Normal mapped GUI and native keyboard check; no product replacements."""
import json
import os
from pathlib import Path
import subprocess
import sys
import time

root,output=map(lambda v:Path(v).resolve(),sys.argv[1:3]);output.mkdir(mode=0o700)
env=dict(os.environ,PYTHONDONTWRITEBYTECODE='1')
for key,name in {'XDG_CONFIG_HOME':'config','XDG_CACHE_HOME':'cache','XDG_DATA_HOME':'data','XDG_STATE_HOME':'state',
    'TMPDIR':'tmp','GXTXT_JOB_ROOT':'jobs','GXTXT_RESOURCE_ROOT':'resources','GXTXT_RESOURCE_STORAGE':'storage'}.items():
    path=output/name;path.mkdir(mode=0o700);env[key]=str(path)
if len(sys.argv)>3:env['GXTXT_MCP_EXECUTABLE']=str(Path(sys.argv[3]).resolve())
display=subprocess.Popen(['Xvfb','-displayfd','1','-screen','0','1200x850x24','-nolisten','tcp'],stdout=subprocess.PIPE,stderr=(output/'Xvfb.log').open('w'),text=True)
env['DISPLAY']=':'+display.stdout.readline().strip()
wm=subprocess.Popen(['xfwm4','--compositor=off','--replace'],env=env,stdout=(output/'WM.log').open('w'),stderr=subprocess.STDOUT)
records=[]
def command(script):
    tmp=output/'COMMAND.tmp';tmp.write_text(script+'\n');tmp.rename(output/'COMMAND.tcl')
    if 'destroy .;exit' in script:
        wait(lambda:gui.poll() is not None,20)
        if (output/'COMMAND.running').exists():(output/'COMMAND.running').unlink()
    else:wait(lambda:not (output/'COMMAND.tcl').exists() and not (output/'COMMAND.running').exists())
def wait(predicate,timeout=65):
    end=time.monotonic()+timeout
    while time.monotonic()<end:
        if predicate():return
        if (output/'BGERROR.txt').exists():raise AssertionError((output/'BGERROR.txt').read_text())
        time.sleep(.1)
    raise AssertionError('Timed out; '+state())
def state():return (output/'STATE.txt').read_text() if (output/'STATE.txt').exists() else ''
def key(*args):subprocess.run(['xdotool','key','--clearmodifiers',*args],env=env,check=True)
def press(widget):
    command('focus -force '+widget);key('space');time.sleep(.3)
def click(widget,row=None):
    coordinate=output/'COORDINATES.txt'
    script='set f [open {'+str(coordinate)+'} w]; '
    if row is None:script+='puts $f [list [expr {[winfo rootx '+widget+']+[winfo width '+widget+']-10}] [expr {[winfo rooty '+widget+']+[winfo height '+widget+']/2}]]'
    else:script+='lassign ['+widget+' bbox '+str(row)+'] bx by bw bh; puts $f [list [expr {[winfo rootx '+widget+']+$bx+20}] [expr {[winfo rooty '+widget+']+$by+$bh/2}]]'
    command(script+'; close $f')
    x,y=coordinate.read_text().split()
    subprocess.run(['xdotool','mousemove','--sync',x,y,'click','1'],env=env,check=True)
    time.sleep(.2)
def screenshot(name):subprocess.run(['import','-display',env['DISPLAY'],'-window','root',str(output/(name+'.png'))],check=True,env=env)
try:
    with (output/'GUI.log').open('w') as log:
        gui=subprocess.Popen(['wish',str(root/'validation/dev112_p009_mcp/gui.tcl'),str(root),str(output)],env=env,stdout=log,stderr=log)
        wait(lambda:(output/'STATE.txt').exists(),90)
        p='.top.nb.configuration.sections.mcp.viewport.body'
        if len(sys.argv)==3:
            assert 'Not installed' in state();screenshot('absent')
            records.append('Normal GUI MCP tab usable with optional component absent')
        else:
            press(p+'.actions.init');wait(lambda:'Ready' in state() and 'busy 0' in state())
            press(p+'.actions.check');wait(lambda:'patch 009' in state() and 'busy 0' in state())
            records.append('Initialize remains OFF; real installed declarations and exact patch shown')
            screenshot('ready')
            click(p+'.transport');click(p+'.transport.popdown.f.l',1);key('Tab')
            command('focus -force '+p+'.port');key('Home','shift+End');subprocess.run(['xdotool','type','--clearmodifiers','18765'],env=env,check=True)
            press(p+'.save');wait(lambda:'Ready' in state() and 'busy 0' in state())
            records.append('Native keyboard transport/port edits persisted through one protected owner')
            command('focus -force '+p+'.actions.refresh');key('Tab')
            time.sleep(.2);assert 'focus {}' not in state()
            command('wm geometry . 940x660; .top.nb.configuration.sections.mcp.viewport yview moveto 0.35')
            time.sleep(.3);screenshot('compact')
            records.append('Compact scrolling layout and native keyboard traversal')
            home=Path(env['XDG_CONFIG_HOME'])/'gxtxt-mcp'
            config=json.loads((home/'configuration.json').read_text())
            assert not config['enabled'] and config['port']==18765 and config['transport']=='streamable-http'
            command('destroy .;exit')
            gui.wait(timeout=15)
            (output/'STATE.txt').unlink()
            gui=subprocess.Popen(['wish',str(root/'validation/dev112_p009_mcp/gui.tcl'),str(root),str(output)],env=env,stdout=log,stderr=log)
            time.sleep(.5)
            wait(lambda:'Ready' in state() and 'busy 0' in state(),90)
            assert json.loads((home/'configuration.json').read_text())==config
            screenshot('reopened');records.append('Normal GUI exit/reopen preserves MCP configuration')
        command('destroy .;exit');gui.wait(timeout=15)
        assert not (output/'BGERROR.txt').exists()
        (output/'RESULT.json').write_text(json.dumps({'status':'PASS','records':records,'state':state()},indent=2)+'\n')
        print(json.dumps({'status':'PASS','records':records}))
finally:
    if 'gui' in locals() and gui.poll() is None:gui.terminate();gui.wait(timeout=15)
    if wm.poll() is None:wm.terminate();wm.wait(timeout=10)
    display.terminate();display.wait(timeout=10)
