"""Project authenticated Curve Fitter PCHIP state into a read-only Function."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
from pathlib import Path
import json
import math
import struct

from accepted_polynomial_state_v1 import _block, binary64, original_fields
from accepted_polynomial_function_v1 import AcceptedPolynomialFunction, _FitNotation
from ast_function_notation_v1 import NOTATION
from ast_function_semantics_v1 import OBJECT, encoded
from provider_manifest_v1 import ProviderManifest
from retained_state_transport_v1 import PROJECTION, SCHEMA, TARGET, RetainedState
from unit_type_semantics_v1 import OriginalUnitAuthority

PROVIDER = 'function.accepted_pchip_v1'
FAMILY = 'gxtxt.family.accepted-pchip'
SERIALIZER = 'gxtxt.accepted-pchip.notation.v1'
VERSION = '1.0.0'
HANDOFF = 'gxtxt.curve_fit.pchip_function_handoff.v1'
NUMERIC_SOURCE = 'plugins/modules/math.numeric/api/octave/gxtxt_numeric_model_query_v1.m'
MAX_HANDOFF = 1048576
MAX_KNOTS = 16384


def _real(value):
    if type(value) not in (float, int) or not math.isfinite(value) or float(value) != value:
        raise ValueError('The retained spline requires an exact finite binary64 value.')
    return float(value)


def decode_handoff(raw):
    if type(raw) is not bytes or not 1 <= len(raw) <= MAX_HANDOFF:
        raise ValueError('The committed PCHIP handoff exceeds its 1 MiB transport limit.')
    handoff = json.loads(raw.decode('utf-8'), object_pairs_hook=original_fields)
    if type(handoff) is not dict or handoff.get('schema') != HANDOFF:
        raise ValueError('Expected an authenticated committed Curve Fitter PCHIP handoff.')
    return handoff


def verified_state(handoff):
    model = handoff['model']
    text = model['state_json']
    raw = text.encode('utf-8')
    if (model['name'] != 'pchip' or len(raw) > MAX_HANDOFF
            or sha256(raw).hexdigest() != model['state_sha256']):
        raise ValueError('The original Numeric PCHIP state differs from its digest.')
    state = json.loads(raw, object_pairs_hook=original_fields)
    if (type(state) is not dict or set(state) != {
            'model', 'parametric', 'source_x', 'source_y', 'extrapolation', 'parameters', 'input_order', 'source_count'}
            or state['model'] != 'pchip' or state['parametric'] is not False
            or state['extrapolation'] != 'error' or state['parameters'] != []):
        raise ValueError('The accepted fit is outside the registered Numeric PCHIP state profile.')
    if type(state['source_x']) is not list or type(state['source_y']) is not list:
        raise ValueError('The original Numeric PCHIP knot and ordinate arrays are required.')
    knots = tuple(map(_real, state['source_x']))
    values = tuple(map(_real, state['source_y']))
    order = state['input_order']
    n = len(knots)
    if (not 3 <= n <= MAX_KNOTS or len(values) != n
            or type(state['source_count']) is not int or state['source_count'] != n
            or any(a >= b for a, b in zip(knots, knots[1:]))
            or type(order) is not list or len(order) != n
            or any(type(item) is not int for item in order)
            or sorted(order) != list(range(1, n + 1))):
        raise ValueError('The retained PCHIP state requires ordered distinct knots, paired ordinates and the original permutation.')
    reference, producer = handoff['reference'], handoff['producer']
    if (reference['schema'] != 'gxtxt.fit_result_ref.v1' or producer['module_id'] != 'viewer.dataset_curve_fit'
            or producer['workspace_id'] != reference['document_id']
            or any(producer[key] != reference[key] for key in ('generation', 'fit_curve_id', 'provenance_sha256'))):
        raise ValueError('The handoff does not identify one committed fit and Workspace generation.')
    axes, source = handoff['axes'], handoff['source']
    orientation = {'y_of_x': ('x', 'y'), 'x_of_y': ('y', 'x')}.get(handoff['orientation'])
    if orientation != (axes['independent_axis'], axes['response_axis']):
        raise ValueError('The recorded coordinate orientation differs from the physical axes.')
    deltas = (_real(model['delta_u']), _real(model['delta_v']))
    for coord, axis, delta in zip(('u', 'v'), orientation, deltas):
        physical = axes[axis]
        variable, unit = physical['variable_id'], physical['unit']
        translated = handoff['evidence']['translation'][coord]
        if (source[axis + '_variable_id'] != variable or physical['descriptor']['variable_id'] != variable
                or physical['descriptor']['unit'] != unit or translated['physical_axis'] != axis
                or translated['variable_id'] != variable or translated['unit'] != unit
                or binary64(translated['delta']) != binary64(delta)):
            raise ValueError('The recorded source Variable, Unit or translation differs from its physical axis.')
    training, evaluation = (tuple(map(_real, handoff[key])) for key in ('training_domain', 'evaluation_domain'))
    if (len(training) != 2 or len(evaluation) != 2
            or not training[0] <= evaluation[0] < evaluation[1] <= training[1]
            or tuple(value + deltas[0] for value in training) != (knots[0], knots[-1])):
        raise ValueError('The original PCHIP domain must follow its retained knot envelope.')
    return knots, values, order, deltas


def retained_model(codec, handoff, profile, numeric):
    knots, values, order, deltas = verified_state(handoff)
    raw = json.dumps(handoff, ensure_ascii=False, allow_nan=False, sort_keys=True,
                     separators=(',', ':')).encode('utf-8')
    if len(raw) > MAX_HANDOFF:
        raise ValueError('The original PCHIP handoff exceeds its 1 MiB transport limit.')
    blocks = [_block('handoff', raw, 'uint8', len(raw))]
    fields = [dict(name='handoff', value=dict(kind='character_array', block_id='handoff'))]
    for name, values, dtype, format_code in (
            ('source_x', knots, 'binary64', 'd'), ('source_y', values, 'binary64', 'd'),
            ('input_order', order, 'uint32', 'I'), ('translation', deltas, 'binary64', 'd')):
        blocks.append(_block(name, struct.pack(f'<{len(values)}{format_code}', *values), dtype, len(values)))
        fields.append(dict(name=name, value=dict(kind='numeric_array', block_id=name)))
    tree = dict(kind='scalar_struct', fields=fields)
    projection = dict(projection=PROJECTION, state=tree,
                      blocks=[{key: value for key, value in row.items() if key != 'chunks'} for row in blocks])
    return dict(schema='gxtxt.complete_retained_state.proposal.v1', state_profile=profile,
                construction_status='accepted_fit_requires_provenance',
                owner=dict(api_id='NUMERIC_API_v1', evaluate_operation_id='model_query',
                           restore=dict(kind='owner_restore', operation_id='model_state_decode'),
                           implementation_source=numeric),
                dependencies=[dict(dependency_id='numeric.model_query', role='numeric_owner', source=numeric)],
                state=tree, blocks=blocks, total_decoded_byte_count=sum(row['decoded_byte_count'] for row in blocks),
                state_projection_sha256=codec.digest_value(projection))


class _PchipNotation(_FitNotation):
    def expression(self, identity, path):
        source = self.definition_nodes[identity]
        if source['operator_id'] == 'gxtxt.math.retained.reference.v2':
            return self.text('PCHIP', self.anchor(identity, path), role='source_label')
        if source['operator_id'] == 'gxtxt.math.retained.apply.v1':
            primary = self.anchor(identity, path)
            function, argument = [self.expression(child, path+[i]) for i, child in enumerate(source['children'])]
            return self.node('application', dict(function_id=function[0], arguments=[argument[0]]),
                             primary, function[1]+'('+argument[1]+')', function[2]+'('+argument[2]+')')
        return super().expression(identity, path)


class AcceptedPchipFunction(AcceptedPolynomialFunction):
    """Reuse the fixed accepted-fit custody and scalar Function projection owners."""

    def __init__(self, codec, catalog, metadata, declaration, authority, framework):
        if type(declaration) is not ProviderManifest or type(authority) is not OriginalUnitAuthority:
            raise ValueError('A committed spline requires its installed provider and original Unit authorities.')
        self.codec, self.catalog, self.authority, self.framework = codec, catalog, authority, Path(framework)
        self.rows = {row['schema_id']: row for row in metadata['schemas']}
        self.operators = {row['operator_id']: row['schema_sha256'] for row in metadata['operators']}
        for identity in (OBJECT, NOTATION, SCHEMA, TARGET):
            catalog.resolve_document_reference(identity, self.rows[identity]['sha256'])
        self.implementation = sha256(Path(__file__).read_bytes()).hexdigest()
        self.numeric = dict(kind='provider_model', id='NUMERIC_API_v1', revision='model-query.v1',
                            content_sha256=sha256((self.framework/NUMERIC_SOURCE).read_bytes()).hexdigest())
        entry = declaration.declaration()
        dependencies = [row['reference'] for row in entry['pinned_dependencies']]
        if (entry['provider_id'] != PROVIDER or entry['family_id'] != FAMILY or entry['provider_version'] != VERSION
                or entry['implementation_sha256'] != self.implementation or self.numeric not in dependencies
                or entry['notation']['serializer_id'] != SERIALIZER
                or entry['notation']['serializer_source_sha256'] != self.implementation):
            raise ValueError('The installed PCHIP declaration differs from its scientific owners.')
        self.binding = dict(provider_id=PROVIDER, provider_version=VERSION, family_id=FAMILY,
                            manifest_sha256=declaration.receipt()['manifest_raw_sha256'],
                            implementation_sha256=self.implementation, dependencies=dependencies,
                            required_apis=[dict(api_id=row['api_id'], minimum_version=row['minimum_api_version'],
                                                capabilities=row['capabilities']) for row in entry['required_apis']])
        self.profile = dict(id=PROVIDER, version=VERSION, profile_sha256=self.binding['manifest_sha256'])
        self.context = authority.export_source_context()
        codec._tcl.call('source', str(self.framework/'core/mathematics/source_projection_v1.tcl'))

    def _build(self, handoff, title, identity):
        self.authority.assert_current()
        if type(title) is not str or not title.strip() or len(title) > 256:
            raise ValueError('Supply a nonempty Function title of at most 256 characters.')
        model = retained_model(self.codec, handoff, self.profile, self.numeric)
        dataset, fit, axes = handoff['source'], handoff['reference'], handoff['axes']
        independent, response = axes[axes['independent_axis']], axes[axes['response_axis']]
        xu, yu = independent['unit'], response['unit']
        measured = dict(kind='canonical_dataset', id=dataset['dataset_id'], revision=dataset['revision_sha256'],
                        schema_sha256=dataset['schema_identity'], content_sha256=dataset['sha256'],
                        variable_ids=[dataset['x_variable_id'], dataset['y_variable_id']])
        accepted = dict(kind='provider_model', id=fit['document_id']+':'+fit['fit_curve_id'],
                        revision=fit['generation'], content_sha256=fit['provenance_sha256'])
        sources = [measured, accepted, self.numeric]
        origin = dict(kind='derived', sources=sources, method_id='retained_model_projection',
                      statement='Committed Curve Fitter PCHIP '+fit['fit_curve_id']+' from its original observations.')

        def absent(status, reason):
            return dict(status=status, reason=reason, origin=origin)

        def symbol(name, label, role, unit):
            return dict(id=name, label=label, role=role, origin=origin,
                        type=dict(kind='scalar', number_kind='real', shape=[], unit=self._unit(unit),
                                  precision_intent='binary64'))

        def domain(name, kind, bounds, meaning):
            lower, upper = bounds
            return dict(status='available', domain_id='fit.'+name, coordinate_order=['x'],
                        coordinates=[dict(symbol_id='x', unit=self._unit(xu), role='independent')],
                        frame_id='original_fit_axes', orientation=handoff['orientation'],
                        representation=dict(kind='cartesian_regions', regions=[dict(intervals=[dict(
                            symbol_id='x', lower=dict(kind='finite', value=binary64(lower)),
                            upper=dict(kind='finite', value=binary64(upper)), lower_closed=True, upper_closed=True)],
                            exclusions=[])]), coverage=dict(kind=kind, qualified_statement=meaning,
                                                           sources=[measured, accepted]), origin=origin)

        def node(identity, operation, children=(), **attributes):
            operator = 'gxtxt.math.'+operation
            return dict(id=identity, operator_id=operator, operator_schema_sha256=self.operators[operator],
                        children=list(children), attributes=attributes)

        symbols = [symbol('x', independent['name'], 'free_input', xu),
                   symbol('y', response['name'], 'output', yu)]
        for key, label, unit in [('delta_u', 'Δu', xu), ('delta_v', 'Δv', yu)]:
            row = symbol(key, label, 'constant', unit)
            row['declared_assignment'] = dict(kind='scalar', value=binary64(handoff['model'][key]))
            symbols.append(row)
        nodes = [node('x', 'symbol.reference.v1', symbol_id='x'),
                 node('du', 'constant.reference.v1', symbol_id='delta_u'),
                 node('dv', 'constant.reference.v1', symbol_id='delta_v'),
                 node('translated', 'arithmetic.add.v1', ('x', 'du')),
                 node('spline', 'retained.reference.v2', state_projection_sha256=model['state_projection_sha256']),
                 node('interpolate', 'retained.apply.v1', ('spline', 'translated'), extrapolation='error'),
                 node('response', 'arithmetic.subtract.v1', ('interpolate', 'dv'))]
        definition = dict(kind='retained_numeric_model', root_node_id='response', nodes=nodes, binders=[],
                          output_symbol_ids=['y'], retained_model=model)
        self.catalog.validate_nodes(encoded(dict(nodes=nodes)))
        support = handoff['evaluation_domain']
        source = dict(schema='gxtxt.mathematical.function.proposal.v4', identity=deepcopy(identity),
                      provider=deepcopy(self.binding), definition=definition, symbols=symbols, parameters=[],
                      constants=[dict(symbol_id=key) for key in ('delta_u', 'delta_v')],
                      domains=dict(definition=domain('knots', 'mathematical_definition', handoff['training_domain'],
                                                     'Closed original physical knot envelope.'),
                                   admitted_evaluation=domain('admitted', 'declared_admission', support,
                                                               'Closed original accepted export interval.'),
                                   training=domain('training', 'observed_axis_bounds', handoff['training_domain'],
                                                   'Bounds of the eligible interpolation observations.'),
                                   requested_query_or_sample=absent('not_applicable', 'No new queries were requested.'),
                                   held_validation=absent('not_declared', 'No held-validation domain was established.')),
                      scientific_status=dict(mathematical_class='retained_fitted_model',
                          source_precision=dict(source_exactness='approximate', representations=['binary64'],
                              rounding_policy='original_binary_state', origin=origin),
                          evaluation_snapshot=dict(state='not_requested', reason='Evaluation uses the saved Numeric spline.'),
                          inference_status='not_established', origin=origin),
                      inference=absent('not_established', 'The original interpolation qualifications are retained in the accepted fit.'),
                      convergence=dict(claims=[]), scientific_assumptions=[], unit_context=deepcopy(self.context),
                      evaluation_policy=dict(default_action='notation_only', operations=['evaluate'],
                          precision_intent='binary64', budgets=dict(max_terms=MAX_KNOTS, max_samples=4096,
                          max_primitive_work=2000000, max_retained_bytes=8388608, timeout_ms=30000,
                          cancellation_required=True), assumptions=[], finite_policies=[]),
                      metadata=dict(title=title, description='Shape-preserving piecewise cubic interpolation from the original Numeric knots and ordinates.',
                                    tags=['PCHIP', 'spline', 'interpolation'], references=[], origin=origin),
                      provenance={}, notation=None, presentation=dict(default_view='notation', intents=[]))
        source['provenance'] = dict(producer_id=PROVIDER, producer_version=VERSION, sources=sources, origin=origin,
            transformations=[dict(operation_id='retained_model_projection', operation_version=VERSION,
                                  implementation_sha256=self.implementation, inputs=sources,
                                  result_definition_sha256=self.projections(source)['source_definition_sha256'],
                                  qualification='retained_model_projection')])
        view = dict(source, definition={key: value for key, value in definition.items() if key != 'retained_model'})
        view['definition']['kind'] = 'expression_ast'
        ids = self.projections(source)
        notation = _PchipNotation(self, view).build()
        notation.update(serializer=dict(id=SERIALIZER, version=VERSION, implementation_sha256=self.implementation),
                        qualification='Original Numeric PCHIP interpolation with original physical coordinate translations.',
                        **{key: ids[key] for key in ('source_definition_sha256', 'source_projection_id', 'source_view_sha256')})
        source['notation'] = notation
        return source

    def _handoff(self, source):
        stored = source['definition']['retained_model']
        transport = RetainedState(self.codec, self.catalog, encoded(stored),
                                  self.rows[SCHEMA]['sha256'], self.rows[TARGET]['sha256'])
        handoff = decode_handoff(transport.block_bytes('handoff'))
        if retained_model(self.codec, handoff, self.profile, self.numeric) != stored:
            raise ValueError('The original PCHIP fit and its retained scientific projection disagree.')
        return handoff
