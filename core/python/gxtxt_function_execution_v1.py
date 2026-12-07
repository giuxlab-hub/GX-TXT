"""Fixed original-host dispatch for complete installed Function source owners.

Installed catalog entries select a known CORE contract, never imports or
callbacks from data. Complete original source/runtime/Unit and transaction
fences remain mandatory even for notation-only construction and cold reads.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import importlib
import json
import os
from pathlib import Path
import re
import sys

from gxtxt_script_bridge_server import ROOT, BridgeError
from gxtxt_installed_provider_context_v1 import InstalledProviderContext
from gxtxt_mathematical_worker_v1 import framework_file, identity, read_regular
from gxtxt_python_source_observation_v1 import observations
from gxtxt_retained_model_execution_v1 import ModelExecutionContext, ConstructedFunctionResult

OBJECT = 'urn:gxtxt:p012:proposal:c02-object:v4'
SOURCE_SCHEMA = 'gxtxt.mathematical.function.proposal.v4'
PULSE_PROVIDER = 'function.laplace_rectangular_pulse_v1'
PULSE_RULE = 'gxtxt.rule.laplace-pulse.v1'
PULSE_OBJECT = 'urn:gxtxt:mathematics:laplace-pulse-function:v1'
PULSE_SOURCE_SCHEMA = 'gxtxt.mathematical.function.laplace-pulse.v1'
PULSE_REQUEST = 'urn:gxtxt:mathematics:laplace-pulse-request:v1'
VARIATIONAL_RULE = 'gxtxt.rule.variational-quadratic.v1'
RULE = 'gxtxt.rule.scalar-real-ast.v1'
QUANTITY_RULE = 'gxtxt.rule.quantity-real-ast.v1'
POINTWISE_RULE = 'gxtxt.rule.quantity-pointwise-sum.v1'
POINTWISE_PROVIDER = 'function.quantity_pointwise_sum_v1'
FINITE_RULE = 'gxtxt.rule.finite-polynomial-sum.v1'
FINITE_V2 = 'gxtxt.rule.finite-polynomial-sum.v2'
FINITE_V3 = 'gxtxt.rule.finite-polynomial-sum.v3'
SERIES_RULE = 'gxtxt.rule.formal-series-and-prefix.v1'
SERIES_PROVIDER = 'function.functional_series_v1'
PIECEWISE_RULE = 'gxtxt.rule.scalar-piecewise.v1'
PIECEWISE_PROVIDER = 'function.piecewise_real_v1'
FORMAL_CHART_RULE = 'gxtxt.rule.formal-chart-family.v1'
_RULE_OWNERS = {
    FORMAL_CHART_RULE: ('formal_chart_function_v1', 'formal_chart_function_v1', 'FormalChartFunction'),
    VARIATIONAL_RULE: ('variational_quadratic_function_v1', 'variational_quadratic_function_v1', 'VariationalFunction'),
    PIECEWISE_RULE: ('piecewise_function_source_v1', 'piecewise_function_source_v1', 'PiecewiseFunction'),
    SERIES_RULE: ('functional_series_source_v1', 'functional_series_source_v1', 'FunctionalSeries'),
    RULE: ('ast_function_semantics_v1', 'ast_function_v1', 'AstFunction'),
    QUANTITY_RULE: ('quantity_real_ast_function_v1', 'quantity_real_ast_function_v1', 'QuantityAstFunction'),
    'gxtxt.rule.quantity-nested-polynomial.v1': ('nested_polynomial_function_v1','nested_polynomial_function_v1','NestedPolynomialOwner'),
    'gxtxt.rule.quantity-pointwise-sum.v1': ('pointwise_sum_function_v1','pointwise_sum_function_v1','ReferencedSumOwner'),
    FINITE_RULE: ('finite_sum_domain_v1', 'finite_sum_source_v1', 'FiniteSumFunction'),
    FINITE_V3: ('finite_dense_domain_v1', 'finite_sum_source_v3', 'FiniteSumFunction'),
    FINITE_V2: ('finite_sum_domain_v1', 'finite_sum_source_v2', 'FiniteSumFunction'),
}
_AST_MODULES = ('schema_dispatch_v1','provider_manifest_v1','scalar_semantics_v1',
    'definition_graph_v1','ordered_scalar_v1',
    'unit_type_semantics_v1','lexical_semantics_v1','finite_index_law_v1',
    'binding_policy_semantics_v1','domain_semantics_v1','notation_compiler_v1',
    'ast_function_semantics_v1','ast_function_notation_v1','ast_function_v1')


def fail(code, message):
    raise BridgeError('GXTXT:MathematicalProvider:'+code, message)


def _owners(modules):
    directory = ROOT/'core/mathematics'
    for name in modules:
        current = sys.modules.get(name)
        if current is not None and Path(current.__file__).resolve() != directory/(name+'.py'):
            fail('Unavailable', 'A fixed Function owner has a foreign loaded implementation')
    sys.path.insert(0,str(directory))
    try:
        return {name:importlib.import_module(name) for name in modules}
    finally:
        sys.path.remove(str(directory))


class AstFunctionContext(InstalledProviderContext):
    """Declared AST construction without a fictitious Numeric delegate."""

    profile_collection = 'function_profiles'
    profile_schema = 'gxtxt.installed.ast-function-profile.v1'
    object_schema = OBJECT
    construction_schema = 'gxtxt.ast-function.host-construction.v1'
    profile_fields = {'schema','profile_id','version','provider_id','operation_id',
                      'definition_kind','semantic_rule_id','rule_source_sha256','backend_manifest'}
    rule_owners = _RULE_OWNERS

    def __init__(self, host, provider, started_at, *, stored_evaluation=False):
        self.stored_evaluation = stored_evaluation
        super().__init__(host, provider, started_at, profile_collection=self.profile_collection,
            operation_id='construct_function', backend_schema='gxtxt.mathematics.original-host-closure.v1')
        profile = self.profile
        if (set(profile) != self.profile_fields or profile['schema'] != self.profile_schema or
                profile['version'] != '1.0.0' or profile.get('operation_id', 'construct_function') != 'construct_function' or
                profile['definition_kind'] != ('formal_relation' if profile['semantic_rule_id'] == FORMAL_CHART_RULE
                                               else 'expression_ast') or profile['semantic_rule_id'] not in self.rule_owners):
            fail('ProfileUnavailable', 'The installed profile is not a fixed declared AST contract')
        rule_module, owner_module, owner_class = self.rule_owners[profile['semantic_rule_id']]
        self._framework('core/mathematics/'+rule_module+'.py',1048576,profile['rule_source_sha256'])
        self._capture_backend_files()
        # Metadata uses the original Cell encoder; constructed carriers use the
        # original binary owner. Load both fixed owners before capturing the
        # held Python observations, including a metadata-only first invocation.
        import gxtxt_cell_v1
        import gxtxt_scientific_binary_v1
        source_modules = [*_AST_MODULES, rule_module, owner_module]
        if profile['semantic_rule_id'] in (FINITE_V2,FINITE_V3):
            source_modules.append('finite_sum_source_v1')
        if profile['semantic_rule_id'] == FINITE_V3:
            source_modules.extend(('finite_sum_source_v2','finite_sum_source_qualifications_v2',
                                   'finite_dense_coefficients_v1','ast_indexed_notation_v1'))
        if profile['semantic_rule_id'] == SERIES_RULE:
            source_modules.extend(('formal_series_prefix_program_v1','finite_polynomial_program_v1','finite_sum_domain_v1'))
        if profile['semantic_rule_id'] == PIECEWISE_RULE:
            source_modules.extend(('piecewise_partition_v1','piecewise_program_v1','piecewise_derivative_program_v1',
                                   'finite_polynomial_program_v1','finite_sum_domain_v1','piecewise_addition_v1','piecewise_product_scale_v1'))
        if profile['semantic_rule_id'] == PULSE_RULE:
            source_modules.append('laplace_pulse_notation_v1')
        if profile['semantic_rule_id'] == 'gxtxt.rule.quantity-pointwise-sum.v1':
            source_modules.extend(('pointwise_source_recipe_v1','pointwise_source_addition_v1',
                                   'pointwise_quantity_domains_v1','pointwise_reference_notation_v1'))
        if profile['semantic_rule_id'] == 'gxtxt.rule.quantity-nested-polynomial.v1':
            from gxtxt_nested_polynomial_evaluation_v1 import WIRE as nested_wire
            self.finite_execution_modules = {
                'gxtxt_nested_polynomial_evaluation_v1':'core/python/gxtxt_nested_polynomial_evaluation_v1.py'
            }
            source_modules.extend(('nested_source_plan_v1','nested_reference_notation_v1',
                                   'pointwise_sum_function_v1','pointwise_source_recipe_v1',
                                   'pointwise_source_addition_v1','pointwise_quantity_domains_v1',
                                   'pointwise_reference_notation_v1'))
        if profile['semantic_rule_id'] == FORMAL_CHART_RULE:
            source_modules.append('formal_chart_family_v1')
        if profile['semantic_rule_id'] == FINITE_V3:
            source_modules.extend(('finite_family_algebra_v1','finite_family_transforms_v1'))
        if profile['semantic_rule_id'] in (RULE, FINITE_V3):
            source_modules.extend(('ast_lexical_algebra_v1', 'ast_lexical_transforms_v1'))
        self.required_modules = tuple(dict.fromkeys(source_modules))
        self.owners = _owners(self.required_modules)
        self.source_owner_class = getattr(self.owners[owner_module], owner_class)
        schema = self.owners['schema_dispatch_v1']
        self.codec = schema.NativeJsonCodec(ROOT/'core/workspace/libgxtxt_workspace.so')
        documents = tuple(schema.SchemaDocument(row['schema_id'],row['sha256'],
            self._framework(row['path'],1048576,row['sha256'])) for row in self.catalog_value['schemas'])
        self.catalog = schema.SchemaCatalog(self.codec,documents,tuple(schema.OperatorBinding(
            row['operator_id'],row['schema_id'],row['schema_sha256']) for row in self.catalog_value['operators']))
        registration = self.catalog_value['provider_schema']
        definition = host.as_dict(self.discovery['declaration'])
        manifest = self._framework(Path(str(definition['manifest'])).relative_to(ROOT).as_posix(),1048576)
        self.declaration = self.owners['provider_manifest_v1'].ProviderManifest(self.codec,self.catalog,
            manifest,registration['schema_id'],registration['sha256'],provider,self.codec.decode(manifest)['provider_version'])
        selected = [row for row in self.declaration.declaration()['operations'] if row['operation_id'] == 'construct_function']
        if len(selected) != 1 or selected[0]['script_admission'] != 'script_callable':
            fail('OperationUnavailable', 'The installed AST construction is not available through the original public bridge')
        expected_dependency = dict(reference=dict(kind='provider_model',id='MATHEMATICAL_MODEL_PROVIDER_API_v1',
            revision='installed.host.v1',content_sha256=self.backend_sha256),provider_version='1.0.0',required_for=['notation'])
        declared = self.declaration.declaration()
        if profile['semantic_rule_id'] == PULSE_RULE:
            authority = dict(owner_kind='core', owner_id='mathematical_model_provider',
                api_id='MATHEMATICAL_MODEL_PROVIDER_API_v1', api_version=1,
                operation_id='construct_function', implementation_sha256=profile['rule_source_sha256'],
                admission='installed_registered_public_owner')
            if selected[0]['authority'] != authority:
                fail('OperationUnavailable', 'The formal pulse requires its installed CORE constructor authority')
        dependencies = [expected_dependency]
        apis = []
        if profile['semantic_rule_id'] == 'gxtxt.rule.quantity-nested-polynomial.v1':
            evaluator, = [row for row in declared['operations'] if row['operation_id']=='evaluate']
            evaluator_path=str(ROOT/self.finite_execution_modules['gxtxt_nested_polynomial_evaluation_v1'])
            authority=dict(owner_kind='core',owner_id='mathematical_model_provider',
                api_id='MATHEMATICAL_MODEL_PROVIDER_API_v1',api_version=1,operation_id='evaluate_dataset_function',
                implementation_sha256=self.files[evaluator_path][1],admission='installed_registered_public_owner')
            if (evaluator['authority']!=authority or evaluator['result_schema_ref']!=nested_wire
                    or evaluator['dependency_ids'] or evaluator['script_admission']!='script_callable'):
                fail('OperationUnavailable','Nested evaluation differs from the exact installed composition owner.')
        if profile['semantic_rule_id'] in (FINITE_V2,FINITE_V3,SERIES_RULE,PIECEWISE_RULE,QUANTITY_RULE,POINTWISE_RULE):
            indexed = profile['semantic_rule_id'] == FINITE_V3
            collection = 'finite_dense_execution_profiles' if indexed else 'finite_execution_profiles'
            filename = 'numeric-indexed-backend.json' if indexed else 'numeric-evaluation-backend.json'
            if profile['semantic_rule_id'] == SERIES_RULE:
                collection, filename = 'series_execution_profiles', 'numeric-prefix-backend.json'
            if profile['semantic_rule_id'] == PIECEWISE_RULE:
                collection, filename = 'piecewise_execution_profiles', 'numeric-piecewise-backend.json'
            if profile['semantic_rule_id'] == QUANTITY_RULE:
                collection, filename = 'quantity_execution_profiles', 'numeric-quantity-backend.json'
            if profile['semantic_rule_id'] == POINTWISE_RULE:
                collection, filename = 'pointwise_execution_profiles', 'numeric-pointwise-backend.json'
            self.finite_backend_path = 'plugins/models/'+provider+'/'+filename
            finite = [r for r in self.catalog_value.get(collection, []) if r['provider_id'] == provider]
            if len(finite) != 1:
                fail('ProfileDependencies', 'The finite evaluator requires one installed Numeric actor')
            actor = finite[0]['backend_manifest']
            if actor['path'] != self.finite_backend_path:
                fail('ProfileDependencies', 'The finite evaluator must use the registered Numeric backend')
            self.finite_backend_sha256 = actor['sha256']
            if not re.fullmatch('[a-f0-9]{64}',self.finite_backend_sha256):
                fail('ProfileDependencies','The declared finite Numeric backend must have an exact digest')
            dependencies.append(dict(reference=dict(kind='provider_model', id='NUMERIC_API_v1',
                revision='installed.backend.v1', content_sha256=self.finite_backend_sha256),
                provider_version='1.67.0', required_for=['evaluate']))
            apis.append(dict(dependency_id='dep.numeric', api_id='NUMERIC_API_v1', minimum_api_version=1,
                             capabilities=['safe_mathematical_expressions' if profile['semantic_rule_id'] in (PIECEWISE_RULE,QUANTITY_RULE,POINTWISE_RULE)
                                           else 'bounded_indexed_sum'], required_for=['evaluate']))
        if profile['semantic_rule_id'] == PIECEWISE_RULE:
            # The value expression and the ordinary derivative have distinct registered Numeric runtimes.
            retained, = [r for r in self.catalog_value['retained_profiles'] if r['provider_id'] == 'polynomial.scaled_binary64_v1']
            profile_data = self.codec.decode(self._framework(retained['path'], 65536, retained['sha256']))
            self.derivative_backend = profile_data['backend_manifest']
            if self.derivative_backend['path'] != 'plugins/models/polynomial.scaled_binary64_v1/backend.json':
                fail('ProfileDependencies', 'The derivative requires the original registered polynomial runtime')
            dependencies.append(dict(reference=dict(kind='provider_model', id='polynomial.scaled_binary64_v1',
                revision='installed.backend.v1', content_sha256=self.derivative_backend['sha256']),
                provider_version='1.0.0', required_for=['study']))
            apis[0]['capabilities'].append('polynomial_fit')
            apis[0]['required_for'].append('study')
        if (declared['pinned_dependencies'] != dependencies or declared['required_apis'] != apis or selected[0]['dependency_ids']):
            fail('ProfileDependencies', 'The AST provider dependencies differ from its installed constructor and numerical actors')
        self.unit_authority = self.owners['unit_type_semantics_v1'].OriginalUnitAuthority(host.tcl)
        self.unit_context = self.unit_authority.export_source_context()
        self.owner = self.source_owner_class(self.codec,self.catalog,
            self.catalog_value['schemas'],self.declaration,self.unit_authority,ROOT)
        self.python_sources = self._scientific_python_sources()
        self.assert_current()

    def _scientific_python_sources(self):
        loaded = observations()
        required = set(self.required_modules) | {'gxtxt_function_execution_v1',
            'gxtxt_installed_provider_context_v1','gxtxt_function_read_contract_v1',
            'gxtxt_retained_model_execution_v1','gxtxt_mathematical_worker_v1',
            'gxtxt_cell_v1','gxtxt_scientific_binary_v1','numpy'}
        required.update(getattr(self,'finite_execution_modules', ()))
        if not required <= set(loaded):
            fail('PythonSourceUnavailable', 'Function owners lack original held Python source observations')
        expected = self._python_source_digests(loaded, required)
        for name in getattr(self,'finite_execution_modules', ()):
            path = str(ROOT/self.finite_execution_modules[name])
            expected[path] = self.files[path][1]
        selected = {}
        for name,record in loaded.items():
            if name in ('piecewise_partition_v1','piecewise_program_v1','piecewise_function_source_v1',
                        'piecewise_addition_v1','piecewise_product_scale_v1','gxtxt_piecewise_evaluation_v1','gxtxt_piecewise_numeric_v1','finite_polynomial_program_v1','finite_dense_program_v1','formal_series_prefix_program_v1','gxtxt_geometric_prefix_evaluation_v1','gxtxt_finite_function_evaluation_v1','gxtxt_finite_term_evaluation_v1','finite_term_selection_v1','finite_family_algebra_v1',
                        'finite_family_transforms_v1','ast_lexical_algebra_v1','ast_lexical_transforms_v1','declared_physical_surface_v1',
                        'koren_static_function_v1','koren_static_model_v1','retained_fourier_function_v1',
                        'accepted_polynomial_function_v1','accepted_polynomial_state_v1','accepted_curve_function_v1','accepted_fitted_models_v1',
                        'laplace_pulse_function_v1','laplace_pulse_notation_v1','variational_quadratic_function_v1') and name not in required:
                continue
            filename = record['path']
            if (name in required or filename.startswith(str(ROOT/'core/mathematics')+'/') or
                    name.startswith(('numpy.','jsonschema.','referencing.','attr.','attrs.','rpds.')) or
                    name in {'fractions','numbers','decimal','_decimal','dataclasses',
                             'gxtxt_function_object_host_v1','gxtxt_script_inspection'}):
                if (not record['cached_owner_current'] or expected.get(filename) != record['sha256'] or
                        identity(Path(filename).stat(follow_symlinks=False)) != record['physical_version']):
                    fail('PythonSourceChanged', 'Loaded Function owner differs from its actual installed Host source closure')
                selected[name] = record
        return selected

    def assert_current(self, *, full_digest=False):
        self.remaining_ms()
        self._check_python_state()
        if any(os.environ.get(key) != value for key,value in self.backend['environment'].items()):
            fail('SourceChanged', 'Original Function Host environment changed')
        self._check_provider_files(digests=full_digest or not self.stored_evaluation)

    def evaluate_finite(self, admitted, queries, *, term_selection=None):
        derivative = self.provider == PIECEWISE_PROVIDER and self.bridge_operation == 'evaluate_dataset_function_derivative'
        terms = self.bridge_operation == 'evaluate_dataset_terms'
        if terms != (term_selection is not None) or (terms and self.provider not in ('function.finite_sum_v1', SERIES_PROVIDER)):
            fail('OperationUnavailable', 'Selected terms require an admitted finite or geometric-prefix Function')
        if self.provider not in ('function.finite_sum_v1', SERIES_PROVIDER, PIECEWISE_PROVIDER, 'function.quantity_real_ast_v1', POINTWISE_PROVIDER) or (self.bridge_operation != 'evaluate_dataset_function' and not derivative and not terms):
            fail('OperationUnavailable', 'Finite samples require the canonical stored evaluation owner')
        from gxtxt_function_read_contract_v1 import C105_FINITE_ACTOR, qualified_finite_actor
        saved = qualified_finite_actor(self,admitted.source)
        if saved is None:
            fail('ExecutionContract','The source has no qualified installed finite numerical actor')
        reference = dict(path=self.finite_backend_path,sha256=self.finite_backend_sha256)
        if saved == C105_FINITE_ACTOR and saved != self.finite_backend_sha256:
            reference, = [r['backend_manifest'] for r in self.catalog_value['finite_execution_profiles']
                          if r['provider_id'] == self.provider]
        self.evaluation_actor = reference
        manifest = json.loads(self._framework(reference['path'],1048576,reference['sha256']))
        names = {'gxtxt_finite_function_evaluation_v1':'core/python/gxtxt_finite_function_evaluation_v1.py',
                 'finite_polynomial_program_v1':'core/mathematics/finite_polynomial_program_v1.py'}
        self.indexed_evaluation = (reference['sha256'] == self.finite_backend_sha256 and
            any(row['operator_id'] == 'gxtxt.math.parameter.indexed.v1' for row in admitted.source['definition']['nodes']))
        if self.indexed_evaluation:
            names['finite_dense_program_v1'] = 'core/mathematics/finite_dense_program_v1.py'
        if self.provider == SERIES_PROVIDER:
            names['formal_series_prefix_program_v1'] = 'core/mathematics/formal_series_prefix_program_v1.py'
            names['gxtxt_geometric_prefix_evaluation_v1'] = 'core/python/gxtxt_geometric_prefix_evaluation_v1.py'
        if terms:
            names['gxtxt_finite_term_evaluation_v1'] = 'core/python/gxtxt_finite_term_evaluation_v1.py'
            names['finite_term_selection_v1'] = 'core/mathematics/finite_term_selection_v1.py'
        if self.provider == PIECEWISE_PROVIDER:
            names['piecewise_program_v1'] = 'core/mathematics/piecewise_program_v1.py'
            if not derivative:
                names['gxtxt_piecewise_numeric_v1'] = 'core/python/gxtxt_piecewise_numeric_v1.py'
                names['gxtxt_piecewise_evaluation_v1'] = 'core/python/gxtxt_piecewise_evaluation_v1.py'
        if self.provider == 'function.quantity_real_ast_v1':
            names['quantity_expression_samples_v1'] = 'core/mathematics/quantity_expression_samples_v1.py'
            names['gxtxt_piecewise_numeric_v1'] = 'core/python/gxtxt_piecewise_numeric_v1.py'
            names['gxtxt_quantity_expression_evaluation_v1'] = 'core/python/gxtxt_quantity_expression_evaluation_v1.py'
        if self.provider == POINTWISE_PROVIDER:
            names['gxtxt_piecewise_numeric_v1'] = 'core/python/gxtxt_piecewise_numeric_v1.py'
            names['gxtxt_pointwise_evaluation_v1'] = 'core/python/gxtxt_pointwise_evaluation_v1.py'
        if derivative:
            names['piecewise_derivative_program_v1'] = 'core/mathematics/piecewise_derivative_program_v1.py'
            names['gxtxt_piecewise_derivative_v1'] = 'core/python/gxtxt_piecewise_derivative_v1.py'
        for module, source in names.items():
            records = [r for r in manifest['framework_files'] if r['path'] == source]
            if len(records) != 1:
                fail('ExecutionContract', 'The finite execution owner is missing from the installed actor')
            self._observe_framework_member(source)
            loaded = sys.modules.get(module)
            if loaded is not None and Path(loaded.__file__).resolve() != ROOT/source:
                fail('ExecutionContract', 'A loaded finite execution owner differs from the registered source')
        self.owners.update(_owners(tuple(name for name, path in names.items() if path.startswith('core/mathematics/'))))
        evaluators = {PIECEWISE_PROVIDER:'gxtxt_piecewise_evaluation_v1', SERIES_PROVIDER:'gxtxt_geometric_prefix_evaluation_v1'}
        evaluators['function.quantity_real_ast_v1'] = 'gxtxt_quantity_expression_evaluation_v1'
        evaluators[POINTWISE_PROVIDER] = 'gxtxt_pointwise_evaluation_v1'
        if derivative:
            evaluators[PIECEWISE_PROVIDER] = 'gxtxt_piecewise_derivative_v1'
        evaluator_name = 'gxtxt_finite_term_evaluation_v1' if terms else evaluators.get(self.provider,'gxtxt_finite_function_evaluation_v1')
        evaluator = importlib.import_module(evaluator_name)
        if terms and self.provider == SERIES_PROVIDER:
            importlib.import_module('gxtxt_geometric_prefix_evaluation_v1')
        self.finite_execution_modules = names
        observed = self._scientific_python_sources()
        self.python_sources.update({name:observed[name] for name in names})
        self.assert_current()
        if terms:
            return evaluator.evaluate(admitted,queries,term_selection,saved)
        return evaluator.evaluate(admitted,queries)

    def prove_arguments(self, control):
        run = self.host.modules['MATHEMATICAL_MODEL_PROVIDER_API_v1']._run
        if hasattr(self, 'read_contract'):
            return run(self.host, '::GX::MathematicalWorker::_startInstalledReadContractResource',
                self.provider, self.read_contract['reference']['manifest_sha256'],
                control, timeout_ms=self.remaining_ms())
        return run(self.host,'::GX::MathematicalWorker::_startInstalledProviderResource',
            self.provider,'construct_function',control,timeout_ms=self.remaining_ms())

    def _checked_recipe(self, raw_arguments, worker):
        if type(worker) is not dict or set(worker) != {'schema','declaration','arguments'} or worker['schema'] != 'gxtxt.math.provider-arguments-result.v1':
            fail('Protocol', 'The original managed owner did not supply an exact declared-argument result')
        declaration = worker['declaration']
        for key,value in self.declaration.receipt().items():
            if declaration.get(key) != value:
                fail('SourceChanged', 'Managed declaration differs from the current original installed owner')
        for key,path in [('catalog_sha256','catalog.json'),('runtime_sha256','runtime.json'),('bundle_sha256','implementation.json')]:
            if declaration.get(key) != self.files[str(ROOT/'core/mathematics/runtime'/path)][1]:
                fail('SourceChanged', 'Managed argument proof differs from the held source/runtime/catalog context')
        prepared = self.declaration.prepare_arguments('construct_function',raw_arguments)
        if worker['arguments'] != prepared.receipt():
            fail('SourceChanged', 'Managed proof differs from the complete exact current recipe bytes')
        self.assert_current()
        return prepared.named()['recipe']

    def construct(self, raw_arguments, worker):
        recipe = self._checked_recipe(raw_arguments,worker)
        source = self.owner.construct(recipe)
        receipt = self.owner.validate(source)
        receipt.update(schema=self.construction_schema,provider_id=self.provider,
            profile_sha256=hashlib.sha256(self.profile_bytes).hexdigest(),
            request_raw_sha256=hashlib.sha256(raw_arguments).hexdigest(),
            unit_context_sha256=self.unit_context['fingerprint_sha256'],registered_execution_performed=False,
            mathematical_dataset_admission=False,wall_budget_ms=self.wall_limit_ms,
            source_runtime_permission_checked=True,original_host_source_runtime_unit_checked=True)
        encoded = self.owners['ast_function_semantics_v1'].encoded(source)
        carrier = self.codec._tcl.call('::GX::workspaceNative','mathematical_carrier_encode',encoded)
        if type(carrier) is not bytes:
            fail('Protocol', 'The original native carrier lost its byte-array identity')
        receipt.update(carrier_byte_count=len(carrier),carrier_sha256=hashlib.sha256(carrier).hexdigest())
        self.assert_current()
        return ConstructedFunctionResult(self,self.owner,source,carrier,receipt)

    def decode_function(self, carrier):
        if type(carrier) is not bytes or not 1 <= len(carrier) <= 16777280:
            fail('Carrier', 'A bounded original native mathematical carrier is required')
        try:
            text = self.codec._tcl.call('::GX::workspaceNative','mathematical_carrier_decode',carrier)
            source = self.codec.decode(str(text).encode('utf-8'))
            self.catalog.validate_document(self.owners['ast_function_semantics_v1'].encoded(source),
                self.object_schema,self.owner.rows[self.object_schema]['sha256'])
        except MemoryError:
            raise
        except Exception as error:
            fail('Carrier', 'Original native mathematical source structure is invalid')
        if source['definition']['kind'] != self.profile['definition_kind']:
            fail('FunctionSource', 'The carrier does not bind this exact original installed AST source owner')
        owner = self.owner
        if source['provider'] != owner.binding:
            self.read_contract = self._capture_function_read_contract(source, self.declaration)
            registration = self.catalog_value['provider_schema']
            self.read_current_declaration = self.declaration
            raw = self.read_contract['provider_bytes']
            self.read_declaration = self.owners['provider_manifest_v1'].ProviderManifest(
                self.codec, self.catalog, raw, registration['schema_id'], registration['sha256'],
                self.provider, self.codec.decode(raw)['provider_version'])
            historical_rule = self.read_contract['profile']['semantic_rule_id']
            if historical_rule not in self.rule_owners:
                fail('ReadContractUnavailable', 'The historical Function has no installed source validator')
            _, module, owner_class = self.rule_owners[historical_rule]
            if module not in self.owners:
                fail('ReadContractUnavailable', 'The historical source validator is outside this provider closure')
            reader_options = {}
            transitions = {POINTWISE_RULE:'pointwise_rule_transition', QUANTITY_RULE:'quantity_rule_transition',
                           PIECEWISE_RULE:'piecewise_rule_transition'}
            if historical_rule in transitions:
                archived = self.read_contract['profile']['rule_source_sha256']
                if archived != self.profile['rule_source_sha256']:
                    transition = self.read_contract.get(transitions[historical_rule])
                    if transition != dict(previous_sha256=archived, current_sha256=self.profile['rule_source_sha256']):
                        fail('ReadContractUnavailable', 'The original Function has no qualified constructor transition.')
                    reader_options['archived_constructor'] = transition
            self.read_owner = getattr(self.owners[module], owner_class)(self.codec, self.catalog,
                self.catalog_value['schemas'], self.read_declaration, self.read_unit_authority, ROOT, **reader_options)
            owner = self.read_owner
            if source['provider'] != owner.binding:
                fail('FunctionSource', 'The carrier does not preserve its exact authenticated historical binding')
        raw = self.owners['ast_function_semantics_v1'].encoded(dict(recipe=owner.recipe(source)))
        self.assert_current()
        return source,raw

    def admit_function(self, carrier, source, raw_arguments, worker, *, verify_with=None):
        owner = self.owner
        if hasattr(self, 'read_contract'):
            worker, model = self._checked_function_read_proof(raw_arguments, worker, 'construct_function')
            if model != {}:
                fail('Protocol', 'An AST read contract cannot grant retained model semantics')
            owner = self.read_owner
        recipe = self._checked_recipe(raw_arguments,worker)
        if owner.recipe(source) != recipe:
            fail('SourceChanged', 'The drained managed arguments differ from the actual complete source')
        if verify_with is not None:
            owner = verify_with(owner, source)
        receipt = owner.validate(source)
        identities = owner.projections(source)
        receipt.update(schema='gxtxt.function-object.host-admission.v1',provider_id=self.provider,
            profile_sha256=hashlib.sha256(self.profile_bytes).hexdigest(),
            carrier_sha256=hashlib.sha256(carrier).hexdigest(),carrier_byte_count=len(carrier),
            unit_context_sha256=self.unit_context['fingerprint_sha256'],
            registered_execution_performed=False,mathematical_dataset_admission=False,
            source_runtime_permission_checked=True,original_host_source_runtime_unit_checked=True)
        metadata = dict(object_schema_id=self.object_schema,**{key:identities[key] for key in
            ('source_definition_sha256','source_metadata_sha256','source_view_sha256','source_projection_id')})
        self.assert_current()
        if hasattr(self, 'read_contract'):
            receipt.update(read_contract=self.read_contract['reference'],
                historical_definition_contract_checked=True, current_runtime_separately_checked=True)
        return owner,receipt,metadata

    def description(self):
        """Current inert recipe context, never a portable access capability."""
        from copy import deepcopy
        if self.profile['semantic_rule_id'] == FORMAL_CHART_RULE:
            result = self.owner.description()
            result.update(profile_sha256=hashlib.sha256(self.profile_bytes).hexdigest(),
                          source_runtime_current_at_capture=True)
            self.assert_current()
            return ConstructionContextResult(self, result)
        if self.profile['semantic_rule_id'] == VARIATIONAL_RULE:
            schema = self.owners['variational_quadratic_function_v1'].REQUEST
            result = dict(schema='gxtxt.function-construction-context.v1', provider=deepcopy(self.owner.binding),
                          unit_context=deepcopy(self.unit_context), recipe_schema_id=schema,
                          recipe_schema_sha256=self.owner.rows[schema]['sha256'], semantic_rule_id=VARIATIONAL_RULE,
                          profile_sha256=hashlib.sha256(self.profile_bytes).hexdigest(), formal_only=True,
                          source_runtime_current_at_capture=True, mathematical_admission=False,
                          execution_authorized=False, publication_authorized=False)
            self.assert_current()
            return ConstructionContextResult(self, result)
        supported = self.owner.semantics.rule.operators
        operators = [dict(operator_id=row['operator_id'],schema_id=row['schema_id'],
                          schema_sha256=row['schema_sha256']) for row in self.catalog_value['operators']
                     if row['operator_id'] in supported]
        if {row['operator_id'] for row in operators} != supported:
            fail('OperatorUnavailable', 'The complete fixed construction rule lacks installed operator bindings')
        result = dict(schema='gxtxt.function-construction-context.v1',
            provider=deepcopy(self.owner.binding),binder_rule=deepcopy(self.owner.binder_rule),
            unit_context=deepcopy(self.unit_context),operators=operators,
            recipe_schema_id='urn:gxtxt:mathematics:ast-function-recipe:v1',
            recipe_schema_sha256=self.owner.rows['urn:gxtxt:mathematics:ast-function-recipe:v1']['sha256'],
            semantic_rule_id=self.owner.semantics.rule.identity,profile_sha256=hashlib.sha256(self.profile_bytes).hexdigest(),
            source_runtime_current_at_capture=True,mathematical_admission=False,
            execution_authorized=False,publication_authorized=False,
            qualification='Inert declarations only. Construction rechecks actual installed source, original Units and complete recipe; this context may become stale and grants no authority.')
        self.assert_current()
        return ConstructionContextResult(self,result)


class LaplacePulseContext(AstFunctionContext):
    """Admit the formal pulse through the original AST and Unit owners."""

    profile_collection = 'laplace_pulse_profiles'
    profile_schema = 'gxtxt.installed.laplace-pulse-function.v1'
    profile_fields = AstFunctionContext.profile_fields - {'profile_id', 'operation_id'}
    object_schema = PULSE_OBJECT
    construction_schema = 'gxtxt.laplace-pulse.host-construction.v1'
    rule_owners = {PULSE_RULE: ('laplace_pulse_function_v1', 'laplace_pulse_function_v1', 'LaplacePulseFunction')}

    def __init__(self, host, provider, started_at):
        if provider != PULSE_PROVIDER:
            fail('ProfileUnavailable', 'The formal pulse profile belongs to its fixed installed provider')
        super().__init__(host, provider, started_at)

    def description(self):
        from copy import deepcopy
        self.assert_current()
        return ConstructionContextResult(self, dict(
            schema='gxtxt.function-construction-context.v1', provider=deepcopy(self.owner.binding),
            unit_context=deepcopy(self.unit_context), recipe_schema_id=PULSE_REQUEST,
            recipe_schema_sha256=self.owner.rows[PULSE_REQUEST]['sha256'], semantic_rule_id=PULSE_RULE,
            profile_sha256=hashlib.sha256(self.profile_bytes).hexdigest(), formal_only=True,
            source_runtime_current_at_capture=True, mathematical_admission=False,
            execution_authorized=False, publication_authorized=False))


class ConstructionContextResult(dict):
    """Hold the actual original context through metadata result encoding."""
    def __init__(self, context, value):
        super().__init__(value)
        self.context = context

    def validate_wire(self, encoded):
        from gxtxt_script_bridge_server import encode_value
        self.context.assert_current()
        if encoded != encode_value(dict(self)):
            fail('Protocol', 'Construction declarations lost their exact original wire identity')
        self.context.assert_current()


def function_context(host, provider, started_at, *, declared_only=False, bridge_operation=None):
    """Installed lookup selects a fixed contract; full live admission follows."""
    if type(provider) is not str or re.fullmatch('[A-Za-z][A-Za-z0-9_.-]{0,127}',provider) is None:
        fail('ProviderIdentity', 'Choose an exact installed Function provider')
    path = framework_file('core/mathematics/runtime/catalog.json')
    before = identity(path.stat(follow_symlinks=False))
    raw = read_regular(path,2097152)
    if identity(path.stat(follow_symlinks=False)) != before:
        fail('SourceChanged', 'Installed Function selection changed during capture')
    catalog = json.loads(raw)
    matches = [(collection,row) for collection in ('retained_profiles','function_profiles','physical_surface_profiles',
                                                   'koren_static_profiles','fourier_profiles','laplace_pulse_profiles')
               for row in catalog.get(collection,[]) if row['provider_id'] == provider]
    if len(matches) != 1:
        fail('ProfileUnavailable', 'The installed provider has no unique fixed Function profile')
    collection,_ = matches[0]
    if declared_only and collection == 'retained_profiles':
        fail('OperationUnavailable', 'Declared construction requires its actual installed construction contract')
    if collection == 'retained_profiles':
        context = ModelExecutionContext(host, provider, started_at,
                                        stored_evaluation=bridge_operation == 'evaluate_dataset_function')
    elif provider == 'function.accepted_polynomial_v1':
        from gxtxt_accepted_polynomial_host_v1 import AcceptedPolynomialContext
        context = AcceptedPolynomialContext(host, provider, started_at)
    elif provider == 'function.accepted_pchip_v1':
        from gxtxt_accepted_polynomial_host_v1 import AcceptedPchipContext
        context = AcceptedPchipContext(host, provider, started_at)
    elif provider == 'function.accepted_exponential_v1':
        from gxtxt_accepted_polynomial_host_v1 import AcceptedExponentialContext
        context = AcceptedExponentialContext(host, provider, started_at)
    elif provider == 'function.accepted_callback_descriptor_v1':
        from gxtxt_accepted_polynomial_host_v1 import AcceptedCallbackDescriptorContext
        context = AcceptedCallbackDescriptorContext(host, provider, started_at)
    elif collection == 'fourier_profiles':
        from gxtxt_retained_fourier_host_v1 import FourierContext
        context = FourierContext(host, provider, started_at)
    elif collection == 'laplace_pulse_profiles':
        context = LaplacePulseContext(host, provider, started_at)
    elif collection == 'physical_surface_profiles':
        from gxtxt_physical_surface_host_v1 import PhysicalSurfaceContext
        context = PhysicalSurfaceContext(host,provider,started_at)
    elif collection == 'koren_static_profiles':
        from gxtxt_koren_static_host_v1 import KorenStaticContext
        context = KorenStaticContext(host,provider,started_at)
    else:
        context = AstFunctionContext(host, provider, started_at, stored_evaluation=bridge_operation == 'evaluate_dataset_function')
    if context.files[str(path)][:2] != (before,hashlib.sha256(raw).hexdigest()):
        fail('SourceChanged', 'The selected Function owner differs from the original installed catalog capture')
    context._bind_bridge_operation(bridge_operation or ('construct_declared_function' if declared_only else None))
    return context


def carrier_source(carrier):
    """Decode a lookup identity only; the complete owner must still admit it."""
    from gxtxt_retained_model_execution_v1 import _mathematical_modules
    Codec = _mathematical_modules()[0]
    codec = Codec(ROOT/'core/workspace/libgxtxt_workspace.so')
    if type(carrier) is not bytes or not 1 <= len(carrier) <= 16777280:
        fail('Carrier', 'A bounded original Function carrier is required')
    try:
        text = codec._tcl.call('::GX::workspaceNative','mathematical_carrier_decode',carrier)
        source = codec.decode(str(text).encode('utf-8'))
        provider = source['provider']['provider_id']
        required_schema = PULSE_SOURCE_SCHEMA if provider == PULSE_PROVIDER else SOURCE_SCHEMA
        if (source.get('schema') != required_schema or type(provider) is not str
                or re.fullmatch('[A-Za-z][A-Za-z0-9_.-]{0,127}',provider) is None):
            raise ValueError('Invalid original Function provider identity')
    except MemoryError:
        raise
    except Exception as error:
        fail('Carrier', 'Original canonical Function carrier has no valid installed lookup identity')
    return source


def carrier_provider(carrier):
    return carrier_source(carrier)['provider']['provider_id']
