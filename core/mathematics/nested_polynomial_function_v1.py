"""Fixed C02 owner for the original Fitter polynomial applied to a Mathematics Function."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
from pathlib import Path
from uuid import UUID

from ast_function_v1 import BINDING, FIELDS, NOTATION, VERSION
from ast_function_semantics_v1 import OBJECT, RECIPE, encoded, fail
from nested_reference_notation_v1 import SERIALIZER, serialize
from nested_source_plan_v1 import FITTER, MATHEMATICS, OPERATOR, plan
from pointwise_source_addition_v1 import REFERENCE
from pointwise_sum_function_v1 import ReferencedSumOwner

PROVIDER = 'function.quantity_nested_polynomial_v1'
RULE = 'gxtxt.rule.quantity-nested-polynomial.v1'
POLICY = 'gxtxt.unit-policy.quantity-nested-polynomial.v1'
OPERATION = 'gxtxt.quantity.compose-fitted-polynomial.v1'
OPERAND_PROVIDERS = frozenset((FITTER, MATHEMATICS))


def operand_references(source):
    if source['provider']['provider_id'] != PROVIDER:
        return None
    return [node['attributes']['source'] for node in source['definition']['nodes']
            if node['operator_id'] == REFERENCE]


class NestedPolynomialOwner(ReferencedSumOwner):
    """Reuse the original C02 constructor and final schema/projection validation."""
    def __init__(self, codec, catalog, schema_rows, declaration, authority, framework):
        self.codec, self.catalog, self.declaration = codec, catalog, declaration
        self.authority, self.framework = authority, Path(framework)
        self.rows = {row['schema_id']:row for row in schema_rows}
        for identity in (RECIPE, BINDING, NOTATION):
            catalog.resolve_document_reference(identity, self.rows[identity]['sha256'])
        self.unit_context = authority.export_source_context()
        value = declaration.declaration()
        self.source_sha256 = sha256(Path(__file__).read_bytes()).hexdigest()
        self.operation, = [row for row in value['operations'] if row['operation_id']=='construct_function']
        self.historical_read_only = False
        self.sampling_declared = any(row['operation_id']=='evaluate' for row in value['operations'])
        if (value['provider_id'] != PROVIDER or value['implementation_sha256'] != self.source_sha256
                or self.operation['authority']['implementation_sha256'] != self.source_sha256
                or self.operation['semantic_validator_ids'] != [RULE]
                or self.operation['unit_domain_binding_policy_id'] != POLICY):
            fail('RuleSource', 'Construction requires the installed nested polynomial owner.')
        self.binding = dict(provider_id=PROVIDER, provider_version=value['provider_version'], family_id=value['family_id'],
            manifest_sha256=declaration.receipt()['manifest_raw_sha256'], implementation_sha256=self.source_sha256,
            required_apis=[dict(api_id=row['api_id'],minimum_version=row['minimum_api_version'],
                                capabilities=deepcopy(row['capabilities'])) for row in value['required_apis']],
            dependencies=[deepcopy(row['reference']) for row in value['pinned_dependencies']])
        self.provider_reference = dict(kind='provider_model',id=PROVIDER,revision=value['provider_version'],
                                       content_sha256=self.binding['manifest_sha256'])
        serializer = self.framework/'core/mathematics/nested_reference_notation_v1.py'
        contract = dict(serializer_id=SERIALIZER, serializer_version=VERSION,
                        serializer_source_sha256=sha256(serializer.read_bytes()).hexdigest(), definition_schema_ref=OBJECT,
                        notation_schema_ref=NOTATION, contexts=['inline','display'], safe_package_ids=['amsmath','amssymb'],
                        source_node_mapping_required=True, faithfulness_validator_id='gxtxt.nested-source.source-correspondence.v1',
                        max_fragment_bytes=262144)
        if value['notation'] != contract:
            fail('NotationContract', 'The declaration must bind the original nested serializer.')
        for path in ('core/mathematics/source_projection_v1.tcl','core/tcl/dataset_authority_v1.tcl'):
            codec._tcl.call('source',str(self.framework/path))

    @staticmethod
    def _status(recipe):
        return dict(mathematical_class='exact_definition', source_precision=deepcopy(recipe['source_precision']),
                    evaluation_snapshot=dict(state='not_requested',reason='Construction requests no sampling.'),
                    inference_status='not_applicable',origin=deepcopy(recipe['metadata']['origin']))

    @staticmethod
    def _inference(origin):
        return dict(status='not_applicable',reason='Fit and covariance remain with the original fitted Function.',
                    origin=deepcopy(origin))

    def _provenance(self, source, definition_sha):
        refs = operand_references(source)
        return dict(producer_id='mathematical_model_provider',producer_version=VERSION,
                    sources=[*deepcopy(refs),deepcopy(self.provider_reference)],
                    origin=deepcopy(source['metadata']['origin']),
                    transformations=[dict(operation_id=OPERATION,operation_version=VERSION,
                                          implementation_sha256=self.source_sha256,inputs=deepcopy(refs),
                                          result_definition_sha256=definition_sha,qualification='exact_identity')])

    def _notation(self, source):
        order=('definition','admitted_evaluation','training','held_validation','requested_query_or_sample')
        return serialize(self,dict(source,domains={slot:source['domains'][slot] for slot in order}))

    def _check_shape(self, source):
        definition=source['definition']
        self.catalog.validate_nodes(encoded(dict(nodes=definition['nodes'])))
        expected=[('outer',REFERENCE,[]),('inner',REFERENCE,[]),('composition',OPERATOR,['outer','inner'])]
        if (definition['kind']!='expression_ast' or definition['binders']
                or definition['root_node_id']!='composition' or definition['output_symbol_ids']!=['response']
                or [(row['id'],row['operator_id'],row['children']) for row in definition['nodes']]!=expected
                or source['constants'] or source['parameters'] or source['scientific_assumptions']
                or source['convergence']['claims']):
            fail('ResultDefinition','The result must retain exactly the two ordered source references.')
        refs=operand_references(source)
        origin=source['metadata']['origin']
        if (len({ref['id'] for ref in refs})!=2 or origin!=_origin(refs)):
            fail('OperandSource','The result must retain two distinct ordered Dataset citations.')
        for ref in refs:
            if (ref['kind']!='canonical_dataset'
                    or not self.codec._tcl.getboolean(self.codec._tcl.call('::GX::_datasetRevisionPortableIdentifies',
                                                                         ref['revision'],ref['id'],ref['content_sha256']))):
                fail('OperandSource','A source citation does not identify its exact Dataset revision.')
        citations=source['metadata']['references']
        if len(citations)!=2:
            fail('OperandIdentity','Both original Function instances must be cited.')
        for ref,citation in zip(refs,citations,strict=True):
            try:
                instance, revision=citation['identifier'].removeprefix('urn:uuid:').split('#revision=')
                if citation['label']!=ref['id'] or str(UUID(instance))!=instance or int(revision)<1:
                    raise ValueError
            except ValueError:
                fail('OperandIdentity','The source instance or scientific revision is invalid.')
        symbols=source['symbols']
        if [(row['id'],row['role']) for row in symbols]!=[('u','free_input'),('response','output')]:
            fail('OperandSignature','The result must retain one original coordinate and one scalar response.')
        for row in symbols:
            self.authority.unit(row['type']['unit'])
            if row['type']['kind']!='scalar' or row['type']['number_kind']!='real' or row['origin']!=origin:
                fail('OperandSignature','The stored result has a different scalar signature.')
        coordinate=symbols[0]['type']['unit']
        for slot in ('definition','admitted_evaluation'):
            domain=source['domains'][slot]
            if (domain['status']!='available' or domain['origin']!=origin or domain['coverage']['sources']!=refs
                    or domain['coordinate_order']!=['u'] or domain['coordinates']!=[
                        dict(role='independent',symbol_id='u',unit=coordinate)]
                    or domain['representation']['kind']!='cartesian_regions'
                    or len(domain['representation']['regions'])!=1):
                fail('CompositionDomain','The stored domain differs from the reviewed inner support.')
        if any(source['domains'][slot]['status']=='available' for slot in ('training','held_validation','requested_query_or_sample')):
            fail('CompositionDomain','The result cannot inherit training or a requested sample range.')
        policy=source['evaluation_policy']
        if (policy['default_action']!='notation_only' or policy['precision_intent']!='binary64'
                or policy['operations'] not in ([],['evaluate'])
                or (policy['operations'] and not self.sampling_declared)
                or policy['assumptions'] or policy['finite_policies']
                or source['scientific_status']['source_precision']['origin']!=origin
                or source['scientific_status']!=self._status(self.recipe(source))
                or source['inference']!=self._inference(origin)):
            fail('EvaluationPolicy','Sampling, precision and inference require their reviewed original authority.')


def _origin(refs):
    return dict(kind='derived',method_id=OPERATION,sources=deepcopy(refs),
                statement='The cited outer fitted Function is applied to the cited inner Mathematics Function.')


class LiveNestedComposition:
    """Regenerate the complete result while the caller holds both original operands."""
    def __init__(self, owner, operands):
        self.owner, self.operands=owner,operands
        self.operators={identity:owner.catalog._operators[identity].schema_sha256 for identity in (REFERENCE,OPERATOR)}

    def recipe(self, title):
        if type(title) is not str or not 1 <= len(title) <= 256:
            fail('AlgebraInput','Enter a result title of at most 256 characters.')
        owner=self.owner
        operands=self.operands
        shape=plan(owner.codec, operands[1][0].authority, [(row[3],row[4]) for row in operands],
                   self.operators[REFERENCE],self.operators[OPERATOR])
        refs=shape['ordered_original_sources']
        origin=_origin(refs)
        def unit(raw,source):
            identity=raw['unit_id']
            def entry(context):
                rows=[row for row in context['definitions'] if row['unit_id']==identity]
                if len(rows)!=1:
                    fail('OperandUnit','A result Unit must be original and intrinsic.')
                return rows[0]
            original,active=entry(source['unit_context']),entry(owner.unit_context)
            if original!=active or active['original_definition']['conversion_kind']!='intrinsic':
                fail('OperandUnit','The scientific input or output Unit differs in the current registry.')
            value=dict(raw,registry_context_sha256=owner.unit_context['fingerprint_sha256'])
            owner.authority.unit(value)
            return value
        coordinate=unit(shape['coordinate_unit'],operands[1][1])
        response=unit(shape['response_unit'],operands[0][1])
        symbols=[dict(id=identity,label=label,role=role,origin=deepcopy(origin),
                      type=dict(kind='scalar',number_kind='real',shape=[],unit=value,precision_intent='binary64'))
                 for identity,label,role,value in (('u','u','free_input',coordinate),('response','h','output',response))]
        domains={}
        for slot,coverage in (('definition','mathematical_definition'),('admitted_evaluation','declared_admission')):
            original=shape['domains'][slot]
            representation=deepcopy(original['representation'])
            representation['regions'][0]['intervals'][0]['symbol_id']='u'
            domains[slot]=dict(status='available',domain_id='domain.'+slot,frame_id='inner_scalar_coordinate',
                               coordinates=[dict(role='independent',symbol_id='u',unit=coordinate)],
                               coordinate_order=['u'],orientation=original['orientation'],representation=representation,
                               coverage=dict(kind=coverage,sources=deepcopy(refs),
                                             qualified_statement='Original inner support with proved containment in the outer Function.'),
                               origin=deepcopy(origin))
        for slot,status in (('training','not_applicable'),('held_validation','not_applicable'),
                            ('requested_query_or_sample','not_requested')):
            domains[slot]=dict(status=status,reason='No new fit, holdout or sampled request is created.',origin=deepcopy(origin))
        policies=[row[1]['evaluation_policy'] for row in operands]
        sampling=owner.sampling_declared and all(row[4].get('sample_evaluation_available') is True for row in operands)
        budgets={key:min(policy['budgets'][key] for policy in policies) for key in
                 ('max_terms','max_samples','max_primitive_work','max_retained_bytes','timeout_ms')}
        budgets['cancellation_required']=True
        if sampling:
            budgets['timeout_ms']=60000+sum(min(30000,policy['budgets']['timeout_ms']) for policy in policies)
        citations=[dict(label=ref['id'],identifier='urn:uuid:'+row[1]['identity']['instance_id']+
                        '#revision='+str(row[1]['identity']['scientific_revision'])) for ref,row in zip(refs,operands,strict=True)]
        return dict(schema='gxtxt.mathematical.ast-recipe.v1',definition=shape['definition'],symbols=symbols,
                    constants=[],parameters=[],domains=domains,scientific_assumptions=[],convergence=dict(claims=[]),
                    source_precision=dict(source_exactness='mixed',representations=['binary64'],
                                          rounding_policy='not_applicable',origin=deepcopy(origin)),
                    evaluation_policy=dict(default_action='notation_only',operations=['evaluate'] if sampling else [],
                                           precision_intent='binary64',budgets=budgets,assumptions=[],finite_policies=[]),
                    metadata=dict(title=title,description='Ordered nested composition of original Functions.',
                                  tags=['algebra','composition'],references=citations,origin=deepcopy(origin)))

    def result(self,title):
        return self.owner.construct_from_operands(self.recipe(title))

    def validate(self,source):
        if self.owner.recipe(source)!=self.recipe(source['metadata']['title']):
            fail('OperandSource','The stored result differs from its ordered held definitions and admitted domains.')
        return self.owner.validate(source)

    def projections(self,source):
        return self.owner.projections(source)


def committed_referenced_composition(owner, _source):
    return owner
