"""One normal public Python consumer of the newly bound operations only."""
from pathlib import Path
import json
import hashlib
import gxtxt
cases=json.loads(Path('__CASES__').read_text())
with Path('__OUTPUT__').open('x',encoding='utf-8') as f:
 def emit(row):
    f.write(json.dumps(row,ensure_ascii=True,allow_nan=False)+'\n');f.flush()
 if cases[0]['api'] in ('VIEWER_GUI_HOST_API_v1','VIEWER_COMPONENT_DEMO_API_v1'):
  gxtxt.gxtxt_api_require(['VIEWER_GUI_HOST_API_v1@1:viewer_gui_host','VIEWER_COMPONENT_DEMO_API_v1@1:CORE'])
 else:
  gxtxt.gxtxt_api_require(['MATHEMATICS_EXPLORER_API_v1@1:viewer.mathematics_explorer',
    'OCR_LAYOUT_API_v1@1:CORE','TABLE_EXTRACTOR_API_v1@1:CORE',
    'REPLICATE_VIEWER_API_v1@1:viewer.replicate_curve_analysis','SCIENTIFIC_RECIPE_API_v1@1:scientific_recipe'])
 emit({'event':'context','value':gxtxt.gxtxt_context()})
 for c in cases:
    emit({'event':'before','id':c['id']})
    try:
        value=gxtxt.gxtxt_api_call(c['api'],c['operation'],c['args'])
    except gxtxt.GXTXTBridgeError as e:
        emit({'event':'after','id':c['id'],'ok':False,'identifier':e.identifier,'message':str(e)})
    else:
        if c.get('result_kind')=='bytes':
            assert str(value.dtype)=='uint8'
            data=value.tobytes(order='F')
            with Path('__OUTPUT__').with_name('py_'+c['id']+'.bin').open('xb') as binary:binary.write(data)
            value={'sha256':hashlib.sha256(data).hexdigest(),'byte_count':len(data)}
        emit({'event':'after','id':c['id'],'ok':True,'value':value,'type':type(value).__name__})
 emit({'event':'complete','cases':len(cases)})
