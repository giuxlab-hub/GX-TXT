"""Admit measured finite Fourier Functions and publish through the canonical Function owner."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
from pathlib import Path

from gxtxt_function_execution_v1 import (
    AstFunctionContext, ConstructionContextResult, _AST_MODULES, _owners, fail,
)
from gxtxt_installed_provider_context_v1 import InstalledProviderContext
from gxtxt_retained_model_execution_v1 import ConstructedFunctionResult
from gxtxt_script_bridge_server import ROOT


PROVIDER = 'function.fourier_partial_sum_v1'
RULE = 'gxtxt.rule.retained-fourier.v1'
REQUEST = 'urn:gxtxt:mathematics:retained-fourier-request:v1'
OWNER = 'retained_fourier_function_v1'
CUSTODY = 'gxtxt_fourier_publication_custody_v1'
NUMERIC = 'plugins/modules/math.numeric/api/octave/gxtxt_numeric_curve_models_v1.m'


class FourierContext(AstFunctionContext):
    """Only first construction and a fresh publication require the original live Job."""

    def __init__(self, host, provider, started_at):
        self.stored_evaluation = True
        InstalledProviderContext.__init__(self, host, provider, started_at,
            profile_collection='fourier_profiles', operation_id='construct_function',
            backend_schema='gxtxt.mathematics.original-host-closure.v1')
        profile = self.profile
        if (provider != PROVIDER or profile['schema'] != 'gxtxt.installed.retained-fourier-function.v1'
                or profile['semantic_rule_id'] != RULE or profile['definition_kind'] != 'retained_numeric_model'):
            fail('ProfileUnavailable', 'Choose the installed finite Fourier Function provider.')
        self._framework(f'core/mathematics/{OWNER}.py', 1048576, profile['rule_source_sha256'])
        self._capture_backend_files()
        import gxtxt_cell_v1
        import gxtxt_scientific_binary_v1
        import gxtxt_fourier_publication_custody_v1
        import numpy
        self.custody = gxtxt_fourier_publication_custody_v1
        math_owners = (*_AST_MODULES, 'retained_state_transport_v1', 'ast_indexed_notation_v1', OWNER)
        self.owners = _owners(math_owners)
        self.required_modules = (*math_owners, __name__, CUSTODY)
        schema = self.owners['schema_dispatch_v1']
        self.codec = schema.NativeJsonCodec(ROOT/'core/workspace/libgxtxt_workspace.so')
        self.catalog = schema.SchemaCatalog(self.codec, tuple(
            schema.SchemaDocument(row['schema_id'], row['sha256'], self._framework(row['path'],1048576,row['sha256']))
            for row in self.catalog_value['schemas']), tuple(
            schema.OperatorBinding(row['operator_id'],row['schema_id'],row['schema_sha256'])
            for row in self.catalog_value['operators']))
        registration = self.catalog_value['provider_schema']
        discovered = host.as_dict(self.discovery['declaration'])
        manifest = self._framework(Path(str(discovered['manifest'])).relative_to(ROOT).as_posix(),1048576)
        self.declaration = self.owners['provider_manifest_v1'].ProviderManifest(
            self.codec, self.catalog, manifest, registration['schema_id'], registration['sha256'], provider, profile['version'])
        declared = self.declaration.declaration()
        operation, = declared['operations']
        dependencies = [entry['reference'] for entry in declared['pinned_dependencies']]
        numeric_sha = sha256(self._framework(NUMERIC,1048576)).hexdigest()
        if (declared['family_id'] != 'gxtxt.family.fitted-fourier'
                or operation['operation_id'] != 'construct_function' or operation['script_admission'] != 'script_callable'
                or operation['semantic_validator_ids'] != [RULE] or [row['name'] for row in operation['arguments']] != ['recipe']
                or operation['arguments'][0]['schema_ref'] != REQUEST
                or dependencies != [
                    dict(kind='provider_model',id='MATHEMATICAL_MODEL_PROVIDER_API_v1',revision='installed.host.v1',
                         content_sha256=self.backend_sha256),
                    dict(kind='provider_model',id='NUMERIC_API_v1',revision='curve-models.v1',
                         content_sha256=numeric_sha)]):
            fail('ProfileDependencies','The Fourier provider requires the original fit, evaluator and host declarations.')
        self.unit_authority = self.owners['unit_type_semantics_v1'].OriginalUnitAuthority(host.tcl)
        self.unit_context = self.unit_authority.export_source_context()
        self.owner = self._make_owner(self.declaration,self.unit_authority)
        self.python_sources = self._scientific_python_sources()
        self.assert_current()

    def _make_owner(self, declaration, units):
        return self.owners[OWNER].FourierFunction(
            self.codec, self.catalog, self.catalog_value, declaration, units, ROOT)

    def description(self):
        reference, = [row for row in self.catalog_value['schemas'] if row['schema_id'] == REQUEST]
        return ConstructionContextResult(self, dict(
            schema='gxtxt.function-construction-context.v1', provider=deepcopy(self.owner.binding),
            unit_context=deepcopy(self.unit_context), recipe_schema_id=REQUEST,
            recipe_schema_sha256=reference['sha256'], semantic_rule_id=RULE,
            profile_sha256=sha256(self.profile_bytes).hexdigest(), mathematical_admission=False,
            execution_authorized=False, publication_authorized=False))

    def construct(self, raw_arguments, worker):
        selector = self._checked_recipe(raw_arguments,worker)
        facts, publication = self.custody.capture(self.host,selector['job_id'],selector['output_dataset_id'])
        source = self.owner.construct(facts,publication,selector['retained_order'],selector['title'])
        if self.owner.recipe(source) != selector:
            fail('SourceChanged','The constructed Fourier Function differs from the selected Job and truncation.')
        receipt = self.owner.validate(source)
        raw = self.codec._tcl.call('::GX::workspaceNative','mathematical_carrier_encode',
                                   self.owners['ast_function_semantics_v1'].encoded(source))
        if type(raw) is not bytes:
            fail('Carrier','The native Fourier Function carrier lost its byte identity.')
        receipt.update(schema='gxtxt.retained-fourier.host-construction.v1',provider_id=self.provider,
            profile_sha256=sha256(self.profile_bytes).hexdigest(),request_raw_sha256=sha256(raw_arguments).hexdigest(),
            unit_context_sha256=self.unit_context['fingerprint_sha256'],registered_execution_performed=False,
            mathematical_dataset_admission=False,source_runtime_permission_checked=True,
            original_host_source_runtime_unit_checked=True,wall_budget_ms=self.wall_limit_ms,
            carrier_byte_count=len(raw),carrier_sha256=sha256(raw).hexdigest())
        self.assert_current(full_digest=True)
        return ConstructedFunctionResult(self,self.owner,source,raw,receipt)

    def decode_function(self, raw):
        source = self.codec.decode(str(self.codec._tcl.call(
            '::GX::workspaceNative','mathematical_carrier_decode',raw)).encode('utf-8'))
        if (source.get('schema') != 'gxtxt.mathematical.function.proposal.v4'
                or source.get('provider',{}).get('provider_id') != PROVIDER
                or source.get('definition',{}).get('kind') != 'retained_numeric_model'):
            fail('FunctionSource','The carrier does not describe a retained Fourier Function.')
        owner = self.owner
        if source['provider'] != owner.binding:
            self.read_contract = self._capture_function_read_contract(source,self.declaration)
            self.read_current_declaration = self.declaration
            row = self.catalog_value['provider_schema']
            self.read_declaration = self.owners['provider_manifest_v1'].ProviderManifest(
                self.codec,self.catalog,self.read_contract['provider_bytes'],row['schema_id'],row['sha256'],
                self.provider,self.profile['version'])
            self.read_owner = self._make_owner(self.read_declaration,self.read_unit_authority)
            owner = self.read_owner
        if source['provider'] != owner.binding:
            fail('FunctionSource','The Fourier Function does not match its registered provider.')
        return source,self.owners['ast_function_semantics_v1'].encoded(dict(recipe=owner.recipe(source)))

    def admit_function(self, carrier, source, raw_arguments, worker):
        owner,proof,metadata = super().admit_function(carrier,source,raw_arguments,worker)
        if self.bridge_operation == 'publish_function':
            facts, publication, _ = self.owners[OWNER].stored_characterization(source)
            self.source_revisions = self.custody.verify_current(self.host,facts,publication)
            self.source_identities = {
                facts['source']['dataset_id']: (facts['source']['identity']['sha256'], facts['source']['identity']['schema_identity']),
                publication['dataset_id']: (publication['dataset_sha256'], publication['dataset_schema_identity']),
            }
        self.assert_current(full_digest=True)
        return owner,proof,metadata

    def bind_publication(self, token):
        dependencies = tuple(item for dataset, revision in self.source_revisions
                             for item in (dataset,(revision,*self.source_identities[dataset])))
        self.host.tcl.call('::GX::FunctionObject::_bindPublicationStudy',token,dependencies)
