"""Admit accepted polynomial fits through their original Fitter and Function owners."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
from pathlib import Path
import re

from gxtxt_function_execution_v1 import (
    AstFunctionContext, ConstructionContextResult, _AST_MODULES, _owners, fail,
)
from gxtxt_installed_provider_context_v1 import InstalledProviderContext
from gxtxt_retained_model_execution_v1 import ConstructedFunctionResult
from gxtxt_script_bridge_server import ROOT


PROVIDER = 'function.accepted_polynomial_v1'
RULE = 'gxtxt.rule.accepted-polynomial.v1'
REQUEST = 'urn:gxtxt:mathematics:accepted-polynomial-request:v1'
OWNER = 'accepted_polynomial_function_v1'


class AcceptedPolynomialContext(AstFunctionContext):
    """Read retained accepted fits and verify live Fitter custody for new writes."""

    provider_id = PROVIDER
    semantic_rule = RULE
    source_module = OWNER
    profile_schema = 'gxtxt.installed.accepted-polynomial-function.v1'
    handoff_schema = 'gxtxt.curve_fit.polynomial_function_handoff.v1'
    source_modules = ('accepted_polynomial_state_v1', OWNER)
    construction_schema = 'gxtxt.accepted-polynomial.host-construction.v1'

    def __init__(self, host, provider, started_at):
        self.stored_evaluation = True
        InstalledProviderContext.__init__(self, host, provider, started_at,
            profile_collection='function_profiles', operation_id='construct_function',
            backend_schema='gxtxt.mathematics.original-host-closure.v1')
        profile = self.profile
        if (provider != self.provider_id or profile['schema'] != self.profile_schema
                or profile['semantic_rule_id'] != self.semantic_rule or profile['definition_kind'] != 'retained_numeric_model'):
            fail('ProfileUnavailable', 'Choose the installed provider for this accepted fit.')
        self._framework(f'core/mathematics/{self.source_module}.py', 1048576, profile['rule_source_sha256'])
        self._capture_backend_files()
        import gxtxt_cell_v1
        import gxtxt_scientific_binary_v1
        import numpy
        math_owners = (*_AST_MODULES, 'retained_state_transport_v1', *self.source_modules)
        self.owners = _owners(math_owners)
        import gxtxt_accepted_polynomial_evaluation_v1
        self.required_modules = (*math_owners, __name__, gxtxt_accepted_polynomial_evaluation_v1.__name__)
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
        if (operation['operation_id'] != 'construct_function'
                or operation['script_admission'] != 'script_callable'
                or operation['semantic_validator_ids'] != [self.semantic_rule]
                or [row['name'] for row in operation['arguments']] != ['recipe']
                or operation['arguments'][0]['schema_ref'] != REQUEST
                or not dependencies or dependencies[0] !=
                    dict(kind='provider_model',id='MATHEMATICAL_MODEL_PROVIDER_API_v1',revision='installed.host.v1',
                         content_sha256=self.backend_sha256)):
            fail('ProfileDependencies','The accepted fit requires its original fixed Host declaration.')
        self.unit_authority = self.owners['unit_type_semantics_v1'].OriginalUnitAuthority(host.tcl)
        self.unit_context = self.unit_authority.export_source_context()
        self.owner = self._make_owner(self.declaration,self.unit_authority)
        self.python_sources = self._scientific_python_sources()
        self.assert_current()

    def _make_owner(self, declaration, units):
        return self.owners[OWNER].AcceptedPolynomialFunction(
            self.codec, self.catalog, self.catalog_value, declaration, units, ROOT)

    def description(self):
        reference, = [row for row in self.catalog_value['schemas'] if row['schema_id'] == REQUEST]
        return ConstructionContextResult(self, dict(
            schema='gxtxt.function-construction-context.v1', provider=deepcopy(self.owner.binding),
            unit_context=deepcopy(self.unit_context), recipe_schema_id=REQUEST,
            recipe_schema_sha256=reference['sha256'], semantic_rule_id=self.semantic_rule,
            profile_sha256=sha256(self.profile_bytes).hexdigest(), mathematical_admission=False,
            execution_authorized=False, publication_authorized=False))

    def _decode_handoff(self, wire):
        return self.owners['accepted_polynomial_state_v1'].decode_handoff(wire)

    def _capture_fit(self, reference):
        if (type(reference) is not dict or set(reference) !=
                {'schema','document_id','generation','fit_curve_id','provenance_sha256'}
                or reference['schema'] != 'gxtxt.fit_result_ref.v1'
                or any(type(value) is not str or not 1 <= len(value) <= 256 or
                       any(ord(character) < 32 for character in value) for value in reference.values())
                or re.fullmatch('[a-f0-9]{64}',reference['provenance_sha256']) is None):
            fail('FitReference','Choose the exact reference from a committed Curve Fitter result.')
        self.host.call('::GX::modulePublicApiActivate','viewer.dataset_curve_fit','DATASET_CURVE_FIT_API_v1')
        raw = self.host.call('::GX::FunctionObject::_acceptedFitHandoff',self.host.session,reference,self.provider)
        text = str(raw)
        if not 1 <= len(text) <= 1048576:
            fail('FitReference','The original accepted-fit handoff exceeds its bounded representation.')
        wire = text.encode('utf-8')
        if len(wire) > 1048576:
            fail('FitReference','The original accepted-fit handoff exceeds its bounded representation.')
        try:
            handoff = self._decode_handoff(wire)
        except (ValueError, RecursionError) as error:
            fail('FitReference', str(error))
        if (type(handoff) is not dict or handoff.get('schema') != self.handoff_schema
                or handoff.get('reference') != reference):
            fail('FitReference','Curve Fitter did not return the selected authenticated handoff.')
        return handoff, str(self.host.call('::GX::FunctionObject::_acceptedFitDigest',text))

    def construct(self, raw_arguments, worker):
        recipe = self._checked_recipe(raw_arguments,worker)
        handoff, _ = self._capture_fit(recipe['reference'])
        source = self.owner.construct(handoff,recipe['title'])
        if self.owner.recipe(source) != recipe:
            fail('SourceChanged','The constructed Function differs from the selected accepted fit.')
        receipt = self.owner.validate(source)
        raw = self.codec._tcl.call('::GX::workspaceNative','mathematical_carrier_encode',
                                   self.owners['ast_function_semantics_v1'].encoded(source))
        if type(raw) is not bytes:
            fail('Carrier','The native accepted-fit carrier lost its byte identity.')
        receipt.update(schema=self.construction_schema,provider_id=self.provider,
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
                or source.get('provider',{}).get('provider_id') != self.provider_id
                or source.get('definition',{}).get('kind') != 'retained_numeric_model'):
            fail('FunctionSource','The carrier does not describe the selected retained Fitter Function.')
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
            fail('FunctionSource','The accepted fit Function does not match its registered provider.')
        return source,self.owners['ast_function_semantics_v1'].encoded(dict(recipe=owner.recipe(source)))

    def admit_function(self, carrier, source, raw_arguments, worker):
        owner,proof,metadata = super().admit_function(carrier,source,raw_arguments,worker)
        if self.bridge_operation == 'publish_function' and not getattr(self, 'canonical_operand_read', False):
            recipe = owner.recipe(source)
            handoff, digest = self._capture_fit(recipe['reference'])
            try:
                owner.validate_custody(source,handoff)
            except ValueError as error:
                fail('FitSource',str(error))
            self.publication_fit = recipe['reference'],digest,handoff['source']['dataset_id']
        self.assert_current(full_digest=True)
        return owner,proof,metadata

    def bind_publication(self, token):
        self.host.call('::GX::FunctionObject::_bindPublicationAcceptedFit',token,*self.publication_fit)


class AcceptedPchipContext(AcceptedPolynomialContext):
    provider_id = 'function.accepted_pchip_v1'
    semantic_rule = 'gxtxt.rule.accepted-pchip.v1'
    source_module = 'accepted_curve_function_v1'
    profile_schema = 'gxtxt.installed.accepted-pchip-function.v1'
    handoff_schema = 'gxtxt.curve_fit.pchip_function_handoff.v1'
    source_modules = (*AcceptedPolynomialContext.source_modules, source_module)
    construction_schema = 'gxtxt.accepted-pchip.host-construction.v1'

    def _make_owner(self, declaration, units):
        return self.owners[self.source_module].AcceptedPchipFunction(
            self.codec, self.catalog, self.catalog_value, declaration, units, ROOT)

    def _decode_handoff(self, wire):
        return self.owners[self.source_module].decode_handoff(wire)


class _AcceptedFittedModelContext(AcceptedPolynomialContext):
    source_module = 'accepted_fitted_models_v1'
    source_modules = (*AcceptedPolynomialContext.source_modules, source_module)

    def _make_owner(self, declaration, units):
        return self.owners[self.source_module].AcceptedFittedModel(
            self.codec,self.catalog,self.catalog_value,declaration,units,ROOT,self.model)

    def _decode_handoff(self, wire):
        return self.owners[self.source_module].decode_handoff(wire,self.model)


class AcceptedExponentialContext(_AcceptedFittedModelContext):
    model = 'exponential'
    provider_id = 'function.accepted_exponential_v1'
    semantic_rule = 'gxtxt.rule.accepted-exponential.v1'
    profile_schema = 'gxtxt.installed.accepted-exponential-function.v1'
    handoff_schema = 'gxtxt.curve_fit.exponential_function_handoff.v1'
    construction_schema = 'gxtxt.accepted-exponential.host-construction.v1'


class AcceptedCallbackDescriptorContext(_AcceptedFittedModelContext):
    model = 'registered'
    provider_id = 'function.accepted_callback_descriptor_v1'
    semantic_rule = 'gxtxt.rule.accepted-callback-descriptor.v1'
    profile_schema = 'gxtxt.installed.accepted-callback-descriptor-function.v1'
    handoff_schema = 'gxtxt.curve_fit.registered_function_handoff.v1'
    construction_schema = 'gxtxt.accepted-callback-descriptor.host-construction.v1'
