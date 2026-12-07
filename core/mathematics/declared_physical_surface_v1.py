"""Build and reopen a declared physical bivariate Function through original owners."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
from copy import deepcopy
from hashlib import sha256
import math
from pathlib import Path
import re
import struct
import uuid

from ast_function_notation_v1 import _Tree
from ast_function_semantics_v1 import OBJECT, encoded
from provider_manifest_v1 import ProviderManifest
from retained_state_transport_v1 import PROJECTION, SCHEMA, TARGET, RetainedState
from unit_type_semantics_v1 import OriginalUnitAuthority, check_scalar_unit_types


PROVIDER = 'function.physical_surface_v1'
SERIALIZER = 'gxtxt.declared-physical-surface.notation.v1'
NOTATION = 'urn:gxtxt:p012:proposal:c03-notation:v4'
VERSION = '1.0.0'
REQUEST = 'urn:gxtxt:mathematics:declared-physical-surface-request:v1'
NUMERIC_SOURCE = 'plugins/modules/math.numeric/api/octave/gxtxt_numeric_surface_v1.m'
HASH_FIELDS = ('declaration_sha256', 'source_sha256', 'binding_sha256')
STATE_FIELDS = {'recipe', 'parameters', *HASH_FIELDS}
PARAMETER_SCALARS = ('initial', 'lower', 'upper', 'fixed')
DESCRIPTION = 'Declared physical surface with ordered X and Y, fixed gain and a closed rectangular domain.'


def origin():
    return dict(kind='declared', sources=[],
                statement='Declared physical surface; no training observations, fitting or inference.')


def absent(reason):
    return dict(status='not_applicable', reason=reason, origin=origin())


def finite(value):
    if (type(value) not in (int, float) or isinstance(value, int) and abs(value)>2**53
            or not math.isfinite(value)):
        raise ValueError('Surface support and gain require finite original binary64 values.')
    return float(value)


def binary64(value):
    if type(value) is bool:
        value = int(value)
    return dict(kind='binary64', bits=struct.pack('>d', finite(value)).hex())


def exact_float(value):
    if type(value) is not dict or set(value)!={'kind','bits'} or value['kind']!='binary64':
        raise ValueError('The retained declared recipe requires exact binary64 parameter and bound data.')
    return finite(struct.unpack('>d',bytes.fromhex(value['bits']))[0])


def typed_recipe(model_recipe):
    recipe = deepcopy(model_recipe)
    parameter, = recipe['parameters']
    for key in PARAMETER_SCALARS:
        parameter[key] = binary64(parameter[key])
    return recipe


def recipe_values(typed):
    recipe = deepcopy(typed)
    parameter, = recipe['parameters']
    for key in PARAMETER_SCALARS:
        parameter[key] = exact_float(parameter[key])
    return recipe


def request_values(request):
    recipe = recipe_values(request['numeric_recipe'])
    PhysicalSurfaceFunction._checked_recipe(recipe)
    bounds = [[exact_float(value) for value in interval] for interval in request['bounds_xy']]
    if any(not lower < upper for lower,upper in bounds):
        raise ValueError('Each declared X/Y bound must be finite and increasing.')
    return recipe,bounds,request['title'],request['allow_sampling']


def expression_view(source):
    """Use the existing expression owners on the actual typed definition DAG."""
    definition = dict(source['definition'], kind='expression_ast')
    definition.pop('retained_model')
    return dict(source, definition=definition)


class PhysicalSurfaceFunction:
    """Data owner for the first fixed physical formula, x * (1 + a * y).

    The caller supplies the original Numeric compose result for the declaration.
    A cold reopen must recompose the held recipe and compare that result here.
    """
    def __init__(self, codec, catalog, metadata, declaration, authority, framework):
        if type(declaration) is not ProviderManifest or type(authority) is not OriginalUnitAuthority:
            raise ValueError('Physical surfaces require the original C01 and Unit Registry owners.')
        self.codec, self.catalog, self.authority = codec, catalog, authority
        self.declaration = declaration
        self.framework = Path(framework)
        self.rows = {row['schema_id']: row for row in metadata['schemas']}
        self.operators = {row['operator_id']: row['schema_sha256'] for row in metadata['operators']}
        for identity in (OBJECT, NOTATION, SCHEMA, TARGET):
            catalog.resolve_document_reference(identity, self.rows[identity]['sha256'])
        self.context = authority.export_source_context()
        self.implementation = sha256(Path(__file__).read_bytes()).hexdigest()
        self.numeric = dict(kind='provider_model', id='NUMERIC_API_v1', revision='physical-surface.v1',
                            content_sha256=sha256((self.framework/NUMERIC_SOURCE).read_bytes()).hexdigest())
        value = declaration.declaration()
        constructor = value['operations']
        if (value['provider_id']!=PROVIDER or value['implementation_sha256']!=self.implementation
                or value['notation']['serializer_id']!=SERIALIZER
                or value['notation']['serializer_source_sha256']!=self.implementation
                or len(constructor)!=1 or constructor[0]['script_admission'] not in ('intentionally_host_only','script_callable')
                or [row['reference'] for row in value['pinned_dependencies'] if row['reference']['id']=='NUMERIC_API_v1']!=[self.numeric]):
            raise ValueError('The C01 declaration differs from the fixed physical source owner.')
        self.binding = dict(provider_id=PROVIDER, provider_version=value['provider_version'],
            family_id=value['family_id'], manifest_sha256=declaration.receipt()['manifest_raw_sha256'],
            implementation_sha256=self.implementation, required_apis=[
                dict(api_id=api['api_id'], minimum_version=api['minimum_api_version'], capabilities=api['capabilities'])
                for api in value['required_apis']], dependencies=[row['reference'] for row in value['pinned_dependencies']])
        self.public = constructor[0]['script_admission']=='script_callable'
        codec._tcl.call('source', str(self.framework/'core/mathematics/source_projection_v1.tcl'))

    def _unit(self, unit):
        reference = dict(unit_id=unit, registry_context_sha256=self.context['fingerprint_sha256'], quantity_semantics='linear')
        self.authority.unit(reference)
        return reference

    @staticmethod
    def _checked_recipe(recipe):
        if (set(recipe)!={'expression','predictor_ids','predictor_units','response_unit','parameters'}
                or recipe['expression']!='x*(1+a*y)' or recipe['predictor_ids']!=['x','y']
                or recipe['predictor_units']!=['V','1'] or recipe['response_unit']!='V'
                or len(recipe['parameters'])!=1):
            raise ValueError('The pilot requires the declared fixed-gain voltage surface in original X/Y order.')
        parameter, = recipe['parameters']
        if (set(parameter)!={'id','unit','initial','lower','upper','fixed'}
                or parameter['id']!='a' or parameter['unit']!='1' or parameter['fixed']!=1
                or any(binary64(parameter[key])!=binary64(parameter['initial']) for key in ('lower','upper'))):
            raise ValueError('The original declared gain must remain fixed in its dimensionless Unit.')
        return finite(parameter['initial'])

    def _checked_model(self, model):
        recipe = model['recipe']
        gain = self._checked_recipe(recipe)
        if ('observation_domain' in model or model['schema']!='gxtxt.surface_model.v1' or model['kind']!='surface'
                or model['fit_geometry']!='vertical_response_z_at_exact_xy' or model['interpolation_performed'] is not False
                or model['predictor_ids']!=recipe['predictor_ids'] or model['predictor_units']!=recipe['predictor_units']
                or model['response_unit']!=recipe['response_unit'] or model['parameter_ids']!=['a']
                or model['parameter_units']!=['1'] or len(model['parameters'])!=1
                or binary64(model['parameters'][0])!=binary64(gain)):
            raise ValueError('The pilot requires the declared fixed-gain voltage surface in original X/Y order.')
        if any(not re.fullmatch('[0-9a-f]{64}', model[key]) for key in HASH_FIELDS):
            raise ValueError('The original Numeric declaration, source and binding digests are required.')
        return gain

    def _retained(self, model, gain):
        recipe = encoded(typed_recipe(model['recipe']))
        inputs = [('recipe', recipe, 'uint8', 'character_array', len(recipe)),
                  ('parameters', struct.pack('<d',gain), 'binary64', 'numeric_array', 1)]
        inputs.extend((name,model[name].encode('ascii'),'uint8','character_array',64) for name in HASH_FIELDS)
        blocks, fields = [], []
        for name, raw, dtype, kind, length in inputs:
            digest = sha256(raw).hexdigest()
            fields.append(dict(name=name,value=dict(kind=kind,block_id=name)))
            blocks.append(dict(block_id=name,dtype=dtype,shape=[1,length],logical_order='row_major',
                byte_order='little_endian',component_order='real_then_imaginary_per_element',
                decoded_byte_count=len(raw),decoded_sha256=digest,
                chunks=[dict(index=0,decoded_offset=0,decoded_byte_count=len(raw),decoded_sha256=digest,
                             data_base64=base64.b64encode(raw).decode('ascii'))]))
        tree = dict(kind='scalar_struct',fields=fields)
        projection = dict(projection=PROJECTION,state=tree,
                          blocks=[{key:value for key,value in row.items() if key!='chunks'} for row in blocks])
        return dict(schema='gxtxt.complete_retained_state.proposal.v1',
                    construction_status='synthetic_declared_unaccepted',
                    state_profile=dict(id=PROVIDER,version=VERSION,profile_sha256=self.binding['manifest_sha256']),
                    owner=dict(api_id='NUMERIC_API_v1',evaluate_operation_id='surface_evaluate',
                               restore=dict(kind='owner_restore',operation_id='surface_model_compose'),
                               implementation_source=deepcopy(self.numeric)),
                    dependencies=[dict(dependency_id='numeric.surface',role='numeric_owner',source=deepcopy(self.numeric))],
                    state=tree,blocks=blocks,total_decoded_byte_count=sum(row['decoded_byte_count'] for row in blocks),
                    state_projection_sha256=self.codec.digest_value(projection))

    def _domain(self, bounds, kind):
        if len(bounds)!=2 or any(len(interval)!=2 for interval in bounds):
            raise ValueError('Surface support requires two ordered pairs of bounds.')
        intervals = []
        for identity, (lower, upper) in zip(('x','y'),bounds,strict=True):
            if not finite(lower)<finite(upper):
                raise ValueError('Each physical surface interval requires finite increasing bounds.')
            intervals.append(dict(symbol_id=identity,lower=dict(kind='finite',value=binary64(lower)),
                                  upper=dict(kind='finite',value=binary64(upper)),lower_closed=True,upper_closed=True))
        return dict(status='available',domain_id='surface.'+kind,coordinate_order=['x','y'],
                    coordinates=[dict(symbol_id=identity,unit=self._unit(unit),role='independent')
                                 for identity,unit in (('x','V'),('y','1'))],
                    frame_id='original_surface_xy',orientation='direct',
                    representation=dict(kind='cartesian_regions',regions=[dict(intervals=intervals,exclusions=[])]),
                    coverage=dict(kind=kind,qualified_statement='Declared closed support in original X/Y Units; no observed coverage.',
                                  sources=[]),origin=origin())

    def _definition(self, model, gain):
        def node(identity, operator, children=(), **attributes):
            operation = 'gxtxt.math.'+operator+'.v1'
            return dict(id=identity,operator_id=operation,operator_schema_sha256=self.operators[operation],
                        children=list(children),attributes=attributes)
        nodes = [node('root','arithmetic.multiply',('input.x','gain.sum')),
                 node('input.x','symbol.reference',symbol_id='x'),
                 node('input.y','symbol.reference',symbol_id='y'),
                 node('gain.sum','arithmetic.add',('one','gain.product')),
                 node('gain.product','arithmetic.multiply',('gain','input.y')),
                 node('gain','parameter.reference',symbol_id='a'),
                 node('one','literal.scalar',value=dict(kind='integer',decimal='1'))]
        self.catalog.validate_nodes(encoded(dict(nodes=nodes)))
        return dict(kind='retained_numeric_model',root_node_id='root',nodes=nodes,output_symbol_ids=['z'],
                    binders=[],retained_model=self._retained(model,gain))

    def projections(self, source):
        tcl = self.codec._tcl
        raw = tcl.call('::GX::MathematicalSource::project',encoded(source),OBJECT)
        return {str(key):str(tcl.call('dict','get',raw,key)) for key in tcl.splitlist(tcl.call('dict','keys',raw))}

    def _notation(self, source, projection):
        notation = _Tree(self, expression_view(source)).build()
        notation.update(source_definition_sha256=projection['source_definition_sha256'],
                        source_projection_id=projection['source_projection_id'],source_view_sha256=projection['source_view_sha256'],
                        serializer=dict(id=SERIALIZER,version=VERSION,implementation_sha256=self.implementation),
                        qualification='Equation and current fixed gain from the retained declared Numeric recipe.')
        self.catalog.validate_document(encoded(notation),NOTATION,self.rows[NOTATION]['sha256'])
        return notation

    def _assemble(self, model, bounds, title, identity, allow_sampling):
        gain = self._checked_model(model)
        symbols = [dict(id=name,label=label,role=role,origin=origin(),type=dict(kind='scalar',number_kind='real',
                    shape=[],unit=self._unit(unit),precision_intent='binary64'))
                    for name,label,role,unit in (('x','x','free_input','V'),('y','y','free_input','1'),
                                                 ('z','f','output','V'),('a','a','parameter','1'))]
        component = dict(component_id='a',indices=[],unit_ref=dict(symbol_id='a',logical_flat_index=0),
                         fit_role='fixed',covariance_binding=dict(kind='not_applicable',reason='Fixed declared gain.'))
        definition = self._definition(model,gain)
        source = dict(schema='gxtxt.mathematical.function.proposal.v4',identity=deepcopy(identity),provider=deepcopy(self.binding),
            definition=definition,symbols=symbols,constants=[],parameters=[dict(symbol_id='a',declaration_role='fixed',
                value=dict(kind='scalar',value=binary64(gain),component=component),constraint_node_ids=[],origin=origin())],
            domains=dict(definition=self._domain(bounds,'mathematical_definition'),
                         admitted_evaluation=self._domain(bounds,'declared_admission'),
                         requested_query_or_sample=absent('No sample request is part of the Function source.'),
                         training=absent('No training observations.'),held_validation=absent('No held observations.')),
            scientific_status=dict(mathematical_class='retained_numerical_model',
                source_precision=dict(source_exactness='approximate',representations=['integer','binary64'],
                                      rounding_policy='original_binary_state',origin=origin()),
                evaluation_snapshot=dict(state='not_requested',reason='No evaluation result is stored in the Function.'),
                inference_status='not_applicable',origin=origin()),
            evaluation_policy=dict(default_action='notation_only',operations=['evaluate'] if allow_sampling else [],precision_intent='binary64',
                budgets=dict(max_terms=0,max_samples=4096,max_primitive_work=1000000,max_retained_bytes=65536,
                             timeout_ms=30000,cancellation_required=True),assumptions=[],finite_policies=[]),
            convergence=dict(claims=[]),unit_context=deepcopy(self.context),inference=absent('No fit or inference.'),
            scientific_assumptions=[],provenance={},metadata=dict(title=title,description=DESCRIPTION,
                tags=['physical_surface','declared'],references=[],origin=origin()),notation=None,
            presentation=dict(default_view='notation',intents=[]))
        if not self.public:
            self.declaration.prepare_arguments('construct_function',
                encoded(dict(state=definition['retained_model'],support=source['domains'])))
        proof = check_scalar_unit_types(expression_view(source),self.authority)
        if proof['output_conversion_plan']['right_scale']!=1:
            raise ValueError('The declared surface output must retain the same original voltage Unit.')
        original = [deepcopy(self.numeric),dict(kind='provider_model',id='surface.declaration',revision=VERSION,
                                               content_sha256=model['declaration_sha256'])]
        source['provenance'] = dict(producer_id=PROVIDER,producer_version=VERSION,sources=original,
            transformations=[dict(operation_id='retained_model_projection',operation_version=VERSION,
                implementation_sha256=self.implementation,inputs=original,
                result_definition_sha256=self.projections(source)['source_definition_sha256'],
                qualification='retained_model_projection')],origin=origin())
        source['notation'] = self._notation(source,self.projections(source))
        self.catalog.validate_document(encoded(source),OBJECT,self.rows[OBJECT]['sha256'])
        return source

    def construct(self, composed, bounds, title, *, allow_sampling=False):
        self.authority.assert_current()
        if type(title) is not str or not 1<=len(title)<=256:
            raise ValueError('A declared surface requires a bounded title.')
        if type(allow_sampling) is not bool or allow_sampling and not self.public:
            raise ValueError('Sampling intent requires its installed physical surface provider.')
        return self._assemble(composed,bounds,title,dict(instance_id=str(uuid.uuid4()),scientific_revision=1),allow_sampling)

    def recompose_request(self, source):
        self.catalog.validate_document(encoded(source),OBJECT,self.rows[OBJECT]['sha256'])
        self.authority.check_source_context(source['unit_context'])
        if source['provider']!=self.binding:
            raise ValueError('The Function does not bind this exact physical declaration owner.')
        value = source['definition']['retained_model']
        state = RetainedState(self.codec,self.catalog,encoded(value),self.rows[SCHEMA]['sha256'],self.rows[TARGET]['sha256'])
        fields = {row['name']:row['value'] for row in state.typed_state()['fields']}
        if set(fields)!=STATE_FIELDS or fields['recipe']['kind']!='character_array':
            raise ValueError('The Function must retain its complete declared recipe and Numeric identities.')
        recipe = recipe_values(self.codec.decode(state.block_bytes(fields['recipe']['block_id'])))
        self._checked_recipe(recipe)
        intervals = source['domains']['definition']['representation']['regions'][0]['intervals']
        bounds = [[exact_float(row[key]['value']) for key in ('lower','upper')] for row in intervals]
        return recipe,bounds

    def request(self, source):
        recipe,bounds = self.recompose_request(source)
        return dict(numeric_recipe=typed_recipe(recipe),
                    bounds_xy=[[binary64(value) for value in interval] for interval in bounds],
                    title=source['metadata']['title'],allow_sampling=source['evaluation_policy']['operations']==['evaluate'])

    def validate(self, source, recomposed):
        recipe,bounds = self.recompose_request(source)
        if recomposed['recipe']!=recipe:
            raise ValueError('Original Numeric recomposition differs from the held declared recipe.')
        expected = self._assemble(recomposed,bounds,source['metadata']['title'],source['identity'],
                                  source['evaluation_policy']['operations']==['evaluate'])
        if source!=expected:
            raise ValueError('Source, Units, support, Numeric identities or notation differ from their original projection.')
        self.authority.assert_current()
        return dict(**self.projections(source),retained_state_projection_sha256=source['definition']['retained_model']['state_projection_sha256'],
                    coordinate_order=['x','y'],coordinate_units=['V','1'],response_unit='V',
                    declaration_sha256=recomposed['declaration_sha256'],numeric_binding_sha256=recomposed['binding_sha256'],
                    complete_source_Unit_binding_domain_notation_checked=True,mathematical_dataset_admission=False)
