"""Construct a typed exact quadratic mechanical Function from its four declarations."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from fractions import Fraction
from hashlib import sha256
from pathlib import Path
import re
from uuid import uuid4

from ast_function_notation_v1 import SERIALIZER, serialize
from ast_function_semantics_v1 import OBJECT, encoded
from ast_function_v1 import AstFunction, NOTATION, VERSION, fail, origin
from binding_policy_semantics_v1 import check_binding_policy_relationships
from definition_graph_v1 import DefinitionGraph
from domain_semantics_v1 import Interval, _Request
from ordered_scalar_v1 import OrderedRealContext
from provider_manifest_v1 import ProviderManifest
from scalar_semantics_v1 import check_scalar
from schema_dispatch_v1 import SchemaCatalog
from unit_type_semantics_v1 import OriginalUnitAuthority, check_scalar_unit_types

PROVIDER = 'function.variational_quadratic_v1'
FAMILY = 'gxtxt.family.variational-quadratic'
RULE = 'gxtxt.rule.variational-quadratic.v1'
UNIT_POLICY = 'gxtxt.unit-policy.variational-quadratic.cartesian-si.v1'
REQUEST = 'urn:gxtxt:mathematics:variational-quadratic-request:v1'
KINDS = {'lagrangian': ('v', 'm/s', 'L'), 'hamiltonian': ('p', 'kg*m/s', 'H')}
TWO = dict(kind='integer', decimal='2')


class VariationalFunction(AstFunction):
    """Reuse C02 projections/provenance and C03 arithmetic notation under a fixed physical rule."""

    def __init__(self, codec, catalog, schema_rows, declaration, authority, framework):
        if (type(catalog) is not SchemaCatalog or type(authority) is not OriginalUnitAuthority
                or type(declaration) is not ProviderManifest):
            fail('OriginalOwners', 'A quadratic Function requires the installed schema, provider and Unit owners.')
        self.codec, self.catalog, self.declaration = codec, catalog, declaration
        self.authority, self.framework = authority, Path(framework)
        self.rows = {row['schema_id']: row for row in schema_rows}
        self.unit_context = authority.export_source_context()
        for identity in (REQUEST, OBJECT, NOTATION):
            catalog.resolve_document_reference(identity, self.rows[identity]['sha256'])
        self.source_sha256 = sha256(Path(__file__).read_bytes()).hexdigest()
        manifest = declaration.declaration()
        actor = dict(owner_kind='core', owner_id='mathematical_model_provider',
                     api_id='MATHEMATICAL_MODEL_PROVIDER_API_v1', api_version=1,
                     operation_id='construct_function', implementation_sha256=self.source_sha256,
                     admission='installed_registered_public_owner')
        operations = manifest['operations']
        if (manifest['provider_id'] != PROVIDER or manifest['provider_version'] != VERSION
                or manifest['family_id'] != FAMILY or manifest['input_schema_ref'] != REQUEST
                or manifest['implementation_sha256'] != self.source_sha256
                or manifest['symbol_kinds'] != ['scalar'] or len(operations) != 1):
            fail('OperationContract', 'The manifest must bind the installed quadratic Function constructor.')
        self.operation = op = operations[0]
        if (op['operation_id'] != 'construct_function' or op['operation_version'] != 1
                or op['authority'] != actor or op['dependency_ids'] or op['script_admission'] != 'script_callable'
                or op['input_kinds'] != ['expression_ast'] or op['result_kinds'] != ['function_source']
                or op['classification_policy'] != 'fixed' or op['possible_classifications'] != ['exact']
                or op['result_schema_ref'] != OBJECT or op['semantic_validator_ids'] != [RULE]
                or op['unit_domain_binding_policy_id'] != UNIT_POLICY or len(op['arguments']) != 1):
            fail('OperationContract', 'The installed operation differs from the exact quadratic declaration.')
        arg = op['arguments'][0]
        if arg['name'] != 'recipe' or arg['schema_ref'] != REQUEST or not arg['required'] or arg['nullable']:
            fail('OperationContract', 'The quadratic constructor requires its complete typed recipe.')
        self.binding = dict(provider_id=PROVIDER, provider_version=VERSION, family_id=FAMILY,
                            manifest_sha256=declaration.receipt()['manifest_raw_sha256'],
                            implementation_sha256=self.source_sha256, required_apis=[],
                            dependencies=[deepcopy(row['reference']) for row in manifest['pinned_dependencies']])
        self.provider_reference = dict(kind='provider_model', id=PROVIDER, revision=VERSION,
                                       content_sha256=self.binding['manifest_sha256'])
        expected = dict(serializer_id=SERIALIZER, serializer_version=VERSION,
                        serializer_source_sha256=sha256(Path(__file__).with_name('ast_function_notation_v1.py').read_bytes()).hexdigest(),
                        definition_schema_ref=OBJECT, notation_schema_ref=NOTATION, contexts=['inline','display'],
                        safe_package_ids=['amsmath','amssymb'], source_node_mapping_required=True,
                        faithfulness_validator_id='gxtxt.ast-function.current-source-correspondence.v1',
                        max_fragment_bytes=262144)
        if manifest['notation'] != expected:
            fail('NotationContract', 'Quadratic Functions require the installed source-derived AST serializer.')
        codec._tcl.call('source', str(self.framework / 'core/mathematics/source_projection_v1.tcl'))

    def recipe(self, source):
        symbols = {symbol['id']: symbol for symbol in source['symbols']}
        values = {parameter['symbol_id']: parameter['value']['value'] for parameter in source['parameters']}
        outputs = source['definition']['output_symbol_ids']
        kinds = [kind for kind, (_, _, output) in KINDS.items() if outputs == [output]]
        if len(kinds) != 1 or 'q' not in symbols or set(values) != {'m', 'k'}:
            fail('ModelSource', 'The Function must preserve its original two fixed quantities, coordinate and output.')
        return dict(kind=kinds[0], coordinate_label=symbols['q']['label'],
                    mass_kg=deepcopy(values['m']), stiffness_n_per_m=deepcopy(values['k']))

    def _check_input(self, recipe):
        self.catalog.validate_document(encoded(recipe), REQUEST, self.rows[REQUEST]['sha256'])
        motion, _, output = KINDS[recipe['kind']]
        if (not re.fullmatch('[A-Za-z][A-Za-z0-9_]{0,31}', recipe['coordinate_label'])
                or recipe['coordinate_label'] in {motion, 'm', 'k', output}):
            fail('CoordinateLabel', 'Choose a distinct Cartesian coordinate label for this declaration.')
        for field in ('mass_kg', 'stiffness_n_per_m'):
            check_scalar(recipe[field])
        if OrderedRealContext().value(recipe['mass_kg']) <= 0:
            fail('PositiveMass', 'A quadratic Legendre pair requires a strictly positive mass.')

    def _definition(self, motion, output):
        nodes = []
        def node(identity, operator, *children, **attributes):
            schema = 'urn:gxtxt:p012:proposal:operator:' + operator.replace('.', '-') + ':v1'
            nodes.append(dict(id=identity, operator_id='gxtxt.math.' + operator + '.v1',
                              operator_schema_sha256=self.rows[schema]['sha256'],
                              children=list(children), attributes=attributes))
            return identity

        node('q', 'symbol.reference', symbol_id='q')
        node(motion, 'symbol.reference', symbol_id=motion)
        for parameter in ('m', 'k'):
            node(parameter, 'parameter.reference', symbol_id=parameter)
        node('two', 'literal.scalar', value=deepcopy(TWO))
        node('speed_square' if motion == 'v' else 'momentum_square', 'arithmetic.power', motion, 'two')
        node('coordinate_square', 'arithmetic.power', 'q', 'two')
        node('spring', 'arithmetic.multiply', 'k', 'coordinate_square')
        if motion == 'v':
            node('inertia', 'arithmetic.multiply', 'm', 'speed_square')
            node('difference', 'arithmetic.subtract', 'inertia', 'spring')
            node('root', 'arithmetic.divide', 'difference', 'two')
        else:
            node('double_mass', 'arithmetic.multiply', 'two', 'm')
            node('kinetic', 'arithmetic.divide', 'momentum_square', 'double_mass')
            node('potential', 'arithmetic.divide', 'spring', 'two')
            node('root', 'arithmetic.add', 'kinetic', 'potential')
        return dict(kind='expression_ast', root_node_id='root', nodes=nodes, output_symbol_ids=[output], binders=[])

    def _source(self, recipe, identity):
        self._check_input(recipe)
        motion, motion_unit, output = KINDS[recipe['kind']]
        label = recipe['coordinate_label']
        def symbol(name, symbol_label, unit_id, role):
            unit = dict(unit_id=unit_id, registry_context_sha256=self.unit_context['fingerprint_sha256'],
                        quantity_semantics='linear')
            self.authority.unit(unit)
            return dict(id=name, label=symbol_label, role=role, origin=origin(),
                        type=dict(kind='scalar', number_kind='real', shape=[], unit=unit, precision_intent='exact'))
        symbols = [symbol('q', label, 'm', 'free_input'), symbol(motion, motion, motion_unit, 'free_input'),
                   symbol('m', 'm', 'kg', 'parameter'), symbol('k', 'k', 'kg/s^2', 'parameter'),
                   symbol(output, output, 'kg*m^2/s^2', 'output')]
        parameters = []
        for key, name in [('mass_kg', 'm'), ('stiffness_n_per_m', 'k')]:
            component = dict(component_id=name, indices=[], unit_ref=dict(symbol_id=name, logical_flat_index=0),
                             fit_role='fixed', covariance_binding=dict(kind='not_applicable', reason='Fixed declared parameter.'))
            parameters.append(dict(symbol_id=name, declaration_role='fixed', constraint_node_ids=[], origin=origin(),
                                   value=dict(kind='scalar', value=deepcopy(recipe[key]), component=component)))
        order = ['q', motion]
        region = dict(intervals=[dict(symbol_id=name, lower=dict(kind='negative_infinity'), lower_closed=False,
                                      upper=dict(kind='positive_infinity'), upper_closed=False) for name in order], exclusions=[])
        plane = dict(status='available', domain_id='mechanical.plane', frame_id='cartesian', orientation='direct',
                     coordinates=[dict(symbol_id=row['id'], role='independent', unit=deepcopy(row['type']['unit'])) for row in symbols[:2]],
                     coordinate_order=order, representation=dict(kind='cartesian_regions', regions=[region]),
                     coverage=dict(kind='mathematical_definition', qualified_statement='Both state variables range over all real coordinates in their declared SI Units.', sources=[]),
                     origin=origin())
        definition = self._definition(motion, output)
        precision = dict(source_exactness='exact', representations=sorted({p['value']['value']['kind'] for p in parameters} | {'integer'}),
                         rounding_policy='exact_arithmetic', origin=origin())
        return dict(schema='gxtxt.mathematical.function.proposal.v4', identity=deepcopy(identity), provider=deepcopy(self.binding),
                    definition=definition, symbols=symbols, constants=[], parameters=parameters,
                    domains=dict(definition=plane, admitted_evaluation=self.absent('Only the symbolic source is declared.'),
                                requested_query_or_sample=self.absent('No evaluation points were requested.'),
                                training=self.absent('The model is declared.'), held_validation=self.absent('The model is declared.')),
                    scientific_status=self._status(dict(definition=definition, source_precision=precision)),
                    evaluation_policy=dict(default_action='notation_only', operations=[], precision_intent='exact',
                                           budgets=dict(max_terms=0, max_samples=0, max_primitive_work=1000, max_retained_bytes=4096,
                                                        timeout_ms=1000, cancellation_required=True), assumptions=['positive.mass'], finite_policies=[]),
                    convergence=dict(claims=[]), unit_context=deepcopy(self.unit_context),
                    inference=self.absent('Declared function; no fitted inference, accepted fit or covariance.'),
                    scientific_assumptions=[dict(id='positive.mass', domain_id='mechanical.plane',
                                                 statement='The declared mass is strictly positive and stiffness may be signed.', origin=origin())],
                    metadata=dict(title=f'Quadratic {recipe["kind"].capitalize()} for {label}',
                                  description='One independent Cartesian degree of freedom with fixed mass and stiffness.',
                                  tags=['variational'], references=[], origin=origin()),
                    provenance={}, notation=None, presentation=dict(default_view='notation', intents=[]))

    def _prove_domain(self, source):
        definition = source['definition']
        self.catalog.validate_nodes(encoded(dict(nodes=definition['nodes'])))
        graph = DefinitionGraph(definition['nodes'], definition['root_node_id']).receipt()
        budget = self.operation['budget']
        if graph['node_count'] > budget['max_ast_nodes'] or graph['maximum_path_nodes'] > budget['max_depth']:
            fail('OperationBudget', 'The model exceeds its registered arithmetic DAG bound.')
        check_binding_policy_relationships(source)
        types = check_scalar_unit_types(source, self.authority)
        # The registry's mechanical base mass is the gram. Derive exact ratios
        # from its integral base scales for this fixed SI profile, and require
        # their published binary64 conversion plans to agree at every step.
        req = _Request(source, self.authority, min(budget['max_work_units'], 1000000))
        domain = req.domain(source['domains']['definition'], 'definition')
        (box, exclusions), = domain['regions']
        if exclusions:
            fail('DomainProfile', 'The model requires its complete Cartesian state plane.')
        units = {node: typ['unit'] for node, typ in types['inferred_node_types'].items()}
        bases = {}
        def basis(unit):
            if unit not in bases:
                plan = self.authority.power(unit, 1, 1)
                scale = plan['argument_to_base_scale']
                if plan['argument_offset'] != 0 or scale not in {1, 1000}:
                    fail('CoordinateScale', 'The exact mechanical SI proof requires gram-based homogeneous Units.')
                bases[unit] = Fraction(scale)
            return bases[unit]

        def scaled(value, factor):
            interval, integer = value
            def bound(x):
                return req.exact('multiply', x, factor) if x is not None else None
            return (Interval(bound(interval.lower), bound(interval.upper), interval.lower_closed, interval.upper_closed),
                    integer and factor.denominator == 1)

        def require_scales(plan, left, right):
            if (plan['left_scale'], plan['right_scale']) != (float(left), float(right)):
                fail('CoordinateScale', 'The original conversion differs from the exact mechanical SI basis ratio.')

        # The owner emits the fixed DAG in child-first order. Preserve one
        # enclosure per node, applying the parent's actual Unit conversions
        # before invoking the original exact interval operator.
        values, factors = {}, {}
        for node in definition['nodes']:
            identity = node['id']
            children = node['children']
            if not children:
                values[identity], factors[identity] = req.infer(identity, box, {}), Fraction(1)
                continue
            left, right = children
            op = node['operator_id'].removeprefix('gxtxt.math.arithmetic.').removesuffix('.v1')
            plan = types['original_Unit_plans'][identity]
            ls, rs, out = basis(units[left]), basis(units[right]), basis(units[identity])
            if op == 'power':
                if right != 'two' or rs != 1 or plan['argument_offset'] != 0:
                    fail('CoordinatePower', 'The fixed mechanical formula uses unshifted squares only.')
                coefficient = ls**2 / out
                if (plan['argument_to_base_scale'], plan['result_scale']) != (float(ls), float(coefficient)):
                    fail('CoordinateScale', 'The original squared Unit differs from the exact squared SI basis.')
                values[identity] = scaled(req.infer(identity, box, {left: values[left], right: values[right]}), coefficient)
                factors[identity] = factors[left]**2 * coefficient
                continue
            if op in {'add', 'subtract'}:
                ls, rs = ls / out, rs / out
            elif op not in {'multiply', 'divide'} or out != 1:
                fail('OperatorProfile', 'The declared SI profile requires its registered homogeneous arithmetic.')
            require_scales(plan, ls, rs)
            values[identity] = req.infer(identity, box, {left: scaled(values[left], ls), right: scaled(values[right], rs)})
            lf, rf = factors[left] * ls, factors[right] * rs
            if op in {'add', 'subtract'}:
                if lf != rf:
                    fail('CoordinateScale', 'The quadratic terms must have exactly the same physical scale.')
                factors[identity] = lf
            else:
                factors[identity] = lf * rf if op == 'multiply' else lf / rf

        root = definition['root_node_id']
        unit = source['symbols'][-1]['type']['unit']['unit_id']
        output_ratio = basis(units[root]) / basis(unit)
        require_scales(types['output_conversion_plan'], Fraction(1), output_ratio)
        if factors[root] * output_ratio != 1:
            fail('OutputScale', 'The gram basis and declared mechanical joule must preserve the formula coordinates.')
        return dict(coordinate_order=list(domain['order']), coordinate_units=[domain['units'][x] for x in domain['order']],
                    response_unit=unit, complete_definition_box_proved=True, original_unit_scales_checked=True,
                    root_to_declared_unit_ratio=str(output_ratio), declared_formula_scale='1', numeric_samples_evaluated=0)

    def _assemble(self, recipe, identity):
        source = self._source(recipe, identity)
        proof = self._prove_domain(source)
        source['provenance'] = self._provenance(source, self.projections(source)['source_definition_sha256'])
        source['notation'] = serialize(self, source)
        return source, proof

    def construct(self, recipe):
        self.authority.assert_current()
        source, _ = self._assemble(recipe, dict(instance_id=str(uuid4()), scientific_revision=1))
        self.validate(source)
        return source

    def validate(self, source):
        self.authority.assert_current()
        raw = encoded(source)
        if len(raw) > self.operation['budget']['max_output_bytes']:
            fail('OperationBudget', 'The complete Function exceeds its registered byte allowance.')
        self.catalog.validate_document(raw, OBJECT, self.rows[OBJECT]['sha256'])
        self.authority.check_source_context(source['unit_context'])
        expected, proof = self._assemble(self.recipe(source), source['identity'])
        if self.codec.canonical(raw) != self.codec.canonical(encoded(expected)):
            fail('ModelSource', 'The Function differs from its exact quadratic definition, data, domain, provenance or notation.')
        self.authority.assert_current()
        return dict(**self.projections(source), **proof, current_parameter_count=2,
                    complete_source_Unit_binding_domain_notation_checked=True)
