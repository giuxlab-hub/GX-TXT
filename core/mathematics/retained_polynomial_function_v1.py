"""Construct and check complete retained-polynomial function source.

The trusted caller holds installed discovery, backend and original input
permissions. This data/Unit owner grants neither execution nor publication.
Publication must re-enter the original complete-object transaction owner.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import uuid

from installed_retained_profile_v1 import check_installed_retained_model
from ordered_scalar_v1 import OrderedRealContext
from provider_manifest_v1 import ProviderManifest
from retained_state_transport_v1 import RetainedState
from scaled_polynomial_semantics_v1 import check_scaled_polynomial
from unit_type_semantics_v1 import OriginalUnitAuthority

OBJECT = 'urn:gxtxt:p012:proposal:c02-object:v4'
NOTATION = 'urn:gxtxt:p012:proposal:c03-notation:v4'
STATE = 'urn:gxtxt:p012:proposal:complete-retained-state:v1'
TARGET = 'urn:gxtxt:p012:proposal:retained-target:v1'
OPERATOR = 'gxtxt.math.retained.reference.v2'
ROOT_SCHEMA = 'urn:gxtxt:p012:proposal:operator:retained-reference:v2'
VERSION = '1.0.0'
PRODUCER = 'mathematical_model_provider'
METHOD = 'gxtxt.retained-polynomial.construct.v1'
DESCRIPTION = ('Declared retained polynomial in its original scaled basis. '
               'Fixed current binary64 Parameters; exact affine coefficient consistency. '
               'No accepted fit, observations, covariance or global accuracy claim.')


class FunctionSourceError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def fail(code, message):
    raise FunctionSourceError(code, message)


def encoded(value):
    return json.dumps(value, ensure_ascii=False, separators=(',', ':'), allow_nan=False).encode('utf-8')


def origin():
    return {'kind':'declared','sources':[],
            'statement':'Declared retained mathematical model; no fitting or inference performed.'}


class PolynomialFunction:
    """One original installed profile and complete current Unit capture.

    Source/profile files and authority lifetime remain the caller's fences.
    No payload can choose this implementation or reconstruct Unit authority.
    """
    def __init__(self, codec, catalog, schema_rows, declaration, profile_bytes,
                 authority, framework):
        if type(declaration) is not ProviderManifest or type(authority) is not OriginalUnitAuthority:
            fail('OriginalOwners', 'Function construction requires original declaration and Unit owners')
        self.codec, self.catalog, self.declaration = codec, catalog, declaration
        self.rows = {r['schema_id']:r for r in schema_rows}
        for identity in (OBJECT,NOTATION,STATE,TARGET):
            catalog.resolve_document_reference(identity,self.rows[identity]['sha256'])
        self.profile_bytes = profile_bytes
        self.profile = codec.decode(profile_bytes)
        self.authority = authority
        self.framework = Path(framework)
        self.unit_context = authority.export_source_context()
        self.unit = {'unit_id':'1','registry_context_sha256':self.unit_context['fingerprint_sha256'],
                     'quantity_semantics':'linear'}
        if authority.unit(self.unit) != '1':
            fail('Unit', 'This retained polynomial requires the actual dimensionless Unit')
        self.binding = self._provider_binding()
        self.projector = self.framework/'core/mathematics/source_projection_v1.tcl'
        codec._tcl.call('source',str(self.projector))
        self.source_sha256 = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()

    def _provider_binding(self):
        value = self.declaration.declaration()
        return {'provider_id':value['provider_id'],'provider_version':value['provider_version'],
                'family_id':value['family_id'],
                'manifest_sha256':self.declaration.receipt()['manifest_raw_sha256'],
                'implementation_sha256':value['implementation_sha256'],
                'required_apis':[{'api_id':r['api_id'],'minimum_version':r['minimum_api_version'],
                                  'capabilities':deepcopy(r['capabilities'])} for r in value['required_apis']],
                'dependencies':[deepcopy(r['reference']) for r in value['pinned_dependencies']]}

    def checked_state(self, value):
        prepared = self.declaration.prepare_arguments('evaluate',encoded({'state':value}))
        state, receipt = check_installed_retained_model(self.codec,self.catalog,
            list(self.rows.values()),self.declaration,prepared,self.profile_bytes)
        return state, check_scaled_polynomial(state), receipt

    @staticmethod
    def target(state, field, index=None):
        path=[{'kind':'field','name':field}]
        target={'kind':'retained_state','state_projection_sha256':state.projection_sha256,
                'value_path':path,'selection':{'kind':'whole_value'}}
        leaf=state.select(target)
        if index is not None:
            target['selection']={'kind':'numeric_element','block_id':leaf['block_id'],
                                 'logical_flat_index':index}
            state.select(target).finite_scalar()
        return target

    @classmethod
    def parameter_reference(cls, state, field, index):
        target=cls.target(state,field,index)
        return {'kind':'numeric_element','source':{
            'state_projection_sha256':target['state_projection_sha256'],
            'value_path':target['value_path'],'block_id':target['selection']['block_id']},
            'logical_flat_index':index}

    def _symbols_parameters(self, state, degree):
        scalar={'kind':'scalar','number_kind':'real','shape':[],
                'unit':self.unit,'precision_intent':'binary64'}
        symbols=[{'id':identity,'label':label,'role':role,'type':deepcopy(scalar),'origin':origin()}
                 for identity,label,role in [('x','x','free_input'),('y','y','output')]]
        parameters=[]
        parts=[('q.'+str(i),'q_'+str(i),'scaled_coefficients',i) for i in range(degree+1)]
        parts += [('center','center','x_center',0),('scale','scale','x_scale',0)]
        for identity,label,field,index in parts:
            symbols.append({'id':identity,'label':label,'role':'parameter',
                            'type':deepcopy(scalar),'origin':origin()})
            parameters.append({'symbol_id':identity,'declaration_role':'fixed',
                'value':{'kind':'scalar_retained','reference':self.parameter_reference(state,field,index),
                    'component':{'component_id':identity,'indices':[],
                        'unit_ref':{'symbol_id':identity,'logical_flat_index':0},'fit_role':'fixed',
                        'covariance_binding':{'kind':'not_applicable','reason':'Declared model; no fit or observations.'}}},
                'constraint_node_ids':[],'origin':origin()})
        return symbols,parameters

    @staticmethod
    def _absent(reason):
        return {'status':'not_applicable','reason':reason,'origin':origin()}

    @staticmethod
    def _policy():
        return {'default_action':'notation_only','operations':['evaluate'],
            'precision_intent':'binary64','budgets':{'max_terms':64,'max_samples':4096,
                'max_primitive_work':1000000,'max_retained_bytes':8388608,'timeout_ms':30000,
                'cancellation_required':True},'assumptions':[],'finite_policies':[]}

    def _domain(self, identity, lower, upper, coverage):
        order=OrderedRealContext(maximum_values=2)
        if not order.value(lower)<order.value(upper):
            fail('DomainOrder','A declared finite closed interval requires lower < upper')
        return {'status':'available','domain_id':identity,
            'coordinates':[{'symbol_id':'x','unit':deepcopy(self.unit),'role':'independent'}],
            'coordinate_order':['x'],'frame_id':'dimensionless_x','orientation':'y_of_x',
            'representation':{'kind':'cartesian_regions','regions':[{'intervals':[{
                'symbol_id':'x','lower':{'kind':'finite','value':deepcopy(lower)},
                'upper':{'kind':'finite','value':deepcopy(upper)},'lower_closed':True,'upper_closed':True}],
                'exclusions':[]}]},
            'coverage':{'kind':coverage,'qualified_statement':'Declared support only; not observed training or guaranteed finite/accurate output.',
                        'sources':[]},'origin':origin()}

    def projections(self, source):
        raw=self.codec._tcl.call('::GX::MathematicalSource::project',encoded(source),OBJECT)
        return {str(k):str(self.codec._tcl.call('dict','get',raw,k))
                for k in self.codec._tcl.splitlist(self.codec._tcl.call('dict','keys',raw))}

    def _provenance(self, source, state_value, definition_sha):
        instance=source['identity']
        references=[{'kind':'provider_model','id':self.binding['provider_id'],
            'revision':self.binding['provider_version'],'content_sha256':self.binding['manifest_sha256']},
            {'kind':'provider_model','id':instance['instance_id']+':retained-state',
             'revision':str(instance['scientific_revision']),
             'content_sha256':hashlib.sha256(self.codec.canonical(encoded(state_value)).encode('utf-8')).hexdigest()}]
        return {'producer_id':PRODUCER,'producer_version':VERSION,'sources':references,
            'transformations':[{'operation_id':'retained_model_projection','operation_version':VERSION,
                'implementation_sha256':self.source_sha256,'inputs':deepcopy(references),
                'result_definition_sha256':definition_sha,'qualification':'retained_model_projection'}],
            'origin':origin()}

    def construct(self, state_value, lower, upper, *, title='Declared scaled polynomial'):
        self.authority.assert_current()
        if type(title) is not str or not 1<=len(title)<=256:
            fail('Title','A bounded nonempty function title is required')
        state,proof,_=self.checked_state(state_value)
        symbols,parameters=self._symbols_parameters(state,proof.degree)
        root={'id':'poly.retained','operator_id':OPERATOR,
              'operator_schema_sha256':self.rows[ROOT_SCHEMA]['sha256'],
              'children':[],'attributes':{'state_projection_sha256':state.projection_sha256}}
        absent=self._absent
        source={'schema':'gxtxt.mathematical.function.proposal.v4',
            'identity':{'instance_id':str(uuid.uuid4()),'scientific_revision':1},'provider':deepcopy(self.binding),
            'definition':{'kind':'retained_numeric_model','root_node_id':root['id'],'nodes':[root],
                'output_symbol_ids':['y'],'binders':[],'retained_model':deepcopy(state_value)},
            'symbols':symbols,'constants':[],'parameters':parameters,
            'domains':{'definition':self._domain('support.definition',lower,upper,'mathematical_definition'),
                'admitted_evaluation':self._domain('support.admitted',lower,upper,'declared_admission'),
                'requested_query_or_sample':self._domain('support.requested',lower,upper,'requested_queries'),
                'training':absent('Declared model; no training observations.'),
                'held_validation':absent('No independent held observations.')},
            'scientific_status':{'mathematical_class':'retained_numerical_model',
                'source_precision':{'source_exactness':'approximate','representations':['binary64'],
                    'rounding_policy':'original_binary_state','origin':origin()},
                'evaluation_snapshot':{'state':'not_requested','reason':'No retained evaluation result.'},
                'inference_status':'not_applicable','origin':origin()},
            'evaluation_policy':self._policy(),
            'convergence':{'claims':[]},'unit_context':deepcopy(self.unit_context),
            'inference':absent('Declared/unfitted state; no observations, accepted fit or covariance.'),
            'scientific_assumptions':[],'provenance':{},
            'metadata':{'title':title,'description':DESCRIPTION,'tags':['polynomial','retained','declared'],
                        'references':[],'origin':origin()},
            # Internal assembly only: the original pure projection excludes
            # notation. This draft is never admitted or published as a C02.
            'notation':None,'presentation':{'default_view':'notation','intents':[]}}
        definition_sha=self.projections(source)['source_definition_sha256']
        source['provenance']=self._provenance(source,state_value,definition_sha)
        from retained_polynomial_notation_v1 import serialize
        source['notation']=serialize(self,source,state,proof)
        self.validate(source)
        self.authority.assert_current()
        return source

    def _interval(self, domain, identity, coverage):
        try:
            intervals=domain['representation']['regions'][0]['intervals']
            row=intervals[0];lower=row['lower']['value'];upper=row['upper']['value']
        except (KeyError,IndexError,TypeError):
            fail('DomainProfile','Only the closed one-dimensional retained support profile is admitted')
        if domain!=self._domain(identity,lower,upper,coverage):
            fail('DomainProfile','Domain frame, roles, units, coverage or finite closed support differs from the profile')
        order=OrderedRealContext(maximum_values=2)
        return order.value(lower),order.value(upper)

    def validate(self, source):
        self.authority.check_source_context(source['unit_context'])
        self.catalog.validate_document(encoded(source),OBJECT,self.rows[OBJECT]['sha256'])
        definition=source['definition'];state,proof,_=self.checked_state(definition['retained_model'])
        expected_root={'id':'poly.retained','operator_id':OPERATOR,
            'operator_schema_sha256':self.rows[ROOT_SCHEMA]['sha256'],'children':[],
            'attributes':{'state_projection_sha256':state.projection_sha256}}
        if (source['provider']!=self.binding or definition!={
                'kind':'retained_numeric_model','root_node_id':'poly.retained','nodes':[expected_root],
                'output_symbol_ids':['y'],'binders':[],'retained_model':definition['retained_model']}):
            fail('DefinitionProfile','The function must retain its actual installed profile and complete retained root')
        self.catalog.validate_nodes(encoded({'nodes':definition['nodes']}))
        symbols,parameters=self._symbols_parameters(state,proof.degree)
        if source['symbols']!=symbols or source['parameters']!=parameters or source['constants']:
            fail('CurrentParameters','Symbols and fixed Parameters must select actual current scaled coefficients and normalization')
        domains=source['domains']
        if (set(domains)!={'definition','admitted_evaluation','requested_query_or_sample','training','held_validation'} or
                domains['training']!=self._absent('Declared model; no training observations.') or
                domains['held_validation']!=self._absent('No independent held observations.')):
            fail('DomainEvidence','Declared support cannot supply invented training or held-observation coverage')
        definition_interval=self._interval(domains['definition'],'support.definition','mathematical_definition')
        admitted=self._interval(domains['admitted_evaluation'],'support.admitted','declared_admission')
        requested=self._interval(domains['requested_query_or_sample'],'support.requested','requested_queries')
        if not definition_interval[0]<=admitted[0]<admitted[1]<=definition_interval[1] or not admitted[0]<=requested[0]<requested[1]<=admitted[1]:
            fail('DomainInclusion','Requested support must be included in admitted and definition support')
        expected_status={'mathematical_class':'retained_numerical_model',
            'source_precision':{'source_exactness':'approximate','representations':['binary64'],
                'rounding_policy':'original_binary_state','origin':origin()},
            'evaluation_snapshot':{'state':'not_requested','reason':'No retained evaluation result.'},
            'inference_status':'not_applicable','origin':origin()}
        if (source['scientific_status']!=expected_status or source['inference']!={
                'status':'not_applicable','reason':'Declared/unfitted state; no observations, accepted fit or covariance.','origin':origin()} or
                source['convergence']!={'claims':[]} or source['scientific_assumptions']):
            fail('ScientificStatus','Declared model construction cannot claim evaluation, fitting, inference or convergence evidence')
        if source['evaluation_policy']!=self._policy() or source['presentation']!={'default_view':'notation','intents':[]}:
            fail('Policy','This function profile retains explicit original budgets and notation-only default intent')
        identities=self.projections(source)
        if source['provenance']!=self._provenance(source,definition['retained_model'],identities['source_definition_sha256']):
            fail('Provenance','The source must record its actual retained projection and current constructor identity')
        from retained_polynomial_notation_v1 import serialize
        expected=serialize(self,source,state,proof)
        if source['notation']!=expected:
            fail('NotationCorrespondence','Notation must be freshly derived from the complete current source and retained targets')
        self.authority.assert_current()
        return {'schema':'gxtxt.retained-polynomial.function-data.v1',
            'source_definition_sha256':identities['source_definition_sha256'],
            'source_view_sha256':identities['source_view_sha256'],'current_parameter_count':len(parameters),
            'state_projection_sha256':state.projection_sha256,
            'source_unit_binding_domain_notation_checked':True,
            'execution_or_publication_authority':False}

    def resolve_contained_state(self, source, reference):
        """Resolve only this checked object's embedded model-state identity.

        The UUID:retained-state provider_model reference is contained by the
        C02 owner, not an installed provider lookup, external Resource or access
        capability. Its revision and canonical digest must both agree. External
        provider references keep their original installed declaration owner.
        """
        self.validate(source)
        expected=source['provenance']['sources'][1]
        if reference!=expected:
            fail('ContainedSource','The reference does not select this exact contained retained state')
        return deepcopy(source['definition']['retained_model'])

    def check_queries(self, source, values):
        self.validate(source)
        lo,hi=self._interval(source['domains']['admitted_evaluation'],'support.admitted','declared_admission')
        order=OrderedRealContext()
        for value in values:
            point=order.value(value)
            if not lo<=point<=hi:
                fail('QueryDomain','A function query lies outside its current declared admitted support')
