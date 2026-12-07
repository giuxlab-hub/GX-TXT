"""Complete formal chart Function through the original C02/C03 data owners."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from decimal import Decimal
from hashlib import sha256
import json
import os
from pathlib import Path
import uuid

from ast_function_notation_v1 import _Tree
from ast_function_semantics_v1 import OBJECT, encoded
from ast_function_v1 import AstFunction, NOTATION, VERSION
from formal_chart_family_v1 import ChartSelectionError, select
from notation_compiler_v1 import text_tex
from provider_manifest_v1 import ProviderManifest
from unit_type_semantics_v1 import OriginalUnitAuthority


PROVIDER = 'thyratron.ge_2d21_formal_v1'
RULE = 'gxtxt.rule.formal-chart-family.v1'
RECIPE = 'urn:gxtxt:mathematics:formal-chart-recipe:v1'
OPERATOR = 'gxtxt.math.formal.chart_family.v1'
OPERATOR_SCHEMA = 'urn:gxtxt:mathematics:formal-chart-family-operator:v1'
SERIALIZER = 'gxtxt.formal-chart-family.notation.v1'
FIXTURE = 'caf4bff786f37651a9c865312376cf112e1de7107815e1cd212241c7d49f944e'
REGIME = 'b307167fd75c01f0c38ccab299006334f3973837ad390370c627ba5806c72c38'
QUANTITIES = {
    'grid_1_voltage': ('Grid 1 voltage', r'V_{g1}'),
    'grid_1_current': ('Grid 1 current', r'I_{g1}'),
    'anode_voltage': ('Anode voltage', r'V_a'),
    'anode_current': ('Anode current', r'I_a'),
    'heater_voltage': ('Heater voltage', r'E_f'),
    'shield_grid_voltage': ('Shield grid 2 voltage', r'E_{c2}'),
}
UNITS = {'V': r'\mathrm{V}', 'mA': r'\mathrm{mA}', 'uA': r'\mu\mathrm{A}'}


def read_pinned(root, name, digest):
    path = root / 'plugins/models' / PROVIDER / name
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    try:
        raw = os.read(fd, 65537)
    finally:
        os.close(fd)
    if len(raw) > 65536 or sha256(raw).hexdigest() != digest:
        raise ChartSelectionError('ChartSource', 'The installed chart definition or regime type changed')
    return raw


def scalar(value):
    if type(value) is int:
        return dict(kind='integer', decimal=str(value))
    if value == Decimal('6.3'):
        return dict(kind='decimal', coefficient='63', exponent=-1, qualification='exact')
    raise ChartSelectionError('ChartSource', 'The fixed chart condition has no exact scalar representation')


class ChartNotation(_Tree):
    def expression(self, identity, path):
        anchor = self.anchor(identity, path)
        selected = self.definition_nodes[identity]['attributes']
        row = select(self.owner.chart, self.owner.regime, selected)
        input_id, output_id, family_id = row['input'], row['output'], row['family_parameter']
        given = [self.symbol(name) for name in (input_id, family_id)]
        output = self.symbol(output_id)
        member = next(item for item in self.owner.regime['type']['members'] if item['value_id'] == row['id'])
        label = member['label']
        tag = self.node('text', dict(text=label, role='source_label'), dict(kind='symbol', symbol_id='regime'),
                        text_tex(label), label)
        function = self.node('scripts', dict(base_id=output[0], superscript_id=tag[0]), anchor,
                             output[1]+'^{'+tag[1]+'}', output[2]+' ['+tag[2]+']')
        app = self.node('application', dict(function_id=function[0], arguments=[item[0] for item in given]), anchor,
                        function[1]+r'\bigl('+given[0][1]+';'+given[1][1]+r'\bigr)',
                        function[2]+'('+given[0][2]+'; '+given[1][2]+')')
        output_unit = self.unit(output_id)
        input_unit = self.unit(input_id)
        separator = self.glyph(',', anchor)
        values = []
        for value in row['family_values']:
            if values:
                values.append(separator)
            values.append(self.literal(scalar(value), anchor))
        body = self.row(values, anchor)
        members = self.node('delimited', dict(body_id=body[0], delimiter='braces'), anchor,
                            r'\{'+body[1]+r'\}', '{'+body[2]+'}')
        in_set = self.node('operator', dict(glyph='∈'), anchor, r'\in', 'in')
        family_labels = self.row([given[1], in_set, members, self.unit(family_id)], anchor)
        self.qualifiers.extend([self.row([given[0], input_unit], anchor), family_labels])
        self.qualify('Source: '+self.owner.chart['source']['title']+'; printed page '
                     +str(self.owner.chart['source']['printed_page'])+'; '+row['panel']+' panel.', anchor)
        return self.row([app, output_unit], anchor)

    def symbol(self, identity, primary=None, contexts=()):
        if identity not in QUANTITIES:
            return super().symbol(identity, primary, contexts)
        linear, latex = QUANTITIES[identity]
        return self.node('symbol', dict(symbol_id=identity), primary or dict(kind='symbol', symbol_id=identity),
                         latex, linear, contexts)

    def unit(self, identity):
        unit = self.symbols[identity]['type']['unit']['unit_id']
        anchor = dict(kind='symbol_unit', symbol_id=identity, logical_flat_index=0)
        return self.node('text', dict(text=unit, role='source_label'), anchor,
                         r'\;['+UNITS[unit]+']', '['+unit+']')

    def declarations(self):
        for symbol in self.source['symbols']:
            identity = symbol['id']
            if symbol['type']['kind'] != 'scalar' or symbol['role'] != 'constant':
                continue
            anchor = dict(kind='constant', symbol_id=identity)
            label = self.symbol(identity)
            typed = symbol['declared_assignment']['value']
            if typed == scalar(Decimal('6.3')):
                value = self.node('literal', dict(value=typed), anchor, '6.3', '6.3')
            else:
                value = self.literal(typed, anchor)
            unit = self.unit(identity)
            right = self.row([value, unit], anchor)
            self.qualifiers.append(self.node('aligned', dict(rows=[dict(left_id=label[0], relation='=', right_id=right[0])]),
                                             anchor, label[1]+'='+right[1], label[2]+' = '+right[2]))


class FormalChartFunction(AstFunction):
    """An exact chart declaration. Reopening reconstructs and compares the whole object."""
    def __init__(self, codec, catalog, schema_rows, declaration, authority, framework):
        if type(declaration) is not ProviderManifest or type(authority) is not OriginalUnitAuthority:
            raise ChartSelectionError('OriginalOwners', 'Formal charts require the original C01 and Unit authorities')
        self.codec, self.catalog, self.declaration = codec, catalog, declaration
        self.authority, self.framework = authority, Path(framework)
        self.rows = {row['schema_id']: row for row in schema_rows}
        for name in (OBJECT, NOTATION, RECIPE, OPERATOR_SCHEMA):
            catalog.resolve_document_reference(name, self.rows[name]['sha256'])
        self.chart = json.loads(read_pinned(self.framework, 'GE_2D21.json', FIXTURE), parse_float=Decimal)
        self.regime = codec.decode(read_pinned(self.framework, 'REGIME_SYMBOL.json', REGIME))
        catalog.validate_document(encoded(self.regime), 'urn:gxtxt:p012:proposal:symbol-type:v1',
            self.rows['urn:gxtxt:p012:proposal:symbol-type:v1']['sha256'])
        self.unit_context = authority.export_source_context()
        self.implementation = sha256(Path(__file__).read_bytes()).hexdigest()
        current = declaration.declaration()
        operation, = current['operations']
        if (current['provider_id'] != PROVIDER or current['implementation_sha256'] != self.implementation
                or current['notation']['serializer_id'] != SERIALIZER
                or current['notation']['serializer_source_sha256'] != self.implementation
                or operation['semantic_validator_ids'] != [RULE]
                or operation['input_kinds'] != ['formal_relation']
                or operation['arguments'][0]['schema_ref'] != RECIPE
                or operation['authority']['implementation_sha256'] != self.implementation):
            raise ChartSelectionError('OperationOwner', 'The formal chart differs from its registered C01 source')
        self.binding = dict(provider_id=PROVIDER, provider_version=current['provider_version'], family_id=current['family_id'],
                            manifest_sha256=declaration.receipt()['manifest_raw_sha256'], implementation_sha256=self.implementation,
                            required_apis=[], dependencies=[item['reference'] for item in current['pinned_dependencies']])
        self.source_reference = dict(kind='provider_model', id=PROVIDER+':chart-definition', revision=VERSION, content_sha256=FIXTURE)
        self.origin = dict(kind='source', sources=[self.source_reference], statement='Original GE chart declaration.')
        codec._tcl.call('source', str(self.framework/'core/mathematics/source_projection_v1.tcl'))

    def description(self):
        chart = deepcopy(self.chart)
        for condition in chart['fixed_conditions']:
            condition['value'] = scalar(condition['value'])
        return deepcopy(dict(schema='gxtxt.formal-chart.construction-context.v1', provider=self.binding,
            chart=chart, regime_symbol=self.regime, unit_context=self.unit_context,
            recipe_schema_id=RECIPE, recipe_schema_sha256=self.rows[RECIPE]['sha256'],
            constructible_definition_kind='formal_relation',
            mathematical_admission=False, execution_authorized=False, publication_authorized=False))

    def recipe(self, source):
        return deepcopy(source['definition']['nodes'][0]['attributes'])

    def symbol(self, identity, role, unit, value=None):
        reference = dict(unit_id=unit, registry_context_sha256=self.unit_context['fingerprint_sha256'],
                         quantity_semantics='linear')
        self.authority.unit(reference)
        symbol = dict(id=identity, label=QUANTITIES[identity][0], role=role,
            type=dict(kind='scalar', number_kind='real', shape=[], unit=reference,
                      precision_intent='not_evaluated' if value is None else 'exact'), origin=self.origin)
        if value is not None:
            symbol['declared_assignment'] = dict(kind='scalar', value=scalar(value))
        return symbol

    def _source(self, recipe, identity):
        self.authority.assert_current()
        row = select(self.chart, self.regime, recipe)
        origin = self.origin
        chart = self.chart['source']
        regime = dict(self.regime, declared_assignment=deepcopy(recipe['regime']))
        symbols = [regime, self.symbol(row['input'], 'free_input', row['input_unit']),
            self.symbol(row['output'], 'output', row['output_unit']),
            self.symbol(row['family_parameter'], 'constant', row['family_unit'], recipe['family']['value'])]
        symbols.extend(self.symbol(item['quantity'], 'constant', item['unit'], item['value'])
                       for item in self.chart['fixed_conditions'])
        definition = dict(kind='formal_relation', root_node_id='chart', output_symbol_ids=[row['output']], binders=[],
            nodes=[dict(id='chart', operator_id=OPERATOR, operator_schema_sha256=self.rows[OPERATOR_SCHEMA]['sha256'],
                        children=[], attributes=deepcopy(recipe))])
        self.catalog.validate_nodes(encoded(dict(nodes=definition['nodes'])))
        domains = {
            'definition': dict(status='not_declared', reason='Original chart families provide discrete labels only.', origin=origin),
            **{slot: dict(status='not_applicable', reason='Formal chart declaration supplies no quantitative law or observations.', origin=origin)
               for slot in ('admitted_evaluation','requested_query_or_sample','training','held_validation')},
        }
        source = dict(schema='gxtxt.mathematical.function.proposal.v4', identity=identity, provider=self.binding,
            definition=definition, symbols=symbols, constants=[dict(symbol_id=s['id']) for s in symbols if s['role']=='constant'],
            parameters=[], domains=domains, unit_context=self.unit_context, notation=None,
            convergence=dict(claims=[]), scientific_assumptions=[], presentation=dict(default_view='notation',intents=[]),
            inference=self.absent('Formal chart declaration supplies no fitted inference.'),
            metadata=dict(title=chart['title']+' '+row['panel']+' panel', tags=['thyratron','formal_chart'],
                description='Electrodes: '+', '.join(self.chart['electrodes'])+'. Explicit chart regime and selected family.',
                references=[dict(label=chart['title']+' PDF page '+str(chart['pdf_page']), identifier=chart['url']),
                            dict(label='Archived original PDF SHA-256', identifier=chart['sha256'])], origin=origin),
            provenance={}, scientific_status=dict(mathematical_class='formal_object',
                source_precision=dict(source_exactness='exact', representations=['integer','decimal'], rounding_policy='not_applicable', origin=origin),
                evaluation_snapshot=dict(state='formal_only', reason='Discrete chart declarations supply no numerical law.'),
                inference_status='not_applicable', origin=origin),
            evaluation_policy=dict(default_action='notation_only', operations=[], precision_intent='unavailable', assumptions=[],
                finite_policies=[], budgets=dict(max_terms=0,max_samples=0,max_primitive_work=0,max_retained_bytes=0,timeout_ms=0,cancellation_required=True)))
        source['provenance'] = dict(producer_id='mathematical_model_provider', producer_version=VERSION, sources=[self.source_reference],
            transformations=[dict(operation_id='formal_chart_construction', operation_version=VERSION,
                implementation_sha256=self.implementation, inputs=[self.source_reference],
                result_definition_sha256=self.projections(source)['source_definition_sha256'], qualification='exact_identity')], origin=origin)
        source['notation'] = ChartNotation(self, source).build()
        source['notation']['serializer'] = dict(id=SERIALIZER, version=VERSION, implementation_sha256=self.implementation)
        source['notation']['qualification'] = 'Original chart labels and electrode conditions; formal notation only.'
        return source

    def construct(self, recipe):
        source = self._source(recipe, dict(instance_id=str(uuid.uuid4()),scientific_revision=1))
        self.validate(source)
        return source

    def validate(self, source):
        self.catalog.validate_document(encoded(source), OBJECT, self.rows[OBJECT]['sha256'])
        if source != self._source(self.recipe(source), source['identity']):
            raise ChartSelectionError('ChartCorrespondence', 'Formal source, Unit, chart provenance or C03 notation changed')
        return dict(schema='gxtxt.formal-chart.function-receipt.v1', **self.projections(source),
                    complete_source_Unit_binding_domain_notation_checked=True,
                    current_parameter_count=0,
                    source_runtime_permission_checked=False, execution_or_publication_authority=False)
