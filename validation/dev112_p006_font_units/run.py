"""Pure original-source font-control math checks; no application or GUI."""
from pathlib import Path
import datetime,hashlib,json,re,sys,tkinter
assert len(sys.argv)==3
root=Path(sys.argv[1]);out=Path(sys.argv[2]);assert root.is_absolute()and out.is_absolute()and not out.exists()
base=root/'plugins/modules/viewer.scientific_image_inspector/runtime'
sources={'_viewerGuiSiiTextFontDraft':'native2d_canvas_sii_v1.tcl','figureValidInt':'article.tcl','annotationFontDpi':'annotation_tools.tcl'}
t=tkinter.Tcl();t.eval('namespace eval ::GX::SII::CanvasApplication {}');hashes={}
for name,filename in sources.items():
 p=base/filename;s=p.read_text();namespace='::GX::SII::CanvasApplication::' if name.startswith('_viewer')else'::GX::SII::'
 match=re.search(r'(?ms)^proc '+re.escape(namespace+name)+r' .*?^}\n',s);assert match,name
 definition=match.group();assert int(t.call('info','complete',definition))==1;t.eval(definition)
 hashes[filename]=hashlib.sha256(p.read_bytes()).hexdigest()
t.eval('set ::GX::cfg(analysis_png_dpi) 200')
call=lambda *args:t.call(*args)
def d(**values):return call('dict','create',*[x for pair in values.items()for x in pair])
def change(row,**values):
 for key,value in values.items():row=call('dict','replace',row,key,value)
 return row
function='::GX::SII::CanvasApplication::_viewerGuiSiiTextFontDraft';cases=[]
def check(name,before,after,expected=None,rejected=False):
 try:result=call(function,before,after)
 except tkinter.TclError as error:
  assert rejected,(name,str(error));cases.append(dict(case=name,rejected=True,error=str(error)));return None
 assert not rejected,name
 if expected is None:assert str(result)==str(after),name
 else:
  for key,value in expected.items():assert float(call('dict','get',result,key))==float(value),(name,key,result)
  unit=call('dict','get',result,'font_unit');value=call('dict','get',result,'font_value');dpi=call('dict','get',result,'font_dpi')
  scale=f'({dpi}/72.0)'if unit=='pt'else'1.0'
  implied=call('expr',f'round(double({value})*{scale})')
  assert int(call('dict','get',result,'size'))==int(implied),(name,'stored value and pixel size differ',result)
 cases.append(dict(case=name,rejected=False,result=str(result)));return result
px=d(size=46,font_unit='px',font_value=46,font_dpi='')
check('unchanged legacy draft is not rewritten',px,px)
pt=check('px to pt preserves 46 image pixels at current 200 DPI',px,change(px,font_unit='pt'),dict(size=46,font_value=16.56,font_dpi=200))
check('pt to px returns exact 46 pixels',pt,change(pt,font_unit='px'),dict(size=46,font_value=46,font_dpi=200))
check('36 points become 100 image pixels at 200 DPI',pt,change(pt,font_value=36),dict(size=100,font_value=36,font_dpi=200))
check('editing pixel size updates displayed points',pt,change(pt,size=100),dict(size=100,font_value=36,font_dpi=200))
check('point DPI change retains physical value and changes pixel size',pt,change(pt,font_dpi=300),dict(size=69,font_value=16.56,font_dpi=300))
check('pixel DPI change does not change image pixels',px,change(px,font_dpi=300),dict(size=46,font_value=46,font_dpi=300))
explicit=change(pt,font_dpi=100,font_value=33.12)
check('clearing declared DPI selects current output resolution',explicit,change(explicit,font_dpi=''),dict(size=92,font_value=33.12,font_dpi=200))
check('pixel numeric edit updates retained image size',px,change(px,font_value=100),dict(size=100,font_value=100,font_dpi=200))
near_half=d(size=8,font_unit='pt',font_value='1.01',font_dpi=600)
precision=check('N37-D01 accepted full precision stays below the half-pixel boundary',near_half,change(near_half,font_value='1.01999999999'),dict(size=8,font_value='1.01999999999',font_dpi=600))
assert str(call('dict','get',precision,'font_value'))=='1.01999999999'
legacy_px=d(size=46,font_unit='px',font_value=24,font_dpi=72)
check('N37-D02 unchanged legacy declaration remains byte exact',legacy_px,legacy_px)
check('N37-D02 DPI-only px edit preserves actual46 pixels and normalizes display',legacy_px,change(legacy_px,font_dpi=144),dict(size=46,font_value=46,font_dpi=144))
check('derived point values round-trip at600 DPI',px,change(change(px,font_dpi=600),font_unit='pt'),rejected=True)
px600=change(px,font_dpi=600)
pt600=check('derived point value preserves46 pixels at600 DPI',px600,change(px600,font_unit='pt'),dict(size=46,font_value=5.52,font_dpi=600))
check('derived600 DPI point value returns to exact46 pixels',pt600,change(pt600,font_unit='px'),dict(size=46,font_value=46,font_dpi=600))
for name,after in [('invalid DPI',change(pt,font_dpi=0)),('unbounded points',change(pt,font_value='Inf')),('non numeric points',change(pt,font_value='no')),('below pixel range',change(pt,font_value=1)),('mixed unit and size edit',change(px,font_unit='pt',size=90))]:check(name,pt if name!='mixed unit and size edit'else px,after,rejected=True)
out.mkdir(mode=0o700)
receipt=dict(utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),candidate=str(root),source_hashes=hashes,cases=cases,scope='Exact three source procedure definitions in a Tcl interpreter, controlled scalar data only; no Tk, application, Session, Canvas, native owner, compiled ACK, READY, Job, publication or runtime qualification.',product_runtime_executions=0,font_pixel_parity_accepted=False)
(out/'RECEIPT.json').write_text(json.dumps(receipt,indent=2)+'\n')
print(json.dumps(dict(receipt=str(out/'RECEIPT.json'),cases=len(cases),product_runtime_executions=0)))
