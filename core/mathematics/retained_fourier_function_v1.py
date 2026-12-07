"""Project an authenticated Fourier Study publication into a portable physical Function."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
from copy import deepcopy
from hashlib import sha256
import json
import math
from pathlib import Path
import re
import struct
import uuid

from ast_function_notation_v1 import NOTATION, _Tree
from ast_function_semantics_v1 import OBJECT, encoded
from notation_compiler_v1 import text_tex
from provider_manifest_v1 import ProviderManifest
from retained_state_transport_v1 import PROJECTION, SCHEMA, TARGET, RetainedState
from unit_type_semantics_v1 import OriginalUnitAuthority


PROVIDER = 'function.fourier_partial_sum_v1'
VERSION = '1.0.0'
FAMILY = 'gxtxt.family.fitted-fourier'
SERIALIZER = 'gxtxt.retained-fourier.notation.v1'
REQUEST = 'urn:gxtxt:mathematics:retained-fourier-request:v1'
RULE = 'gxtxt.rule.retained-fourier.v1'
NUMERIC_SOURCE = 'plugins/modules/math.numeric/api/octave/gxtxt_numeric_curve_models_v1.m'
BINDING = 'urn:gxtxt:p012:proposal:binding:v1'
MAX_REVIEW_BYTES = 131072


def integer(value):
    return dict(kind='integer', decimal=str(value))


def finite(value):
    if type(value) not in (float, int) or (type(value) is int and abs(value) > 2**53) or not math.isfinite(value):
        raise ValueError('Expected an original finite binary64 value.')
    return float(value)


def binary64(value):
    return dict(kind='binary64', bits=struct.pack('>d', finite(value)).hex())


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(',', ':'), allow_nan=False).encode('ascii')


def reference(kind, identity, revision, checksum):
    return dict(kind=kind, id=identity, revision=revision, content_sha256=checksum)


def expression_view(source):
    definition = dict(source['definition'], kind='expression_ast')
    del definition['retained_model']
    return dict(source, definition=definition)


def verified_facts(fit, publication, order):
    """Check the reviewed bytes and data contract. The host authenticates the publication."""
    if type(fit) is not dict or type(publication) is not dict or set(publication) != {
            'job_id','worker_sha256','dataset_id','dataset_sha256','dataset_schema_identity','review_sha256'}:
        raise ValueError('A Fourier Function requires the original verified publication identity.')
    raw = canonical(fit)
    if (len(raw) > MAX_REVIEW_BYTES or 'review_sha256' in fit or
            sha256(raw).hexdigest() != publication['review_sha256']):
        raise ValueError('The characterization differs from the original admitted review.')
    source = fit['source']
    identity = source['identity']
    if (identity['dataset_id'] != source['dataset_id'] or source['dataset_id'] == publication['dataset_id'] or
            source['x_variable_id'] == source['y_variable_id'] or
            (source['x_unit'],source['y_unit']) != (fit['time_unit'],fit['response_unit'])):
        raise ValueError('The Fourier source identities or physical units disagree.')
    for key in ('job_id','dataset_id'):
        if not re.fullmatch(r'[A-Za-z0-9_][A-Za-z0-9_.:-]{0,255}', publication[key]):
            raise ValueError('Invalid Fourier publication identity.')
    for value in (publication['worker_sha256'], publication['dataset_sha256'], publication['dataset_schema_identity'],
                  identity['sha256'],identity['schema_identity'],fit['observations_sha256_le_binary64']):
        if not re.fullmatch('[a-f0-9]{64}',value):
            raise ValueError('The Fourier source requires original SHA-256 fingerprints.')
    if (fit['study'] != 'finite_sample_fourier_v1' or fit['basis'] != '2*pi*k*(t-origin_time)/period' or
            fit['coefficient_order'] != 'DC, cos1, sin1, ..., cosN, sinN' or fit['window'] != 'none' or
            fit['solver'] not in ('orthogonal_dft','least_squares') or
            fit['fit_owner'] != 'NUMERIC_API_v1/curve_model_fit' or
            fit['evaluation_owner'] != 'NUMERIC_API_v1/curve_model_evaluate' or
            fit['truncation_owner'] != 'NUMERIC_API_v1/curve_model_parameter_state'):
        raise ValueError('The stored Fourier basis, parameter order or numerical owner is unavailable.')
    n = fit['fit_order']
    if (type(n) is not int or not 1 <= n <= 32 or type(order) is not int or not 0 <= order <= n or
            type(fit['rows']) is not int or not 2*n+1 <= fit['rows'] <= 4096 or
            type(fit['coefficients']) is not list or len(fit['coefficients']) != 2*n+1):
        raise ValueError('Invalid Fourier coefficient count, source dimensions or retained order.')
    for value in fit['coefficients']:
        finite(value)
    if (finite(fit['period']) <= 0 or finite(fit['period_seconds']) <= 0 or
            finite(fit['fundamental_angular_frequency']) <= 0):
        raise ValueError('Invalid physical Fourier period or frequency.')
    origin = finite(fit['origin_time'])
    if type(fit['display_points']) is not int or not 2 <= fit['display_points'] <= 4096:
        raise ValueError('A stored Fourier Function needs an actual evaluated reconstruction interval.')
    for name in ('observation_bounds','display_bounds'):
        bounds = fit[name]
        if type(bounds) is not list or len(bounds) != 2 or finite(bounds[0]) != origin or finite(bounds[1]) <= origin:
            raise ValueError('Invalid measured or reconstruction interval.')
    return raw


def block(name, raw, dtype, shape):
    checksum = sha256(raw).hexdigest()
    return dict(block_id=name,dtype=dtype,shape=shape,logical_order='row_major',byte_order='little_endian',
                component_order='real_then_imaginary_per_element',decoded_byte_count=len(raw),decoded_sha256=checksum,
                chunks=[dict(index=0,decoded_offset=0,decoded_byte_count=len(raw),decoded_sha256=checksum,
                             data_base64=base64.b64encode(raw).decode('ascii'))])


def stored_characterization(source):
    """Recover bounded inert fields from the original carrier; read admission is performed by the owner."""
    held = source['definition']['retained_model']
    parts = {row['block_id']:row for row in held['blocks']}
    if set(parts) != {'review','publication','coefficients','basis','retained_order'} or len(held['blocks']) != len(parts):
        raise ValueError('Incomplete retained Fourier state.')
    def raw(name, limit):
        row = parts[name]
        if len(row['chunks']) != 1 or not 1 <= row['decoded_byte_count'] <= limit:
            raise ValueError('Invalid retained Fourier block bounds.')
        item, = row['chunks']
        if len(item['data_base64']) != 4*((row['decoded_byte_count']+2)//3):
            raise ValueError('Invalid retained Fourier block length.')
        data = base64.b64decode(item['data_base64'],validate=True)
        if len(data) != row['decoded_byte_count'] or sha256(data).hexdigest()!=row['decoded_sha256']:
            raise ValueError('Invalid retained Fourier block checksum.')
        return data
    fit = json.loads(raw('review',MAX_REVIEW_BYTES))
    publication = json.loads(raw('publication',4096))
    order, = struct.unpack('<I',raw('retained_order',4))
    verified_facts(fit,publication,order)
    return fit,publication,order


class _FourierTree(_Tree):
    """Use the original typed nodes with a compact fixed finite harmonic specialization."""

    def __init__(self, owner, source, fit, order):
        super().__init__(owner,source)
        self.fit, self.order = fit, order

    def expression(self, identity, path):
        node = self.definition_nodes[identity]
        anchor = self.anchor(identity,path)
        if identity == 'phase':
            return self.node('text',dict(text='θ',role='source_label'),anchor,r'\theta','θ')
        # In this fixed tree the sum groups its body, the trigonometric functions
        # group their arguments, and the fraction groups its numerator.
        infix = {'gxtxt.math.arithmetic.add.v1': '+', 'gxtxt.math.arithmetic.subtract.v1': '−',
                 'gxtxt.math.arithmetic.multiply.v1': '·'}
        if node['operator_id'] in infix:
            left, right = node['children']
            return self.row([self.expression(left,path+[0]),self.glyph(infix[node['operator_id']],anchor),
                             self.expression(right,path+[1])],anchor)
        if node['operator_id'] == 'gxtxt.math.parameter.indexed.v1':
            symbol = node['attributes']['symbol_id']
            base = self.symbol(symbol,anchor)
            index = self.expression(node['children'][0],path+[0])
            return self.node('scripts',dict(base_id=base[0],subscript_id=index[0]),anchor,
                             base[1]+'_{'+index[1]+'}',base[2]+'_('+index[2]+')')
        return super().expression(identity,path)

    def summation(self, node, path):
        anchor = self.anchor(node['id'],path)
        bound = dict(kind='binder',binder_id='harmonics')
        body = self.expression('term',path+[0])
        lower = self.literal(integer(1),bound)
        upper = self.literal(integer(self.order),bound)
        return self.node('sum',dict(binder_id='harmonics',body_id=body[0],index_symbol_id='k',
                                   lower_id=lower[0],upper_id=upper[0]),anchor,
                         r'\sum_{k=1}^{'+str(self.order)+'}'+body[1],
                         'finite sum(k=1..'+str(self.order)+'; '+body[2]+')',[bound])

    def declarations(self):
        if self.order:
            path = [1,0,0,1,0,1]
            primary = self.anchor('phase',path)
            label = self.node('text',dict(text='θ',role='source_label'),primary,r'\theta','θ')
            value = super().expression('phase',path)
            self.qualifiers.append(self.node('aligned',dict(rows=[dict(left_id=label[0],relation='=',right_id=value[0])]),
                                             primary,label[1]+'='+value[1],label[2]+' = '+value[2]))
        for param in self.source['parameters']:
            identity = param['symbol_id']
            value = param['value']
            pairs = [(value['value'],value['component'])] if value['kind']=='scalar' else zip(
                value['storage']['values_row_major'],value['components_row_major'],strict=True)
            for number,(scalar,component) in enumerate(pairs):
                primary = dict(kind='parameter_component',symbol_id=identity,component_id=component['component_id'])
                unit = dict(kind='symbol_unit',symbol_id=identity,logical_flat_index=number)
                label = component['component_id']
                left = self.node('text',dict(text=label,role='source_label'),primary,text_tex(label),label)
                right = self.literal(scalar,primary,[unit])
                self.qualifiers.append(self.node('aligned',dict(rows=[dict(left_id=left[0],relation='=',right_id=right[0])]),
                                                 primary,left[1]+'='+right[1],left[2]+' = '+right[2],[unit]))

    def metadata(self):
        fit = self.fit
        for key in ('training','admitted_evaluation'):
            domain = self.source['domains'][key]
            self.qualify(domain['coverage']['qualified_statement'],dict(kind='domain',domain_id=domain['domain_id']))
        self.qualify(self.source['metadata']['description'],dict(kind='metadata',section='metadata',pointer='/description'))
        for name in ('origin','width','phase_step','period'):
            value = self.symbols[name]['declared_assignment']['value']
            primary = dict(kind='constant',symbol_id=name)
            unit = dict(kind='symbol_unit',symbol_id=name,logical_flat_index=0)
            left = self.symbol(name)
            right = self.literal(value,primary,[unit])
            self.qualifiers.append(self.node('aligned',dict(rows=[dict(left_id=left[0],relation='=',right_id=right[0])]),
                                             primary,left[1]+'='+right[1],left[2]+' = '+right[2],[unit]))

    def build(self):
        notation = super().build()
        fit, n = self.fit, self.order
        coefficients = fit['coefficients']
        formula = r'f(t)=c' if n==0 else (r'f(t)=c+\sum_{k=1}^{'+str(n)+r'}\!\left(a_k\cos(k\theta)+b_k\sin(k\theta)\right)')
        # The compact table uses round-trip binary64 decimals. Typed literal nodes keep all original bits.
        def val(number):
            value = repr(finite(number))
            if 'e' in value:
                mantissa, exponent = value.split('e')
                return mantissa + r'\times 10^{' + str(int(exponent)) + '}'
            return value
        unit = text_tex(fit['response_unit'])
        time = text_tex(fit['time_unit'])
        measured = ','.join(val(v) for v in fit['observation_bounds'])
        sampled = ','.join(val(v) for v in fit['display_bounds'])
        lines = [formula]
        if n:
            lines.append(r'\theta=w\,(t-o)/u')
        lines += [r'o='+val(fit['origin_time'])+r'\,'+time+r',\quad u=1\,'+time+r',\quad T='+val(fit['period'])+r'\,'+time,
                  r'w='+val(fit['fundamental_angular_frequency'])+r'\quad\text{radians per interval }u',
                  r't_{\rm obs}\in['+measured+r']\,'+time+r',\quad t_{\rm eval}\in['+sampled+r']\,'+time,
                  r'c='+val(coefficients[0])+r'\,'+unit+r',\quad N_{\rm fit}='+str(fit['fit_order'])+
                  r',\quad N_{\rm retained}='+str(n)]
        # The complete fitted table also preserves coefficients excluded by a selected truncation.
        rows = [r'k & a_k\ ('+unit+r') & b_k\ ('+unit+r')']
        for k in range(1,fit['fit_order']+1):
            rows.append(str(k)+' & '+val(coefficients[2*k-1])+' & '+val(coefficients[2*k]))
        lines.append(r'\begin{smallmatrix}'+r'\\'.join(rows)+r'\end{smallmatrix}')
        notation['latex'] = dict(inline=formula, display=r'\begin{gathered}'+r'\\'.join(lines)+r'\end{gathered}',
                                 packages=['amsmath','amssymb'])
        return notation


class FourierFunction:
    def __init__(self, codec, catalog, metadata, declaration, authority, framework):
        if type(declaration) is not ProviderManifest or type(authority) is not OriginalUnitAuthority:
            raise ValueError('The fitted Fourier Function requires the original C01 and Unit owners.')
        self.codec, self.catalog = codec, catalog
        self.authority, self.framework = authority, Path(framework)
        self.rows = {row['schema_id']:row for row in metadata['schemas']}
        self.operators = {row['operator_id']:row['schema_sha256'] for row in metadata['operators']}
        for key in (OBJECT, NOTATION, BINDING, SCHEMA, TARGET):
            catalog.resolve_document_reference(key,self.rows[key]['sha256'])
        self.implementation = sha256(Path(__file__).read_bytes()).hexdigest()
        self.numeric = reference('provider_model','NUMERIC_API_v1','curve-models.v1',
                                 sha256((self.framework/NUMERIC_SOURCE).read_bytes()).hexdigest())
        value = declaration.declaration()
        deps = [row['reference'] for row in value['pinned_dependencies']]
        if (value['provider_id']!=PROVIDER or value['family_id']!=FAMILY or value['provider_version']!=VERSION
                or value['implementation_sha256']!=self.implementation or value['notation']['serializer_id']!=SERIALIZER
                or value['notation']['serializer_source_sha256']!=self.implementation or self.numeric not in deps):
            raise ValueError('The installed declaration does not bind the original Fourier source and Numeric evaluator.')
        self.binding = dict(provider_id=PROVIDER,provider_version=VERSION,family_id=FAMILY,
                            manifest_sha256=declaration.receipt()['manifest_raw_sha256'],implementation_sha256=self.implementation,
                            required_apis=[dict(api_id=r['api_id'],minimum_version=r['minimum_api_version'],
                                               capabilities=r['capabilities']) for r in value['required_apis']],dependencies=deps)
        self.context = authority.export_source_context()
        codec._tcl.call('source',str(self.framework/'core/mathematics/source_projection_v1.tcl'))

    def projections(self, source):
        tcl = self.codec._tcl
        projected = tcl.call('::GX::MathematicalSource::project',encoded(source),OBJECT)
        return {str(k):str(tcl.call('dict','get',projected,k)) for k in tcl.splitlist(tcl.call('dict','keys',projected))}

    def _unit(self, name):
        ref = dict(unit_id=name,registry_context_sha256=self.context['fingerprint_sha256'],quantity_semantics='linear')
        self.authority.unit(ref)
        return ref

    def _retained(self, fit, publication, order, sources):
        coefficients = fit['coefficients']
        basis = [fit[name] for name in ('origin_time','period','fundamental_angular_frequency')]
        data = [('review',canonical(fit),'uint8','character_array'),('publication',canonical(publication),'uint8','character_array'),
                ('coefficients',struct.pack('<'+'d'*len(coefficients),*coefficients),'binary64','numeric_array'),
                ('basis',struct.pack('<3d',*basis),'binary64','numeric_array'),
                ('retained_order',struct.pack('<I',order),'uint32','numeric_array')]
        blocks, fields = [], []
        for name,raw,dtype,kind in data:
            count = len(raw) // {'uint8':1,'uint32':4,'binary64':8}[dtype]
            blocks.append(block(name,raw,dtype,[1,count]))
            fields.append(dict(name=name,value=dict(kind=kind,block_id=name)))
        state = dict(kind='scalar_struct',fields=fields)
        projected = dict(projection=PROJECTION,state=state,blocks=[{k:v for k,v in x.items() if k!='chunks'} for x in blocks])
        return dict(schema='gxtxt.complete_retained_state.proposal.v1',construction_status='exploratory_fit_unaccepted',
                    state_profile=dict(id=PROVIDER,version=VERSION,profile_sha256=self.binding['manifest_sha256']),
                    owner=dict(api_id='NUMERIC_API_v1',evaluate_operation_id='curve_model_evaluate',
                               restore=dict(kind='direct_state_original_evaluator'),implementation_source=deepcopy(self.numeric)),
                    dependencies=[dict(dependency_id='fourier.numeric',role='numeric_owner',source=deepcopy(self.numeric))],
                    state=state,blocks=blocks,total_decoded_byte_count=sum(len(item[1]) for item in data),
                    state_projection_sha256=self.codec.digest_value(projected))

    def _assemble(self, fit, publication, order, title, identity):
        verified_facts(fit,publication,order)
        if type(title) is not str or not 1 <= len(title) <= 256:
            raise ValueError('A Fourier Function requires a bounded title.')
        xu,yu = fit['time_unit'],fit['response_unit']
        self.authority.arithmetic('+',xu,'s')
        measured = fit['source']['identity']
        sources = [reference('canonical_dataset',measured['dataset_id'],measured['schema_identity'],measured['sha256']),
                   reference('canonical_dataset',publication['dataset_id'],publication['dataset_schema_identity'],publication['dataset_sha256']),
                   reference('provider_model',PROVIDER+'.study',publication['job_id'],publication['worker_sha256']),
                   deepcopy(self.numeric)]
        origin = dict(kind='derived',sources=sources,method_id='curve_model_fit',
                      statement='Fitted once to the identified original observations at the declared period.')
        def absent(reason,status='not_applicable'):
            return dict(status=status,reason=reason,origin=origin)
        def symbol(name,label,role,unit):
            return dict(id=name,label=label,role=role,origin=origin,type=dict(
                kind='scalar',number_kind='real',shape=[],unit=self._unit(unit),precision_intent='binary64'))
        def domain(name,kind,bounds,statement):
            lo,hi = bounds
            coverage = statement+' ['+str(lo)+', '+str(hi)+'] '+xu+'.'
            return dict(status='available',domain_id=name,coordinate_order=['t'],
                coordinates=[dict(symbol_id='t',unit=self._unit(xu),role='independent')],
                frame_id='original_time_coordinate',orientation='direct',representation=dict(kind='cartesian_regions',
                    regions=[dict(intervals=[dict(symbol_id='t',lower=dict(kind='finite',value=binary64(lo)),
                                                  upper=dict(kind='finite',value=binary64(hi)),lower_closed=True,upper_closed=True)],
                                  exclusions=[])]),coverage=dict(kind=kind,qualified_statement=coverage,sources=sources[:2]),origin=origin)
        exp = fit['fit_order']
        coefficients = fit['coefficients']
        symbols = [symbol('t','t','free_input',xu),symbol('response','f','output',yu),symbol('dc','c','parameter',yu)]
        constants = [('origin','o',xu,fit['origin_time']),('width','u',xu,1.0),
                     ('phase_step','w','1',fit['fundamental_angular_frequency']),('period','T',xu,fit['period'])]
        for name,label,unit,value in constants:
            item = symbol(name,label,'constant',unit)
            item['declared_assignment'] = dict(kind='scalar',value=binary64(value))
            symbols.append(item)

        def component(name,tag,idx):
            return dict(component_id=tag,indices=[] if idx is None else [integer(idx+1)],
                        unit_ref=dict(symbol_id=name,logical_flat_index=idx or 0),
                        fit_role='fitted',covariance_binding=dict(kind='not_established',reason='No fitted covariance was reported.'))
        params = [dict(symbol_id='dc',declaration_role='fitted',value=dict(kind='scalar',value=binary64(coefficients[0]),
                       component=component('dc','c',None)),constraint_node_ids=[],origin=origin)]
        for name,values in [('a',coefficients[1::2]),('b',coefficients[2::2])]:
            if order == 0:
                # A DC-only definition has no summation binder. Keep the original fitted
                # coefficients as individual components without inventing a lexical index.
                for k,value in enumerate(values,1):
                    key = name+'.'+str(k)
                    symbols.append(symbol(key,key,'parameter',yu))
                    params.append(dict(symbol_id=key,declaration_role='fitted',
                        value=dict(kind='scalar',value=binary64(value),component=component(key,key,None)),
                        constraint_node_ids=[],origin=origin))
                continue
            symbols.append(dict(id=name,label=name,role='parameter',origin=origin,type=dict(kind='vector',component_number_kind='real',
                                shape=[exp],units=dict(kind='uniform',unit=self._unit(yu)),precision_intent='binary64')))
            params.append(dict(symbol_id=name,declaration_role='fitted',value=dict(kind='indexed_dense',shape=[exp],
                axes=[dict(index_symbol_id='k',origin=integer(1),step=integer(1),length=exp)],logical_order='row_major',
                element_number_kind='real',storage=dict(kind='inline_exact_values',values_row_major=[binary64(v) for v in values]),
                components_row_major=[component(name,name+'.'+str(k+1),k) for k in range(exp)],missing_index_policy='unavailable'),
                constraint_node_ids=[],origin=origin))
        nodes = []
        def node(id, operator, *children, **attrs):
            op = 'gxtxt.math.'+operator+'.v1'
            nodes.append(dict(id=id,operator_id=op,operator_schema_sha256=self.operators[op],children=list(children),attributes=attrs))
        policies, binders = [], []
        if order:
            index = symbol('k','k','bound_index','1')
            index['type'].update(number_kind='integer',precision_intent='exact')
            index['scope_owner_binder_id'] = 'harmonics'
            symbols.append(index)
            node('root','arithmetic.add','dc','sum')
            node('dc','parameter.reference',symbol_id='dc')
            node('sum','sum.finite','term',binder_id='harmonics')
            node('term','arithmetic.add','cos.term','sin.term')
            node('cos.term','arithmetic.multiply','a','cos')
            node('sin.term','arithmetic.multiply','b','sin')
            node('a','parameter.indexed','k',symbol_id='a')
            node('b','parameter.indexed','k',symbol_id='b')
            node('cos','function.cos','angle')
            node('sin','function.sin','angle')
            node('angle','arithmetic.multiply','k','phase')
            node('k','symbol.reference',symbol_id='k')
            node('phase','arithmetic.multiply','phase_step','relative')
            node('relative','arithmetic.divide','shifted','width')
            node('shifted','arithmetic.subtract','t','origin')
            node('t','symbol.reference',symbol_id='t')
            for field in ('origin','width','phase_step'):
                node(field,'constant.reference',symbol_id=field)
            bounds = dict(lower=integer(1),upper=integer(order),step=integer(1),lower_inclusive=True,upper_inclusive=True)
            binders = [dict(binder_id='harmonics',rule=dict(operator_id='gxtxt.binding.scalar-real-index.v1',
                            operator_version=VERSION,schema_sha256=self.rows[BINDING]['sha256'],
                            provider_source=reference('provider_model',PROVIDER,VERSION,self.implementation)),
                        binding_mode='lexical',bound_symbol_ids=['k'],referenced_symbol_ids=[],
                        scope_map=[dict(root_node_id='term',visible_bound_symbol_ids=['k'])],
                        semantics=dict(kind='finite_integer_range',index_symbol_id='k',range=bounds,
                                       body_node_id='term',finite_policy_id='harmonic.order'),origin=origin)]
            policies = [dict(policy_id='harmonic.order',binder_id='harmonics',policy=dict(
                binder=dict(binder_id='harmonics',symbol_id='k',index_type='integer',body_root_node_id='term'),
                range=bounds,term_count=order,traversal=dict(direction='ascending',order_policy='index_order'),
                coefficient_bindings=[dict(symbol_id=name,index_origin=integer(1),length=exp,
                    association='dense_consecutive') for name in ('a','b')],empty_range_policy='reject',accumulation=dict(owner_operation_id='curve_model_evaluate',
                    owner_version='1',method='Original binary64 Fourier design matrix and retained coefficients.',
                    precision='binary64',nonfinite_policy='reject',overflow_policy='reject',cancellation_policy='abort_without_result'),
                work_budget=dict(max_terms=exp,max_coordinates=4096,max_primitive_evaluations=2000000,max_retained_bytes=4194304),
                origin=origin))]
        else:
            node('root','parameter.reference',symbol_id='dc')
        self.catalog.validate_nodes(encoded(dict(nodes=nodes)))
        retained = self._retained(fit,publication,order,sources)
        description = ('Source '+measured['dataset_id']+', '+fit['source']['x_variable_id']+' ('+xu+') and '+
                       fit['source']['y_variable_id']+' ('+yu+'). '+str(fit['rows'])+' observations. '+
                       fit['solver']+' fit of order '+str(exp)+', retained order '+str(order)+
                       '. Coefficients are fitted values. Continuous convergence and predictive accuracy are unestablished.')
        source = dict(schema='gxtxt.mathematical.function.proposal.v4',identity=identity,provider=deepcopy(self.binding),
            definition=dict(kind='retained_numeric_model',root_node_id='root',nodes=nodes,output_symbol_ids=['response'],
                            binders=binders,retained_model=retained),symbols=symbols,parameters=params,
            constants=[dict(symbol_id=row[0]) for row in constants],
            domains=dict(definition=domain('definition','mathematical_definition',fit['display_bounds'],'Stored reconstruction interval'),
                         admitted_evaluation=domain('evaluation','declared_admission',fit['display_bounds'],'Closed evaluation interval'),
                         training=domain('training','observed_axis_bounds',fit['observation_bounds'],'Bounds of the measured time coordinates'),
                         held_validation=absent('No independent validation observations are recorded.','not_declared'),
                         requested_query_or_sample=absent('No sample request is stored.')),
            scientific_status=dict(mathematical_class='retained_fitted_model',source_precision=dict(source_exactness='approximate',
                representations=['binary64','integer'],rounding_policy='original_binary_state',origin=origin),
                evaluation_snapshot=dict(state='not_requested',reason='Function source contains no sampled predictions.'),
                inference_status='not_established',origin=origin),
            evaluation_policy=dict(default_action='notation_only',operations=['evaluate'],precision_intent='binary64',
                budgets=dict(max_terms=exp,max_samples=4096,max_primitive_work=2000000,max_retained_bytes=4194304,
                             timeout_ms=30000,cancellation_required=True),assumptions=[],finite_policies=policies),
            convergence=dict(claims=[]),unit_context=deepcopy(self.context),
            inference=absent('The Study supplies finite fitted coefficients without covariance or predictive inference.','not_established'),
            scientific_assumptions=[],provenance={},metadata=dict(title=title,description=description,
                tags=['fourier','finite','fitted'],references=[dict(label=s['id'],identifier='sha256:'+s['content_sha256']) for s in sources],
                origin=origin),notation=None,presentation=dict(default_view='notation',intents=[]))
        source['provenance'] = dict(producer_id=PROVIDER,producer_version=VERSION,sources=sources,origin=origin,
            transformations=[dict(operation_id='retained_model_projection',operation_version=VERSION,implementation_sha256=self.implementation,
                inputs=sources,result_definition_sha256=self.projections(source)['source_definition_sha256'],qualification='retained_model_projection')])
        projection = self.projections(source)
        notation = _FourierTree(self,expression_view(source),fit,order).build()
        notation.update(serializer=dict(id=SERIALIZER,version=VERSION,implementation_sha256=self.implementation),
                source_definition_sha256=projection['source_definition_sha256'],source_view_sha256=projection['source_view_sha256'],
                source_projection_id=projection['source_projection_id'],qualification='Finite fitted harmonic reconstruction in original time and response units.')
        source['notation'] = notation
        return source

    def construct(self, characterization, publication, retained_order, title):
        self.authority.assert_current()
        source = self._assemble(characterization,publication,retained_order,title,
                                dict(instance_id=str(uuid.uuid4()),scientific_revision=1))
        self.validate(source)
        return source

    def validate(self, source):
        self.authority.assert_current()
        self.authority.check_source_context(source['unit_context'])
        raw = encoded(source)
        if getattr(self,'_checked_source',None) == raw:
            return deepcopy(self._checked_receipt)
        self.catalog.validate_document(raw,OBJECT,self.rows[OBJECT]['sha256'])
        self.catalog.validate_document(encoded(source['notation']),NOTATION,self.rows[NOTATION]['sha256'])
        state = RetainedState(self.codec,self.catalog,encoded(source['definition']['retained_model']),
                              self.rows[SCHEMA]['sha256'],self.rows[TARGET]['sha256'])
        fit,pub,order = stored_characterization(source)
        expected = self._assemble(fit,pub,order,source['metadata']['title'],source['identity'])
        if self.codec.digest_value(expected) != self.codec.digest_value(source):
            raise ValueError('The source no longer represents the original finite model, units, support or notation.')
        self.authority.assert_current()
        receipt = dict(**self.projections(source),retained_state_projection_sha256=state.projection_sha256,
                       coordinate_order=['t'], coordinate_units=[fit['time_unit']],response_unit=fit['response_unit'],
                       fit_order=fit['fit_order'],retained_order=order,source_dataset_id=fit['source']['dataset_id'],
                       complete_source_Unit_binding_domain_notation_checked=True,mathematical_dataset_admission=False)
        self._checked_source,self._checked_receipt = raw,deepcopy(receipt)
        return receipt

    def facts(self, source):
        self.validate(source)
        return stored_characterization(source)

    def validate_custody(self, source, characterization, publication):
        fit,pub,_ = self.facts(source)
        if canonical(fit) != canonical(characterization) or pub != publication:
            raise ValueError('The held Fourier model differs from the verified original publication.')
        return self.validate(source)

    def recipe(self, source):
        _,pub,order = self.facts(source)
        return dict(job_id=pub['job_id'],output_dataset_id=pub['dataset_id'],retained_order=order,title=source['metadata']['title'])

    def model(self, source):
        fit,_,order = self.facts(source)
        coeff = fit['coefficients'][:2*order+1]+[0.0]*(2*(fit['fit_order']-order))
        return dict(model='fourier',parametric=False,order=fit['fit_order'],origin=fit['origin_time'],period=fit['period'],
                    fundamental_angular_frequency=fit['fundamental_angular_frequency'],coefficients=coeff)
