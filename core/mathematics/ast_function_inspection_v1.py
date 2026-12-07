"""Readable declared AST source fields after original Function read admission.

This is a bounded presentation projection, never a scientific admission,
evaluation, fitting result, convergence proof or replacement Dataset owner.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import json
import re
import tkinter
from pathlib import Path

from notation_compiler_v1 import Compiler


def inspection(source, identities, codec, framework):
    if (source.get('schema') != 'gxtxt.mathematical.function.proposal.v4'
            or source.get('definition', {}).get('kind') != 'expression_ast'
            or source.get('notation', {}).get('serializer', {}).get('id') != 'gxtxt.ast-function.notation.v1'):
        raise ValueError('Unsupported declared Function inspection source')
    formatter = Compiler(codec, Path(framework))
    symbols = {row['id']: row for row in source['symbols']}
    units = {row['unit_id']: row['original_definition'] for row in source['unit_context']['definitions']}
    sections, provenance, parameters = [], [], []
    row_count = 0

    def row(label, value, anchor=None):
        nonlocal row_count
        if type(label) is not str or type(value) is not str or len((label+value).encode('utf-8')) > 16384:
            raise ValueError('Function inspection row exceeds its bounded text profile')
        row_count += 1
        if row_count > 512:raise ValueError('Function inspection exceeds512 readable rows')
        result = dict(label=label, value=value)
        if anchor is not None:result['source_anchor'] = deepcopy(anchor)
        return result

    def section(title, values, target=sections):
        target.append(dict(title=title, rows=values))

    def scalar(value):
        return formatter._scalar_text(value)[1]

    derived_units = set()
    grammar = None

    def unit_text(unit):
        nonlocal grammar
        identity = unit['unit_id']
        if type(identity) is not str or unit['registry_context_sha256'] != source['unit_context']['fingerprint_sha256']:
            raise ValueError('Inspection Unit differs from the admitted original source')
        if identity in units:
            label = units[identity]['label']
            return label+' ('+identity+')' if label and label != identity else identity
        # Compare original constituent definitions before displaying a derived Unit.
        provider = source['provider']['provider_id']
        coherent_quantity = provider == 'function.quantity_real_ast_v1' and identity == 'V/s'
        if ((provider != 'function.variational_quadratic_v1' and not coherent_quantity)
                or source['provider']['provider_version'] != '1.0.0'
                or unit.get('quantity_semantics') != 'linear'
                or len(identity) > 128 or not re.fullmatch(r'[A-Za-z]+(?:\^[+-]?[0-9]{1,2})?(?:[*/][A-Za-z]+(?:\^[+-]?[0-9]{1,2})?)+', identity)):
            raise ValueError('Inspection Unit differs from the admitted original source')
        if identity in derived_units:
            return identity
        if grammar is None:
            grammar = tkinter.Tcl()
            for filename in ('scientific_plot_framework_api_v1.tcl', 'unit_registry_api_v1.tcl'):
                grammar.call('source', str(Path(framework)/'core/tcl'/filename))
        for symbol in set(re.findall(r'[A-Za-z]+', identity)):
            original = units.get(symbol)
            actual = grammar.call('::GX::unitRegistryDefinition', symbol)
            if (original is None or original['conversion_kind'] != 'intrinsic'
                    or any(str(grammar.call('format','%s',grammar.call('dict','get',actual,key))) != value
                           for key,value in original.items())):
                raise ValueError('Inspection Unit constituent differs from its admitted original definition')
        try:
            plan = grammar.call('::GX::unitRegistryRationalPowerPlan', identity, 1, 1)
            if coherent_quantity and (float(grammar.call('dict','get',plan,'argument_to_base_scale')) != 1
                    or float(grammar.call('dict','get',plan,'argument_offset')) != 0):
                raise ValueError('Inspection Unit lacks its original coherent quantity plan')
        except tkinter.TclError as error:
            raise ValueError('Inspection Unit has no original homogeneous arithmetic plan') from error
        derived_units.add(identity)
        return identity

    def symbol_type(symbol):
        typ = symbol['type']
        if typ['kind'] == 'boolean':return 'Boolean'
        if typ['kind'] != 'scalar':raise ValueError('Unsupported declared Function Symbol type')
        return typ['number_kind']+' · '+unit_text(typ['unit'])

    def meta(section, pointer):
        return dict(kind='metadata', section=section, pointer=pointer)

    roles = {'free_input': 'Independent input', 'output': 'Output', 'bound_index': 'Bound index',
             'constant': 'Constant', 'parameter': 'Parameter'}
    section('Symbols and Units', [row(symbol['label']+' ['+symbol['id']+']',
        roles[symbol['role']]+' · '+symbol_type(symbol), dict(kind='symbol', symbol_id=symbol['id']))
        for symbol in source['symbols']])
    section('Input coordinates', [row('Coordinate '+str(index+1),
        symbols[identity]['label']+' ['+identity+'] · '+symbol_type(symbols[identity]),
        dict(kind='symbol', symbol_id=identity)) for index, identity in enumerate(source['domains']['definition']['coordinate_order'])])
    values = []
    for parameter in source['parameters']:
        identity = parameter['symbol_id'];symbol = symbols[identity];value = parameter['value']
        if value['kind'] != 'scalar':raise ValueError('Unsupported declared Parameter value')
        component = value['component']
        if component['unit_ref'] != dict(symbol_id=identity, logical_flat_index=0):
            raise ValueError('Parameter component Unit binding differs from its admitted Symbol')
        anchor = dict(kind='parameter_component', symbol_id=identity, component_id=component['component_id'])
        text = scalar(value['value'])
        values.append(row(symbol['label']+' ['+identity+']', text+' · '+symbol_type(symbol)+' · '+parameter['declaration_role'], anchor))
        covariance = component['covariance_binding']
        if covariance['kind'] != 'not_applicable':raise ValueError('Declared Parameters cannot invent fitted uncertainty')
        values.append(row(symbol['label']+' uncertainty', 'Not applicable: '+covariance['reason'], anchor))
        parameters.append(dict(symbol_id=identity, component_id=component['component_id'], scalar=deepcopy(value['value']),
            exact_text=text, unit_id=symbol['type']['unit']['unit_id'], source_target=deepcopy(anchor)))
    section('Current fixed parameters', values or [row('Parameters', 'No Parameters declared')])
    values = []
    for constant in source['constants']:
        identity = constant['symbol_id'];symbol = symbols[identity];assignment = symbol['declared_assignment']
        if assignment['kind'] == 'scalar':text = scalar(assignment['value'])
        elif assignment['kind'] == 'boolean' and type(assignment['value']) is bool:
            text = 'true' if assignment['value'] else 'false'
        else:raise ValueError('Unsupported declared Constant value')
        values.append(row(symbol['label']+' ['+identity+']', text+' · '+symbol_type(symbol), dict(kind='constant', symbol_id=identity)))
    section('Constants', values or [row('Constants', 'No Constants declared')])

    def domain_rows(domain, anchor):
        if domain['status'] != 'available':
            return [row('Coverage', domain['status'].replace('_', ' ').capitalize()+': '+domain['reason'], anchor)]
        if domain['representation']['kind'] != 'cartesian_regions':
            raise ValueError('Unsupported declared readable domain representation')
        values = [row('Coordinate order', ', '.join(domain['coordinate_order']), anchor),
                  row('Frame', domain['frame_id']+' · '+domain['orientation'], anchor)]
        for ordinal, region in enumerate(domain['representation']['regions']):
            if region['exclusions']:raise ValueError('Readable domain exclusions require their exact formatter')
            for interval in region['intervals']:
                def bound(value):
                    if value['kind'] == 'finite':return scalar(value['value'])
                    if value['kind'] in ('negative_infinity', 'positive_infinity'):return value['kind'].replace('_', ' ')
                    raise ValueError('Unsupported domain bound')
                identity = interval['symbol_id'];symbol = symbols[identity]
                text = ('[' if interval['lower_closed'] else '(')+bound(interval['lower'])+', '+bound(interval['upper'])+(']' if interval['upper_closed'] else ')')
                if symbol['type']['number_kind'] == 'integer':text += ' intersect integers'
                values.append(row(symbol['label']+' · region '+str(ordinal+1), text+' · '+symbol_type(symbol),
                    dict(kind='domain', domain_id=domain['domain_id'])))
        coverage = domain['coverage']
        values.append(row('Qualification', coverage['kind']+': '+coverage['qualified_statement'], anchor))
        return values

    for name, title in [('definition', 'Definition'), ('admitted_evaluation', 'Admitted evaluation'),
                        ('requested_query_or_sample', 'Requested query or sample'), ('training', 'Training observations'),
                        ('held_validation', 'Held validation observations')]:
        section(title+' domain', domain_rows(source['domains'][name], meta('domains', '/'+name)))
    policies = []
    for index, entry in enumerate(source['evaluation_policy']['finite_policies']):
        anchor = meta('evaluation_policy', '/finite_policies/'+str(index));policy = entry['policy'];bounds = policy['range']
        policies.append(row(entry['policy_id'], 'Binder '+entry['binder_id']+' · start '+scalar(bounds['lower'])+
            ' · stop '+scalar(bounds['upper'])+' · step '+scalar(bounds['step'])+' · '+
            ('start included' if bounds['lower_inclusive'] else 'start excluded')+' · '+
            ('stop included' if bounds['upper_inclusive'] else 'stop excluded'), anchor))
        policies.append(row('Term and empty-range policy', str(policy['term_count'])+' terms · '+policy['empty_range_policy'], anchor))
        if 'empty_identity' in policy:
            identity = policy['empty_identity']
            policies.append(row('Empty sum identity', scalar(identity['value'])+' · '+unit_text(identity['unit']), anchor))
        traversal = policy['traversal'];text = traversal['direction']+' · '+traversal['order_policy']
        if traversal['order_policy'] == 'explicit_permutation':text += ' · '+', '.join(scalar(v) for v in traversal['permutation'])
        policies.append(row('Traversal', text, anchor))
        accumulation = policy['accumulation']
        policies.append(row('Declared accumulation intent', ' · '.join(accumulation[key] for key in
            ('owner_operation_id', 'owner_version', 'method', 'precision', 'nonfinite_policy', 'overflow_policy', 'cancellation_policy'))+
            ' · no execution authority implied', anchor))
    section('Finite policies', policies or [row('Finite policies', 'No finite policies declared')])
    convergence = []
    for index, entry in enumerate(source['convergence']['claims']):
        anchor = meta('convergence', '/claims/'+str(index));value = entry['claim'];scope = entry['scope']
        convergence.append(row(entry['claim_id'], value['classification']+' · '+scope['kind']+' · '+
            ', '.join(key+'='+text for key, text in scope.items() if key != 'kind'), anchor))
        convergence.append(row('Modes', value['spatial_mode']+' · '+value['term_mode'], anchor))
        convergence.extend(domain_rows(value['domain'], anchor))
        for assumption in value['assumptions']:convergence.append(row('Convergence assumption', assumption, anchor))
        for evidence in value['evidence']:
            convergence.append(row('Convergence evidence', evidence['kind']+' · '+evidence['method_id']+' · '+evidence['statement'], anchor))
        assessment = value['error_assessment']
        if assessment['kind'] != 'unavailable':raise ValueError('Unsupported declared error assessment')
        convergence.append(row('Error assessment unavailable', assessment['reason'], anchor))
    section('Convergence', convergence or [row('Convergence', 'No convergence claim declared')])
    section('Assumptions', [row(value['id'], value['statement']+(' · domain '+value['domain_id'] if 'domain_id' in value else ''),
        meta('scientific_assumptions', '/'+str(index))) for index, value in enumerate(source['scientific_assumptions'])] or
        [row('Declared assumptions', 'No scientific assumptions declared')])
    status = source['scientific_status'];precision = status['source_precision'];snapshot = status['evaluation_snapshot']
    section('Scientific status', [row('Origin', status['origin']['statement']),
        row('Model class', status['mathematical_class'].replace('_', ' ')),
        row('Source precision', precision['source_exactness']+' · '+', '.join(precision['representations'])+' · '+precision['rounding_policy']),
        row('Displayed values', 'Exact stored representations; physical exactness and numerical accuracy are separate questions.'),
        row('Evaluation', snapshot['state']+': '+snapshot['reason']),
        row('Inference', source['inference']['status']+': '+source['inference']['reason'])])
    p = source['provenance'];metadata = source['metadata']
    section('Origin', [row('Title', metadata['title']), row('Description', metadata['description']),
        row('Declaration', p['origin']['statement']), row('Producer', p['producer_id']+' · version '+p['producer_version'])], provenance)
    section('Scientific sources', [row(reference['kind'], reference['id']+' · revision '+reference['revision'],
        meta('provenance', '/sources/'+str(index))) for index, reference in enumerate(p['sources'])] or
        [row('Sources', 'No scientific sources declared')], provenance)
    section('Transformations', [row(value['operation_id'], 'Version '+value['operation_version']+' · '+value['qualification'],
        meta('provenance', '/transformations/'+str(index))) for index, value in enumerate(p['transformations'])] or
        [row('Transformations', 'No transformations declared')], provenance)
    result = dict(schema='gxtxt.function_inspection_presentation.v1', source_identities=deepcopy(identities),
        sections=sections, provenance_sections=provenance, parameter_values=parameters, mathematical_admission=False)
    if len(json.dumps(result, ensure_ascii=False).encode('utf-8')) > 1048576:
        raise ValueError('Readable Function inspection exceeds1MiB')
    return result
