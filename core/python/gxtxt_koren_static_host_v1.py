"""First-class canonical admission and point sampling for the static Koren Function."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
import json
import struct
from pathlib import Path
from gxtxt_mathematical_worker_v1 import configured_octave

from gxtxt_function_execution_v1 import AstFunctionContext, ConstructionContextResult, _AST_MODULES, _owners, fail
from gxtxt_installed_provider_context_v1 import InstalledProviderContext
from gxtxt_koren_static_actor_v1 import OPERATION, PROFILE, PROVIDER, points_array
from gxtxt_script_bridge_server import ROOT, BridgeError, NumericArray

API = 'NUMERIC_API_v1'
SAMPLE = 'sample_static_triode_dataset'
STUDY = 'study_static_triode_parameters'
STUDY_OPERATION = 'koren_static_parameter_study'
STUDY_PROFILE = 'plugins/models/function.koren_static_6bx7_v1/parameter_study_actor.json'
STUDY_SOURCE = 'core/python/gxtxt_koren_parameter_study_v1.py'
STUDY_LAUNCHER = 'plugins/models/function.koren_static_6bx7_v1/study_koren_parameters_v1.m'
STUDY_PROFILE_SHA256 = '471a27e4c4ba87145989a6a9a156610dbadbe962f799fb9e7378cbe586e3b985'
PARAMETER_IDS = ('mu','Kp','Kvb','Kg1','Ex')
STUDY_SCHEMA = 'gxtxt.koren-static.parameter-study.v1'
RULE = 'gxtxt.rule.koren-static-6bx7.v1'
OWNER = 'koren_static_function_v1'
ACTOR_SOURCE = 'plugins/modules/math.numeric/api/script_bridge_binding.py'


class KorenStaticContext(AstFunctionContext):
    """Use the same held C01, native C02/C03, Unit and Function Job owners."""

    def __init__(self, host, provider, started_at):
        self.stored_evaluation = True
        InstalledProviderContext.__init__(self, host, provider, started_at, profile_collection='koren_static_profiles',
            operation_id='construct_function', backend_schema='gxtxt.mathematics.original-host-closure.v1')
        profile = self.profile
        if (provider != PROVIDER or profile['schema'] != 'gxtxt.installed.koren-static-function.v1'
                or profile['semantic_rule_id'] != RULE or profile['definition_kind'] != 'retained_numeric_model'):
            fail('ProfileUnavailable', 'Choose the fixed retained Koren Function profile.')
        self._framework(f'core/mathematics/{OWNER}.py',1048576,profile['rule_source_sha256'])
        self._capture_backend_files()
        import gxtxt_cell_v1
        import gxtxt_scientific_binary_v1
        import numpy
        self.required_modules = (*_AST_MODULES, 'retained_state_transport_v1','koren_static_model_v1',OWNER)
        self.owners = _owners(self.required_modules)
        source = self.owners[OWNER]
        codec = self.owners['schema_dispatch_v1']
        self.codec = codec.NativeJsonCodec(ROOT/'core/workspace/libgxtxt_workspace.so')
        self.catalog = codec.SchemaCatalog(self.codec, tuple(codec.SchemaDocument(
            row['schema_id'],row['sha256'],self._framework(row['path'],1048576,row['sha256']))
            for row in self.catalog_value['schemas']), tuple(codec.OperatorBinding(
                row['operator_id'],row['schema_id'],row['schema_sha256']) for row in self.catalog_value['operators']))
        registration = self.catalog_value['provider_schema']
        discovered = host.as_dict(self.discovery['declaration'])
        manifest = self._framework(Path(str(discovered['manifest'])).relative_to(ROOT).as_posix(),1048576)
        self.declaration = self.owners['provider_manifest_v1'].ProviderManifest(self.codec,self.catalog,manifest,
            registration['schema_id'],registration['sha256'],provider,profile['version'])
        declared = self.declaration.declaration()
        operation, = declared['operations']
        if (operation['script_admission'] != 'script_callable' or operation['semantic_validator_ids'] != [RULE]
                or [row['name'] for row in operation['arguments']] != ['recipe']
                or operation['arguments'][0]['schema_ref'] != source.REQUEST
                or declared['pinned_dependencies'][0]['reference'] != dict(
                    kind='provider_model',id='MATHEMATICAL_MODEL_PROVIDER_API_v1',
                    revision='installed.host.v1',content_sha256=self.backend_sha256)):
            fail('ProfileDependencies', 'Koren construction requires the exact original declaration and Host.')
        self.unit_authority = self.owners['unit_type_semantics_v1'].OriginalUnitAuthority(host.tcl)
        self.unit_context = self.unit_authority.export_source_context()
        model = self.owners['koren_static_model_v1'].FixedKorenModel(self._framework)
        self.owner = source.KorenStaticFunction(self.codec,self.catalog,self.catalog_value,
                                                self.declaration,self.unit_authority,ROOT,model)
        self.python_sources = self._scientific_python_sources()
        self.assert_current()

    def assert_current(self, *, full_digest=False):
        super().assert_current(full_digest=full_digest)
        if hasattr(self, 'numeric_registration') and self.host.registered_operation_snapshot(
                API,OPERATION) != self.numeric_registration:
            fail('RegistrationChanged', 'The original Koren Numeric operation changed.')
        if hasattr(self, 'held_study_registration') and self.study_registration() != self.held_study_registration:
            fail('RegistrationChanged', 'The registered Koren parameter Study changed.')

    def study_registration(self):
        # Discovery is a read-only observation. Missing or disabled
        # registration cannot confer Study admission on a carrier.
        try:
            capture = self.host.registered_operation_snapshot(API, STUDY_OPERATION)
        except BridgeError as error:
            if error.identifier not in ('GXTXT:ScriptBridge:UnknownAPI', 'GXTXT:ScriptBridge:UnknownOperation'):
                raise
            return None
        if not capture['provider_enabled']:
            return None
        entry = capture['entry_source']
        expected = self.files.get(str(ROOT/ACTOR_SOURCE))
        if (capture['provider_kind'] != 'module' or capture['provider_id'] != 'math.numeric'
                or capture['api_version'] != 1 or entry['relative_path'] != ACTOR_SOURCE
                or expected is None or entry['raw_sha256'] != expected[1]):
            fail('RegistrationChanged', 'The Koren Study requires its held Numeric operation.')
        if any(str(ROOT/path) not in self.files for path in (STUDY_PROFILE, STUDY_SOURCE, STUDY_LAUNCHER)):
            return None
        if self.files[str(ROOT/STUDY_PROFILE)][1] != STUDY_PROFILE_SHA256:
            fail('RegistrationChanged', 'The registered Koren Study manifest differs from its exact authority.')
        return capture

    def construct(self, raw_arguments, worker):
        result = super().construct(raw_arguments, worker)
        self.assert_current(full_digest=True)
        return result

    def admit_function(self, carrier, source, raw_arguments, worker):
        result = super().admit_function(carrier, source, raw_arguments, worker)
        self.assert_current(full_digest=True)
        return result

    def decode_function(self, raw):
        source = self.codec.decode(str(self.codec._tcl.call(
            '::GX::workspaceNative','mathematical_carrier_decode',raw)).encode('utf-8'))
        owner = self.owner
        if (source.get('schema') != 'gxtxt.mathematical.function.proposal.v4'
                or type(source.get('definition')) is not dict
                or source['definition'].get('kind') != 'retained_numeric_model'):
            fail('FunctionSource', 'The carrier does not bind the exact installed retained Koren declaration.')
        if type(source.get('metadata')) is not dict or type(source.get('evaluation_policy')) is not dict:
            fail('FunctionSource', 'The carrier does not bind the exact installed retained Koren declaration.')
        if source.get('provider') != owner.binding:
            if type(source.get('provider')) is not dict or source['provider'].get('provider_id') != PROVIDER:
                fail('FunctionSource', 'The carrier does not identify the retained Koren provider.')
            self.read_contract = self._capture_function_read_contract(source, self.declaration)
            self.read_current_declaration = self.declaration
            registration = self.catalog_value['provider_schema']
            self.read_declaration = self.owners['provider_manifest_v1'].ProviderManifest(
                self.codec, self.catalog, self.read_contract['provider_bytes'],
                registration['schema_id'], registration['sha256'], self.provider, self.profile['version'])
            module = self.owners[OWNER]
            self.read_owner = module.KorenStaticFunction(self.codec, self.catalog, self.catalog_value,
                self.read_declaration, self.read_unit_authority, ROOT, owner.model)
            if source['provider'] != self.read_owner.binding:
                fail('FunctionSource', 'The carrier differs from its exact archived Koren declaration.')
            owner = self.read_owner
        return source,self.owners[OWNER].encoded(dict(recipe=owner.recipe(source)))

    def description(self):
        request = self.owners[OWNER].REQUEST
        value = dict(schema='gxtxt.function-construction-context.v1',provider=deepcopy(self.owner.binding),
            unit_context=deepcopy(self.unit_context),recipe_schema_id=request,
            recipe_schema_sha256=self.owner.rows[request]['sha256'],semantic_rule_id=RULE,
            profile_sha256=sha256(self.profile_bytes).hexdigest(),mathematical_admission=False,
            execution_authorized=False,publication_authorized=False,
            qualification='Fixed installed 6BX7-GT frozen coefficients, Units and bounded static scope.')
        return ConstructionContextResult(self,value)


def sample(host, dataset_id, request, started_at):
    """Keep original Dataset admission held until exact returned sample bytes."""
    import numpy as np
    from gxtxt_function_object_host_v1 import read, _end
    from gxtxt_physical_surface_host_v1 import SampledSurface, _array, _bits

    if (type(request) is not dict or set(request) != {'coordinate_ids','coordinate_units','points_xy'}
            or not isinstance(request['coordinate_ids'], (list,tuple))
            or not isinstance(request['coordinate_units'], (list,tuple))
            or list(request['coordinate_ids']) != ['vak','vgk'] or list(request['coordinate_units']) != ['V','V']):
        fail('Arguments', 'Choose the original ordered (vak, vgk) voltage coordinates in V.')
    points = points_array(request['points_xy'])
    admitted = read(host,None,dataset_id,started_at,bridge_operation=SAMPLE)
    try:
        context,source = admitted.context,admitted.source
        if type(context) is not KorenStaticContext or source['evaluation_policy']['operations'] != ['evaluate']:
            fail('EvaluationPolicy', 'This Function has no admitted static Koren sampling permission.')
        budget = source['evaluation_policy']['budgets']
        context.deadline = min(context.deadline,started_at+budget['timeout_ms']/1000.)
        count = len(points)
        if (count > budget['max_samples'] or count*len(source['definition']['nodes']) > budget['max_primitive_work']
                or points.nbytes+16*count > budget['max_retained_bytes']):
            fail('EvaluationBudget', 'The Koren query exceeds the retained Function allowance.')
        model = context.owner.model
        try:
            expected = model.coverage([tuple(map(float,row)) for row in points])
        except ValueError as error:
            fail('QueryDomain',str(error))
        context.numeric_registration = host.registered_operation_snapshot(API,OPERATION)
        actual = context.numeric_registration
        entry = actual['entry_source']
        if (actual['provider_id'] != 'math.numeric' or actual['api_version'] != 1
                or not actual['provider_enabled'] or entry['relative_path'] != ACTOR_SOURCE
                or entry['raw_sha256'] != context.files[str(ROOT/ACTOR_SOURCE)][1]):
            fail('RegistrationChanged', 'The admitted Koren Function requires the held Numeric operation.')
        context.assert_current()
        host.call('::GX::FunctionObject::_check',admitted.token)
        raw = host.invoke_registered(API,OPERATION,[
            NumericArray(points.ravel(order='F'),[count,2]),context.remaining_ms()])
        values,mask = _array(raw['values']),_array(raw['inside_training_hull'])
        actor = raw['receipt']
        if (values.dtype != np.float64 or mask.dtype != np.float64 or values.shape != (count,1)
                or mask.shape != (count,1) or not np.isfinite(values).all() or np.any(values < 0)
                or list(mask.ravel()) != [float(flag) for flag in expected]
                or raw['response_unit'] != 'mA' or raw['coordinate_units'] != ['V','V']
                or raw['coordinate_ids'] != ['vak','vgk']
                or actor['actor_profile_sha256'] != context.files[str(ROOT/PROFILE)][1]
                or actor['training_hull_sha256'] != model.hull_sha256
                or actor['frozen_parameter_sha256'] != sha256(model.parameter_bytes).hexdigest()
                or actor['output_sha256'] != sha256(_bits(values)).hexdigest()
                or not actor['executed_original_static_model']
                or actor['fit_performed'] or actor['interpolation_performed']):
            fail('EvaluationCorrespondence', 'The checked static Koren actor lost its result, Units or training-domain correspondence.')
        old = admitted['receipt']
        source_profile = old.get('read_contract', {}).get('profile_sha256', old['profile_sha256'])
        dataset = dict(id=dataset_id,dataset_revision=old['dataset_revision'],carrier_sha256=old['carrier_sha256'],
            definition_sha256=old['source_definition_sha256'],unit_context_sha256=old['unit_context_sha256'],
            source_profile_sha256=source_profile,execution_profile_sha256=old['profile_sha256'])
        receipt = dict(actor, schema='gxtxt.koren-static.function-sample.v1',
                       source_profile_sha256=dataset['source_profile_sha256'],
                       execution_profile_sha256=dataset['execution_profile_sha256'],
                       query_sha256=sha256(_bits(points)).hexdigest(), point_count=count,
                       outside_training_hull_count=sum(not flag for flag in expected),
                       mathematical_dataset_admission=True,registered_execution_performed=True)
        return SampledSurface(admitted,dataset,dict(layout='points_xy',coordinate_ids=['vak','vgk'],
            coordinate_units=['V','V'],response_unit='mA',
            coverage_meaning='1 inside or on the closed packaged training hull, 0 extrapolated within the axis envelope'),
            dict(points_xy=points,values=values,inside_training_hull=mask),receipt)
    except BaseException:
        _end(host,admitted.token)
        raise


def study_parameters(host, dataset_id, request, started_at):
    """Admit a derived parameter probe without changing the fixed carrier."""
    import numpy as np
    from gxtxt_function_object_host_v1 import read, _end
    from gxtxt_physical_surface_host_v1 import SampledSurface, _array, _bits

    if (type(request) is not dict or set(request) != {'coordinate_ids','coordinate_units','points_xy','study'}
            or not isinstance(request['coordinate_ids'], (list,tuple))
            or not isinstance(request['coordinate_units'], (list,tuple))
            or list(request['coordinate_ids']) != ['vak','vgk'] or list(request['coordinate_units']) != ['V','V']):
        fail('Arguments', 'Choose the original ordered (vak, vgk) voltage coordinates in V and an explicit Study.')
    points = points_array(request['points_xy'])
    admitted = read(host,None,dataset_id,started_at,bridge_operation=STUDY)
    try:
        context, source = admitted.context, admitted.source
        policy = source['evaluation_policy']
        if (type(context) is not KorenStaticContext or policy['operations'] != ['evaluate']
                or policy['precision_intent'] != 'binary64'):
            fail('EvaluationPolicy', 'This Function has no admitted static Koren sampling permission.')
        registration = context.study_registration()
        if registration is None:
            fail('OperationUnavailable', 'The installed Numeric Koren parameter Study is unavailable.')
        context.held_study_registration = registration
        budget = policy['budgets']
        context.deadline = min(context.deadline,started_at+budget['timeout_ms']/1000.)
        context.assert_current(full_digest=True)
        model = context.owner.model

        from gxtxt_koren_parameter_study_v1 import prepare_design
        theta, kind, parameter_id = prepare_design(request['study'],model)
        if kind not in ('local_sensitivity','sweep') or theta.dtype != np.float64 or theta.ndim != 2 or theta.shape[1] != 5:
            fail('EvaluationCorrespondence', 'The installed Koren Study design has an unexpected extent.')
        count, columns = len(points), len(theta)
        shapes = {
            'points_xy': (count,2),
            'inside_training_hull': (count,1),
            'theta': (columns,5),
            'currents_mA': (count,columns),
            'current_resolved': (count,columns),
        }
        if kind == 'local_sensitivity':
            shapes.update({name:(count,5) for name in (
                'jacobian','elasticity','refinement_difference','derivative_resolved')})
        probes = count*columns
        retained = 8*sum(shape[0]*shape[1] for shape in shapes.values())
        if (probes > min(4096,budget['max_samples'])
                or probes*len(source['definition']['nodes']) > budget['max_primitive_work']
                or retained > budget['max_retained_bytes']):
            fail('EvaluationBudget', 'Every Koren parameter probe counts against the retained Function allowance.')
        try:
            hull = model.coverage([tuple(map(float,row)) for row in points])
        except ValueError as error:
            fail('QueryDomain',str(error))
        context.assert_current()
        host.call('::GX::FunctionObject::_check',admitted.token)
        raw = host.invoke_registered(API,STUDY_OPERATION,[
            NumericArray(points.ravel(order='F'),[count,2]),request['study'],context.remaining_ms()])
        if (type(raw) is not dict
                or set(raw) != {'schema','coordinate_ids','coordinate_units','response_unit','metadata','arrays','receipt'}
                or raw['schema'] != STUDY_SCHEMA or raw['coordinate_ids'] != ['vak','vgk']
                or raw['coordinate_units'] != ['V','V'] or raw['response_unit'] != 'mA'
                or type(raw['arrays']) is not dict or set(raw['arrays']) != set(shapes)
                or type(raw['metadata']) is not dict or type(raw['receipt']) is not dict):
            fail('EvaluationCorrespondence', 'The Koren Study result has an unexpected identity or wire layout.')

        arrays = {}
        for name, shape in shapes.items():
            value = raw['arrays'][name]
            if not isinstance(value,NumericArray) or value.dtype != 'float64' or tuple(value.shape) != shape:
                fail('EvaluationCorrespondence', 'The Koren Study returned an unexpected array type or extent.')
            arrays[name] = _array(value)
        actor = raw['receipt']
        metadata = dict(kind=kind,parameter_ids=list(PARAMETER_IDS),parameter_id=parameter_id,
            fixed_electrodes=True,baseline_column=0,derivative_unit='mA per normalized model coefficient',
            elasticity_unit='1',relative_steps=[1e-3,5e-4,2.5e-4] if kind == 'local_sensitivity' else [])
        original_model = context.owners['koren_static_model_v1']
        original_actor = json.loads(context._framework(PROFILE,65536,context.files[str(ROOT/PROFILE)][1]))
        profile = json.loads(context._framework(STUDY_PROFILE,65536,STUDY_PROFILE_SHA256))
        if (profile['original_actor_sha256'] != context.files[str(ROOT/PROFILE)][1]
                or profile['launcher'] != dict(path=STUDY_LAUNCHER,sha256=context.files[str(ROOT/STUDY_LAUNCHER)][1])):
            fail('RegistrationChanged', 'Koren Study actor dependencies differ from their captured identities.')
        currents = arrays['currents_mA']
        inputs = struct.pack('<II',count,columns) + _bits(points) + _bits(theta)
        expected_receipt = dict(actor_profile_sha256=STUDY_PROFILE_SHA256,
            evaluator_sha256=original_model.SOURCES[original_model.EVALUATOR],
            octave_sha256=sha256(configured_octave(host).read_bytes()).hexdigest(),
            descriptor_sha256=original_model.SOURCES[original_model.DESCRIPTOR],
            training_hull_sha256=model.hull_sha256,
            frozen_parameter_sha256=sha256(model.parameter_bytes).hexdigest(),
            input_sha256=sha256(inputs).hexdigest(),output_sha256=sha256(_bits(currents)).hexdigest(),
            array_sha256={name:sha256(_bits(value)).hexdigest() for name,value in arrays.items()},
            point_count=count,design_count=columns,model_evaluations=probes,
            executed_original_static_model=True,fit_performed=False,interpolation_performed=False)
        if (_bits(arrays['points_xy']) != _bits(points) or _bits(arrays['theta']) != _bits(theta)
                or _bits(theta[0,:]) != model.parameter_bytes
                or _bits(arrays['inside_training_hull']) != _bits(np.asarray(hull,dtype=np.float64))
                or not np.isfinite(currents).all() or np.any(currents < 0)
                or _bits(arrays['current_resolved']) != _bits((currents >= np.finfo(np.float64).tiny).astype(np.float64))
                or raw['metadata'] != metadata or type(raw['metadata']['fixed_electrodes']) is not bool
                or type(raw['metadata']['baseline_column']) is not int
                or actor != expected_receipt
                or any(type(actor[name]) is not int for name in ('point_count','design_count','model_evaluations'))
                or actor['executed_original_static_model'] is not True
                or actor['fit_performed'] is not False or actor['interpolation_performed'] is not False):
            fail('EvaluationCorrespondence', 'Koren Study data or provenance differs from the held physical request.')
        if kind == 'local_sensitivity':
            resolved = arrays['derivative_resolved']
            selected = resolved == 1
            if _bits(resolved) != _bits(selected.astype(np.float64)):
                fail('EvaluationCorrespondence', 'Koren Study derivative flags must be binary.')
            for name in ('jacobian','elasticity'):
                values = arrays[name]
                if not np.isfinite(values[selected]).all() or not np.isnan(values[~selected]).all():
                    fail('EvaluationCorrespondence', 'Koren sensitivity availability differs from its mask.')
            refinement = arrays['refinement_difference']
            if np.isinf(refinement).any() or (refinement < 0).any() or not np.isfinite(refinement[selected]).all():
                fail('EvaluationCorrespondence', 'Koren sensitivity refinement has an invalid status.')

        context.assert_current(full_digest=True)
        host.call('::GX::FunctionObject::_check',admitted.token)
        old = admitted['receipt']
        source_profile = old.get('read_contract', {}).get('profile_sha256', old['profile_sha256'])
        dataset = dict(id=dataset_id,dataset_revision=old['dataset_revision'],carrier_sha256=old['carrier_sha256'],
            definition_sha256=old['source_definition_sha256'],unit_context_sha256=old['unit_context_sha256'],
            source_profile_sha256=source_profile,execution_profile_sha256=old['profile_sha256'])
        receipt = dict(actor, schema='gxtxt.koren-static.dataset-parameter-study.v1',
                       source_profile_sha256=source_profile,execution_profile_sha256=old['profile_sha256'],
                       query_sha256=sha256(_bits(points)).hexdigest(),point_count=count,probe_count=probes,
                       outside_training_hull_count=sum(not flag for flag in hull),
                       mathematical_dataset_admission=True,registered_execution_performed=True)
        details = dict(layout='points_xy',coordinate_ids=['vak','vgk'],coordinate_units=['V','V'],response_unit='mA',
                       study=metadata,canonical_function_changed=False)
        return SampledSurface(admitted,dataset,details,arrays,receipt)
    except BaseException:
        _end(host,admitted.token)
        raise
