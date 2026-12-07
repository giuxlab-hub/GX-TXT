"""Readable inspection of the original formal pulse Function in the native Viewer."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import json

from laplace_pulse_notation_v1 import (
    LINEAR_EXPRESSION, OBJECT_SCHEMA, SOURCE_SCHEMA, serializer_identity, unit_anchor, unit_label,
)
from notation_compiler_v1 import Compiler


def inspection(source, identities, codec, framework):
    if (source.get('schema') != SOURCE_SCHEMA or identities.get('object_schema_id') != OBJECT_SCHEMA
            or identities.get('mathematical_admission') is not False
            or source['notation']['serializer'] != serializer_identity(framework)
            or any(source['notation'][key] != identities[key] for key in (
                'source_definition_sha256', 'source_projection_id', 'source_view_sha256'))):
        raise ValueError('Expected the original pulse source and its verified C03 presentation')

    formatter = Compiler(codec, framework)
    symbols = {symbol['id']: symbol for symbol in source['symbols']}
    sections, provenance = [], []

    def metadata(section, pointer):
        return dict(kind='metadata', section=section, pointer=pointer)

    def row(label, value, anchor):
        if type(value) is not str or len((label + value).encode('utf-8')) > 16384:
            raise ValueError('Pulse inspection row exceeds the readable text profile')
        return dict(label=label, value=value, source_anchor=anchor)

    def section(title, rows, destination=sections):
        destination.append(dict(title=title, rows=rows))

    definition = source['definition']
    root = definition['root_node_id']
    definition_anchor = dict(kind='definition_node', node_id=root, root_node_id=root, child_path=[])
    integral = definition['binders'][0]['semantics']
    domain = source['domains']['definition']
    integration = source['domains']['integration']
    claim = source['convergence']['claims'][0]['claim']

    def domain_row(title, value):
        return row(title, value['coverage']['qualified_statement'],
                   dict(kind='domain', domain_id=value['domain_id']))

    section('Formal unilateral Laplace transform', [
        row('Definition', LINEAR_EXPRESSION, definition_anchor),
        domain_row('Integration interval [0, T]', integration),
        row('Integration measure', 'dt in ' + unit_label(source, integral['measure_unit']),
            dict(kind='definition_field', pointer='/binders/0/semantics/measure_unit')),
        domain_row('Complex definition domain', domain),
        row('Region of convergence', claim['domain']['coverage']['qualified_statement'],
            metadata('convergence', '/claims/0/claim/domain')),
    ])

    section('Analytic convergence', [
        row('Classification', claim['classification'] + ' · ' + claim['spatial_mode'] + ' · ' + claim['term_mode'],
            metadata('convergence', '/claims/0/claim')),
        *[row('Proof', entry['statement'], metadata('convergence', f'/claims/0/claim/evidence/{index}/statement'))
          for index, entry in enumerate(claim['evidence'])],
    ])

    roles = {'free_input': 'Independent input', 'output': 'Output', 'constant': 'Declared constant'}
    section('Symbols and Units', [
        row(symbol['label'],
            roles.get(symbol['role'], 'Bound integration variable') + ' · ' +
            symbol['type']['number_kind'] + ' · ' + unit_label(source, symbol['type']['unit']),
            unit_anchor(symbol['id'])) for symbol in source['symbols']
    ])
    section('Current declared constants', [
        row(symbol['label'], formatter._scalar_text(symbol['declared_assignment']['value'])[1] +
            ' · ' + unit_label(source, symbol['type']['unit']),
            dict(kind='constant', symbol_id=symbol['id']))
        for symbol in (symbols[constant['symbol_id']] for constant in source['constants'])
    ])

    section('Scientific qualifications', [
        row(label, assumption['statement'], metadata('scientific_assumptions', f'/{index}/statement'))
        for index, (label, assumption) in enumerate(zip(
            ('Rectangular pulse', 'Formula away from the origin', 'Removable value at s = 0'),
            source['scientific_assumptions'], strict=True))
    ])
    status = source['scientific_status']
    precision = status['source_precision']
    snapshot = status['evaluation_snapshot']
    section('Scientific status', [
        row('Origin', status['origin']['statement'], metadata('scientific_status', '/origin/statement')),
        row('Source precision', precision['source_exactness'].replace('_', ' ') + ' · ' +
            ', '.join(precision['representations']) + ' · ' + precision['rounding_policy'].replace('_', ' '),
            metadata('scientific_status', '/source_precision')),
        row('Evaluation', snapshot['reason'], metadata('scientific_status', '/evaluation_snapshot/reason')),
        row('Inference', source['inference']['reason'], metadata('inference', '/reason')),
    ])
    section('Domain availability', [
        row(label, source['domains'][slot]['reason'], metadata('domains', '/' + slot))
        for label, slot in (('Admitted evaluation', 'admitted_evaluation'),
                            ('Requested query or sample', 'requested_query_or_sample'),
                            ('Training observations', 'training'),
                            ('Held validation observations', 'held_validation'))
    ])

    original = source['provenance']
    section('Origin', [
        row('Title', source['metadata']['title'], metadata('metadata', '/title')),
        row('Description', source['metadata']['description'], metadata('metadata', '/description')),
        row('Declaration', original['origin']['statement'], metadata('provenance', '/origin/statement')),
        row('Producer', original['producer_id'] + ' · version ' + original['producer_version'],
            metadata('provenance', '/producer_id')),
    ], provenance)
    if original['sources']:
        section('Scientific sources', [
            row(item['kind'], item['id'] + ' · revision ' + item['revision'],
                metadata('provenance', f'/sources/{index}'))
            for index, item in enumerate(original['sources'])
        ], provenance)
    if original['transformations']:
        section('Transformations', [
            row(item['operation_id'], item['operation_version'] + ' · ' + item['qualification'],
                metadata('provenance', f'/transformations/{index}'))
            for index, item in enumerate(original['transformations'])
        ], provenance)

    result = dict(schema='gxtxt.function_inspection_presentation.v1', source_identities=deepcopy(identities),
                  sections=sections, provenance_sections=provenance, parameter_values=[], mathematical_admission=False)
    if (sum(len(entry['rows']) for entry in (*sections, *provenance)) > 512
            or len(json.dumps(result, ensure_ascii=False).encode('utf-8')) > 1048576):
        raise ValueError('Pulse inspection exceeds the readable row or byte profile')
    return result
