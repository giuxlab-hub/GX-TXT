"""Native presentation of the installed, source-bound GE formal chart relation."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from decimal import Decimal
from hashlib import sha256
import json
from pathlib import Path
from types import SimpleNamespace

from ast_function_semantics_v1 import encoded
from formal_chart_function_v1 import ChartNotation, FIXTURE, OBJECT, PROVIDER, REGIME, SERIALIZER, VERSION, read_pinned
from formal_chart_family_v1 import select

class _LayoutNotation(ChartNotation):
    def __init__(self, owner, source):
        super().__init__(owner, source)
        self.linear_by_id = {}

    def node(self, kind, content, primary, latex, linear, contexts=()):
        result = super().node(kind, content, primary, latex, linear, contexts)
        self.linear_by_id[result[0]] = linear
        return result


def prepare(source, identities, codec, framework):
    """Replay the registered C03 owner before converting its typed occurrences."""
    from gxtxt_mathematical_worker_v1 import FRAMEWORK, framework_file, read_regular
    if framework.resolve() != FRAMEWORK or identities['object_schema_id'] != OBJECT:
        raise ValueError('The formal chart requires its original publication and layout owners.')

    def read(name, maximum, expected=None):
        return read_regular(framework_file(name), maximum, expected)

    catalog = json.loads(read('core/mathematics/runtime/catalog.json', 2097152))
    [entry] = [item for item in catalog['function_profiles'] if item['provider_id'] == PROVIDER]
    directory = 'plugins/models/' + PROVIDER + '/'
    if entry['path'] != directory + 'profile.json':
        raise ValueError('The formal chart profile path changed.')
    profile = json.loads(read(entry['path'], 65536, entry['sha256']))
    backend = profile['backend_manifest']
    if backend['path'] != directory + 'backend.json' or profile['definition_kind'] != 'formal_relation':
        raise ValueError('The installed chart profile does not hold a formal relation.')
    closure = json.loads(read(backend['path'], 1048576, backend['sha256']))
    owner_path = 'core/mathematics/formal_chart_function_v1.py'
    [member] = [item for item in closure['framework_files'] if item['path'] == owner_path]
    implementation = profile['rule_source_sha256']
    read(owner_path, member['size'], implementation)
    if member['sha256'] != implementation:
        raise ValueError('The registered chart source owner differs.')
    original = read(directory + 'provider.json', 1048576)
    declaration = json.loads(original)
    binding = source['provider']
    manifest = binding['manifest_sha256']
    if manifest != sha256(original).hexdigest():
        from gxtxt_function_read_contract_v1 import select as select_contract
        declaration = select_contract(catalog, PROVIDER, manifest, declaration, profile, closure, read)['provider']
    expected = dict(provider_id=PROVIDER, provider_version=VERSION, family_id='gxtxt.family.thyratron-formal-chart',
                    manifest_sha256=manifest, implementation_sha256=implementation,
                    required_apis=[], dependencies=[item['reference'] for item in declaration['pinned_dependencies']])
    serializer = dict(id=SERIALIZER, version=VERSION, implementation_sha256=implementation)
    if (binding != expected or declaration['provider_id'] != PROVIDER or
            declaration['implementation_sha256'] != implementation or
            declaration['notation']['serializer_source_sha256'] != implementation or
            source['definition']['kind'] != 'formal_relation' or source['notation']['serializer'] != serializer):
        raise ValueError('The formal chart carrier differs from its registered provider or serializer.')

    keys = ('source_definition_sha256', 'source_metadata_sha256', 'source_view_sha256', 'source_projection_id')

    def project(value):
        raw = codec._tcl.call('::GX::MathematicalSource::project', encoded(value), OBJECT)
        return {key: str(codec._tcl.call('dict', 'get', raw, key)) for key in keys}

    if any(identities[key] != value for key, value in project(source).items()):
        raise ValueError('The formal chart differs from its complete admitted source projection.')
    chart = json.loads(read_pinned(framework, 'GE_2D21.json', FIXTURE), parse_float=Decimal)
    regime = codec.decode(read_pinned(framework, 'REGIME_SYMBOL.json', REGIME))
    owner = SimpleNamespace(codec=codec, framework=framework, chart=chart, regime=regime, projections=project)
    tree = _LayoutNotation(owner, source)
    notation = tree.build()
    notation.update(serializer=serializer,
                    qualification='Original chart labels and electrode conditions; formal notation only.')
    if source['notation'] != notation:
        raise ValueError('The formal chart notation differs from its original structured source.')

    templates = {}
    for node in notation['nodes']:
        content = deepcopy(node['content'])
        kind = node['kind']
        children = []
        if kind == 'symbol':
            content['label'] = tree.symbols[content['symbol_id']]['label']
        elif kind == 'literal':
            content['scalar_text'] = tree.linear_by_id[node['id']]
        elif kind == 'row':
            children = content['items']
            content.update(document_root=node['id'] == notation['root_id'], wrap_tokens=True)
        elif kind == 'application':
            children = [content['function_id'], *content['arguments']]
        elif kind == 'scripts':
            children = [content['base_id'], content['superscript_id']]
        elif kind == 'delimited':
            if content['delimiter'] != 'braces':
                raise ValueError('The formal chart family requires set braces.')
            children = []
            for side, glyph in (('left', '{'), ('right', '}')):
                identity = node['id'] + '-' + side
                templates[identity] = dict(node, id=identity, kind='ast_text',
                    content=dict(text=glyph, role='source_label'), children=[], linear=glyph)
                children.append(identity)
            children.insert(1, content['body_id'])
            kind = 'row'
            content = dict(document_root=False, wrap_tokens=False)
        elif kind == 'aligned':
            children = [row[key] for row in content['rows'] for key in ('left_id', 'right_id')]
            content['definition_equation'] = False
        elif kind not in ('text', 'operator'):
            raise ValueError('The chart contains an unsupported structured notation node.')
        if kind == 'text' and node['primary_source'].get('kind') == 'symbol_unit':
            content['text'] = {'uA': 'µA'}.get(content['text'], content['text'])
        templates[node['id']] = dict(node, kind='ast_' + kind, content=content, children=children,
                                     linear=tree.linear_by_id[node['id']])

    nodes = []

    def expand(template_id, depth=0):
        if depth > 64 or len(nodes) >= 8192:
            raise ValueError('Formal chart notation exceeds its occurrence profile.')
        node = dict(templates[template_id], id='chart-' + str(len(nodes)))
        nodes.append(node)
        node['children'] = [expand(child, depth+1) for child in node['children']]
        return node['id']

    root = expand(notation['root_id'])

    recipe = tree.definition_nodes[tree.root]['attributes']
    row = select(chart, regime, recipe)
    details = _inspection(source, identities, row, recipe, chart['source'])
    return dict(nodes=nodes, root_id=root, linear=notation['linear_text'],
                latex=notation['latex']['display'], source_identities=deepcopy(identities),
                notation_source=dict(schema=notation['schema'], serializer=serializer,
                                     adapter=dict(id='gxtxt.formal-chart.layout-adapter.v1',
                                                  implementation_sha256=sha256(Path(__file__).read_bytes()).hexdigest()))), details


def _inspection(source, identities, row, recipe, citation):
    root = source['definition']['root_node_id']
    chart = dict(kind='definition_node', node_id=root, root_node_id=root, child_path=[])

    def item(label, value, anchor=chart):
        return dict(label=label, value=value, source_anchor=anchor)

    sections = [dict(title='Formal chart', rows=[
        item('Regime', row['id'].replace('_', ' ')),
        item('Conditioning family', f"{recipe['family']['value']} {row['family_unit']}"),
        item('Available chart labels', ', '.join(map(str, row['family_values']))),
        item('Input Unit', row['input_unit']),
        item('Output Unit', 'µA' if row['output_unit'] == 'uA' else row['output_unit']),
        item('Heater voltage', '6.3 V', dict(kind='constant', symbol_id='heater_voltage')),
        item('Shield grid voltage', '0 V', dict(kind='constant', symbol_id='shield_grid_voltage')),
        item('Evaluation', 'Formal chart declaration; no numerical law.'),
    ])]
    references = [dict(title='Manufacturer chart', rows=[
        item(citation['title'], f"Printed page {citation['printed_page']}; {row['panel']} panel"),
        item('Bibliographic PDF SHA-256', citation['sha256']),
    ])]
    return dict(schema='gxtxt.function_inspection_presentation.v1', source_identities=deepcopy(identities),
                sections=sections, provenance_sections=references, parameter_values=[], mathematical_admission=False)
