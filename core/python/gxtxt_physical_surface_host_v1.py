"""Bind declared physical surfaces to the original managed Function owners."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
import math
import os
from pathlib import Path

from gxtxt_function_execution_v1 import (
    AstFunctionContext, ConstructionContextResult, _AST_MODULES, _owners, fail,
)
from gxtxt_installed_provider_context_v1 import InstalledProviderContext
from gxtxt_mathematical_worker_v1 import identity
from gxtxt_retained_model_execution_v1 import ConstructedFunctionResult
from gxtxt_scientific_binary_v1 import DTYPES, open_buffer
from gxtxt_script_bridge_server import ROOT, NumericArray, encode_value


PROVIDER = 'function.physical_surface_v1'
RULE = 'gxtxt.rule.declared-physical-surface.v1'
API = 'NUMERIC_API_v1'
COMPOSE = 'surface_model_compose'
SAMPLE = 'sample_surface_dataset'


class HeldSurface:
    """Current Numeric composition held for original return-wire checking."""
    def __init__(self, owner, model):
        self.owner, self.model = owner, model

    @property
    def binding(self):
        return self.owner.binding

    @property
    def authority(self):
        return self.owner.authority

    def validate(self, source):
        return self.owner.validate(source,self.model)

    def projections(self, source):
        return self.owner.projections(source)


class PhysicalSurfaceContext(AstFunctionContext):
    def __init__(self, host, provider, started_at):
        self.stored_evaluation = False
        InstalledProviderContext.__init__(self,host,provider,started_at,
            profile_collection='physical_surface_profiles',operation_id='construct_function',
            backend_schema='gxtxt.mathematics.original-host-closure.v1')
        profile = self.profile
        if (provider!=PROVIDER or profile['schema']!='gxtxt.installed.declared-physical-surface.v1'
                or profile['semantic_rule_id']!=RULE or profile['definition_kind']!='retained_numeric_model'):
            fail('ProfileUnavailable','No fixed physical surface construction profile matches this provider.')
        source_name = 'declared_physical_surface_v1'
        self._framework('core/mathematics/'+source_name+'.py',1048576,profile['rule_source_sha256'])
        self._capture_backend_files()
        import gxtxt_cell_v1
        import gxtxt_scientific_binary_v1
        import numpy
        self.required_modules = (*_AST_MODULES,'retained_state_transport_v1',source_name)
        self.owners = _owners(self.required_modules)
        self.surface = self.owners[source_name]
        codec = self.owners['schema_dispatch_v1']
        self.codec = codec.NativeJsonCodec(ROOT/'core/workspace/libgxtxt_workspace.so')
        rows = self.catalog_value['schemas']
        self.catalog = codec.SchemaCatalog(self.codec,tuple(codec.SchemaDocument(
            row['schema_id'],row['sha256'],self._framework(row['path'],1048576,row['sha256'])) for row in rows),
            tuple(codec.OperatorBinding(row['operator_id'],row['schema_id'],row['schema_sha256'])
                  for row in self.catalog_value['operators']))
        registration = self.catalog_value['provider_schema']
        discovered = host.as_dict(self.discovery['declaration'])
        manifest = self._framework(Path(str(discovered['manifest'])).relative_to(ROOT).as_posix(),1048576)
        self.declaration = self.owners['provider_manifest_v1'].ProviderManifest(self.codec,self.catalog,manifest,
            registration['schema_id'],registration['sha256'],provider,profile['version'])
        current = self.declaration.declaration()
        operation, = current['operations']
        host_reference = dict(kind='provider_model',id='MATHEMATICAL_MODEL_PROVIDER_API_v1',
                              revision='installed.host.v1',content_sha256=self.backend_sha256)
        if (operation['script_admission']!='script_callable' or operation['semantic_validator_ids']!=[RULE]
                or [row['name'] for row in operation['arguments']]!=['recipe']
                or operation['arguments'][0]['schema_ref']!=self.surface.REQUEST
                or current['pinned_dependencies'][0]['reference']!=host_reference):
            fail('ProfileDependencies','Physical source construction requires its exact installed declaration and Host.')
        self.unit_authority = self.owners['unit_type_semantics_v1'].OriginalUnitAuthority(host.tcl)
        self.unit_context = self.unit_authority.export_source_context()
        self.owner = self.surface.PhysicalSurfaceFunction(self.codec,self.catalog,self.catalog_value,
                                                           self.declaration,self.unit_authority,ROOT)
        self.numeric = host.registered_operation_snapshot(API,COMPOSE)
        entry = self.numeric['entry_source']
        held = self.files.get(str(ROOT/entry['relative_path']))
        if (self.numeric['provider_id']!='math.numeric' or self.numeric['api_version']!=1
                or not self.numeric['provider_enabled'] or held is None or held[1]!=entry['raw_sha256']):
            fail('RegistrationChanged','Original Numeric surface composition is unavailable or has changed.')
        self.python_sources = self._scientific_python_sources()
        self.assert_current()

    def assert_current(self, *, full_digest=False):
        super().assert_current(full_digest=full_digest)
        if self.host.registered_operation_snapshot(API,COMPOSE)!=self.numeric:
            fail('RegistrationChanged','The original Numeric surface composition changed.')
        if hasattr(self,'sample_registration') and self.host.registered_operation_snapshot(
                API,self.sample_registration['operation_id'])!=self.sample_registration:
            fail('RegistrationChanged','The original Numeric surface sampling registration changed.')

    def _compose(self, recipe):
        value = self.host.invoke_registered(API,COMPOSE,[recipe])
        if 'observation_domain' in value:
            fail('FunctionSource','This product source expects the original unfitted Numeric composition.')
        fields = ('schema','kind','recipe','predictor_ids','predictor_units','response_unit','parameter_ids',
                  'parameter_units','declaration_sha256','source_sha256','binding_sha256','fit_geometry','interpolation_performed')
        model = {name:value[name] for name in fields}
        parameters = value['parameters']
        model['parameters'] = parameters.values.tolist() if isinstance(parameters,NumericArray) else [parameters]
        self.assert_current()
        return model,value

    def _receipt(self, owner, source, raw):
        receipt = owner.validate(source)
        receipt.update(provider_id=self.provider,profile_sha256=sha256(self.profile_bytes).hexdigest(),
            carrier_sha256=sha256(raw).hexdigest(),carrier_byte_count=len(raw),
            unit_context_sha256=self.unit_context['fingerprint_sha256'],numeric_composition_performed=True,
            registered_execution_performed=False,mathematical_dataset_admission=False)
        return receipt

    def construct(self, raw_arguments, worker):
        request = self._checked_recipe(raw_arguments,worker)
        recipe,bounds,title,sampling = self.surface.request_values(request)
        model,_ = self._compose(recipe)
        source = self.owner.construct(model,bounds,title,allow_sampling=sampling)
        raw = self.codec._tcl.call('::GX::workspaceNative','mathematical_carrier_encode',self.surface.encoded(source))
        if type(raw) is not bytes:
            fail('Protocol','Native mathematical carrier lost its byte identity.')
        held = HeldSurface(self.owner,model)
        receipt = self._receipt(held,source,raw)
        receipt.update(schema='gxtxt.physical-surface.host-construction.v1',request_raw_sha256=sha256(raw_arguments).hexdigest())
        self.assert_current()
        return ConstructedFunctionResult(self,held,source,raw,receipt)

    def decode_function(self, raw):
        value = self.codec._tcl.call('::GX::workspaceNative','mathematical_carrier_decode',raw)
        source = self.codec.decode(str(value).encode('utf-8'))
        owner = self.owner
        if source['provider'] != owner.binding:
            self.read_contract = self._capture_function_read_contract(source, self.declaration)
            self.read_current_declaration = self.declaration
            registration = self.catalog_value['provider_schema']
            self.read_declaration = self.owners['provider_manifest_v1'].ProviderManifest(
                self.codec, self.catalog, self.read_contract['provider_bytes'],
                registration['schema_id'], registration['sha256'], self.provider, self.profile['version'])
            self.read_owner = self.surface.PhysicalSurfaceFunction(
                self.codec, self.catalog, self.catalog_value, self.read_declaration, self.read_unit_authority, ROOT)
            owner = self.read_owner
        return source,self.surface.encoded(dict(recipe=owner.request(source)))

    def admit_function(self, raw, source, arguments, worker):
        owner = self.owner
        if hasattr(self, 'read_contract'):
            worker, retained = self._checked_function_read_proof(arguments, worker, 'construct_function')
            if retained != {}:
                fail('Protocol', 'Physical historical read requires the original Numeric recomposition.')
            owner = self.read_owner
        recipe,_,_,_ = self.surface.request_values(self._checked_recipe(arguments,worker))
        model,self.composed = self._compose(recipe)
        held = HeldSurface(owner,model)
        receipt = self._receipt(held,source,raw)
        if hasattr(self, 'read_contract'):
            receipt.update(read_contract=self.read_contract['reference'],
                historical_definition_contract_checked=True, current_runtime_separately_checked=True)
        receipt['schema'] = 'gxtxt.function-object.host-admission.v1'
        receipt['surface_sampling_declared'] = source['evaluation_policy']['operations']==['evaluate']
        metadata = {'object_schema_id':self.surface.OBJECT}
        metadata.update({key:receipt[key] for key in ('source_definition_sha256','source_metadata_sha256',
                                                     'source_view_sha256','source_projection_id')})
        self.assert_current()
        return held,receipt,metadata

    def description(self):
        request = self.owner.rows[self.surface.REQUEST]
        value = dict(schema='gxtxt.function-construction-context.v1',provider=deepcopy(self.owner.binding),
            unit_context=deepcopy(self.unit_context),recipe_schema_id=self.surface.REQUEST,
            recipe_schema_sha256=request['sha256'],semantic_rule_id=RULE,
            profile_sha256=sha256(self.profile_bytes).hexdigest(),mathematical_admission=False,
            execution_authorized=False,publication_authorized=False)
        self.assert_current()
        return ConstructionContextResult(self,value)


def _array(value):
    import numpy as np
    if isinstance(value,NumericArray):
        return value.values.reshape(value.shape,order='F')
    return np.asarray(value)


def _binary64(value):
    import numpy as np
    if not isinstance(value,NumericArray) or value.dtype!='float64':
        fail('QueryValues','Physical coordinates require original float64 arrays.')
    array = _array(value).copy(order='F')
    if not np.isfinite(array).all():
        fail('QueryValues','Physical coordinates must be finite.')
    return array


def _query(request):
    import numpy as np
    if (type(request) is not dict or request.get('coordinate_ids')!=['x','y']
            or request.get('coordinate_units')!=['V','1']):
        fail('QueryValues','Bind the ordered original x[V] and y[1] coordinates explicitly.')
    base = {'coordinate_ids','coordinate_units','layout'}
    if request.get('layout')=='grid_yx' and set(request)==base|{'x','y'}:
        axes = {}
        for name in ('x','y'):
            value = _binary64(request[name])
            if value.ndim!=1 and (value.ndim!=2 or min(value.shape)!=1):
                fail('QueryValues','Physical grid axes must be vectors.')
            axis = value.ravel(order='F')
            if axis.size<2 or np.any(axis[1:]<=axis[:-1]):
                fail('QueryValues','Each physical grid axis needs at least two strictly increasing coordinates.')
            axes[name] = axis
        return 'surface_grid',axes,axes['x'].size*axes['y'].size
    if request.get('layout')=='points_xy' and set(request)==base|{'points_xy'}:
        points = _binary64(request['points_xy'])
        if points.ndim!=2 or points.shape[1]!=2 or not points.shape[0]:
            fail('QueryValues','Physical point sampling requires a nonempty N×2 x,y matrix.')
        return 'surface_evaluate',{'points_xy':points},points.shape[0]
    fail('QueryValues','Choose the explicit grid_yx or points_xy sampling layout.')


def _bits(values):
    return values.astype('<f8',copy=False).tobytes(order='F')


def _same(left, right):
    left = _array(left)
    return left.dtype==right.dtype and left.shape==right.shape and _bits(left)==_bits(right)


def _verified(field, context, query, domain, grid):
    import numpy as np
    if (not _same(field['domain'],domain) or field['domain_meaning']!='axis_bounds_not_observation_coverage'
            or field['coordinate_units']!=['V','1','V'] or field['declaration_sha256']!=context.composed['declaration_sha256']
            or field['fit_performed'] or field['interpolation_performed'] or np.any(_array(field['is_extrapolated']))):
        fail('EvaluationCorrespondence','Original Numeric result differs from the declared physical surface.')
    predictions = _array(field['predicted']).ravel(order='F')
    if predictions.dtype!=np.float64 or not np.isfinite(predictions).all():
        fail('EvaluationCorrespondence','Physical predictions require finite original float64 data.')
    if not grid:
        points = query['points_xy']
        if predictions.size!=points.shape[0] or not _same(field['coordinates'],points):
            fail('EvaluationCorrespondence','Original point results differ from the ordered requested coordinates.')
        return dict(points_xy=points,values=predictions)
    x,y = query['x'],query['y']
    values = _array(field['z'])
    shape = (y.size,x.size)
    points = np.column_stack((np.repeat(x,y.size),np.tile(y,x.size)))
    if (field['layout']!='grid_yx' or field['representation']!='sampled_declared_surface_model'
            or values.dtype!=np.float64 or values.shape!=shape or _array(field['shape']).ravel(order='F').tolist()!=list(shape)
            or not _same(_array(field['x']).ravel(order='F'),x) or not _same(_array(field['y']).ravel(order='F'),y)
            or not _same(field['coordinates'],points) or _bits(predictions)!=_bits(values)):
        fail('EvaluationCorrespondence','Original grid predictions differ from the ordered Y-by-X coordinates and values.')
    return dict(x=x,y=y,z=values)


class SampledSurface(dict):
    """Keep canonical admission, installed actor and exact bytes through delivery."""
    def __init__(self, admitted, dataset, metadata, arrays, receipt):
        self.admitted = admitted
        # Original Octave transport requires an explicit row/column rank for
        # vectors. Keep the same ordered samples in a portable N-by-1 column.
        self.arrays = {key:(value.reshape((-1,1)) if value.ndim==1 else value).copy(order='F')
                       for key,value in arrays.items()}
        super().__init__(dataset=dataset,receipt=receipt,samples=dict(metadata,**{
            key:NumericArray(value.ravel(order='F'),list(value.shape)) for key,value in self.arrays.items()}))

    def validate_wire(self, encoded):
        import numpy as np
        context = self.admitted.context
        context.assert_current()
        fields = encoded['fields']
        if set(fields)!=set(self) or any(fields[key]!=encode_value(self[key]) for key in ('dataset','receipt')):
            fail('Protocol','Physical sample output lost its canonical Dataset or scientific receipt.')
        samples = fields['samples']['fields']
        if set(samples)!=set(self['samples']):
            fail('Protocol','Physical sample output lost an original array or dimension.')
        for key,node in samples.items():
            if key not in self.arrays:
                if node!=encode_value(self['samples'][key]):
                    fail('Protocol','Physical sample dimension differs during delivery.')
                continue
            value = self.arrays[key]
            if node['shape']!=list(value.shape):
                fail('Protocol','Physical samples changed shape in delivery.')
            if 'values' in node:
                raw = _bits(np.asarray(node['values'],dtype='float64'))
            elif 'binary' in node:
                fd,dtype,count = open_buffer(Path(os.environ['GXTXT_BRIDGE_WORKSPACE']),node['binary'])
                try:
                    before = identity(os.fstat(fd))
                    if dtype!=DTYPES['float64'] or count!=value.size:
                        fail('Protocol','Physical samples lost their original float64 array resource.')
                    raw = os.pread(fd,8*count,0)
                    if identity(os.fstat(fd))!=before:
                        fail('Protocol','Physical sample resource changed during delivery.')
                finally:
                    os.close(fd)
            else:
                fail('Protocol','Physical samples require their original registered wire representation.')
            if raw!=_bits(value):
                fail('Protocol','Physical sample bytes changed during delivery.')
        context.host.call('::GX::FunctionObject::_check',self.admitted.token)
        context.assert_current()


def sample(host, dataset_id, request, started_at):
    import numpy as np
    from gxtxt_function_object_host_v1 import read, _end
    operation,query,count = _query(request)
    admitted = read(host,None,dataset_id,started_at,bridge_operation=SAMPLE)
    try:
        context,source = admitted.context,admitted.source
        if type(context) is not PhysicalSurfaceContext or source['evaluation_policy']['operations']!=['evaluate']:
            fail('EvaluationPolicy','The physical Function has no declared sampling permission.')
        budgets = source['evaluation_policy']['budgets']
        context.deadline = min(context.deadline,started_at+budgets['timeout_ms']/1000.)
        if (count>budgets['max_samples'] or count*len(source['definition']['nodes'])>budgets['max_primitive_work']
                or 8*count+sum(array.nbytes for array in query.values())>budgets['max_retained_bytes']):
            fail('EvaluationBudget','Physical sampling exceeds the stored Function budgets.')
        _,bounds = getattr(context, 'read_owner', context.owner).recompose_request(source)
        domain = np.asarray(bounds,dtype='float64')
        grid = operation=='surface_grid'
        points = np.column_stack((np.repeat(query['x'],query['y'].size),np.tile(query['y'],query['x'].size))) if grid else query['points_xy']
        if np.any(points<domain[:,0]) or np.any(points>domain[:,1]):
            fail('QueryDomain','Physical queries must stay inside their stored closed X/Y support.')
        context.sample_registration = host.registered_operation_snapshot(API,operation)
        if (context.sample_registration['entry_source']!=context.numeric['entry_source']
                or not context.sample_registration['provider_enabled']):
            fail('RegistrationChanged','Sampling must use the original held Numeric actor.')
        context.assert_current()
        host.call('::GX::FunctionObject::_check',admitted.token)
        arguments = [NumericArray(value.ravel(order='F'),list(value.shape)) for value in query.values()]
        field = host.invoke_registered(API,operation,[context.composed,*arguments,
            {'domain':NumericArray(domain.ravel(order='F'),[2,2]),'extrapolation':'error'}])
        arrays = _verified(field,context,query,domain,grid)
        receipt = admitted['receipt']
        profile = receipt['profile_sha256']
        source_profile = receipt.get('read_contract',receipt)['profile_sha256']
        dataset = dict(id=dataset_id,dataset_revision=receipt['dataset_revision'],
            revision=context._text(host.call('::GX::datasetRevisionPortableToken',dataset_id,host.session)),
            provider_id=PROVIDER,manifest_sha256=source['provider']['manifest_sha256'],
            instance_id=source['identity']['instance_id'],scientific_revision=source['identity']['scientific_revision'],
            carrier_sha256=receipt['carrier_sha256'],definition_sha256=receipt['source_definition_sha256'],
            unit_context_sha256=receipt['unit_context_sha256'],source_profile_sha256=source_profile,
            execution_profile_sha256=profile,mathematical_dataset_admission=True,
            coordinate_ids=['x','y'],coordinate_units=['V','1'],response_unit='V')
        proof = dict(schema='gxtxt.installed.physical-surface.samples.v1',operation=operation,
            numeric_registration_sha256=context.sample_registration['entry_source']['raw_sha256'],
            backend_closure_sha256=context.backend_sha256,registered_execution_performed=True,
            query_values_sha256=sha256(_bits(points)).hexdigest(),query_count=count,
            sample_values_sha256=sha256(_bits(arrays['z' if grid else 'values'])).hexdigest(),
            source_bounds_xy=bounds,fit_performed=False,interpolation_performed=False,
            **{key:context.composed[key] for key in ('source_sha256','binding_sha256','declaration_sha256')})
        host.call('::GX::FunctionObject::_check',admitted.token)
        context.assert_current()
        return SampledSurface(admitted,dataset,
            dict(layout=request['layout'],dimension_ids=['y','x'] if grid else ['point','coordinate']),arrays,proof)
    except BaseException:
        _end(host,admitted.token)
        raise
