"""Project one committed Curve Fitter polynomial into a portable mathematical Function."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
from pathlib import Path
import re
import uuid

from accepted_polynomial_state_v1 import binary64, read_retained_model, retained_model, verified_model
from ast_function_notation_v1 import NOTATION, _Tree
from ast_function_semantics_v1 import OBJECT, encoded
from provider_manifest_v1 import ProviderManifest
from retained_state_transport_v1 import SCHEMA, TARGET
from unit_type_semantics_v1 import OriginalUnitAuthority, check_scalar_unit_types


PROVIDER = 'function.accepted_polynomial_v1'
FAMILY = 'gxtxt.family.accepted-polynomial'
SERIALIZER = 'gxtxt.accepted-polynomial.notation.v1'
VERSION = '1.0.0'
NUMERIC_SOURCE = 'plugins/modules/math.numeric/api/octave/gxtxt_numeric_model_query_v1.m'


def _coefficient_unit(response, predictor, power):
    """Distribute the denominator power without changing the source-unit scales."""
    if power == 0 or predictor == '1':
        return response
    factors = re.split(r'([*/])', predictor)
    result = response
    sign = 1
    for term in factors:
        if term in ('*', '/'):
            sign = -1 if term == '/' else 1
        elif term != '1':
            name, sep, exponent = term.partition('^')
            order = (int(exponent) if sep else 1) * -sign * power
            if order:
                result += ('/' if order < 0 else '*') + name
                if abs(order) != 1:
                    result += '^' + str(abs(order))
    return result


class _FitNotation(_Tree):
    def metadata(self):
        for name, domain in self.source['domains'].items():
            if domain['status'] == 'available':
                interval = domain['representation']['regions'][0]['intervals'][0]
                low = self.formatter._scalar_text(interval['lower']['value'])[1]
                high = self.formatter._scalar_text(interval['upper']['value'])[1]
                self.qualify(name + ': [' + low + ', ' + high + '] ' + domain['coordinates'][0]['unit']['unit_id']
                             + '. ' + domain['coverage']['qualified_statement'],
                             dict(kind='domain', domain_id=domain['domain_id']))
        self.qualify(self.source['metadata']['description'], dict(kind='metadata', section='metadata', pointer='/description'))
        self.qualify(self.source['inference']['reason'], dict(kind='metadata', section='inference', pointer='/reason'))


class AcceptedPolynomialFunction:
    def __init__(self, codec, catalog, metadata, declaration, authority, framework):
        if type(declaration) is not ProviderManifest or type(authority) is not OriginalUnitAuthority:
            raise ValueError('A committed polynomial requires the installed C01 and original Unit authorities.')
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
            raise ValueError('The installed accepted-fit declaration differs from its scientific owners.')
        self.binding = dict(provider_id=PROVIDER, provider_version=VERSION, family_id=FAMILY,
                            manifest_sha256=declaration.receipt()['manifest_raw_sha256'],
                            implementation_sha256=self.implementation, dependencies=dependencies,
                            required_apis=[dict(api_id=row['api_id'], minimum_version=row['minimum_api_version'], capabilities=row['capabilities'])
                                           for row in entry['required_apis']])
        self.profile = dict(id=PROVIDER, version=VERSION, profile_sha256=self.binding['manifest_sha256'])
        self.context = authority.export_source_context()
        codec._tcl.call('source', str(self.framework/'core/mathematics/source_projection_v1.tcl'))

    def projections(self, source):
        tcl = self.codec._tcl
        raw = tcl.call('::GX::MathematicalSource::project', encoded(source), OBJECT)
        return {str(k): str(tcl.call('dict', 'get', raw, k)) for k in tcl.splitlist(tcl.call('dict', 'keys', raw))}

    def _unit(self, unit):
        ref = dict(unit_id=unit, registry_context_sha256=self.context['fingerprint_sha256'], quantity_semantics='linear')
        self.authority.unit(ref)
        return ref

    def _build(self, handoff, title, identity):
        self.authority.assert_current()
        if type(title) is not str or not title.strip() or len(title) > 256:
            raise ValueError('Supply a nonempty Function title of at most 256 characters.')
        polynomial = verified_model(handoff)
        dataset, fit, axes = handoff['source'], handoff['reference'], handoff['axes']
        independent, response = axes[axes['independent_axis']], axes[axes['response_axis']]
        measured = dict(kind='canonical_dataset', id=dataset['dataset_id'], revision=dataset['revision_sha256'],
                        schema_sha256=dataset['schema_identity'], content_sha256=dataset['sha256'],
                        variable_ids=[dataset['x_variable_id'], dataset['y_variable_id']])
        # This digest identifies the accepted result record inside the generation, not the entire Workspace.
        accepted = dict(kind='provider_model', id=fit['document_id']+':'+fit['fit_curve_id'],
                        revision=fit['generation'], content_sha256=fit['provenance_sha256'])
        sources = [measured, accepted, self.numeric]
        origin = dict(kind='derived', sources=sources, method_id='retained_model_projection',
                      statement='Committed Curve Fitter result '+fit['fit_curve_id']+' from its original source observations.')
        def absent(status, reason):
            return dict(status=status, reason=reason, origin=origin)
        def symbol(name, label, role, unit):
            return dict(id=name, label=label, role=role, origin=origin, type=dict(
                kind='scalar', number_kind='real', shape=[], unit=self._unit(unit), precision_intent='binary64'))
        def domain(name, kind, bounds, meaning):
            lower, upper = bounds
            return dict(status='available', domain_id='fit.'+name, coordinate_order=['x'],
                        coordinates=[dict(symbol_id='x', unit=self._unit(independent['unit']), role='independent')],
                        frame_id='original_fit_axes', orientation=handoff['orientation'],
                        representation=dict(kind='cartesian_regions', regions=[dict(intervals=[dict(
                            symbol_id='x', lower=dict(kind='finite', value=binary64(lower)),
                            upper=dict(kind='finite', value=binary64(upper)), lower_closed=True, upper_closed=True)],
                            exclusions=[])]), coverage=dict(kind=kind, qualified_statement=meaning, sources=[measured,accepted]),
                        origin=origin)
        xu, yu = independent['unit'], response['unit']
        symbols = [symbol('x', independent['name'], 'free_input', xu), symbol('y', response['name'], 'output', yu)]
        constants = [('delta_u', 'Δu', polynomial.delta_u, xu), ('delta_v', 'Δv', polynomial.delta_v, yu)]
        if polynomial.scaled_coefficients:
            constants += [('center', 'center', polynomial.center, xu), ('scale', 'scale', polynomial.scale, xu)]
        for name, label, value, unit in constants:
            item = symbol(name, label, 'constant', unit)
            item['declared_assignment'] = dict(kind='scalar', value=binary64(value))
            symbols.append(item)
        parameters = []
        normalized_xu = str(self.authority._call('::GX::unitTclNormalizeExpression', xu))
        coefficients = polynomial.evaluated_coefficients
        for i, value in enumerate(coefficients):
            key = 'q'+str(i)
            power = len(coefficients)-1-i
            unit = yu if polynomial.scaled_coefficients else _coefficient_unit(yu, normalized_xu, power)
            symbols.append(symbol(key, key, 'parameter', unit))
            reason = ('Covariance in the reported parameter basis is retained with the original fit. '
                      'No covariance transformation into normalized Horner coordinates is asserted.'
                      if polynomial.scaled_coefficients else 'Original covariance and parameter order are retained in the fit record.')
            component = dict(component_id=key, indices=[], unit_ref=dict(symbol_id=key, logical_flat_index=0),
                             fit_role='fitted', covariance_binding=dict(kind='not_established', reason=reason))
            parameters.append(dict(symbol_id=key, declaration_role='fitted', value=dict(
                kind='scalar', value=binary64(value), component=component), constraint_node_ids=[], origin=origin))
        definition = polynomial.definition(self.operators)
        definition['retained_model'] = retained_model(self.codec, handoff, self.profile, self.numeric)
        self.catalog.validate_nodes(encoded(dict(nodes=definition['nodes'])))
        support = handoff['evaluation_domain']
        source = dict(schema='gxtxt.mathematical.function.proposal.v4', identity=deepcopy(identity), provider=deepcopy(self.binding),
                      definition=definition, symbols=symbols, constants=[dict(symbol_id=k) for k, *_ in constants],
                      parameters=parameters, domains=dict(
                          definition=domain('export','mathematical_definition',support,'Recorded physical export interval.'),
                          admitted_evaluation=domain('admitted','declared_admission',support,'Original accepted model evaluation interval.'),
                          training=domain('training','observed_axis_bounds',handoff['training_domain'],'Bounds of the eligible training observations.'),
                          requested_query_or_sample=absent('not_applicable','No new queries were requested.'),
                          held_validation=absent('not_declared','No independent held-validation domain was established by this projection.')),
                      scientific_status=dict(mathematical_class='retained_fitted_model',
                          source_precision=dict(source_exactness='approximate', representations=['binary64'],
                                                rounding_policy='original_binary_state', origin=origin),
                          evaluation_snapshot=dict(state='not_requested', reason='No scientific Job was run to recover the model.'),
                          inference_status='not_established', origin=origin),
                      inference=absent('not_established','Original training, evaluation, prediction and covariance qualifications are retained in the source fit record. No new parameter or prediction inference has been performed.'),
                      convergence=dict(claims=[]), scientific_assumptions=[], unit_context=deepcopy(self.context),
                      evaluation_policy=dict(default_action='notation_only', operations=['evaluate'], precision_intent='binary64',
                          budgets=dict(max_terms=len(coefficients), max_samples=4096, max_primitive_work=1000000,
                                       max_retained_bytes=8388608, timeout_ms=30000, cancellation_required=True),
                          assumptions=[], finite_policies=[]), provenance={},
                      metadata=dict(title=title, description='Accepted physical polynomial in its recorded evaluation order and original axis orientation.',
                                    tags=['polynomial','fitted'], references=[], origin=origin),
                      notation=None, presentation=dict(default_view='notation', intents=[]))
        view_definition = dict(definition, kind='expression_ast')
        del view_definition['retained_model']
        view = dict(source, definition=view_definition)
        check_scalar_unit_types(view, self.authority)
        source['provenance'] = dict(producer_id=PROVIDER, producer_version=VERSION, sources=sources, origin=origin,
            transformations=[dict(operation_id='retained_model_projection', operation_version=VERSION,
                                  implementation_sha256=self.implementation, inputs=sources,
                                  result_definition_sha256=self.projections(source)['source_definition_sha256'],
                                  qualification='retained_model_projection')])
        view['provenance'] = source['provenance']
        ids = self.projections(source)
        notation = _FitNotation(self, view).build()
        notation.update(serializer=dict(id=SERIALIZER, version=VERSION, implementation_sha256=self.implementation),
                        qualification='Original accepted polynomial with its physical axis translation and recorded evaluation basis.',
                        **{k:ids[k] for k in ('source_definition_sha256','source_projection_id','source_view_sha256')})
        source['notation'] = notation
        return source

    def construct(self, handoff, title):
        result = self._build(handoff, title, dict(instance_id=str(uuid.uuid4()), scientific_revision=1))
        self.validate(result)
        return result

    def _handoff(self, source):
        return read_retained_model(self.codec, self.catalog, source['definition']['retained_model'],
                                   self.rows[SCHEMA]['sha256'], self.rows[TARGET]['sha256'], self.profile, self.numeric)

    def recipe(self, source):
        return dict(reference=self._handoff(source)['reference'], title=source['metadata']['title'])

    def validate(self, source):
        self.authority.check_source_context(source['unit_context'])
        self.catalog.validate_document(encoded(source), OBJECT, self.rows[OBJECT]['sha256'])
        self.catalog.validate_document(encoded(source['notation']), NOTATION, self.rows[NOTATION]['sha256'])
        expected = self._build(self._handoff(source), source['metadata']['title'], source['identity'])
        if source != expected:
            raise ValueError('The accepted fit no longer matches its recorded model, units, notation or source.')
        self.authority.assert_current()
        return dict(**self.projections(source), mathematical_dataset_admission=False,
                    source_unit_binding_domain_notation_checked=True)

    def validate_custody(self, source, live_handoff):
        if source != self._build(live_handoff, source['metadata']['title'], source['identity']):
            raise ValueError('The current committed fit differs from the retained Function source.')
