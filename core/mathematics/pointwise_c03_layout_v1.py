"""Project faithful mixed-reference C03 onto the original AST Canvas layout."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
from pathlib import Path
import json

from ast_c03_layout_v1 import prepare as ast_prepare
from ast_function_inspection_v1 import inspection
from pointwise_sum_function_v1 import PROVIDER, SERIALIZER
from ast_function_semantics_v1 import encoded, fail

ADAPTER = 'gxtxt.pointwise-reference.layout-adapter.v1'


def _verified_binding(source, framework):
    """Select exact historical data through the original registered read owner."""
    from gxtxt_function_read_contract_v1 import select as select_read_contract
    from gxtxt_mathematical_worker_v1 import FRAMEWORK, framework_file, read_regular
    if framework.resolve() != FRAMEWORK:
        fail('AstSource', 'The presentation framework differs from the original worker owner.')
    def read(relative, maximum, expected=None):
        return read_regular(framework_file(relative), maximum, expected)
    catalog = json.loads(read('core/mathematics/runtime/catalog.json', 2097152))
    rows = [row for row in catalog.get('function_profiles', []) if row.get('provider_id') == PROVIDER]
    if len(rows) != 1:
        fail('AstSource', 'The installed pointwise profile is unavailable or ambiguous.')
    profile = json.loads(read(rows[0]['path'], 65536, rows[0]['sha256']))
    backend = json.loads(read(profile['backend_manifest']['path'], 1048576, profile['backend_manifest']['sha256']))
    manifest_path = 'plugins/models/' + PROVIDER + '/provider.json'
    manifest_raw = read(manifest_path, 1048576)
    current_manifest = json.loads(manifest_raw)
    installed_rule = sha256(read('core/mathematics/pointwise_sum_function_v1.py', 1048576)).hexdigest()
    if (profile['provider_id'] != PROVIDER or current_manifest['provider_id'] != PROVIDER or
            profile['rule_source_sha256'] != installed_rule or current_manifest['implementation_sha256'] != installed_rule):
        fail('AstSource', 'The current pointwise declaration differs from its installed scientific owner.')
    manifest_sha = sha256(manifest_raw).hexdigest()
    binding = source['provider']
    stored_sha = binding['manifest_sha256']
    if stored_sha == manifest_sha:
        declaration = current_manifest
    else:
        selected = select_read_contract(catalog, PROVIDER, stored_sha, current_manifest, profile, backend, read)
        declaration = selected['provider']
    expected = dict(provider_id=declaration['provider_id'], provider_version=declaration['provider_version'],
                    family_id=declaration['family_id'], manifest_sha256=stored_sha,
                    implementation_sha256=declaration['implementation_sha256'],
                    required_apis=[dict(api_id=row['api_id'], minimum_version=row['minimum_api_version'],
                                        capabilities=deepcopy(row['capabilities'])) for row in declaration['required_apis']],
                    dependencies=[deepcopy(row['reference']) for row in declaration['pinned_dependencies']])
    if binding != expected or expected['provider_id'] != PROVIDER or expected['provider_version'] != '1.0.0':
        fail('AstSource', 'The pointwise source differs from its complete registered original binding.')
    notation = declaration['notation']
    serializer_sha = sha256((framework/'core/mathematics/pointwise_reference_notation_v1.py').read_bytes()).hexdigest()
    if (notation['serializer_id'] != SERIALIZER or notation['serializer_version'] != '1.0.0'
            or notation['serializer_source_sha256'] != serializer_sha):
        fail('AstSerializer', 'The pointwise serializer differs from the registered original owner.')
    return dict(id=SERIALIZER, version='1.0.0', implementation_sha256=serializer_sha)


def prepare(source, identities, codec, framework):
    framework = Path(framework)
    notation = source['notation']
    serializer = _verified_binding(source, framework)
    if notation['serializer'] != serializer:
        fail('AstSerializer', 'The referenced sum must use its exact original notation owner.')
    keys=('source_definition_sha256','source_metadata_sha256','source_view_sha256','source_projection_id')
    tcl=codec._tcl
    tcl.call('source',str(framework/'core/mathematics/source_projection_v1.tcl'))
    projection=tcl.call('::GX::MathematicalSource::project',encoded(source),identities['object_schema_id'])
    if any(str(tcl.call('dict','get',projection,key))!=identities[key] for key in keys):
        fail('AstSource', 'The mixed notation differs from its admitted source projection.')
    if any(notation[key]!=identities[key] for key in keys if key!='source_metadata_sha256'):
        fail('AstSource', 'The C03 carrier must retain its admitted definition, view and projection.')

    # The original Canvas AST profile represents inline labels as text. Fold
    # only the two proven F subscripts into their corresponding Unicode labels.
    view=deepcopy(source)
    nodes=view['notation']['nodes']
    by_id={node['id']:node for node in nodes}
    remove=set()
    seen=set()
    for node in nodes:
        if node['kind']!='scripts':
            continue
        content=node['content']
        anchor=node['primary_source']
        index={'left':'1','right':'2'}.get(anchor.get('node_id'))
        if (index not in {'1','2'} or index in seen or set(content)!={'base_id','subscript_id'}
                or anchor.get('child_path') != [int(index)-1]):
            fail('AstSource','The mixed notation must have one ordered label per source reference.')
        upper, lower = (by_id[content[key]] for key in ('base_id','subscript_id'))
        if (upper['kind'],upper['content'],lower['kind'],lower['content']) != (
                'text',dict(text='F',role='source_label'), 'text',dict(text=index,role='source_label')):
            fail('AstSource','The mixed source label differs from its original typed occurrence.')
        seen.add(index)
        remove.update((upper['id'],lower['id']))
        label='F'+{'1':'₁','2':'₂'}[index]
        node.update(kind='text',content=dict(text=label,role='source_label'))
        view['notation']['linear_text']=view['notation']['linear_text'].replace('F'+index+'(u)',label+'(u)',1)
    if seen!={'1','2'}:
        fail('AstSource','The mixed notation needs both ordered labels.')
    view['notation']['nodes']=[node for node in nodes if node['id'] not in remove]
    expected = dict(id='gxtxt.ast-function.notation.v1', version='1.0.0',
                    implementation_sha256=sha256((framework/'core/mathematics/ast_function_notation_v1.py').read_bytes()).hexdigest())
    view['notation']['serializer']=expected
    plan=ast_prepare(view,identities,codec,framework)
    plan['notation_source']['serializer']=serializer
    plan['notation_source']['adapter']=dict(id=ADAPTER,implementation_sha256=sha256(Path(__file__).read_bytes()).hexdigest())
    return plan, inspection(view, identities, codec, framework)
