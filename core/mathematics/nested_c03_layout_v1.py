"""Admit nested C03 under its own exact registered layout source."""
from copy import deepcopy
from hashlib import sha256
import json
from pathlib import Path

from ast_c03_layout_v1 import prepare as ast_prepare
from ast_function_inspection_v1 import inspection
from ast_function_semantics_v1 import encoded, fail
from nested_polynomial_function_v1 import PROVIDER, RULE
from nested_reference_notation_v1 import SERIALIZER

ADAPTER='gxtxt.nested-source-reference.layout-adapter.v1'


def prepare(source, identities, codec, framework):
    from gxtxt_mathematical_worker_v1 import FRAMEWORK, framework_file, read_regular
    framework=Path(framework).resolve()
    if framework!=FRAMEWORK:
        fail('AstSource','The layout framework differs from the original worker.')
    def held(path,limit,expected=None):
        return read_regular(framework_file(path),limit,expected)
    catalog=json.loads(held('core/mathematics/runtime/catalog.json',2097152))
    profile_row,=[row for row in catalog['function_profiles'] if row['provider_id']==PROVIDER]
    profile=json.loads(held(profile_row['path'],65536,profile_row['sha256']))
    owner_path='core/mathematics/nested_polynomial_function_v1.py'
    owner_sha=sha256(held(owner_path,1048576,profile['rule_source_sha256'])).hexdigest()
    provider_bytes=held(f'plugins/models/{PROVIDER}/provider.json',1048576)
    provider=json.loads(provider_bytes)
    if (provider['provider_id']!=PROVIDER or provider['implementation_sha256']!=owner_sha
            or profile['provider_id']!=PROVIDER or profile['semantic_rule_id']!=RULE):
        fail('AstSource','The installed nested notation owner has changed.')
    binding=dict(provider_id=PROVIDER,provider_version=provider['provider_version'],family_id=provider['family_id'],
                 manifest_sha256=sha256(provider_bytes).hexdigest(),implementation_sha256=owner_sha,
                 required_apis=[dict(api_id=row['api_id'],minimum_version=row['minimum_api_version'],
                                     capabilities=deepcopy(row['capabilities'])) for row in provider['required_apis']],
                 dependencies=[deepcopy(row['reference']) for row in provider['pinned_dependencies']])
    contract=provider['notation']
    module='core/mathematics/nested_reference_notation_v1.py'
    serializer=dict(id=SERIALIZER,version='1.0.0',
                    implementation_sha256=sha256(held(module,1048576,contract['serializer_source_sha256'])).hexdigest())
    if (binding!=source['provider'] or source['notation']['serializer']!=serializer
            or contract['serializer_id']!=SERIALIZER or contract['serializer_version']!='1.0.0'):
        fail('AstSerializer','The nested source differs from its installed declaration or serializer.')
    keys=('source_definition_sha256','source_metadata_sha256','source_view_sha256','source_projection_id')
    tcl=codec._tcl
    tcl.call('source',str(framework/'core/mathematics/source_projection_v1.tcl'))
    projection=tcl.call('::GX::MathematicalSource::project',encoded(source),identities['object_schema_id'])
    if any(str(tcl.call('dict','get',projection,key))!=identities[key] for key in keys):
        fail('AstSource','Nested notation differs from the original admitted source.')
    view=deepcopy(source)
    nodes=view['notation']['nodes']
    by_id={node['id']:node for node in nodes}
    remove=set()
    seen=set()
    for node in nodes:
        if node['kind']!='scripts':
            continue
        anchor=node['primary_source']
        order={'outer':'1','inner':'2'}.get(anchor.get('node_id'))
        contents=node['content']
        if order is None or order in seen or set(contents)!={'base_id','subscript_id'} or anchor.get('child_path')!=[int(order)-1]:
            fail('AstSource','The nested notation must preserve the two ordered original citations.')
        base,ordinal=(by_id[contents[key]] for key in ('base_id','subscript_id'))
        if (base['kind'],base['content'],ordinal['kind'],ordinal['content'])!=(
                'text',dict(text='F',role='source_label'),'text',dict(text=order,role='source_label')):
            fail('AstSource','A nested notation label differs from the original source occurrence.')
        seen.add(order)
        remove.update((base['id'],ordinal['id']))
        name='F'+{'1':'₁','2':'₂'}[order]
        node.update(kind='text',content=dict(text=name,role='source_label'))
        view['notation']['linear_text']=view['notation']['linear_text'].replace('F'+order+'(',name+'(',1)
    if seen!={'1','2'}:
        fail('AstSource','Nested notation needs the outer and inner source labels.')
    view['notation']['nodes']=[node for node in nodes if node['id'] not in remove]
    view['notation']['serializer']=dict(id='gxtxt.ast-function.notation.v1',version='1.0.0',
        implementation_sha256=sha256(held('core/mathematics/ast_function_notation_v1.py',1048576)).hexdigest())
    plan=ast_prepare(view,identities,codec,framework)
    plan['notation_source']['serializer']=serializer
    plan['notation_source']['adapter']=dict(id=ADAPTER,implementation_sha256=sha256(Path(__file__).read_bytes()).hexdigest())
    return plan,inspection(view,identities,codec,framework)
