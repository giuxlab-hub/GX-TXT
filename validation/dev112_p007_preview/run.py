"""Run isolated actual-Tk Preview regression and performance checks."""
import argparse, json, os, shutil, subprocess
from pathlib import Path
parser=argparse.ArgumentParser()
parser.add_argument('framework',type=Path)
parser.add_argument('output',type=Path)
parser.add_argument('--fixture',type=Path)
args=parser.parse_args()
root=args.framework.resolve();out=args.output.resolve()
out.mkdir(exist_ok=False)
task=Path(__file__).resolve().parent
if args.fixture:
    fixture=out/'fixture'
    shutil.copytree(args.fixture.resolve(),fixture)
    import tkinter
    tcl=tkinter.Tcl()
    tcl.setvar('fixture_data',(fixture/'fixture.tcldict').read_text())
    tcl.call('dict','set','fixture_data','session',str(fixture/'Sessions/SYNTHETIC_P007_PREVIEW'))
    (fixture/'fixture.tcldict').write_text(tcl.eval('set fixture_data')+'\n')
else:
    fixture=out/'fixture'
    subprocess.run(['tclsh',str(task/'fixture.tcl'),str(root),str(fixture)],check=True,timeout=180,capture_output=True,text=True)
command=['xvfb-run','-a','-s','-screen 0 1600x1100x24','wish',str(task/'gui.tcl'),str(root),str(fixture),str(out/'gui')]
(out/'command.json').write_text(json.dumps(command,indent=2)+'\n')
with (out/'gui.log').open('w') as log:
    result=subprocess.run(command,stdout=log,stderr=subprocess.STDOUT,timeout=600,env={**os.environ,'PYTHONDONTWRITEBYTECODE':'1'})
(out/'process.json').write_text(json.dumps(dict(returncode=result.returncode))+'\n')
raise SystemExit(result.returncode)
