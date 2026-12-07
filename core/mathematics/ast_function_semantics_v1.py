"""Shared installed-rule semantics for complete expression function sources.

Original discovery, loaded source/runtime, operation permissions and lifetime
remain the caller's fences. C01 declarations are inert data: only this fixed
CORE table chooses an implementation. These local checks never grant execution,
publication, convergence evidence or an alternative retained-model authority.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from dataclasses import dataclass
import hashlib
import json
from pathlib import Path
from types import MappingProxyType

from binding_policy_semantics_v1 import check_binding_policy_relationships
from definition_graph_v1 import DefinitionGraph
from domain_semantics_v1 import check_cartesian_real_domains
from provider_manifest_v1 import ProviderManifest
from schema_dispatch_v1 import SchemaCatalog
from unit_type_semantics_v1 import OriginalUnitAuthority, check_scalar_unit_types

OBJECT = 'urn:gxtxt:p012:proposal:c02-object:v4'
RECIPE = 'urn:gxtxt:mathematics:ast-function-recipe:v1'
RULE = 'gxtxt.rule.scalar-real-ast.v1'
UNIT_POLICY = 'gxtxt.unit-policy.scalar-real-ast.cartesian-dimensionless.v1'

# Exact registered operator identities precede helpers that inspect ID fragments.
# New providers can use this rule without changing a provider/family allowlist.
_OPERATORS = frozenset({
    'gxtxt.math.literal.scalar.v1', 'gxtxt.math.literal.boolean.v1',
    'gxtxt.math.symbol.reference.v1', 'gxtxt.math.constant.reference.v1',
    'gxtxt.math.parameter.reference.v1',
    'gxtxt.math.arithmetic.positive.v1', 'gxtxt.math.arithmetic.negative.v1',
    'gxtxt.math.arithmetic.add.v1', 'gxtxt.math.arithmetic.subtract.v1',
    'gxtxt.math.arithmetic.multiply.v1', 'gxtxt.math.arithmetic.divide.v1',
    'gxtxt.math.arithmetic.power.v1',
    'gxtxt.math.function.sin.v1', 'gxtxt.math.function.cos.v1',
    'gxtxt.math.function.tan.v1', 'gxtxt.math.function.exp.v1',
    'gxtxt.math.function.log.v1', 'gxtxt.math.function.log10.v1',
    'gxtxt.math.function.sqrt.v1', 'gxtxt.math.function.abs.v1',
    'gxtxt.math.relation.equal.v1', 'gxtxt.math.relation.not_equal.v1',
    'gxtxt.math.relation.less.v1', 'gxtxt.math.relation.less_equal.v1',
    'gxtxt.math.relation.greater.v1', 'gxtxt.math.relation.greater_equal.v1',
    'gxtxt.math.condition.and.v1', 'gxtxt.math.condition.or.v1',
    'gxtxt.math.condition.not.v1', 'gxtxt.math.piecewise.branch.v1',
    'gxtxt.math.piecewise.v1', 'gxtxt.math.sum.finite.v1',
    'gxtxt.math.series.formal.v1', 'gxtxt.math.series.partial_sum.v1',
    'gxtxt.math.formal.qualify.v1',
})


class AstSemanticError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def fail(code, message):
    raise AstSemanticError(code, message)


def encoded(value):
    return json.dumps(value, ensure_ascii=False, separators=(',', ':'), allow_nan=False).encode('utf-8')


@dataclass(frozen=True)
class AstRule:
    identity: str
    operation: str
    argument_names: tuple
    definition_kind: str
    result_schema: str
    unit_policy: str
    operators: frozenset


# Trusted CORE code supplies this table. Manifest strings cannot add callbacks,
# import modules or turn schema availability into semantic authority.
RULES = MappingProxyType({RULE: AstRule(RULE, 'construct_function', ('recipe',),
    'expression_ast', OBJECT, UNIT_POLICY, _OPERATORS)})


def installed_rule(declaration, operation_id='construct_function'):
    """Bind one complete declared operation to its fixed CORE implementation."""
    if type(declaration) is not ProviderManifest:
        fail('OriginalDeclaration', 'An original held C01 declaration is required')
    declared = declaration.declaration()
    matches = [row for row in declared['operations'] if row['operation_id'] == operation_id]
    if len(matches) != 1:
        fail('OperationUnavailable', 'The installed declaration has no unique selected operation')
    operation = matches[0]
    identities = operation['semantic_validator_ids']
    if len(identities) != 1 or identities[0] not in RULES:
        fail('RuleUnavailable', 'The selected operation requires its complete registered CORE rule set')
    rule = RULES[identities[0]]
    if (operation_id != rule.operation or operation['operation_version'] != 1 or
            tuple(row['name'] for row in operation['arguments']) != rule.argument_names or
            any(not row['required'] or row['nullable'] for row in operation['arguments']) or
            operation['arguments'][0]['schema_ref'] != RECIPE or
            operation['result_schema_ref'] != rule.result_schema or
            operation['result_kinds'] != ['function_source'] or
            operation['input_kinds'] != [rule.definition_kind] or
            operation['unit_domain_binding_policy_id'] != rule.unit_policy):
        fail('OperationContract', 'The selected operation differs from its fixed CORE argument/type/Unit contract')
    implementation = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
    if declared['implementation_sha256'] != implementation:
        fail('RuleSource', 'The declaration does not bind the current installed CORE semantic implementation')
    expected_authority = dict(owner_kind='core', owner_id='mathematical_model_provider',
        api_id='MATHEMATICAL_MODEL_PROVIDER_API_v1', api_version=1, operation_id=rule.operation,
        implementation_sha256=hashlib.sha256(Path(__file__).with_name('ast_function_v1.py').read_bytes()).hexdigest(),
        admission='installed_registered_public_owner')
    if operation['authority'] != expected_authority:
        fail('OperationOwner', 'The declaration differs from the exact CORE construction owner binding')
    return rule


class AstSemantics:
    """Compose original local owners after exact rule and full-node dispatch.

    Draft validation is an internal constructor step; only the caller's final
    C02/C03/source/provenance checks may return a complete function object.
    Unsupported formal relations, complex profiles and retained models keep
    their distinct owners rather than being relabelled as expression sources.
    """
    def __init__(self, codec, catalog, schema_rows, declaration, authority):
        if type(catalog) is not SchemaCatalog or type(authority) is not OriginalUnitAuthority:
            fail('OriginalOwners', 'AST semantics requires original schema and Unit owners')
        self.codec, self.catalog, self.authority = codec, catalog, authority
        self.rule = installed_rule(declaration)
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
        types = check_scalar_unit_types(source, self.authority)
        domains = check_cartesian_real_domains(source, self.authority,
            maximum_work=min(1000000, budget['max_work_units']))
        self.authority.assert_current()
        return dict(schema='gxtxt.math.ast-local-semantics.v1', semantic_rule_id=self.rule.identity,
            schema_snapshot_sha256=structural['schema_snapshot_sha256'], graph=graph_receipt,
            bindings=relationships, scalar_unit_types=types, cartesian_domains=domains,
            complete_C02_C03_validated=False, provider_source_runtime_authority_checked=False,
            convergence_truth_checked=False, execution_authorized=False,
            publication_authorized=False, mathematical_admission=False)
