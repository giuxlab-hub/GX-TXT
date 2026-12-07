"""Source-bound C03 integral boxes in the existing Native2D formula renderer."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import hashlib
from pathlib import Path

from ast_function_semantics_v1 import encoded
from formula_layout_v1 import Layout, fail
from laplace_pulse_notation_v1 import OBJECT_SCHEMA, generated

ADAPTER = 'gxtxt.laplace-pulse.layout-adapter.v1'
IDENTITY_FIELDS = {'object_schema_id', 'source_definition_sha256', 'source_metadata_sha256',
                   'source_view_sha256', 'source_projection_id', 'mathematical_admission'}


def prepare(source, identities, codec, framework):
    """Adapt the verified C03 while preserving its exact occurrence identities."""
    if (type(identities) is not dict or set(identities) != IDENTITY_FIELDS
            or identities['object_schema_id'] != OBJECT_SCHEMA
            or identities['mathematical_admission'] is not False):
        fail('PulseSource', 'Expected the original non-admitting pulse presentation identities')
    raw = encoded(source)
    if len(raw) > 16777216:
        fail('WorkLimit', 'Pulse source exceeds the original carrier profile')
    tcl = codec._tcl
    tcl.call('source', str(Path(framework) / 'core/mathematics/source_projection_v1.tcl'))
    projected = tcl.call('::GX::MathematicalSource::project', raw, OBJECT_SCHEMA)
    for key in IDENTITY_FIELDS - {'object_schema_id', 'mathematical_admission'}:
        if identities[key] != str(tcl.call('dict', 'get', projected, key)):
            fail('PulseSource', 'Pulse presentation differs from the original source projection')

    expected, linear, juxtaposed = generated(source, identities, codec, framework)
    notation = source['notation']
    if notation != expected:
        fail('PulseCorrespondence', 'Pulse C03 differs from the freshly generated source notation')

    labels = {symbol['id']: symbol['label'] for symbol in source['symbols']}
    nodes = []
    for node in notation['nodes']:
        identity = node['id']
        kind = node['kind']
        content = deepcopy(node['content'])
        children = []
        if kind == 'symbol':
            content['label'] = labels[content['symbol_id']]
        elif kind == 'operator_name':
            content['name'] = 'exp'
        elif kind == 'row':
            children = content['items']
            content['document_root'] = identity == notation['root_id']
            content['wrap_tokens'] = False
            content['juxtaposed'] = identity in juxtaposed
        elif kind == 'application':
            children = [content['function_id'], *content['arguments']]
        elif kind == 'aligned':
            children = [ref for row in content['rows'] for ref in (row['left_id'], row['right_id'])]
        elif kind == 'integral':
            children = [content[key] for key in ('lower_id', 'upper_id', 'body_id')]
            content['variable_label'] = labels[content['variable_symbol_id']]
        elif kind not in {'literal', 'operator', 'text'}:
            fail('PulseNode', 'Unsupported typed pulse occurrence')
        nodes.append(dict(id=identity, kind='ast_' + kind, content=content, children=list(children),
                          primary_source=deepcopy(node['primary_source']),
                          context_sources=deepcopy(node['context_sources']), linear=linear[identity]))

    return dict(schema='gxtxt.mathematics.ast-presentation-plan.v1', nodes=nodes,
                root_id=notation['root_id'], source_identities=deepcopy(identities),
                linear=notation['linear_text'], latex=notation['latex']['display'],
                notation_source=dict(schema=notation['schema'], serializer=deepcopy(notation['serializer']),
                    adapter=dict(id=ADAPTER, implementation_sha256=hashlib.sha256(
                        Path(__file__).read_bytes()).hexdigest())))


class PulseLayout(Layout):
    def compile_c03(self, source, identities, codec, framework):
        if hasattr(self, 'used'):
            if hasattr(self, 'result'):
                del self.result
            fail('State', 'Each formula layout owns one source snapshot')
        self.used = True
        self.ast_c03 = True
        plan = prepare(source, identities, codec, framework)
        self.notation_source = plan['notation_source']
        return self._compile_nodes(plan)

    def _integral_box(self, lower, upper, body, content, size, level):
        operator = self._glyph(0x222B, size, self._constant(size, 'display_operator_min_height'))
        width = max(operator.width, lower.width, upper.width)
        below = max(self._constant(size, 'lower_limit_baseline_drop_min'),
                    operator.descent + self._constant(size, 'lower_limit_gap_min') + lower.ascent)
        above = operator.ascent + size / 9 + upper.descent
        limits = self._combine([(operator, (width - operator.width) / 2, 0),
                                (lower, (width - lower.width) / 2, below),
                                (upper, (width - upper.width) / 2, -above)], width)
        variable = self._symbol_text(content['variable_label'], content['variable_symbol_id'], size, level)
        differential = self._row([self._text('d', size), variable])
        return self._row([limits, body, differential], size / 5)

    def _render(self, identity, size, level=0, depth=0, reading_width=None):
        node = self.nodes[identity]
        integral = node['kind'] == 'ast_integral'
        if not integral and not node['content'].get('juxtaposed', False):
            return super()._render(identity, size, level, depth, reading_width)

        self.work += 1
        if depth > 64 or self.work > 8192:
            fail('WorkLimit', 'Pulse notation exceeds the original occurrence limits')

        def child(index, pixels, script_level):
            return self._render(node['children'][index], pixels, script_level, depth + 1, reading_width)

        if integral:
            script = self._script_size(size, level)
            box = self._integral_box(child(0, script, level + 1), child(1, script, level + 1),
                                     child(2, size, level), node['content'], size, level)
        else:
            box = self._row([child(index, size, level) for index in range(len(node['children']))])

        box.occurrences.append(dict(notation_node_id=identity, primary_source=deepcopy(node['primary_source']),
                                    context_sources=deepcopy(node['context_sources']),
                                    bounds=[0, -box.ascent, box.width, box.descent], depth=depth,
                                    accessible_text=node['linear'], children=list(node['children'])))
        return box
