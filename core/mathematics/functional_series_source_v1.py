"""Construct and check a declared formal series or its selected finite partial sum."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
from pathlib import Path

from ast_function_notation_v1 import SERIALIZER
from ast_function_semantics_v1 import AstRule, AstSemantics, OBJECT, RECIPE, RULES, RULE as AST_RULE
from ast_function_v1 import AstFunction, BINDING, NOTATION, VERSION, fail
from formal_series_prefix_program_v1 import geometric_prefix_declaration
from provider_manifest_v1 import ProviderManifest
from schema_dispatch_v1 import SchemaCatalog
from unit_type_semantics_v1 import OriginalUnitAuthority


PROVIDER = 'function.functional_series_v1'
WIRE = 'urn:gxtxt:mathematics:geometric-prefix-evaluation-wire:v1'
RULE = AstRule('gxtxt.rule.formal-series-and-prefix.v1', 'construct_function', ('recipe',),
               'expression_ast', OBJECT, 'gxtxt.unit-policy.formal-series.cartesian-dimensionless.v1',
               RULES[AST_RULE].operators)


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


class SeriesSemantics(AstSemantics):
    def __init__(self, codec, catalog, rows, declaration, authority):
        if (type(declaration) is not ProviderManifest or type(catalog) is not SchemaCatalog
                or type(authority) is not OriginalUnitAuthority):
            fail('OriginalOwners', 'Series construction requires the original schema, declaration and Unit owners')
        self.codec, self.catalog, self.rows = codec, catalog, rows
        self.declaration, self.authority, self.rule = declaration, authority, RULE
        self.object_pin = rows[OBJECT]['sha256']
        self.catalog.resolve_document_reference(OBJECT, self.object_pin)
        manifest = declaration.declaration()
        operations = {row['operation_id']: row for row in manifest['operations']}
        if (manifest['provider_id'] != PROVIDER or manifest['provider_version'] != '1.0.0'
                or manifest['family_id'] != 'gxtxt.family.functional-series' or manifest['symbol_kinds'] != ['scalar']
                or manifest['implementation_sha256'] != digest(Path(__file__))
                or set(operations) != {'construct_function', 'evaluate'} or len(manifest['operations']) != 2):
            fail('OperationContract', 'The functional-series declaration requires its registered constructor and evaluator')
        construction = operations[RULE.operation]
        self.operation = construction
        actor = dict(owner_kind='core', owner_id='mathematical_model_provider', api_id='MATHEMATICAL_MODEL_PROVIDER_API_v1',
                     api_version=1, operation_id=RULE.operation, implementation_sha256=digest(Path(__file__)),
                     admission='installed_registered_public_owner')
        if (construction['authority'] != actor or construction['result_kinds'] != ['function_source']
                or construction['result_schema_ref'] != OBJECT or construction['dependency_ids']
                or len(construction['arguments']) != 1):
            fail('OperationContract', 'The registered constructor must accept its complete typed series recipe')
        argument = construction['arguments'][0]
        if (argument['name'] != 'recipe' or argument['schema_ref'] != RECIPE
                or not argument['required'] or argument['nullable']):
            fail('OperationContract', 'The series recipe differs from the registered source contract')
        evaluation = operations['evaluate']
        numeric = evaluation['authority']
        if (evaluation['result_kinds'] != ['numeric_result'] or evaluation['result_schema_ref'] != WIRE
                or evaluation['dependency_ids'] != ['dep.numeric'] or numeric['owner_kind'] != 'module'
                or numeric['owner_id'] != 'math.numeric' or numeric['api_id'] != 'NUMERIC_API_v1'
                or numeric['api_version'] != 1 or numeric['operation_id'] != 'geometric_prefix_evaluate'
                or numeric['admission'] != 'installed_registered_public_owner'):
            fail('OperationContract', 'The series evaluator must use its registered Numeric partial-sum operation')
        for row in operations.values():
            if (row['operation_version'] != 1 or row['input_kinds'] != [RULE.definition_kind]
                    or row['semantic_validator_ids'] != [RULE.identity]
                    or row['unit_domain_binding_policy_id'] != RULE.unit_policy):
                fail('OperationContract', 'The series operations require their complete typed semantic and Unit contracts')

    def check_draft(self, source):
        proof = super().check_draft(source)
        definition = source['definition']
        root = next(node for node in definition['nodes'] if node['id'] == definition['root_node_id'])
        if root['operator_id'] not in {'gxtxt.math.series.formal.v1', 'gxtxt.math.series.partial_sum.v1'}:
            fail('SeriesRoot', 'The Function must define a formal series or an explicitly selected finite partial sum')
        policy = source['evaluation_policy']
        if policy['default_action'] != 'notation_only' or policy['operations'] not in ([], ['evaluate']):
            fail('EvaluationPolicy', 'The series requires an explicit source presentation and evaluation policy')
        if policy['operations']:
            geometric_prefix_declaration(source, self.authority)
            if source['domains']['admitted_evaluation']['status'] != 'available':
                fail('EvaluationDomain', 'An evaluable prefix requires its original admitted evaluation domain')
        return proof


class FunctionalSeries(AstFunction):
    def __init__(self, codec, catalog, schema_rows, declaration, authority, framework):
        self.codec, self.catalog, self.declaration = codec, catalog, declaration
        self.authority, self.framework = authority, Path(framework)
        self.rows = {row['schema_id']: row for row in schema_rows}
        self.semantics = SeriesSemantics(codec, catalog, self.rows, declaration, authority)
        for identity in (RECIPE, BINDING, NOTATION):
            catalog.resolve_document_reference(identity, self.rows[identity]['sha256'])
        self.unit_context = authority.export_source_context()
        manifest = declaration.declaration()
        self.source_sha256 = digest(Path(__file__))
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
            fail('NotationContract', 'The series must use source-derived notation from its installed serializer')
        codec._tcl.call('source', str(self.framework/'core/mathematics/source_projection_v1.tcl'))
