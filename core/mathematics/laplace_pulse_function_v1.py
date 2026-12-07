"""Construct and requalify the formal finite-pulse unilateral Laplace Function."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
import math
from pathlib import Path
import struct
import uuid

from ast_function_notation_v1 import NOTATION
from ast_function_semantics_v1 import encoded
from definition_graph_v1 import DefinitionGraph
from laplace_pulse_notation_v1 import LINEAR_EXPRESSION, serialize
from provider_manifest_v1 import ProviderManifest
from scalar_semantics_v1 import check_scalar
from schema_dispatch_v1 import SchemaCatalog
from unit_type_semantics_v1 import OriginalUnitAuthority, UnitTypeError


PROVIDER = 'function.laplace_rectangular_pulse_v1'
FAMILY = 'gxtxt.family.laplace-rectangular-pulse'
VERSION = '1.0.0'
OBJECT = 'urn:gxtxt:mathematics:laplace-pulse-function:v1'
SOURCE_SCHEMA = 'gxtxt.mathematical.function.laplace-pulse.v1'
DOMAINS = 'urn:gxtxt:mathematics:laplace-pulse-domains:v1'
REQUEST = 'urn:gxtxt:mathematics:laplace-pulse-request:v1'
BINDING = 'urn:gxtxt:p012:proposal:binding:v1'
RULE = 'gxtxt.rule.laplace-pulse.v1'
UNIT_POLICY = 'gxtxt.unit-policy.laplace-pulse.v1'
SERIALIZER = 'gxtxt.laplace-pulse.notation.v1'
BINDER = 'pulse.integral'
COMPLEX_PLANE = 'pulse.complex-plane'
INTEGRATION_INTERVAL = 'pulse.integration-time'
FREQUENCY_UNIT = '1/s'
TIME_UNIT = 's'
ZERO = {'kind': 'integer', 'decimal': '0'}
RECIPE_FIELDS = {'amplitude', 'signal_unit', 'duration_s', 'title'}
QUALIFICATIONS = (
    ('pulse.signal', 'The declared pulse is A from 0 to T, including both endpoints, and zero elsewhere. The duration T is positive and finite.'),
    ('pulse.nonzero', 'For nonzero s, F(s) = A(1 - exp(-sT))/s.'),
    ('pulse.origin', 'At s = 0 the quotient has a removable singularity and F(0) = AT.'),
)
FORMAL = 'Formal analytic Function. Its definition is a finite definite integral.'


def binary64(value):
    """Encode an original finite scalar without changing its IEEE representation."""
    if (type(value) not in (int, float)
            or type(value) is int and abs(value) > 2**53
            or not math.isfinite(value)):
        raise ValueError('Expected a finite binary64 value.')
    return {'kind': 'binary64', 'bits': struct.pack('>d', value).hex()}


def _request_binary64(record):
    if check_scalar(record)['kind'] != 'binary64':
        raise ValueError('Pulse amplitude and duration require exact binary64 values.')
    return struct.unpack('>d', bytes.fromhex(record['bits']))[0]


class LaplacePulseFunction:
    """Fixed CORE source owner, invoked under the original installed-provider fences."""

    def __init__(self, codec, catalog, schema_rows, declaration, authority, framework):
        if (type(declaration) is not ProviderManifest or type(catalog) is not SchemaCatalog
                or type(authority) is not OriginalUnitAuthority):
            raise ValueError('The Laplace pulse requires the original declaration, schema and Unit owners.')
        self.codec, self.catalog, self.authority = codec, catalog, authority
        self.declaration = declaration
        self.framework = Path(framework)
        self.rows = {row['schema_id']: row for row in schema_rows}
        for key in (OBJECT, DOMAINS, REQUEST, NOTATION, BINDING):
            catalog.resolve_document_reference(key, self.rows[key]['sha256'])
        self.implementation = sha256(Path(__file__).read_bytes()).hexdigest()
        serializer = sha256(Path(__file__).with_name('laplace_pulse_notation_v1.py').read_bytes()).hexdigest()
        value = declaration.declaration()
        notation = value['notation']
        if (value['provider_id'] != PROVIDER or value['provider_version'] != VERSION
                or value['family_id'] != FAMILY or value['input_schema_ref'] != REQUEST
                or value['implementation_sha256'] != self.implementation
                or notation['serializer_id'] != SERIALIZER or notation['serializer_version'] != VERSION
                or notation['serializer_source_sha256'] != serializer
                or notation['definition_schema_ref'] != OBJECT or notation['notation_schema_ref'] != NOTATION):
            raise ValueError('The installed declaration differs from the fixed Laplace pulse source owner.')
        operations = value['operations']
        if len(operations) != 1:
            raise ValueError('The formal Laplace pulse declares only its constructor.')
        operation = operations[0]
        arguments = operation['arguments']
        if (operation['operation_id'] != 'construct_function' or operation['operation_version'] != 1
                or operation['script_admission'] != 'script_callable'
                or operation['input_kinds'] != ['expression_ast']
                or operation['result_schema_ref'] != OBJECT or operation['result_kinds'] != ['function_source']
                or operation['classification_policy'] != 'fixed' or operation['possible_classifications'] != ['formal']
                or operation['semantic_validator_ids'] != [RULE]
                or operation['unit_domain_binding_policy_id'] != UNIT_POLICY
                or len(arguments) != 1 or arguments[0]['name'] != 'recipe'
                or arguments[0]['schema_ref'] != REQUEST or not arguments[0]['required'] or arguments[0]['nullable']):
            raise ValueError('The installed constructor differs from the fixed formal Laplace pulse contract.')
        self.operation = operation
        self.binding = dict(
            provider_id=PROVIDER, provider_version=VERSION, family_id=FAMILY,
            manifest_sha256=declaration.receipt()['manifest_raw_sha256'],
            implementation_sha256=self.implementation,
            required_apis=[dict(api_id=api['api_id'], minimum_version=api['minimum_api_version'],
                                capabilities=api['capabilities']) for api in value['required_apis']],
            dependencies=[row['reference'] for row in value['pinned_dependencies']],
        )
        self.provider_source = dict(kind='provider_model', id=PROVIDER, revision=VERSION,
                                    content_sha256=self.implementation)
        self.context = authority.export_source_context()
        codec._tcl.call('source', str(self.framework / 'core/mathematics/source_projection_v1.tcl'))

    def projections(self, source):
        tcl = self.codec._tcl
        result = tcl.call('::GX::MathematicalSource::project', encoded(source), OBJECT)
        return {str(key): str(tcl.call('dict', 'get', result, key))
                for key in tcl.splitlist(tcl.call('dict', 'keys', result))}

    def construct(self, recipe):
        self.authority.assert_current()
        source = self._assemble(recipe, dict(instance_id=str(uuid.uuid4()), scientific_revision=1))
        self.validate(source)
        return source

    def validate(self, source):
        self.authority.assert_current()
        raw = encoded(source)
        self.catalog.validate_document(raw, OBJECT, self.rows[OBJECT]['sha256'])
        self.authority.check_source_context(source['unit_context'])
        self._check_definition(source['definition'])
        recipe = self._source_recipe(source)
        expected = self._assemble(recipe, source['identity'])
        if self.codec.canonical(encoded(expected)) != self.codec.canonical(raw):
            raise ValueError('The held source differs from the installed pulse definition, Units, domains or notation.')
        self.authority.assert_current()
        symbols = {row['id']: row for row in source['symbols']}
        output_unit = symbols['F']['type']['unit']['unit_id']
        convergence = source['convergence']['claims'][0]['claim']
        assumptions = {row['id']: row['statement'] for row in source['scientific_assumptions']}
        return dict(self.projections(source), coordinate_order=['s'], coordinate_units=[FREQUENCY_UNIT],
                    response_unit=output_unit, signal_unit=recipe['signal_unit'], output_unit=output_unit,
                    linear_expression=LINEAR_EXPRESSION, formal_only=True,
                    region_of_convergence=convergence['domain']['coverage']['qualified_statement'],
                    convergence_classification=convergence['classification'],
                    zero_value=assumptions['pulse.origin'], analytic_proof=convergence['evidence'][0]['statement'],
                    complete_source_Unit_binding_domain_notation_checked=True, mathematical_dataset_admission=False)

    def recipe(self, source):
        self.validate(source)
        return self._source_recipe(source)

    @staticmethod
    def _source_recipe(source):
        symbols = {row['id']: row for row in source['symbols']}
        if len(symbols) != len(source['symbols']) or set(symbols) != {'s', 't', 'A', 'T', 'F'}:
            raise ValueError('The pulse requires its original free, bound, constant and output Symbols.')
        amplitude, duration = symbols['A'], symbols['T']
        if any(row.get('declared_assignment', {}).get('kind') != 'scalar' for row in (amplitude, duration)):
            raise ValueError('The pulse requires its original scalar amplitude and duration.')
        return dict(amplitude=deepcopy(amplitude['declared_assignment']['value']),
                    signal_unit=amplitude['type']['unit']['unit_id'],
                    duration_s=deepcopy(duration['declared_assignment']['value']),
                    title=source['metadata']['title'])

    def _check_request(self, recipe):
        if type(recipe) is not dict or set(recipe) != RECIPE_FIELDS:
            raise ValueError('The pulse requires exactly its amplitude, signal Unit, duration and title.')
        self.catalog.validate_document(encoded(recipe), REQUEST, self.rows[REQUEST]['sha256'])
        _request_binary64(recipe['amplitude'])
        if _request_binary64(recipe['duration_s']) <= 0:
            raise ValueError('The finite rectangular pulse requires a strictly positive duration in seconds.')

    def _unit(self, name):
        ref = dict(unit_id=name, registry_context_sha256=self.context['fingerprint_sha256'],
                   quantity_semantics='linear')
        self.authority.unit(ref)
        return ref

    def _product_unit(self, signal):
        exponent = self.authority.arithmetic('*', FREQUENCY_UNIT, TIME_UNIT)
        if (exponent['dimension_key'] != '1' or exponent['output_unit'] != '1'
                or exponent['left_scale'] != 1.0 or exponent['right_scale'] != 1.0):
            raise ValueError('The original reciprocal-second and second Units must form an unscaled exponent.')
        product = self.authority.arithmetic('*', signal, TIME_UNIT)
        compound = TIME_UNIT if signal == '1' else f'{signal}*{TIME_UNIT}'
        if len(compound) <= 128:
            try:
                candidate = self.authority.power(compound, 1, 1)
            except UnitTypeError:
                candidate = None
            if (candidate is not None and candidate['dimension_key'] == product['dimension_key']
                    and candidate['argument_to_base_scale'] == product['left_scale'] * product['right_scale']):
                return self._unit(compound)
        return self._unit(product['output_unit'])

    def _check_definition(self, definition):
        self.catalog.validate_nodes(encoded(dict(nodes=definition['nodes'])))
        graph = DefinitionGraph(definition['nodes'], definition['root_node_id']).receipt()
        budget = self.operation['budget']
        if graph['node_count'] > budget['max_ast_nodes'] or graph['maximum_path_nodes'] > budget['max_depth']:
            raise ValueError('The formal Laplace pulse exceeds its installed definition budget.')

    def _definition(self, time_unit, duration, origin):
        # Full-node dispatch supplies each exact registered operator pin.
        operators = (
            ('root', 'calculus.integral', ['integrand'], dict(binder_id=BINDER)),
            ('integrand', 'arithmetic.multiply', ['amplitude', 'exponential'], {}),
            ('amplitude', 'constant.reference', [], dict(symbol_id='A')),
            ('exponential', 'function.exp', ['negative'], {}),
            ('negative', 'arithmetic.negative', ['product'], {}),
            ('product', 'arithmetic.multiply', ['spectral', 'time'], {}),
            ('spectral', 'symbol.reference', [], dict(symbol_id='s')),
            ('time', 'symbol.reference', [], dict(symbol_id='t')),
        )
        nodes = []
        for identity, operator, children, attributes in operators:
            operator_id = f'gxtxt.math.{operator}.v1'
            schema_id = 'urn:gxtxt:p012:proposal:operator:' + operator.replace('.', '-') + ':v1'
            pin = self.rows[schema_id]['sha256']
            nodes.append(dict(id=identity, operator_id=operator_id, operator_schema_sha256=pin,
                              children=children, attributes=attributes))
        binder = dict(
            binder_id=BINDER, binding_mode='lexical', bound_symbol_ids=['t'], referenced_symbol_ids=['A', 's'],
            rule=dict(operator_id='gxtxt.binding.definite-laplace-pulse.v1', operator_version=VERSION,
                      schema_sha256=self.rows[BINDING]['sha256'], provider_source=deepcopy(self.provider_source)),
            scope_map=[dict(root_node_id='integrand', visible_bound_symbol_ids=['t'])],
            semantics=dict(kind='continuous_integral', integral_kind='definite', variable_symbol_id='t',
                           integrand_node_id='integrand', measure_unit=time_unit, domain_id=INTEGRATION_INTERVAL,
                           lower=dict(kind='finite', value=dict(ZERO), unit=time_unit),
                           upper=dict(kind='finite', value=duration, unit=time_unit),
                           integration_convention='unilateral_laplace', assumption_ids=['pulse.signal']),
            origin=origin,
        )
        return dict(kind='expression_ast', root_node_id='root', nodes=nodes, output_symbol_ids=['F'], binders=[binder])

    def _assemble(self, recipe, identity):
        self._check_request(recipe)
        signal, duration = recipe['signal_unit'], deepcopy(recipe['duration_s'])
        signal_ref, time_ref, frequency_ref = (self._unit(unit) for unit in (signal, TIME_UNIT, FREQUENCY_UNIT))
        output_ref = self._product_unit(signal)
        origin = dict(kind='declared', sources=[], statement='Declared finite rectangular pulse and its formal unilateral Laplace transform.')

        def symbol(identity, role, number_kind, unit, precision='not_evaluated', **extra):
            return dict(id=identity, label=identity, role=role, origin=origin,
                        type=dict(kind='scalar', number_kind=number_kind, shape=[], unit=unit,
                                  precision_intent=precision), **extra)

        def domain(identity, coordinate, unit, role, frame, representation, statement):
            return dict(status='available', domain_id=identity, coordinate_order=[coordinate],
                        coordinates=[dict(symbol_id=coordinate, unit=unit, role=role)],
                        frame_id=frame, orientation='direct', representation=representation,
                        coverage=dict(kind='mathematical_definition', qualified_statement=statement,
                                      sources=[]), origin=origin)

        def absent(reason, status='not_applicable'):
            return dict(status=status, reason=reason, origin=origin)

        definitions = self._definition(time_ref, duration, origin)
        self._check_definition(definitions)
        symbols = [
            symbol('s', 'free_input', 'complex', frequency_ref, domain_id=COMPLEX_PLANE),
            symbol('t', 'bound_variable', 'real', time_ref, scope_owner_binder_id=BINDER, domain_id=INTEGRATION_INTERVAL),
            symbol('A', 'constant', 'real', signal_ref, 'binary64',
                   declared_assignment=dict(kind='scalar', value=deepcopy(recipe['amplitude']))),
            symbol('T', 'constant', 'real', time_ref, 'binary64',
                   declared_assignment=dict(kind='scalar', value=duration)),
            symbol('F', 'output', 'complex', output_ref),
        ]
        plane = domain(COMPLEX_PLANE, 's', frequency_ref, 'independent', 'complex_angular_frequency',
                       dict(kind='whole_complex_plane'), 'The entire complex plane, including s = 0.')
        interval = dict(symbol_id='t', lower=dict(kind='finite', value=dict(ZERO)), lower_closed=True,
                        upper=dict(kind='finite', value=duration), upper_closed=True)
        integration = domain(INTEGRATION_INTERVAL, 't', time_ref, 'time', 'elapsed_time',
                             dict(kind='cartesian_regions', regions=[dict(intervals=[interval], exclusions=[])]),
                             'Closed real interval from 0 to T seconds for the bound time variable.')
        convergence = dict(
            claim_id='pulse.absolute-convergence',
            scope=dict(kind='binder', definition_root_node_id='root', node_id='root', binder_id=BINDER),
            claim=dict(classification='proven', spatial_mode='pointwise', term_mode='absolute', domain=plane,
                       assumptions=['The amplitude is finite and the duration is positive and finite.'],
                       evidence=[dict(kind='proof', method_id='finite_interval_exponential_bound',
                                      statement='For any finite complex s and 0 ≤ t ≤ T, the magnitude of A exp(−st) is bounded by |A| exp(|Re(s)| T), so its absolute integral is finite. This bound is uniform on compact sets of s, and the exponential is entire in s. Thus the integral is entire.',
                                      sources=[deepcopy(self.provider_source)])],
                       error_assessment=dict(kind='unavailable', reason='This analytic identity uses no numerical approximation.'),
                       origin=origin),
        )
        assumptions = [dict(id=assumption_id, statement=statement, origin=origin,
                            domain_id=INTEGRATION_INTERVAL if ordinal == 0 else COMPLEX_PLANE)
                       for ordinal, (assumption_id, statement) in enumerate(QUALIFICATIONS)]

        source = dict(
            schema=SOURCE_SCHEMA, identity=identity, provider=deepcopy(self.binding), definition=definitions,
            symbols=symbols, parameters=[], constants=[dict(symbol_id='A'), dict(symbol_id='T')],
            domains=dict(definition=plane, integration=integration,
                         admitted_evaluation=absent('This Function has a formal evaluation policy.'),
                         training=absent('The pulse is declared analytically.'),
                         held_validation=absent('The analytic declaration has no held observations.'),
                         requested_query_or_sample=absent('No query or sample was requested.', 'not_requested')),
            scientific_status=dict(
                mathematical_class='formal_object',
                source_precision=dict(source_exactness='exact', representations=['integer', 'binary64'],
                                      rounding_policy='original_binary_state', origin=origin),
                evaluation_snapshot=dict(state='formal_only', reason=FORMAL),
                inference_status='not_applicable', origin=origin,
            ),
            evaluation_policy=dict(
                default_action='notation_only', operations=[], precision_intent='unavailable',
                budgets=dict(max_terms=0, max_samples=0, max_primitive_work=0, max_retained_bytes=0,
                             timeout_ms=0, cancellation_required=True),
                assumptions=['pulse.signal'], finite_policies=[],
            ),
            convergence=dict(claims=[convergence]), unit_context=deepcopy(self.context),
            inference=absent('The analytic transform uses a declared amplitude and duration.'),
            scientific_assumptions=assumptions, provenance={},
            metadata=dict(title=recipe['title'], description=FORMAL, tags=['laplace', 'rectangular-pulse', 'formal'],
                          references=[], origin=origin),
            notation=None, presentation=dict(default_view='notation', intents=[]),
        )
        source['provenance'] = dict(
            producer_id=PROVIDER, producer_version=VERSION, sources=[deepcopy(self.provider_source)], origin=origin,
            transformations=[dict(
                operation_id='construct_function', operation_version=VERSION,
                implementation_sha256=self.implementation, inputs=[deepcopy(self.provider_source)],
                result_definition_sha256=self.projections(source)['source_definition_sha256'],
                qualification='formal_under_assumptions',
            )],
        )
        source['notation'] = serialize(self, source)
        return source
