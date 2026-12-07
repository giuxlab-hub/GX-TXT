"""Independent CORE constructor for certified coherent Workspace quantities."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import hashlib
from decimal import Decimal
from fractions import Fraction
from itertools import product
from math import inf, isfinite, nextafter, prod
from sys import float_info
from pathlib import Path

from ast_function_semantics_v1 import AstRule, OBJECT, RECIPE, _OPERATORS, encoded, fail
from ast_function_v1 import AstFunction, BINDING, NOTATION, VERSION
from binding_policy_semantics_v1 import check_binding_policy_relationships
from definition_graph_v1 import DefinitionGraph
from domain_semantics_v1 import Interval, _Request, _fail
from provider_manifest_v1 import ProviderManifest
from schema_dispatch_v1 import SchemaCatalog
from unit_type_semantics_v1 import OriginalUnitAuthority, check_scalar_unit_types

PROVIDER = 'function.quantity_real_ast_v1'
RULE = 'gxtxt.rule.quantity-real-ast.v1'
LEGACY_POLICY = 'gxtxt.unit-policy.quantity-real-ast.coherent-cartesian.v1'
UNIT_POLICY = 'gxtxt.unit-policy.quantity-real-ast.homogeneous-electrical.v2'
LEGACY_OWNER = 'bc0718e93401bf797508617c7c9150f62c256c4d7def823238bb73a400c47d90'
PRE_EXPONENTIAL_OWNER = 'b8aa8241aef90e669ac1872ef1b68a12270e059100073d35659bf2b12fb6244c'
COHERENT_UNITS = frozenset({'1', 's', 'V', 'V/s'})
# Earlier profiles used only exact rational interval operations and guards.
_ARCHIVED_OPERATORS = frozenset(op for op in _OPERATORS if not op.startswith((
    'gxtxt.math.function.', 'gxtxt.math.sum.', 'gxtxt.math.series.', 'gxtxt.math.formal.'))
    and op != 'gxtxt.math.arithmetic.power.v1')
OPERATORS = _ARCHIVED_OPERATORS | {'gxtxt.math.function.exp.v1'}


def check_coherent_unit(authority, reference):
    if reference['unit_id'] not in COHERENT_UNITS:
        fail('UnitProfileUnavailable', 'The coherent quantity profile supports only 1, s, V and V/s.')
    unit = authority.unit(reference)
    plan = authority.power(unit, 1, 1)
    if plan['argument_to_base_scale'] != 1 or plan.get('argument_offset', 0) != 0:
        fail('UnitProfileUnavailable', 'The coherent quantity profile requires unit scale one and no offset.')


class QuantityRanges(_Request):
    """Compare physical ranges in a common basis, retaining the declared coordinate domain."""

    def __init__(self, source, authority, maximum_work):
        super().__init__(source, authority, maximum_work)
        declarations = {row['unit_id']:row['original_definition'] for row in source['unit_context']['definitions']}
        self.binary64_divisor_cells = 0
        self.has_sampled_divisors = ('evaluate' in source['evaluation_policy']['operations']
                                     and any(n['operator_id'] == 'gxtxt.math.arithmetic.divide.v1'
                                             for n in self.nodes.values()))
        units = {}
        self.scales = {}
        for symbol in self.symbols.values():
            if symbol['type']['kind'] != 'scalar':
                continue
            reference = symbol['type']['unit']
            unit = authority.unit(reference)
            if unit not in units:
                plan = authority.power(unit, 1, 1)
                factor = plan['argument_to_base_scale']
                if (plan['coordinate_semantics'] != 'homogeneous_quantity' or plan['argument_offset'] != 0
                        or not isfinite(factor) or factor <= 0):
                    fail('UnitProfileUnavailable', 'Physical range proofs require finite positive homogeneous Unit scales.')
                if unit not in COHERENT_UNITS:
                    definition = declarations.get(unit)
                    bases = {term.split(':')[0] for term in plan['dimension_key'].split(',')}
                    if (definition is None or definition['conversion_kind'] != 'intrinsic' or definition['owner_plugin']
                            or not bases <= {'V','A','s'} or not (bases & {'V','A'} or bases == {'s'} and plan['dimension_key'] == 's:1')):
                        fail('UnitProfileUnavailable', 'Choose registered homogeneous electrical quantities or an elapsed-time Unit.')
                # CORE's decimal SI prefixes express powers of ten. Recover that
                # exact conversion for rational proofs; Numeric retains its own binary64 plans.
                decimal = Decimal(str(factor)).normalize()
                if decimal.as_tuple().digits != (1,):
                    fail('UnitProfileUnavailable', 'This physical proof requires an original decimal SI scale.')
                units[unit] = Fraction(decimal)
            self.scales[symbol['id']] = units[unit]

    def infer(self, identity, coordinates, memo):
        if identity in memo:
            return memo[identity]
        answer = super().infer(identity, coordinates, memo)
        node = self.nodes[identity]
        if node['operator_id'] in ('gxtxt.math.symbol.reference.v1','gxtxt.math.constant.reference.v1',
                                   'gxtxt.math.parameter.reference.v1'):
            scale = self.scales.get(node['attributes']['symbol_id'], 1)
            if scale != 1:
                value, _ = answer
                lo = None if value.lower is None else self.exact('multiply',value.lower,scale)
                hi = None if value.upper is None else self.exact('multiply',value.upper,scale)
                answer = (Interval(lo,hi,value.lower_closed,value.upper_closed),False)
                memo[identity] = answer
        return answer


    def check_sampled_divisors(self, coordinates, truth):
        """Enclose the Numeric divisors on the representable points of one exact physical branch."""
        if not self.has_sampled_divisors:
            return
        bounds = {}
        for symbol_id, box in coordinates.items():
            limits = []
            for value, closed, lower in ((box.lower,box.lower_closed,True),(box.upper,box.upper_closed,False)):
                if value is None:
                    number = -float_info.max if lower else float_info.max
                else:
                    try:
                        number = float(value)
                    except OverflowError:
                        number = inf if value > 0 else -inf
                    if ((lower and number < value) or (not lower and number > value)
                            or (not closed and number == value)):
                        number = nextafter(number,inf if lower else -inf)
                limits.append(number)
            if limits[0] > limits[1] or not all(map(isfinite,limits)):
                return  # This Cartesian cell has no finite binary64 query.
            bounds[symbol_id] = limits

        def children(node):
            if node['operator_id'] != 'gxtxt.math.piecewise.v1':
                return node['children']
            # Predicates belong to the exact physical source. Numeric only
            # executes the chosen response, never evaluates these predicates.
            for child in node['children']:
                predicate, response = self.nodes[child]['children']
                if truth[predicate]:
                    return [response]
            _fail('DomainPredicateUnavailable', 'No verified physical branch selects a Numeric response.')

        def nonzero(interval):
            if interval[0] <= 0.0 <= interval[1]:
                _fail('NumericDivisorDomain', 'A divisor can round to zero in the registered binary64 computation on the admitted coordinates.')

        ranges = {}
        def binary_range(identity):
            if identity in ranges:
                return ranges[identity]
            self.charge()
            node = self.nodes[identity]
            op = node['operator_id'].removeprefix('gxtxt.math.').removesuffix('.v1')
            attrs = node['attributes']
            if op in ('literal.scalar','symbol.reference','constant.reference','parameter.reference'):
                key = attrs.get('symbol_id')
                if key in bounds:
                    lo, hi = bounds[key]
                else:
                    if op == 'literal.scalar':
                        scalar = attrs['value']
                    elif key in self.parameters:
                        scalar = self.parameters[key]
                    else:
                        scalar = self.symbols[key]['declared_assignment']['value']
                    exact = self.scalar(scalar)
                    try:
                        lo = hi = float(exact)
                    except OverflowError:
                        _fail('NumericDivisorDomain','A divisor operand exceeds finite binary64.')
                    if lo != exact:
                        _fail('NumericDivisorDomain','A divisor operand is not exactly representable in the declared binary64 profile.')
                scale = float(self.scales.get(key,1))
                interval = (lo*scale,hi*scale)
            elif op == 'piecewise':
                selected, = children(node)
                interval = binary_range(selected)
            elif op in ('arithmetic.positive','arithmetic.negative'):
                lo, hi = binary_range(node['children'][0])
                interval = (lo,hi) if op.endswith('positive') else (-hi,-lo)
            else:
                a,b = (binary_range(i) for i in node['children'])
                if op == 'arithmetic.add':
                    interval = (a[0]+b[0], a[1]+b[1])
                elif op == 'arithmetic.subtract':
                    interval = (a[0]-b[1], a[1]-b[0])
                elif op in ('arithmetic.multiply','arithmetic.divide'):
                    if op == 'arithmetic.divide':
                        nonzero(b)
                    ends = [v*w if op == 'arithmetic.multiply' else v/w for v in a for w in b]
                    interval = (min(ends),max(ends))
                else:
                    _fail('NumericDivisorDomain','No binary64 divisor enclosure is available for '+op)
            if not all(map(isfinite,interval)):
                _fail('NumericDivisorDomain','A divisor operand can exceed finite binary64 on the admitted coordinates.')
            ranges[identity] = interval
            return interval

        seen = set()
        def visit(identity):
            if identity in seen:
                return
            seen.add(identity)
            self.charge()
            node = self.nodes[identity]
            if node['operator_id'] == 'gxtxt.math.arithmetic.divide.v1':
                nonzero(binary_range(node['children'][1]))
            for child in children(node):
                visit(child)
        visit(self.source['definition']['root_node_id'])
        self.binary64_divisor_cells += 1


def add_quantity_partition_cuts(request, coordinates):
    """Project the saved physical guard thresholds into each declared coordinate unit."""
    # Add literal boundaries before partitioning. This is an exact guard-cell
    # refinement, not a source numeric grid and not an evaluation sample set.
    scales = getattr(request, 'scales', {})
    def physical_value(identity, scalar):
        value = request.scalar(scalar)
        scale = scales.get(identity,1)
        return request.exact('multiply',value,scale) if scale != 1 else value

    constants = []
    for node in request.nodes.values():
        if node["operator_id"] == "gxtxt.math.literal.scalar.v1":
            constants.append(request.scalar(node["attributes"]["value"]))
    for identity, scalar in request.parameters.items():
        constants.append(physical_value(identity,scalar))
    for symbol in request.symbols.values():
        assignment = symbol.get("declared_assignment",{})
        if assignment.get("kind") == "scalar":
            constants.append(physical_value(symbol['id'],assignment["value"]))
    for identity in coordinates:
        # Domain membership remains in the coordinate Unit. A cut derived from
        # a physical threshold must be converted back to that Unit.
        scale = scales.get(identity,1)
        request.cuts[identity].update(request.exact('divide',value,scale) if scale != 1 else value for value in constants)


def check_quantity_domains(source, authority, *, maximum_work, historical=False):
    """Classify the exact declared coordinate intervals and prove their physical expressions."""
    request = (_Request if historical else QuantityRanges)(source, authority, maximum_work)
    definition=source["definition"]
    if definition["kind"]!="expression_ast":_fail("DomainProfileUnavailable", "This domain profile requires an expression AST")
    domains={name:request.domain(row,name) for name,row in source["domains"].items()}
    active=[d for d in domains.values() if d is not None]
    if len({d["id"] for d in active})!=len(active):_fail("DomainIdentity", "Distinct domain slots require unique exact domain identities")
    stated=domains["definition"];admitted=domains["admitted_evaluation"]
    if stated is None:_fail("DomainProfileUnavailable", "Real-domain admission requires an explicit stated definition domain")
    for domain in active:request.compatible(stated,domain)
    add_quantity_partition_cuts(request, stated["order"])
    if request.binders or request.policies:
        _fail("DomainProfileUnavailable", "The coherent quantity rule does not admit indexed expressions.")
    atoms=[request.atoms(i) for i in stated["order"]]
    if prod(len(a) for a in atoms)>65536:_fail("DomainCellBudget", "Exact Cartesian proof exceeds its cell bound")
    for cells in product(*atoms):
        values={i:cell[1] for i,cell in zip(stated["order"],cells)}
        coordinates={i:cell[0] for i,cell in zip(stated["order"],cells)}
        request.membership_cells+=1
        inside=request.inside(stated,values)
        if admitted is not None and request.inside(admitted,values) and not inside:
            _fail("DomainInclusion", "Admitted evaluation domain exceeds the exact definition set")
        query=domains.get("requested_query_or_sample")
        if query is not None and request.inside(query,values) and (admitted is None or not request.inside(admitted,values)):
            _fail("DomainInclusion", "Requested query domain exceeds the exact admitted evaluation set")
        if inside:
            truth = {}
            request.infer(definition["root_node_id"],coordinates,truth)
            if not historical and admitted is not None and request.inside(admitted,values):
                request.check_sampled_divisors(coordinates,truth)
            request.cells+=1
    authority.assert_current()
    receipt = {"schema":"gxtxt.math.cartesian-real-domain-receipt.v1", "profile":("coherent-quantity-cartesian-real-v1" if historical else "homogeneous-electrical-cartesian-v2"),
            "arithmetic":"exact_rational_bounds", "domain_relationships_valid":True,
            "definition_cells_proved":request.cells,"membership_cells_classified":request.membership_cells,
            "primitive_proof_work":request.work,"ordered_scalars":request.order.receipt(),
            "derived_arithmetic":request.arithmetic.receipt(),
            "nonnegative_integer_monomial_zero_exponent":"one_including_zero_base",
            "numeric_exponent_transport_checked":False,"finite_result_or_precision_checked":False,
            "numeric_samples_evaluated":0,"complex_branch_validity_checked":False,
            "training_or_held_coverage_truth_checked":False,"convergence_truth_checked":False,
            "whole_operation_work_checked":False,"provider_admission":False,"mathematical_admission":False}
    if not historical:
        receipt['sampled_divisor_policy'] = 'binary64_enclosure_on_chosen_exact_physical_branch'
        receipt['binary64_divisor_cells_checked'] = request.binary64_divisor_cells
    return receipt


def installed_rule(declaration, operation_id='construct_function', *, archived_constructor=None):
    """Bind one complete declared operation to its fixed CORE implementation."""
    if type(declaration) is not ProviderManifest:
        fail('OriginalDeclaration', 'An original held C01 declaration is required')
    declared = declaration.declaration()
    matches = [row for row in declared['operations'] if row['operation_id'] == operation_id]
    if len(matches) != 1:
        fail('OperationUnavailable', 'The installed declaration has no unique selected operation')
    operation = matches[0]
    identities = operation['semantic_validator_ids']
    if declared['provider_id'] != PROVIDER or identities != [RULE]:
        fail('RuleUnavailable', 'The selected operation requires its complete registered CORE rule set')
    implementation = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
    previous = None
    if archived_constructor is not None:
        previous = archived_constructor.get('previous_sha256')
        if (previous not in (LEGACY_OWNER, PRE_EXPONENTIAL_OWNER)
                or archived_constructor != dict(previous_sha256=previous, current_sha256=implementation)):
            fail('ReadContractUnavailable', 'The stored quantity constructor has no qualified source transition.')
        implementation = previous
    rule = AstRule(RULE, 'construct_function', ('recipe',), 'expression_ast', OBJECT,
        LEGACY_POLICY if previous == LEGACY_OWNER else UNIT_POLICY,
        _ARCHIVED_OPERATORS if previous is not None else OPERATORS)
    if (operation_id != rule.operation or operation['operation_version'] != 1 or
            tuple(row['name'] for row in operation['arguments']) != rule.argument_names or
            any(not row['required'] or row['nullable'] for row in operation['arguments']) or
            operation['arguments'][0]['schema_ref'] != RECIPE or
            operation['result_schema_ref'] != rule.result_schema or
            operation['result_kinds'] != ['function_source'] or
            operation['input_kinds'] != [rule.definition_kind] or
            operation['unit_domain_binding_policy_id'] != rule.unit_policy):
        fail('OperationContract', 'The selected operation differs from its fixed CORE argument/type/Unit contract')
    if declared['implementation_sha256'] != implementation:
        fail('RuleSource', 'The declaration does not bind the current installed CORE semantic implementation')
    expected_authority = dict(owner_kind='core', owner_id='mathematical_model_provider',
        api_id='MATHEMATICAL_MODEL_PROVIDER_API_v1', api_version=1, operation_id=rule.operation,
        implementation_sha256=implementation,
        admission='installed_registered_public_owner')
    if operation['authority'] != expected_authority:
        fail('OperationOwner', 'The declaration differs from the exact CORE construction owner binding')
    return rule


class QuantityAstSemantics:
    """Validate the coherent physical recipe under the separate installed rule."""
    def __init__(self, codec, catalog, schema_rows, declaration, authority, *, archived_constructor=None):
        if type(catalog) is not SchemaCatalog or type(authority) is not OriginalUnitAuthority:
            fail('OriginalOwners', 'AST semantics requires original schema and Unit owners')
        self.codec, self.catalog, self.authority = codec, catalog, authority
        self.historical = archived_constructor is not None
        self.rule = installed_rule(declaration, archived_constructor=archived_constructor)
        self.declaration = declaration
        self.operation = next(row for row in declaration.declaration()['operations']
                              if row['operation_id'] == self.rule.operation)
        self.rows = {row['schema_id']: row for row in schema_rows}
        self.object_pin = self.rows[OBJECT]['sha256']
        catalog.resolve_document_reference(OBJECT, self.object_pin)

    def check_draft(self, source):
        self.authority.assert_current()
        if type(source) is not dict or source.get('schema') != 'gxtxt.mathematical.function.proposal.v4':
            fail('SourceSchema', 'The constructor requires current complete function source fields')
        # Every real field is checked against its existing C02 property schema.
        # The fresh notation is assembled afterward; no dummy C03 is inserted.
        required = {'schema', 'identity', 'provider', 'definition', 'symbols', 'constants',
            'parameters', 'domains', 'scientific_status', 'evaluation_policy', 'convergence',
            'unit_context', 'inference', 'scientific_assumptions', 'provenance', 'metadata',
            'notation', 'presentation'}
        if set(source) != required:
            fail('SourceFields', 'The constructor must hold every current function source field')
        for name in sorted(required - {'notation'}):
            self.catalog.validate_json_value(encoded(source[name]), OBJECT, self.object_pin,
                                             '#/properties/' + name)
        definition = source['definition']
        if definition['kind'] != self.rule.definition_kind:
            fail('DefinitionUnavailable', 'This rule does not admit another definition kind')
        structural = self.catalog.validate_nodes(encoded({'nodes': definition['nodes']}))
        if not set(structural['operator_ids']) <= self.rule.operators:
            fail('OperatorUnavailable', 'The definition requires an operator outside this registered semantic rule')
        graph = DefinitionGraph(definition['nodes'], definition['root_node_id'])
        graph_receipt = graph.receipt()
        budget = self.operation['budget']
        if (graph_receipt['node_count'] > budget['max_ast_nodes'] or
                graph_receipt['maximum_path_nodes'] > budget['max_depth']):
            fail('OperationBudget', 'The definition exceeds its declared operation node/depth allowance')
        self.authority.check_source_context(source['unit_context'])
        # Initial scalar AST construction is declared, fixed and unfitted.
        # A richer Parameter or inference profile requires its actual owner.
        parameter_ids = set()
        for row in source['parameters']:
            if row['symbol_id'] in parameter_ids:
                fail('ParameterDuplicate', 'A Parameter has more than one current value owner')
            parameter_ids.add(row['symbol_id'])
            if row['declaration_role'] not in {'fixed', 'fixed_index_bound'} or row['constraint_node_ids']:
                fail('ParameterProfileUnavailable', 'This rule requires fixed unconstrained current Parameters')
            if row['value']['kind'] != 'scalar' or row['value']['component']['covariance_binding']['kind'] != 'not_applicable':
                fail('ParameterProfileUnavailable', 'Retained values or inferred covariance require their distinct owner')
            component = row['value']['component']
            if (component['indices'] or component['unit_ref'] != dict(symbol_id=row['symbol_id'], logical_flat_index=0) or
                    component['fit_role'] != 'fixed'):
                fail('ParameterComponent', 'A fixed scalar Parameter must retain its actual scalar component and Unit owner')
        symbols = source['symbols']
        coordinates = source['domains']['definition']
        if coordinates['status'] != 'available' or set(coordinates['coordinate_order']) != {row['id'] for row in symbols if row['role'] == 'free_input'}:
            fail('InputOwnership', 'The function signature must cover its exact declared free inputs')
        if set(definition['output_symbol_ids']) != {row['id'] for row in symbols if row['role'] == 'output'}:
            fail('OutputOwnership', 'The function must name its exact declared output Symbol')
        constant_ids = [row['symbol_id'] for row in source['constants']]
        if len(set(constant_ids)) != len(constant_ids) or set(constant_ids) != {row['id'] for row in symbols if row['role'] == 'constant'}:
            fail('ConstantOwnership', 'Each Constant must have one actual declared Symbol owner')
        if parameter_ids != {row['id'] for row in symbols if row['role'] == 'parameter'}:
            fail('ParameterOwnership', 'Every Parameter Symbol requires exactly one current value row')
        for row in symbols:
            if row['role'] not in {'free_input','output','constant','parameter','bound_index'}:
                fail('SymbolProfileUnavailable', 'This registered rule requires its actual scalar-function Symbol roles')
            if row['type']['kind'] == 'scalar' and row['type']['number_kind'] not in {'integer', 'real'}:
                fail('TypeProfileUnavailable', 'This registered rule requires real/integer scalar declarations')
            if row['role'] == 'parameter' and 'declared_assignment' in row:
                fail('ParameterOwnership', 'An initial assignment cannot replace the current Parameter owner')
            if 'declared_assignment' in row and row['role'] != 'constant':
                fail('AssignmentProfileUnavailable', 'This profile keeps declared assignments on actual Constant Symbols')
            if row['role'] == 'constant' and 'declared_assignment' not in row:
                fail('ConstantOwnership', 'A Constant must retain its actual declared value')
        relationships = check_binding_policy_relationships(source)
        coherent_legacy = self.rule.unit_policy == LEGACY_POLICY
        if coherent_legacy:
            for symbol in source['symbols']:
                if symbol['type']['kind'] == 'scalar':
                    check_coherent_unit(self.authority, symbol['type']['unit'])
        types = check_scalar_unit_types(source, self.authority)
        domains = check_quantity_domains(source, self.authority,
            maximum_work=min(1000000, budget['max_work_units']), historical=coherent_legacy)
        self.authority.assert_current()
        return dict(schema='gxtxt.math.ast-local-semantics.v1', semantic_rule_id=self.rule.identity,
            schema_snapshot_sha256=structural['schema_snapshot_sha256'], graph=graph_receipt,
            bindings=relationships, scalar_unit_types=types, cartesian_domains=domains,
            complete_C02_C03_validated=False, provider_source_runtime_authority_checked=False,
            convergence_truth_checked=False, execution_authorized=False,
            publication_authorized=False, mathematical_admission=False)


class QuantityAstFunction(AstFunction):
    """Reuse the original AST carrier, provenance and faithful notation mechanics."""
    def __init__(self, codec, catalog, schema_rows, declaration, authority, framework, *, archived_constructor=None):
        self.codec, self.catalog, self.declaration = codec, catalog, declaration
        self.authority, self.framework = authority, Path(framework)
        self.rows = {row['schema_id']: row for row in schema_rows}
        self.semantics = QuantityAstSemantics(codec, catalog, schema_rows, declaration, authority, archived_constructor=archived_constructor)
        for identity in (RECIPE, BINDING, NOTATION):
            catalog.resolve_document_reference(identity, self.rows[identity]['sha256'])
        self.unit_context = authority.export_source_context()
        value = declaration.declaration()
        self.binding = dict(provider_id=value['provider_id'], provider_version=value['provider_version'],
            family_id=value['family_id'], manifest_sha256=declaration.receipt()['manifest_raw_sha256'],
            implementation_sha256=value['implementation_sha256'],
            required_apis=[dict(api_id=row['api_id'], minimum_version=row['minimum_api_version'],
                                capabilities=deepcopy(row['capabilities'])) for row in value['required_apis']],
            dependencies=[deepcopy(row['reference']) for row in value['pinned_dependencies']])
        self.provider_reference = dict(kind='provider_model', id=value['provider_id'],
            revision=value['provider_version'], content_sha256=self.binding['manifest_sha256'])
        self.binder_rule = dict(operator_id='gxtxt.binding.scalar-real-index.v1', operator_version=VERSION,
            schema_sha256=self.rows[BINDING]['sha256'], provider_source=deepcopy(self.provider_reference))
        from ast_function_notation_v1 import SERIALIZER
        self.notation_contract = dict(serializer_id=SERIALIZER, serializer_version=VERSION,
            serializer_source_sha256=hashlib.sha256((self.framework/'core/mathematics/ast_function_notation_v1.py').read_bytes()).hexdigest(),
            definition_schema_ref=OBJECT, notation_schema_ref=NOTATION, contexts=['inline','display'],
            safe_package_ids=['amsmath','amssymb'], source_node_mapping_required=True,
            faithfulness_validator_id='gxtxt.ast-function.current-source-correspondence.v1', max_fragment_bytes=262144)
        if value['notation'] != self.notation_contract:
            fail('NotationContract', 'The installed declaration must bind the exact current AST serializer contract')
        codec._tcl.call('source', str(self.framework/'core/mathematics/source_projection_v1.tcl'))
        self.source_sha256 = value['implementation_sha256']

    def construct(self, recipe):
        if self.semantics.historical:
            fail('ReadContractUnavailable', 'A historical quantity validator cannot construct a new Function.')
        return super().construct(recipe)
