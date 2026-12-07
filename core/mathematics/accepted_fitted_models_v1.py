"""Project committed exponential fits and unavailable registered callback descriptors."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
import json
import math
from pathlib import Path
import re
import struct

from accepted_polynomial_function_v1 import AcceptedPolynomialFunction, _FitNotation
from accepted_polynomial_state_v1 import _block, binary64, original_fields
from ast_function_notation_v1 import NOTATION
from ast_function_semantics_v1 import OBJECT, encoded
from provider_manifest_v1 import ProviderManifest
from retained_state_transport_v1 import PROJECTION, SCHEMA, TARGET, RetainedState
from unit_type_semantics_v1 import OriginalUnitAuthority, check_scalar_unit_types

EXPONENTIAL = 'function.accepted_exponential_v1'
CALLBACK = 'function.accepted_callback_descriptor_v1'
EXPONENTIAL_NOTATION = 'gxtxt.accepted-exponential.notation.v1'
CALLBACK_NOTATION = 'gxtxt.accepted-callback-descriptor.notation.v1'
VERSION = '1.0.0'
LIMIT = 1048576
EXPONENTIAL_IDS = ('amplitude', 'rate', 'offset')
EXPONENTIAL_QUERY_KEYS = ('kind','expression','parameter_ids','predictor_ids','source_sha256','binding_sha256','parameters')
DEPENDENCY_KEYS = {'reference','callable_id','source_sha256','declaration_sha256','revision','language','version','entrypoint','contract'}
CALLBACK_STATE_KEYS = {'kind','schema_version','parameters','parameter_ids','parameter_units','source_sha256',
    'binding_sha256','predictor_domain','lower_bounds','upper_bounds','fixed_mask','initial_parameters',
    'solver','iterations','converged','exitflag','function_evaluations','message'}
PARAMETER_ROLES = {'free':'fitted','fixed':'fixed','derived':'derived'}
NUMERIC_MODEL_QUERY = 'plugins/modules/math.numeric/api/octave/gxtxt_numeric_model_query_v1.m'
NUMERIC_CALLBACK = 'plugins/modules/math.numeric/api/callback_foundation.py'


def handoff_schema(model):
    return f'gxtxt.curve_fit.{model}_function_handoff.v1'


def _json(raw):
    return json.loads(raw, object_pairs_hook=original_fields)


def decode_handoff(raw, model):
    if type(raw) is not bytes or not 1 <= len(raw) <= LIMIT:
        raise ValueError('The original committed fit handoff exceeds its bounded transport.')
    row = _json(raw)
    if type(row) is not dict or row.get('schema') != handoff_schema(model):
        raise ValueError('The committed Curve Fitter handoff differs from the selected provider.')
    return row


def _finite(value):
    if type(value) not in (float,int) or not math.isfinite(value) or float(value) != value:
        raise ValueError('The recorded fit requires finite exact binary64 values.')
    return float(value)


def _hash(value):
    return type(value) is str and re.fullmatch('[a-f0-9]{64}', value) is not None


def _bounds(handoff, key):
    values = handoff[key]
    if type(values) is not list or len(values) != 2:
        raise ValueError('Two original finite physical bounds are required.')
    lower, upper = map(_finite, values)
    if lower >= upper:
        raise ValueError('The original fit domain must increase.')
    return lower, upper


def _coordinate_frame(handoff, model):
    reference, producer, source, axes = (handoff[key] for key in ('reference','producer','source','axes'))
    orientation = {'y_of_x': ('x','y'), 'x_of_y': ('y','x')}.get(handoff['orientation'])
    if (reference['schema'] != 'gxtxt.fit_result_ref.v1'
            or producer['module_id'] != 'viewer.dataset_curve_fit'
            or producer['workspace_id'] != reference['document_id']
            or any(producer[key] != reference[key] for key in ('generation','fit_curve_id','provenance_sha256'))
            or orientation != (axes['independent_axis'],axes['response_axis'])):
        raise ValueError('The original committed fit identity or physical orientation changed.')
    original = handoff['evidence']['translation']
    for direction, axis in zip(('u','v'),orientation,strict=True):
        binding, translation = axes[axis], original[direction]
        variable, unit = binding['variable_id'],binding['unit']
        if (source[axis+'_variable_id'] != variable or binding['descriptor']['variable_id'] != variable
                or binding['descriptor']['unit'] != unit or translation['physical_axis'] != axis
                or translation['variable_id'] != variable or translation['unit'] != unit
                or binary64(model['delta_'+direction]) != binary64(translation['delta'])):
            raise ValueError('The recorded Variable, Unit or translation differs from its original physical frame.')
    for key in ('training_domain','evaluation_domain'):
        _bounds(handoff,key)


def unavailable_reason(pin, reason):
    return (f"Unavailable pinned registered callback {pin['reference']} / {pin['callable_id']} "
            f"(revision {pin['revision']}). Source SHA-256 {pin['source_sha256']}. "
            f"Declaration SHA-256 {pin['declaration_sha256']}. {reason}.")


def _state(handoff, name):
    model = handoff['model']
    raw = model['state_json'].encode('utf-8')
    if (model['name'] != name or not 1 <= len(raw) <= LIMIT
            or sha256(raw).hexdigest() != model['state_sha256'] or not _hash(model['original_state_sha256'])):
        raise ValueError('The complete original fitted model disagrees with its captured identity.')
    state = _json(raw)
    _coordinate_frame(handoff,model)
    values=tuple(map(_finite,state['parameters']))
    ids=tuple(state['parameter_ids'])
    if name == 'exponential':
        query = _json(model['query_json'])
        if (state.get('kind') != name or ids != EXPONENTIAL_IDS
                or state['predictor_ids'] != ['x'] or state['expression'] != ['amplitude*exp(rate*x)+offset']
                or len(values) != 3 or set(query) != set(EXPONENTIAL_QUERY_KEYS)
                or any(query[key] != state[key] for key in EXPONENTIAL_QUERY_KEYS if key != 'parameters')
                or [binary64(v) for v in query['parameters']] != [binary64(v) for v in values]
                or not _hash(state['source_sha256']) or not _hash(state['binding_sha256'])):
            raise ValueError('The retained fit and original exponential query arguments disagree.')
        axes=handoff['axes']
        xunit=axes[axes['independent_axis']]['unit']
        yunit=axes[axes['response_axis']]['unit']
        units=tuple(row['unit'] for row in handoff['statistics']['training']['parameters'])
        if units[0] != yunit or units[2] != yunit or not units[1]:
            raise ValueError('The exponential amplitude, rate or offset lacks its original physical Unit.')
    else:
        pin = model['dependency']
        if (type(pin) is not dict or set(pin) != DEPENDENCY_KEYS or pin['contract'] != 'gxtxt.fit_model.v1'
                or type(pin['revision']) is not int or pin['revision'] < 1
                or pin['language'] not in ('Python','Octave')
                or not all(type(pin[key]) is str and 1 <= len(pin[key]) <= 256 for key in DEPENDENCY_KEYS-{'revision'})
                or not (_hash(pin['source_sha256']) and _hash(pin['declaration_sha256']))
                or set(state) != CALLBACK_STATE_KEYS or state.get('kind') != 'registered_callback'
                or state['source_sha256'] != pin['source_sha256'] or state['binding_sha256'] != pin['declaration_sha256']
                or not model['unavailable_reason']):
            raise ValueError('The retained registered state lacks its exact inactive declaration and source identity.')
        units=tuple(state['parameter_units'])
        if (len(ids) != len(values) or len(units) != len(values) or not 1 <= len(ids) <= 128
                or len(set(ids)) != len(ids) or any(re.fullmatch('[A-Za-z][A-Za-z0-9_]{0,63}',key) is None for key in ids)):
            raise ValueError('The registered callback parameters differ from their captured declaration.')
    accepted=handoff['statistics']['training']['parameters']
    if (tuple(row['id'] for row in accepted) != ids or tuple(row['unit'] for row in accepted) != units
            or [binary64(row['value']) for row in accepted] != [binary64(v) for v in values]
            or any(row['role'] not in PARAMETER_ROLES for row in accepted)):
        raise ValueError('Retained fit parameters differ from the accepted estimates or their roles.')
    return ids, values, units, tuple(PARAMETER_ROLES[row['role']] for row in accepted)


def _pin_source(pin, digest):
    return dict(kind='provider_model', id=pin['reference']+':'+pin['callable_id'],
                revision=str(pin['revision']), content_sha256=pin[digest])


class _RetainedFitNotation(_FitNotation):
    def expression(self, identity, path):
        node=self.definition_nodes[identity]
        if node['operator_id']=='gxtxt.math.retained.reference.v2':
            return self.text('Registered callback', self.anchor(identity,path), role='source_label')
        if node['operator_id']=='gxtxt.math.retained.apply.v1':
            primary=self.anchor(identity,path)
            function,argument=(self.expression(child,path+[i]) for i,child in enumerate(node['children']))
            return self.node('application',dict(function_id=function[0],arguments=[argument[0]]),
                             primary,function[1]+'('+argument[1]+')',function[2]+'('+argument[2]+')')
        return super().expression(identity,path)


class AcceptedFittedModel(AcceptedPolynomialFunction):
    """Reuse accepted-fit publication custody and validate each fixed scientific profile."""

    def __init__(self, codec, catalog, metadata, declaration, authority, framework, model):
        if type(declaration) is not ProviderManifest or type(authority) is not OriginalUnitAuthority:
            raise ValueError('A committed fit requires its installed provider and original Unit authorities.')
        self.codec,self.catalog,self.authority,self.framework=codec,catalog,authority,Path(framework)
        self.model=model
        self.callback=model=='registered'
        if self.callback:
            self.provider,self.family,self.serializer=CALLBACK,'gxtxt.family.accepted-callback-descriptor',CALLBACK_NOTATION
            numeric_path,numeric_revision=NUMERIC_CALLBACK,'registered-nonlinear-evaluate.v1'
        elif model=='exponential':
            self.provider,self.family,self.serializer=EXPONENTIAL,'gxtxt.family.accepted-exponential',EXPONENTIAL_NOTATION
            numeric_path,numeric_revision=NUMERIC_MODEL_QUERY,'model-query.v1'
        else:
            raise ValueError('Choose a supported retained fitted model.')
        self.rows={row['schema_id']:row for row in metadata['schemas']}
        self.operators={row['operator_id']:row['schema_sha256'] for row in metadata['operators']}
        for identity in (OBJECT,NOTATION,SCHEMA,TARGET):
            catalog.resolve_document_reference(identity,self.rows[identity]['sha256'])
        self.implementation=sha256(Path(__file__).read_bytes()).hexdigest()
        self.numeric=dict(kind='provider_model',id='NUMERIC_API_v1',revision=numeric_revision,
                          content_sha256=sha256((self.framework/numeric_path).read_bytes()).hexdigest())
        entry=declaration.declaration()
        dependencies=[row['reference'] for row in entry['pinned_dependencies']]
        if (entry['provider_id'] != self.provider or entry['family_id'] != self.family or entry['provider_version'] != VERSION
                or entry['implementation_sha256'] != self.implementation or self.numeric not in dependencies
                or entry['notation']['serializer_id'] != self.serializer or entry['notation']['serializer_source_sha256'] != self.implementation):
            raise ValueError('The installed retained-fit declaration differs from its original owners.')
        self.binding=dict(provider_id=self.provider,provider_version=VERSION,family_id=self.family,
                          manifest_sha256=declaration.receipt()['manifest_raw_sha256'],
                          implementation_sha256=self.implementation,dependencies=dependencies,
                          required_apis=[dict(api_id=row['api_id'],minimum_version=row['minimum_api_version'],
                                              capabilities=row['capabilities']) for row in entry['required_apis']])
        self.profile=dict(id=self.provider,version=VERSION,profile_sha256=self.binding['manifest_sha256'])
        self.context=authority.export_source_context()
        codec._tcl.call('source',str(self.framework/'core/mathematics/source_projection_v1.tcl'))

    def _pack(self, handoff):
        _,values,_,_=_state(handoff,self.model)
        raw=json.dumps(handoff,ensure_ascii=False,allow_nan=False,sort_keys=True,separators=(',',':')).encode()
        if len(raw)>LIMIT:
            raise ValueError('The original committed fit exceeds its bounded transport.')
        blocks=[_block('handoff',raw,'uint8',len(raw)),
                _block('parameters',struct.pack('<'+'d'*len(values),*values),'binary64',len(values))]
        tree=dict(kind='scalar_struct',fields=[
            dict(name='handoff',value=dict(kind='character_array',block_id='handoff')),
            dict(name='parameters',value=dict(kind='numeric_array',block_id='parameters'))])
        projection=dict(projection=PROJECTION,state=tree,
                        blocks=[{key:value for key,value in row.items() if key!='chunks'} for row in blocks])
        dependencies=[dict(dependency_id='numeric.owner',role='numeric_owner',source=self.numeric)]
        restore=dict(kind='owner_restore',operation_id='model_state_decode')
        operation='model_query'
        if self.callback:
            pin=handoff['model']['dependency']
            dependencies.append(dict(dependency_id='registered.callback',role='registered_kernel',
                                     source=_pin_source(pin,'source_sha256')))
            restore=dict(kind='direct_state_original_evaluator')
            operation='nonlinear_evaluate'
        return dict(schema='gxtxt.complete_retained_state.proposal.v1',state_profile=self.profile,
                    construction_status='accepted_fit_requires_provenance',
                    owner=dict(api_id='NUMERIC_API_v1',evaluate_operation_id=operation,restore=restore,
                               implementation_source=self.numeric),
                    dependencies=dependencies,state=tree,blocks=blocks,
                    total_decoded_byte_count=sum(row['decoded_byte_count'] for row in blocks),
                    state_projection_sha256=self.codec.digest_value(projection))

    def _handoff(self, source):
        stored=source['definition']['retained_model']
        state=RetainedState(self.codec,self.catalog,encoded(stored),self.rows[SCHEMA]['sha256'],self.rows[TARGET]['sha256'])
        handoff=decode_handoff(state.block_bytes('handoff'),self.model)
        if self._pack(handoff)!=stored:
            raise ValueError('The original accepted fit differs from the retained scientific projection.')
        return handoff

    def refusal(self, source):
        model=self._handoff(source)['model']
        return unavailable_reason(model['dependency'],model['unavailable_reason'])

    def _build(self, handoff, title, identity):
        self.authority.assert_current()
        if type(title) is not str or not title.strip() or len(title)>256:
            raise ValueError('Supply a nonempty Function title of at most 256 characters.')
        ids,values,units,roles=_state(handoff,self.model)
        original=self._pack(handoff)
        dataset,fit,axes=handoff['source'],handoff['reference'],handoff['axes']
        independent,response=axes[axes['independent_axis']],axes[axes['response_axis']]
        xu,yu=independent['unit'],response['unit']
        measured=dict(kind='canonical_dataset',id=dataset['dataset_id'],revision=dataset['revision_sha256'],
                      schema_sha256=dataset['schema_identity'],content_sha256=dataset['sha256'],
                      variable_ids=[dataset['x_variable_id'],dataset['y_variable_id']])
        accepted=dict(kind='provider_model',id=fit['document_id']+':'+fit['fit_curve_id'],
                      revision=fit['generation'],content_sha256=fit['provenance_sha256'])
        sources=[measured,accepted,self.numeric]
        description='Accepted exponential with its original amplitude, exponent rate, offset and coordinate translations.'
        if self.callback:
            pin=handoff['model']['dependency']
            sources.extend(_pin_source(pin,key) for key in ('source_sha256','declaration_sha256'))
            description=unavailable_reason(pin,handoff['model']['unavailable_reason'])
        origin=dict(kind='derived',sources=sources,method_id='retained_model_projection',
                    statement='Committed Curve Fitter result '+fit['fit_curve_id']+' from its original source observations.')

        def absent(status,reason):
            return dict(status=status,reason=reason,origin=origin)

        def symbol(key,label,role,unit):
            return dict(id=key,label=label,role=role,origin=origin,
                        type=dict(kind='scalar',number_kind='real',shape=[],unit=self._unit(unit),precision_intent='binary64'))

        def domain(key,kind,bounds,statement):
            lower,upper=bounds
            interval=dict(symbol_id='x', lower=dict(kind='finite',value=binary64(lower)),
                          upper=dict(kind='finite',value=binary64(upper)),lower_closed=True,upper_closed=True)
            return dict(status='available',domain_id='fit.'+key,coordinate_order=['x'],
                        coordinates=[dict(symbol_id='x',unit=self._unit(xu),role='independent')],
                        frame_id='original_fit_axes',orientation=handoff['orientation'],
                        representation=dict(kind='cartesian_regions',regions=[dict(intervals=[interval],exclusions=[])]),
                        coverage=dict(kind=kind,qualified_statement=statement,sources=[measured,accepted]),origin=origin)

        nodes=[]
        def node(key,op,children=(),**attributes):
            operator='gxtxt.math.'+op
            nodes.append(dict(id=key,operator_id=operator,operator_schema_sha256=self.operators[operator],
                              children=list(children),attributes=attributes))

        symbols=[symbol('x',independent['name'],'free_input',xu),symbol('y',response['name'],'output',yu)]
        for key,label,unit in (('delta_u','Δu',xu),('delta_v','Δv',yu)):
            item=symbol(key,label,'constant',unit)
            item['declared_assignment']=dict(kind='scalar',value=binary64(handoff['model'][key]))
            symbols.append(item)
        parameters=[]
        for index,(label,value,unit,role) in enumerate(zip(ids,values,units,roles,strict=True)):
            key='p'+str(index)
            symbols.append(symbol(key,label,'parameter',unit))
            component=dict(component_id=key,indices=[],unit_ref=dict(symbol_id=key,logical_flat_index=0),
                           fit_role=role,covariance_binding=dict(kind='not_established',
                           reason='Original covariance and parameter qualifications are retained with the committed fit.'))
            parameters.append(dict(symbol_id=key,declaration_role=role,value=dict(kind='scalar',
                                   value=binary64(value),component=component),constraint_node_ids=[],origin=origin))
        node('x','symbol.reference.v1',symbol_id='x')
        node('du','constant.reference.v1',symbol_id='delta_u')
        node('dv','constant.reference.v1',symbol_id='delta_v')
        node('translated','arithmetic.add.v1',('x','du'))
        if self.callback:
            node('callback','retained.reference.v2',state_projection_sha256=original['state_projection_sha256'])
            node('fitted','retained.apply.v1',('callback','translated'),extrapolation='error')
        else:
            for key in ('p0','p1','p2'):
                node(key,'parameter.reference.v1',symbol_id=key)
            node('exponent','arithmetic.multiply.v1',('p1','translated'))
            node('exponential','function.exp.v1',('exponent',))
            node('amplitude','arithmetic.multiply.v1',('p0','exponential'))
            node('fitted','arithmetic.add.v1',('amplitude','p2'))
        node('response','arithmetic.subtract.v1',('fitted','dv'))
        definition=dict(kind='retained_numeric_model',root_node_id='response',nodes=nodes,binders=[],
                        output_symbol_ids=['y'],retained_model=original)
        self.catalog.validate_nodes(encoded(dict(nodes=nodes)))
        support=handoff['evaluation_domain']
        inference=absent('not_established','Original training, evaluation and covariance qualifications are retained in the accepted fit.')
        admitted=(absent('unresolved',description) if self.callback else
                  domain('admitted','declared_admission',support,'Original accepted physical evaluation interval.'))
        source=dict(schema='gxtxt.mathematical.function.proposal.v4',identity=deepcopy(identity),provider=deepcopy(self.binding),
            definition=definition,symbols=symbols,constants=[dict(symbol_id=k) for k in ('delta_u','delta_v')],parameters=parameters,
            domains=dict(definition=domain('export','mathematical_definition',support,'Original accepted physical export interval.'),
                admitted_evaluation=admitted,training=domain('training','observed_axis_bounds',handoff['training_domain'],
                                                              'Bounds of the original eligible training observations.'),
                requested_query_or_sample=absent('not_applicable','No new query was requested.'),
                held_validation=absent('not_declared','No independent held observations were established.')),
            scientific_status=dict(mathematical_class='retained_fitted_model',
                source_precision=dict(source_exactness='approximate',representations=['binary64'],
                                      rounding_policy='original_binary_state',origin=origin),
                evaluation_snapshot=dict(state='not_requested',reason=description),inference_status='not_established',origin=origin),
            inference=inference,convergence=dict(claims=[]),scientific_assumptions=[],unit_context=deepcopy(self.context),
            evaluation_policy=dict(default_action='notation_only',operations=[] if self.callback else ['evaluate'],
                precision_intent='unavailable' if self.callback else 'binary64',budgets=dict(max_terms=len(values),
                max_samples=0 if self.callback else 4096,max_primitive_work=0 if self.callback else 1000000,
                max_retained_bytes=8388608,timeout_ms=30000,cancellation_required=True),assumptions=[],finite_policies=[]),
            metadata=dict(title=title,description=description,tags=[self.model,'retained fit'],references=[],origin=origin),
            provenance={},notation=None,presentation=dict(default_view='notation',intents=[]))
        view=dict(source,definition={key:value for key,value in definition.items() if key!='retained_model'})
        view['definition']['kind']='expression_ast'
        if not self.callback:
            check_scalar_unit_types(view,self.authority)
        ids_out=self.projections(source)
        source['provenance']=dict(producer_id=self.provider,producer_version=VERSION,sources=sources,origin=origin,
            transformations=[dict(operation_id='retained_model_projection',operation_version=VERSION,
                implementation_sha256=self.implementation,inputs=sources,
                result_definition_sha256=ids_out['source_definition_sha256'],qualification='retained_model_projection')])
        view['provenance']=source['provenance']
        identities=self.projections(source)
        notation=_RetainedFitNotation(self,view).build()
        notation.update(serializer=dict(id=self.serializer,version=VERSION,implementation_sha256=self.implementation),
                        qualification=description,
                        **{key:identities[key] for key in ('source_definition_sha256','source_projection_id','source_view_sha256')})
        source['notation']=notation
        return source
