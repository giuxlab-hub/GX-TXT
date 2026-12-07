"""Construct physical finite sums with an explicit, source-owned binary64 evaluation policy."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import hashlib
from pathlib import Path

from ast_function_notation_v1 import SERIALIZER
from ast_function_semantics_v1 import AstRule, OBJECT, RECIPE, encoded
from ast_function_v1 import AstFunction, BINDING, FIELDS, NOTATION, VERSION, fail
from finite_sum_domain_v1 import ARITY, SUM, check_finite_polynomial_domains
from finite_sum_source_qualifications_v1 import check_finite_declarations
from provider_manifest_v1 import ProviderManifest
from schema_dispatch_v1 import SchemaCatalog
from unit_type_semantics_v1 import OriginalUnitAuthority


RULE = AstRule('gxtxt.rule.finite-polynomial-sum.v2', 'construct_function', ('recipe',),
    'expression_ast', OBJECT, 'gxtxt.unit-policy.finite-polynomial.cartesian-linear.v1',
    frozenset(ARITY) | {SUM})


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


class FiniteSumSemantics:
    rule = RULE

    def __init__(self, catalog, rows, declaration, authority):
        if (type(catalog) is not SchemaCatalog or type(declaration) is not ProviderManifest or
                type(authority) is not OriginalUnitAuthority):
            fail('OriginalOwners', 'The finite-sum rule requires the installed schema, C01 and Unit owners')
        self.catalog, self.authority = catalog, authority
        self.object_pin = rows[OBJECT]['sha256']
        manifest = declaration.declaration()
        operations = manifest['operations']
        by_id = {item['operation_id']: item for item in operations}
        if (manifest['provider_id'] != 'function.finite_sum_v1' or manifest['provider_version'] != '1.1.0'
                or len(operations) != 2 or set(by_id) != {'construct_function', 'evaluate'}):
            fail('OperationContract', 'This provider version requires its constructor and registered evaluator')
        evaluation = by_id['evaluate']
        numeric = evaluation['authority']
        if (evaluation['operation_version'] != 1 or evaluation['result_kinds'] != ['numeric_result']
                or evaluation['input_kinds'] != ['expression_ast'] or evaluation['dependency_ids'] != ['dep.numeric']
                or evaluation['result_schema_ref'] != 'urn:gxtxt:mathematics:finite-polynomial-evaluation-wire:v1'
                or evaluation['unit_domain_binding_policy_id'] != RULE.unit_policy
                or evaluation['semantic_validator_ids'] != [RULE.identity]
                or numeric['owner_kind'] != 'module' or numeric['owner_id'] != 'math.numeric'
                or numeric['operation_id'] != 'finite_polynomial_evaluate'
                or numeric['api_id'] != 'NUMERIC_API_v1' or numeric['api_version'] != 1
                or numeric['admission'] != 'installed_registered_public_owner'):
            fail('OperationContract', 'The finite-sum evaluation declaration differs from its registered Numeric operation')
        self.operation = by_id['construct_function']
        op = self.operation
        owner = dict(owner_kind='core', owner_id='mathematical_model_provider',
            api_id='MATHEMATICAL_MODEL_PROVIDER_API_v1', api_version=1, operation_id=RULE.operation,
            implementation_sha256=digest(Path(__file__)), admission='installed_registered_public_owner')
        if (manifest['implementation_sha256'] != digest(Path(__file__).with_name('finite_sum_domain_v1.py')) or
                op['authority'] != owner or op['operation_id'] != RULE.operation or op['operation_version'] != 1 or
                op['semantic_validator_ids'] != [RULE.identity] or op['input_kinds'] != [RULE.definition_kind] or
                op['result_kinds'] != ['function_source'] or op['result_schema_ref'] != OBJECT or
                op['unit_domain_binding_policy_id'] != RULE.unit_policy or len(op['arguments']) != 1):
            fail('OperationContract', 'The finite-sum scientific rule or original constructor binding differs')
        argument = op['arguments'][0]
        if (argument['name'] != 'recipe' or argument['schema_ref'] != RECIPE or
                not argument['required'] or argument['nullable']):
            fail('OperationContract', 'The finite-sum constructor requires its complete typed recipe')

    def check_draft(self, source):
        self.authority.assert_current()
        fields = set(FIELDS) | {'schema','identity','provider','scientific_status','unit_context',
            'inference','provenance','notation','presentation'}
        if set(source) != fields:
            fail('SourceFields', 'The finite-sum constructor requires every original source field')
        for key in sorted(fields - {'notation'}):
            self.catalog.validate_json_value(encoded(source[key]), OBJECT, self.object_pin, '#/properties/' + key)
        structural = self.catalog.validate_nodes(encoded({'nodes': source['definition']['nodes']}))
        if not set(structural['operator_ids']) <= RULE.operators:
            fail('OperatorUnavailable', 'The finite sum requires an operator outside its registered source rule')
        for row in source['parameters']:
            if row['value']['kind'] != 'scalar':
                fail('ParameterProfileUnavailable', 'This coefficient profile requires fixed scalar Parameters')
            component = row['value']['component']
            if (component['indices'] or component['fit_role'] != 'fixed' or
                    component['covariance_binding']['kind'] != 'not_applicable' or
                    component['unit_ref'] != dict(symbol_id=row['symbol_id'], logical_flat_index=0)):
                fail('ParameterComponent', 'A fixed scalar coefficient must preserve its component and Unit binding')
        policy = source['evaluation_policy']
        if (policy['default_action'] != 'notation_only' or policy['operations'] not in ([], ['evaluate'])
                or (policy['operations'] == ['evaluate'] and policy['precision_intent'] != 'binary64')):
            fail('EvaluationAuthority', 'Only explicitly requested binary64 sampling is supported for this finite sum')
        for row in policy['finite_policies']:
            if row['policy']['accumulation'] != dict(owner_operation_id='bounded_indexed_sum', owner_version='1',
                    method='declared_order', precision='binary64', nonfinite_policy='reject',
                    overflow_policy='reject', cancellation_policy='abort_without_result'):
                fail('AccumulationContract', 'A new declaration must identify the installed ordered binary64 reduction')
        budget = self.operation['budget']
        result = check_finite_polynomial_domains(source, self.authority, maximum_work=min(1000000, budget['max_work_units']))
        graph = result['scalar_unit_types']['graph']
        if graph['node_count'] > budget['max_ast_nodes'] or graph['maximum_path_nodes'] > budget['max_depth']:
            fail('OperationBudget', 'The finite sum exceeds its installed node or depth allowance')
        return dict(schema='gxtxt.math.finite-polynomial-local-semantics.v1', semantic_rule_id=RULE.identity,
            graph=graph, cartesian_domains=result, schema_snapshot_sha256=structural['schema_snapshot_sha256'],
            execution_authorized=False, publication_authorized=False, mathematical_admission=False)


class FiniteSumFunction(AstFunction):
    """Use the original AST constructor, provenance projection, C03 serializer and cold verifier."""
    def _check_declarations(self, source):
        check_finite_declarations(self, source)

    def __init__(self, codec, catalog, schema_rows, declaration, authority, framework):
        self.codec, self.catalog, self.declaration = codec, catalog, declaration
        self.authority, self.framework = authority, Path(framework)
        self.rows = {row['schema_id']: row for row in schema_rows}
        self.semantics = FiniteSumSemantics(catalog, self.rows, declaration, authority)
        for identity in (OBJECT, RECIPE, BINDING, NOTATION):
            catalog.resolve_document_reference(identity, self.rows[identity]['sha256'])
        self.unit_context = authority.export_source_context()
        manifest = declaration.declaration()
        self.binding = dict(provider_id=manifest['provider_id'], provider_version=manifest['provider_version'],
            family_id=manifest['family_id'], manifest_sha256=declaration.receipt()['manifest_raw_sha256'],
            implementation_sha256=manifest['implementation_sha256'],
            required_apis=[dict(api_id=row['api_id'], minimum_version=row['minimum_api_version'],
                capabilities=deepcopy(row['capabilities'])) for row in manifest['required_apis']],
            dependencies=[deepcopy(row['reference']) for row in manifest['pinned_dependencies']])
        self.provider_reference = dict(kind='provider_model', id=manifest['provider_id'],
            revision=manifest['provider_version'], content_sha256=self.binding['manifest_sha256'])
        self.binder_rule = dict(operator_id='gxtxt.binding.scalar-real-index.v1', operator_version=VERSION,
            schema_sha256=self.rows[BINDING]['sha256'], provider_source=deepcopy(self.provider_reference))
        self.notation_contract = dict(serializer_id=SERIALIZER, serializer_version=VERSION,
            serializer_source_sha256=digest(self.framework/'core/mathematics/ast_function_notation_v1.py'),
            definition_schema_ref=OBJECT, notation_schema_ref=NOTATION, contexts=['inline','display'],
            safe_package_ids=['amsmath','amssymb'], source_node_mapping_required=True,
            faithfulness_validator_id='gxtxt.ast-function.current-source-correspondence.v1', max_fragment_bytes=262144)
        if manifest['notation'] != self.notation_contract:
            fail('NotationContract', 'The finite sum must bind the complete installed AST notation owner')
        codec._tcl.call('source', str(self.framework/'core/mathematics/source_projection_v1.tcl'))
        self.source_sha256 = digest(Path(__file__))
