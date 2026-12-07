"""Construct and verify a declared scalar piecewise Function and its faithful notation."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
from pathlib import Path

from ast_function_notation_v1 import SERIALIZER
from ast_function_semantics_v1 import AstRule, AstSemantics, OBJECT, RECIPE, RULES, RULE as AST_RULE
from ast_function_v1 import AstFunction, BINDING, NOTATION, VERSION, fail
from piecewise_program_v1 import check_evaluable_source
from provider_manifest_v1 import ProviderManifest
from schema_dispatch_v1 import SchemaCatalog
from unit_type_semantics_v1 import OriginalUnitAuthority


PROVIDER = 'function.piecewise_real_v1'
WIRE = 'urn:gxtxt:mathematics:piecewise-evaluation-wire:v2'
DERIVATIVE = 'ordinary_first_derivative'
EXTREMA = 'bounded_piecewise_extrema'
DERIVATIVE_CONSTRUCTOR = 'ac48e76dc0778a0c3009ad4158024633567a6c3ff93dc47c8622777c2c2181f1'
EXTREMA_WIRE = 'urn:gxtxt:mathematics:bounded-piecewise-extrema:v1'
DERIVATIVE_WIRE = 'urn:gxtxt:mathematics:piecewise-ordinary-first-derivative-wire:v1'
VALUE_CONSTRUCTOR = 'e6d08e0a63aa486424862615cf96f12d3a6dfc084ee11f8f11fbc0acd9c9c922'
PREVIOUS_WIRE = 'urn:gxtxt:mathematics:piecewise-evaluation-wire:v1'
PREVIOUS_CONSTRUCTOR = '8a3472eb69627481ee44fc8635a52182c70c264838d010cca52247ee8da6c1b7'
RULE = AstRule('gxtxt.rule.scalar-piecewise.v1', 'construct_function', ('recipe',),
               'expression_ast', OBJECT, 'gxtxt.unit-policy.piecewise.cartesian-dimensionless.v1',
               RULES[AST_RULE].operators)


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


class PiecewiseSemantics(AstSemantics):
    def __init__(self, codec, catalog, rows, declaration, authority, *, archived_constructor=None):
        if (type(declaration) is not ProviderManifest or type(catalog) is not SchemaCatalog
                or type(authority) is not OriginalUnitAuthority):
            fail('OriginalOwners', 'Piecewise construction requires the original schema, declaration and Unit owners')
        self.codec, self.catalog, self.rows = codec, catalog, rows
        self.declaration, self.authority, self.rule = declaration, authority, RULE
        self.object_pin = rows[OBJECT]['sha256']
        self.catalog.resolve_document_reference(OBJECT, self.object_pin)
        manifest = declaration.declaration()
        operations = {row['operation_id']: row for row in manifest['operations']}
        self.constructor_sha256 = digest(Path(__file__))
        wire = WIRE
        self.extrema_declared = archived_constructor is None
        self.derivative_declared = archived_constructor is None
        if archived_constructor is not None:
            previous = archived_constructor.get('previous_sha256')
            if previous not in (PREVIOUS_CONSTRUCTOR, VALUE_CONSTRUCTOR, DERIVATIVE_CONSTRUCTOR) or archived_constructor != dict(previous_sha256=previous, current_sha256=self.constructor_sha256):
                fail('ReadContractUnavailable', 'The stored piecewise constructor has no qualified source transition.')
            self.constructor_sha256 = previous
            self.derivative_declared = previous == DERIVATIVE_CONSTRUCTOR
            if previous == PREVIOUS_CONSTRUCTOR:
                wire = PREVIOUS_WIRE
        expected = {'construct_function', 'evaluate'}
        if self.derivative_declared:
            expected.add(DERIVATIVE)
        if self.extrema_declared:
            expected.add(EXTREMA)
        if (manifest['provider_id'] != PROVIDER or manifest['provider_version'] != '1.0.0'
                or manifest['family_id'] != 'gxtxt.family.scalar-piecewise' or manifest['symbol_kinds'] != ['scalar']
                or manifest['implementation_sha256'] != self.constructor_sha256
                or set(operations) != expected or len(manifest['operations']) != len(expected)):
            fail('OperationContract', 'The piecewise declaration requires its registered constructor and evaluator')
        construction = operations[RULE.operation]
        self.operation = construction
        actor = dict(owner_kind='core', owner_id='mathematical_model_provider', api_id='MATHEMATICAL_MODEL_PROVIDER_API_v1',
                     api_version=1, operation_id=RULE.operation, implementation_sha256=self.constructor_sha256,
                     admission='installed_registered_public_owner')
        if (construction['authority'] != actor or construction['result_kinds'] != ['function_source']
                or construction['result_schema_ref'] != OBJECT or construction['dependency_ids']
                or len(construction['arguments']) != 1):
            fail('OperationContract', 'The registered constructor must accept its complete typed piecewise recipe')
        argument = construction['arguments'][0]
        if (argument['name'] != 'recipe' or argument['schema_ref'] != RECIPE
                or not argument['required'] or argument['nullable']):
            fail('OperationContract', 'The piecewise recipe differs from the registered source contract')
        evaluation = operations['evaluate']
        numeric = evaluation['authority']
        if (evaluation['result_kinds'] != ['numeric_result'] or evaluation['result_schema_ref'] != wire
                or evaluation['dependency_ids'] != ['dep.numeric'] or numeric['owner_kind'] != 'module'
                or numeric['owner_id'] != 'math.numeric' or numeric['api_id'] != 'NUMERIC_API_v1'
                or numeric['api_version'] != 1 or numeric['operation_id'] != 'expression_evaluate'
                or numeric['admission'] != 'installed_registered_public_owner'):
            fail('OperationContract', 'The piecewise evaluator must use its registered Numeric expression operation')
        if self.derivative_declared:
            derivative = operations[DERIVATIVE]
            derivative_authority = derivative['authority']
            if (derivative['result_kinds'] != ['numeric_result'] or derivative['result_schema_ref'] != DERIVATIVE_WIRE
                    or derivative['arguments'] != evaluation['arguments'] or derivative['dependency_ids'] != ['dep.numeric']
                    or derivative_authority != dict(numeric, operation_id='polynomial_evaluate',
                        implementation_sha256='dba9ce38937e36c116f19f8519bcad7b8abc5cfaa2d1070f13856ac158b638d5')):
                fail('OperationContract', 'The ordinary derivative requires the registered Numeric polynomial evaluator')
        if self.extrema_declared:
            extrema = operations[EXTREMA]
            if (extrema['result_kinds'] != ['study_result'] or extrema['result_schema_ref'] != EXTREMA_WIRE
                    or extrema['arguments'][0] != argument or len(extrema['arguments']) != 2
                    or extrema['arguments'][1]['schema_ref'] != 'urn:gxtxt:mathematics:piecewise-study-window:v1'
                    or extrema['dependency_ids'] != ['dep.numeric'] or extrema['authority'] != dict(
                        owner_kind='module', owner_id='viewer.mathematics_explorer', api_id='MATHEMATICS_EXPLORER_API_v1',
                        api_version=1, operation_id='analyzePiecewiseExtrema', implementation_sha256='76ef1bbfd15056041974c9b940e8a69dcb21e82260cd343aa9c321a7e5f0a046',
                        admission='installed_registered_public_owner')):
                fail('OperationContract', 'The bounded extrema Study requires its registered owner and exact result contract.')
        for row in operations.values():
            if (row['operation_version'] != 1 or row['input_kinds'] != [RULE.definition_kind]
                    or row['semantic_validator_ids'] != [RULE.identity]
                    or row['unit_domain_binding_policy_id'] != RULE.unit_policy):
                fail('OperationContract', 'The piecewise operations require their complete typed semantic and Unit contracts')

    def check_draft(self, source):
        proof = super().check_draft(source)
        definition = source['definition']
        root = next(node for node in definition['nodes'] if node['id'] == definition['root_node_id'])
        if root['operator_id'] != 'gxtxt.math.piecewise.v1':
            fail('PiecewiseSource', 'The declared expression must have a piecewise root')
        policy = source['evaluation_policy']
        allowed = ([], ['evaluate'], ['evaluate', DERIVATIVE]) if self.derivative_declared else ([], ['evaluate'])
        if self.extrema_declared:
            allowed += (['evaluate', EXTREMA], ['evaluate', DERIVATIVE, EXTREMA])
        if policy['default_action'] != 'notation_only' or policy['operations'] not in allowed:
            fail('EvaluationPolicy', 'Piecewise construction requires a declared notation or evaluation policy')
        if policy['operations']:
            check_evaluable_source(source, self.authority)
        return proof


class PiecewiseFunction(AstFunction):
    def __init__(self, codec, catalog, schema_rows, declaration, authority, framework, *, archived_constructor=None):
        self.codec, self.catalog, self.declaration = codec, catalog, declaration
        self.authority, self.framework = authority, Path(framework)
        self.rows = {row['schema_id']: row for row in schema_rows}
        self.semantics = PiecewiseSemantics(codec, catalog, self.rows, declaration, authority,
                                            archived_constructor=archived_constructor)
        for identity in (RECIPE, BINDING, NOTATION):
            catalog.resolve_document_reference(identity, self.rows[identity]['sha256'])
        self.unit_context = authority.export_source_context()
        manifest = declaration.declaration()
        self.source_sha256 = self.semantics.constructor_sha256
        self.binding = dict(provider_id=PROVIDER, provider_version=manifest['provider_version'],
            family_id=manifest['family_id'], manifest_sha256=declaration.receipt()['manifest_raw_sha256'],
            implementation_sha256=manifest['implementation_sha256'],
            required_apis=[dict(api_id=row['api_id'], minimum_version=row['minimum_api_version'],
                                capabilities=deepcopy(row['capabilities'])) for row in manifest['required_apis']],
            dependencies=[deepcopy(row['reference']) for row in manifest['pinned_dependencies']])
        self.provider_reference = dict(kind='provider_model', id=PROVIDER, revision=manifest['provider_version'],
                                       content_sha256=self.binding['manifest_sha256'])
        self.binder_rule = dict(operator_id='gxtxt.binding.scalar-real-index.v1', operator_version=VERSION,
                                schema_sha256=self.rows[BINDING]['sha256'], provider_source=deepcopy(self.provider_reference))
        self.notation_contract = dict(serializer_id=SERIALIZER, serializer_version=VERSION,
            serializer_source_sha256=digest(self.framework/'core/mathematics/ast_function_notation_v1.py'),
            definition_schema_ref=OBJECT, notation_schema_ref=NOTATION, contexts=['inline','display'],
            safe_package_ids=['amsmath','amssymb'], source_node_mapping_required=True,
            faithfulness_validator_id='gxtxt.ast-function.current-source-correspondence.v1', max_fragment_bytes=262144)
        if manifest['notation'] != self.notation_contract:
            fail('NotationContract', 'The piecewise Function must use source-derived notation from its installed serializer')
        codec._tcl.call('source', str(self.framework/'core/mathematics/source_projection_v1.tcl'))
