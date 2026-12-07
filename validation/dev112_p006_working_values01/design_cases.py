"""Small original-owner corpus and declared-schema reference, no GUI instance."""
import base64
import hashlib
import struct
import tkinter

GUI='VIEWER_GUI_HOST_API_v1'
DEMO='VIEWER_COMPONENT_DEMO_API_v1'

def cases(t, root, out, session, carrier):
    def item(ident, kind, parent, properties, row=0):
        return {'id':ident,'type':kind,'parent':parent,'properties':properties,
                'layout':{'row':str(row),'column':'0','weight':'0','sticky':'nsew','padding':'0'}}
    def value(x):
        if isinstance(x,dict):
            parts=[]
            for k,v in x.items():parts.extend((k,value(v)))
            return t.call('dict','create',*parts)
        if isinstance(x,list):return t.call('list',*(value(v) for v in x))
        return x
    simple=t.call('::GX::viewerGuiDesignNew','Owned value design')
    design=carrier(simple)
    model=carrier(t.call('::GX::viewerGuiDesignModelCreate',simple))
    # Original CORE declaration factory, not a rendered Plot or scientific run.
    analysis=t.call('::GX::_viewerGuiComparisonTemplate','Analysis authoring metadata')
    current=list(t.splitlist(t.call('dict','get',analysis,'components')))
    current.extend(value(c) for c in [item('analysis_form','section','inspector',{'title':'Analysis'}),
      item('ana_ds','dataset_selector','analysis_form',{'label':'Dataset'}),
      item('ana_log','log','analysis_form',{'text':''},1),
      item('ana_rows','table','analysis_form',{'columns':['Rank']},2),
      item('ana_choice','choice','analysis_form',{'choices':[],'default':''},3)])
    analysis=t.call('dict','replace',analysis,'components',tuple(current))
    properties={'analysis_module':'analysis.declared_only','analysis_dataset':'ana_ds',
      'analysis_bindings':{},'analysis_config':{},'analysis_status':'ana_log',
      'analysis_candidates':'ana_rows','analysis_candidate':'ana_choice',
      'analysis_comparison_form':'comparison_form'}
    # Fixed distributed PNG, read as fixture bytes only. The ORIGINAL icon
    # validator checks its actual PNG/provenance/hash contract; no renderer.
    png=(root/'plugins/modules/viewer.mathematics_explorer/icons/mathematics_explorer.png').read_bytes()
    width,height=struct.unpack('>II',png[16:24]);alpha=png[25]in(4,6)or b'tRNS'in png
    armor=base64.b64encode(png).decode('ascii');digest=hashlib.sha256(png).hexdigest()
    asset={'title':'Existing Math icon','category':'Author check','license':'GPL-3.0-or-later',
      'source_format':'png','source_data':armor,'sha256':digest,'png':armor,'png_sha256':digest,
      'width':str(width),'height':str(height),'alpha':'1'if alpha else'0'}
    (out/'.gxtxt-gui-test-fixture').write_text('P006 private author fixture\n')
    rows=[
      ('register_dict_companion',DEMO,'register',['label',{'properties':{'text':'dictionary retained'},'instructions':'Dictionary companion'}],'specs'),
      ('register_non_dict',DEMO,'register',['entry',{'properties':'{','instructions':'literal'}],'specs'),
      ('catalog_after_non_dict',DEMO,'catalog',[],'catalog'),
      ('catalog',DEMO,'catalog',[],'catalog'),
      ('register_full',DEMO,'register',['entry',{'properties':{'default':'literal [exec never]','future':{'x':'data'}},'instructions':'Local declaration'}],'specs'),
      ('register_error',DEMO,'register',['entry',{'properties':{},'instructions':'bad','extra':'not admitted'}],'specs'),
      ('analysis_profile',GUI,'viewerGuiDesignAnalysisProfile',[carrier(analysis),'analysis_form',properties],'design'),
      ('analysis_error',GUI,'viewerGuiDesignAnalysisProfile',[design,'missing',{}],'design'),
      ('handler_bytes',GUI,'viewerGuiDesignHandlerSource',['viewer.signal_analysis','signal_analysis'],'bytes'),
      ('handler_error',GUI,'viewerGuiDesignHandlerSource',['viewer.mathematics_explorer','mathematics_explorer'],'bytes'),
      ('model_create',GUI,'viewerGuiDesignModelCreate',[design],'model'),
      ('model_create_error',GUI,'viewerGuiDesignModelCreate',[{}],'model'),
      ('model_edit',GUI,'viewerGuiDesignModelEdit',[model,'metadata','title','Edited original model'],'model'),
      ('model_selector_error',GUI,'viewerGuiDesignModelEdit',[model,'not_an_original_selector'],'model'),
      ('design_validate',GUI,'viewerGuiDesignValidate',[design],'design'),
      ('design_error',GUI,'viewerGuiDesignValidate',[{}],'design'),
      ('icon_put',GUI,'viewerGuiIconEdit',[design,'put','owned_icon',asset],'design'),
      ('icon_selector_error',GUI,'viewerGuiIconEdit',[design,'not_an_original_selector'],'design'),
      ('icons_validate',GUI,'viewerGuiIconsValidate',[{'owned_icon':asset}],'icons'),
      ('icons_error',GUI,'viewerGuiIconsValidate',[{'owned_icon':{}}],'icons'),
      ('fixture_true',GUI,'viewerGuiTestFixtureValidate',['unused-data',{'fixture_root':str(out),'permitted_commands':'presence only'}],'boolean'),
      ('fixture_false',GUI,'viewerGuiTestFixtureValidate',['unused-data',{}],'boolean'),
      ('fixture_error',GUI,'viewerGuiTestFixtureValidate',['unused-data','{'],'boolean'),
    ]
    return rows


def project(t, raw, kind, carrier):
    def txt(v):
        data=bytes.fromhex(carrier(v)['lexeme'])
        return data.decode('utf-16-le'if carrier(v)['representation'].endswith('_le')else'utf-16-be',errors='surrogatepass')
    def dictionary(v):
        p=list(t.splitlist(v));return {txt(k):x for k,x in zip(p[::2],p[1::2])}
    def typed(v):
        tag,data=t.splitlist(v);tag=txt(tag)
        if tag=='object':return {k:typed(x)for k,x in dictionary(data).items()}
        if tag=='array':return [typed(x)for x in t.splitlist(data)]
        if tag=='int':return int(txt(data))
        if tag=='real':return float(txt(data))
        if tag=='bool':return bool(t.getboolean(data))
        if tag=='null':return None
        assert tag=='text';return txt(data)
    def design(v):
        return typed(t.call('::GX::viewerGuiWorkspaceEncode',('design',v)))['design']
    def spec(v):
        d=dictionary(v)
        try:
            t.call('dict','size',d['properties'])
            properties=dictionary(d['properties'])
            for key in properties:key.encode('utf-8')
        except (UnicodeError, tkinter.TclError):
            properties=carrier(d['properties'])
        else:
            properties={k:carrier(x)for k,x in properties.items()}
        return {'properties':properties,
          'instructions':txt(d['instructions']),'states':[txt(x)for x in t.splitlist(d['states'])]}
    if kind=='boolean':return bool(t.getboolean(raw))
    if kind=='design':return design(raw)
    if kind=='model':
        d=dictionary(raw);result={}
        for k,v in d.items():
            if k in('design','saved'):result[k]=design(v)
            elif k in('past','future'):result[k]=[design(x)for x in t.splitlist(v)]
            elif k=='revision':result[k]=int(txt(v))
            elif k=='schema':result[k]=txt(v)
            else:result[k]=carrier(v)
        return result
    if kind=='icons':
        fields={'title':'text','category':'text','license':'text','source_format':'text',
         'source_data':'text','sha256':'text','png':'text','png_sha256':'text',
         'width':'int','height':'int','alpha':'bool'}
        return typed(t.call('::GX::nativeWorkspaceEncode',('map',('record',tuple(y for k,v in fields.items() for y in(k,v)))),raw))
    if kind=='specs':return {k:spec(v)for k,v in dictionary(raw).items()}
    assert kind=='catalog'
    result={}
    for name,v in dictionary(raw).items():
        row=dictionary(v);cap=dictionary(row['capability']);capout={k:txt(x)for k,x in cap.items()}
        capout['api_version']=int(txt(cap['api_version']))
        capout['properties']={k:txt(x)for k,x in dictionary(cap['properties']).items()}
        for key in('events','supported_parents'):
            if key in cap:capout[key]=[txt(x)for x in t.splitlist(cap[key])]
        for key in('default_properties','canvas_mode','scope_contract','demo'):
            if key not in cap:continue
            fields={k:txt(x)for k,x in dictionary(cap[key]).items()}
            if key=='canvas_mode':fields['multiple_instances']=bool(t.getboolean(fields['multiple_instances']))
            if key=='scope_contract':
                fields['dimensions']=[txt(x)for x in t.splitlist(fields['dimensions'])]
                for count in('max_ids_per_dimension','max_utf8_json_bytes'):fields[count]=int(fields[count])
            if key=='demo':fields['fixture_version']=int(fields['fixture_version'])
            capout[key]=fields
        item={'capability':capout,'fixture_version':int(txt(row['fixture_version'])),
          'provenance':txt(row['provenance']),'source_identity':txt(row['source_identity'])}
        if'example'in row:item['example']=spec(row['example'])
        if'gap'in row:item['gap']=txt(row['gap'])
        result[name]=item
    return result
