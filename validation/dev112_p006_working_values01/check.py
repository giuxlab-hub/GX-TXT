"""Focused original-owner equivalence; reuses normal Registry/runner admission."""
from pathlib import Path
import base64
import argparse
import hashlib
import json
import os
import sys
import time
import tkinter

ROOT = Path(__file__).resolve().parents[2]
cli=argparse.ArgumentParser();cli.add_argument('output');cli.add_argument('--language',choices=['Python','Octave','both'],default='both');cli.add_argument('--cases',default='');cli.add_argument('--domain',choices=['values','design'],default='values');selection=cli.parse_args()
OUT = Path(selection.output).resolve()
OUT.mkdir(mode=0o700)
started = time.monotonic()
for key, relative in {
    'XDG_CONFIG_HOME':'config', 'XDG_CACHE_HOME':'cache', 'XDG_DATA_HOME':'data',
    'XDG_STATE_HOME':'state', 'TMPDIR':'tmp', 'GXTXT_JOB_ROOT':'jobs',
    'GXTXT_RESOURCE_ROOT':'resources', 'GXTXT_RESOURCE_STORAGE':'resource_storage',
}.items():
    path = OUT / relative; path.mkdir(mode=0o700); os.environ[key] = str(path)
os.environ['PYTHONDONTWRITEBYTECODE'] = '1'
t = tkinter.Tcl()
t.call('set', 'argv0', '__p006_value_author_check__')
t.call('source', str(ROOT / 'gxtxt_pipeline.tcl'))

def text(raw):
    return str(t.call('format', '%s', raw))

def save(name, value):
    with (OUT / name).open('x', encoding='utf-8') as f:
        json.dump(value, f, ensure_ascii=True, allow_nan=False, indent=2); f.write('\n')

def rawhex(value):
    return text(t.call('binary', 'encode', 'hex', t.call('encoding', 'convertto', 'unicode', value)))

def carrier(raw):
    marker = rawhex('A')
    return {'format':'gxtxt.inert_tcl_value.v2', 'representation':'tcl_unicode_hex_le' if marker == '4100' else 'tcl_unicode_hex_be',
            'shape':'unresolved', 'lexeme':rawhex(raw)}

def arg(value):
    if isinstance(value, dict):
        if set(value)=={'format','representation','shape','lexeme'} and value.get('format') == 'gxtxt.inert_tcl_value.v2':
            data = bytes.fromhex(value['lexeme'])
            marker = rawhex('A')
            if (value['representation'].endswith('_le')) != (marker == '4100'):
                data = b''.join(data[i:i+2][::-1] for i in range(0, len(data), 2))
            return t.call('encoding', 'convertfrom', 'unicode', data)
        pairs=[]
        for k,v in value.items(): pairs.extend((k,arg(v)))
        return t.call('dict', 'create', *pairs)
    if isinstance(value, list): return t.call('list', *(arg(x) for x in value))
    return value

# Public configuration preseed before defaults, as in the accepted normal
# admission check; no shared preference contents or fake Host configuration.
fields = {'storage.cache_dir':str(OUT/'product_cache'), 'storage.temp_dir':str(OUT/'product_tmp'),
          'storage.session_root':str(OUT/'sessions'), 'scripts.user_root':str(OUT/'scripts'),
          'diagnostics.stderr_log_directory':str(OUT/'diagnostics')}
for key, value in fields.items():
    Path(value).mkdir(mode=0o700)
    descriptor = ['group','P006 author check','label',key,'type','path','default',value,'scope','user']
    t.call('::GX::configurationRegister', key, tuple(descriptor))
    t.call('::GX::configurationSet', key, value)
t.call('::GX::configurationSave', tuple(fields), 0)
paths = {key:text(t.call('::GX::'+key)) for key in ('configurationPath','workspaceProfilesPath')}
assert all(Path(v).is_relative_to(OUT/'config') for v in paths.values())
t.call('::GX::defaults')
assert {k:text(t.call('::GX::configurationGet', k)) for k in fields} == fields
t.call('::GX::configurationSave', tuple(fields), 1)
t.call('::GX::stderrDiagnostics', 'configure', ('log_directory', fields['diagnostics.stderr_log_directory']))
t.call('::GX::loadModuleCatalog')
session = text(t.call('::GX::createNewSession', 'P006_value_bindings01', '', 0))
assert Path(session).is_relative_to(OUT/'sessions')
save('NORMAL_CONTEXT.json', {'session':session,'configuration':paths,'public_preseed':fields})
if selection.domain=='values':
    for module, api in [('viewer.mathematics_explorer','MATHEMATICS_EXPLORER_API_v1'),
                        ('viewer.replicate_curve_analysis','REPLICATE_VIEWER_API_v1')]:
        t.call('::GX::modulePublicApiActivate', module, api)
    t.call('::GX::sessionWorkspaceProviderDiscover', 'viewer.replicate_curve_analysis')
    word = {'text':'café\0💡','x_norm':'0.1','y_norm':'0.2','width_norm':'0.1','height_norm':'0.1',
            'cx_norm':'0.15','cy_norm':'0.25','block':'1','paragraph':'1','line':'1','confidence':'95',
            'future':{'command':'[exec never]','resource':'/not/a/file','empty':[]}}
    layout = {'words':[word], 'source_path':'/must/not/be/read','page':'1','future':{'empty':'','001':'NaN'}}
    ocr='OCR_LAYOUT_API_v1'; table='TABLE_EXTRACTOR_API_v1'; math='MATHEMATICS_EXPLORER_API_v1'
    rep='REPLICATE_VIEWER_API_v1'; recipe='SCIENTIFIC_RECIPE_API_v1'
    record={'workbench_id':'viewer.replicate_curve_analysis','base':{'old':'value'},'steps':[],
            'cursor':'7','future':{'literal':'[destroy .]','empty':[]}}
    current={'open':'unknown metadata','text':'\0λ','empty':[]}
    context={'owner':'viewer.replicate_curve_analysis','document_id':'logical-only','retention':'complete'}
    legacy=dict(record,format='gxtxt.scientific_recipe.v1')
    encoded=text(t.call('::GX::scientificRecipeEncode',arg(legacy)))
    cases=[
     ('text_default',ocr,'toText',[layout]),
     ('text_separator',ocr,'toText',[{'pages':[layout,layout]},{'page_separator':' | '}]),
     ('text_error',ocr,'toText',[{}]),
     ('filter_open_fields',ocr,'filterRoi',[layout,['0','0','0.5','0.5']]),
     ('filter_format_metadata',ocr,'filterRoi',[dict(layout,format='gxtxt.inert_tcl_value.v2',shape='unresolved',extra='ordinary open data'),['0','0','1','1']]),
     ('filter_error',ocr,'filterRoi',[layout,['0','0','1']]),
     ('extract_default',table,'extractLayout',[layout]),
     ('extract_empty_options',table,'extractLayout',[{'words':[]},{}]),
     ('extract_error',table,'extractLayout',[layout,{'expected_columns':'-1'}]),
     ('model_values',math,'nativeModel',[{'symbol_units':{'x':'s'},'output_unit':'V','title':'curve'},
            {'x':['1.0'],'series':[{'id':'f1','label':'literal','unit':'V','values':['-0.0']}]}]),
     ('model_empty_sentinels',math,'nativeModel',[{'symbol_units':{'x':''},'output_unit':'','title':'empty'},
            {'x':[],'series':[{'id':'f1','label':'empty','unit':'','values':[]}]}]),
     ('model_error',math,'nativeModel',[{}, {'series':[]}]),
     ('history_weak',rep,'historyValidate',[{'workbench_id':'viewer.replicate_curve_analysis','unknown':'not a full history'}]),
     ('history_error',rep,'historyValidate',[{'workbench_id':'other'}]),
     ('workspace_weak',rep,'validate',[{'format':'gxtxt.replicate_viewer.v1','request':'not stronger validation','hidden':[]}]),
     ('workspace_error',rep,'validate',[{'format':'gxtxt.replicate_viewer.v1','request':{}}]),
     ('recipe_raw',recipe,'rebase',[record,current,context]),
     ('recipe_legacy',recipe,'rebase',[encoded,current,context]),
     ('recipe_error',recipe,'rebase',[record,current,{'owner':'viewer.replicate_curve_analysis','document_id':'logical-only'}]),
    ]
else:
    import importlib.util
    spec=importlib.util.spec_from_file_location('design_reference',Path(__file__).with_name('design_cases.py'))
    design_reference=importlib.util.module_from_spec(spec);spec.loader.exec_module(design_reference)
    design_rows=design_reference.cases(t,ROOT,OUT,session,carrier)
    cases=[row[:4]for row in design_rows]
    result_kinds={row[0]:row[4]for row in design_rows}
if selection.cases:
    requested=selection.cases.split(','); cases=[c for c in cases if c[0] in requested]
    assert {c[0] for c in cases}==set(requested)
commands = {'toText':'::GX::OCRLayoutAPIv1::toText','filterRoi':'::GX::OCRLayoutAPIv1::filterRoi',
 'extractLayout':'::GX::TableExtractorAPIv1::extractLayout','nativeModel':'::GX::MathematicsExplorer::nativeModel',
 'historyValidate':'::GX::ReplicateViewer::historyValidate','validate':'::GX::ReplicateWorkspace::validate',
 'rebase':'::GX::scientificRecipeRebase'}
if selection.domain=='design':
    commands.update({row[2]:'::GX::'+({'catalog':'viewerGuiComponentDemoCatalog','register':'viewerGuiComponentDemoRegister'}.get(row[2],row[2]))for row in design_rows})
reference=[]; inputs=[]
with (OUT/'ORIGINAL_OWNER_CATCHES.jsonl').open('x',encoding='utf-8') as journal:
 for ident,api,operation,values in cases:
    native = [arg(v) for v in values]
    if ident=='recipe_legacy': native[0]=t.call('::GX::scientificRecipeDataDecode',encoded,'gxtxt.scientific_recipe.v1')
    command=t.call('list',commands[operation],*native)
    binary_result=selection.domain=='design' and result_kinds[ident]=='bytes'
    body='set c [catch {uplevel #0 $command} r o]; list $c [binary encode hex [encoding convertto unicode $r]] [binary encode hex [encoding convertto unicode $o]]'
    if binary_result:body='set c [catch {uplevel #0 $command} r o]; if {$c==0} {set h [binary encode hex $r]} else {set h [binary encode hex [encoding convertto unicode $r]]}; list $c $h [binary encode hex [encoding convertto unicode $o]]'
    caught=t.call('apply',('command',body),command)
    parts=t.splitlist(caught)
    save('CATCH_'+ident+'.json', {'repr':repr(caught),'parts':repr(parts)})
    code,resultHex,optionsHex=parts
    code=int(text(code)); base=carrier('')
    resultCarrier=dict(base,lexeme=text(resultHex)); optionsCarrier=dict(base,lexeme=text(optionsHex))
    codec='utf-16-le' if base['representation'].endswith('_le') else 'utf-16-be'
    nativeBytes=bytes.fromhex(resultCarrier['lexeme'])
    resultText=nativeBytes.decode(codec,errors='surrogatepass') if not (binary_result and code==0) else ''
    raw={'id':ident,'code':code,'result':resultCarrier,'options':optionsCarrier}
    journal.write(json.dumps(raw,ensure_ascii=True)+'\n');journal.flush();os.fsync(journal.fileno())
    expected=resultCarrier
    if selection.domain=='design' and code==0:
        if binary_result:
            (OUT/('ORIGINAL_'+ident+'.bin')).write_bytes(nativeBytes)
            expected={'sha256':hashlib.sha256(nativeBytes).hexdigest(),'byte_count':len(nativeBytes)}
        else:
            nativeRaw=t.call('encoding','convertfrom','unicode',nativeBytes)
            expected=design_reference.project(t,nativeRaw,result_kinds[ident],carrier)
    if int(code)==0 and operation=='toText': expected=resultText
    if int(code)==0 and operation in ('validate','historyValidate'): expected=int(resultText)
    if int(code)==0 and ident=='recipe_legacy': expected=text(t.call('::GX::scientificRecipeEncode',arg(resultCarrier)))
    reference.append({'id':ident,'ok':int(code)==0,'value':expected,'error':resultText if int(code) else ''})
    wire_args=[carrier(arg(v)) for v in values]
    if ident=='recipe_legacy':wire_args[0]=encoded
    inputs.append({'id':ident,'api':api,'operation':operation,'args':values,'opaque_args':wire_args,'result_kind':result_kinds[ident]if selection.domain=='design'else'normal'})
save('CASES.json',inputs);save('ORIGINAL_REFERENCE.json',reference)
requirements='MATHEMATICS_EXPLORER_API_v1@1:viewer.mathematics_explorer;OCR_LAYOUT_API_v1@1:CORE;TABLE_EXTRACTOR_API_v1@1:CORE;REPLICATE_VIEWER_API_v1@1:viewer.replicate_curve_analysis;SCIENTIFIC_RECIPE_API_v1@1:scientific_recipe'
languages=[('Python','py'),('Octave','m')]
if selection.language!='both':languages=[x for x in languages if x[0]==selection.language]
if selection.domain=='design':requirements='VIEWER_GUI_HOST_API_v1@1:viewer_gui_host;VIEWER_COMPONENT_DEMO_API_v1@1:CORE'
for language, ext in languages:
    source=(Path(__file__).with_name('consumer.'+ext)).read_text().replace('__CASES__',str(OUT/'CASES.json')).replace('__OUTPUT__',str(OUT/('consumer_'+ext+'.jsonl')))
    ident='p006_values_'+ext
    t.call('::GX::scriptRegistrySave','session',ident,'P006 supplied value bindings',source,('language',language,'required_apis',requirements),session)
    run=t.call('::GX::scriptExecutionRun','session:'+ident,'',session)
    parts=t.splitlist(run);runfields={text(k):text(v) for k,v in zip(parts[::2],parts[1::2])}
    save('NORMAL_RUN_'+ext+'.json',runfields)
    assert runfields['status']=='PASS',runfields
    actual=[json.loads(s) for s in (OUT/('consumer_'+ext+'.jsonl')).read_text().splitlines()]
    rows=[r for r in actual if r.get('event')=='after']
    assert len(rows)==len(reference),(ext,len(rows))
    for expected,got,case in zip(reference,rows,inputs):
        assert got['id']==expected['id'] and got['ok']==expected['ok'],(ext,expected,got)
        if got['ok']:
            if selection.domain=='design' and case['result_kind']=='bytes':
                assert got['value']==expected['value'],(ext,expected,got)
                assert (OUT/(ext+'_'+case['id']+'.bin')).read_bytes()==(OUT/('ORIGINAL_'+case['id']+'.bin')).read_bytes()
            elif ext=='m' and isinstance(expected['value'],str):
                assert got['value_utf8_hex']==expected['value'].encode('utf-8').hex(),(ext,expected['id'],expected['value'],got)
            else:
                assert got['value']==expected['value'],(ext,expected['id'],expected['value'],got['value'])
        else:
            prefix=case['api']+'/'+case['operation']+': '
            message=prefix+expected['error']
            if ext=='py':message='GXTXT:ScriptBridge:RemoteError: '+message
            assert got['identifier']=='GXTXT:ScriptBridge:RemoteError' and got['message']==message,(ext,expected,got)
    assert actual[-1]['event']=='complete'
assert time.monotonic()-started<240
save('RESULT.json',{'author_check_passed':True,'source_root':str(ROOT),'cases_per_frontend':len(cases),'domain':selection.domain,
     'frontends':[x[0] for x in languages],'normal_admission':True,'original_owner_equivalence':True,
     'no_accepted_nine_replayed':True,'seconds':time.monotonic()-started,'independent_acceptance':False})
print(json.dumps({'passed':True,'output':str(OUT),'cases_per_frontend':len(cases)}))
