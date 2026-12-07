"""Native closed C02/C03 source for a sum of two admitted Function Datasets."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
from pathlib import Path
import re
import uuid

from ast_function_v1 import AstFunction, BINDING, FIELDS, NOTATION, VERSION
from ast_function_semantics_v1 import OBJECT, RECIPE, encoded, fail
from pointwise_reference_notation_v1 import serialize
from pointwise_source_addition_v1 import ADD, REFERENCE
from pointwise_source_recipe_v1 import OPERATION, referenced_sum_recipe

PROVIDER = 'function.quantity_pointwise_sum_v1'
RULE = 'gxtxt.rule.quantity-pointwise-sum.v1'
UNIT_POLICY = 'gxtxt.unit-policy.quantity-pointwise-exact-intersection.v1'
SERIALIZER = 'gxtxt.pointwise-reference.notation.v1'
OPERAND_PROVIDERS = frozenset({'function.accepted_polynomial_v1', 'function.quantity_real_ast_v1'})


def digest_file(path):
    return sha256(path.read_bytes()).hexdigest()


def operand_references(source):
    if source['provider']['provider_id'] != PROVIDER:
        return None
    return [node['attributes']['source'] for node in source['definition']['nodes']
            if node['operator_id'] == REFERENCE]


class ReferencedSumOwner(AstFunction):
    """Use the original C02/projection codec and a fixed reference proof."""
    def __init__(self, codec, catalog, schema_rows, declaration, authority, framework, *, archived_constructor=None):
        self.codec, self.catalog, self.declaration = codec, catalog, declaration
        self.authority, self.framework = authority, Path(framework)
        self.rows = {row['schema_id']: row for row in schema_rows}
        for identity in (RECIPE, BINDING, NOTATION):
            catalog.resolve_document_reference(identity, self.rows[identity]['sha256'])
        self.unit_context = authority.export_source_context()
        value = declaration.declaration()
        self.binding = dict(provider_id=value['provider_id'], provider_version=value['provider_version'],
            family_id=value['family_id'], manifest_sha256=declaration.receipt()['manifest_raw_sha256'],
            implementation_sha256=value['implementation_sha256'],
            required_apis=[dict(api_id=row['api_id'], minimum_version=row['minimum_api_version'],
                                capabilities=deepcopy(row['capabilities'])) for row in value['required_apis']],
            dependencies=[deepcopy(row['reference']) for row in value['pinned_dependencies']])
        self.provider_reference = dict(kind='provider_model', id=value['provider_id'],
            revision=value['provider_version'], content_sha256=self.binding['manifest_sha256'])
        implementation = digest_file(Path(__file__))
        operation, = [row for row in value['operations'] if row['operation_id'] == 'construct_function']
        self.sampling_declared = any(row['operation_id'] == 'evaluate' for row in value['operations'])
        if archived_constructor is not None:
            previous = '151fe2fc33f0c304812974cf9e7e0674c61d2ce002b250ff2f0210894c24504f'
            if (self.sampling_declared or len(value['operations']) != 1 or archived_constructor !=
                    dict(previous_sha256=previous, current_sha256=implementation)):
                fail('ReadContractUnavailable', 'The original mixed constructor only admitted stored notation.')
            implementation = previous
        self.historical_read_only = archived_constructor is not None
        if (value['provider_id'] != PROVIDER or value['implementation_sha256'] != implementation
                or operation['operation_id'] != 'construct_function'
                or operation['semantic_validator_ids'] != [RULE]
                or operation['authority']['implementation_sha256'] != implementation
                or operation['unit_domain_binding_policy_id'] != UNIT_POLICY):
            fail('RuleSource', 'The declaration differs from the original installed mixed quantity proof.')
        self.operation = operation
        serializer = self.framework/'core/mathematics/pointwise_reference_notation_v1.py'
        self.notation_contract = dict(serializer_id=SERIALIZER, serializer_version=VERSION,
            serializer_source_sha256=digest_file(serializer), definition_schema_ref=OBJECT,
            notation_schema_ref=NOTATION, contexts=['inline','display'],
            safe_package_ids=['amsmath','amssymb'], source_node_mapping_required=True,
            faithfulness_validator_id='gxtxt.pointwise-reference.source-correspondence.v1', max_fragment_bytes=262144)
        if value['notation'] != self.notation_contract:
            fail('NotationContract', 'The installed declaration must bind the exact current AST serializer contract')
        codec._tcl.call('source', str(self.framework/'core/mathematics/source_projection_v1.tcl'))
        codec._tcl.call('source', str(self.framework/'core/tcl/dataset_authority_v1.tcl'))
        self.source_sha256 = implementation


    def construct(self, recipe):
        fail('OperandSource', 'Use the registered Algebra operation on two admitted Function Datasets.')

    def construct_from_operands(self, recipe):
        if self.historical_read_only:
            fail('ReadContractUnavailable', 'The archived mixed constructor is available for committed reads only.')
        self.declaration.prepare_arguments('construct_function', encoded(dict(recipe=recipe)))
        source = dict(schema='gxtxt.mathematical.function.proposal.v4',
            identity=dict(instance_id=str(uuid.uuid4()), scientific_revision=1), provider=deepcopy(self.binding),
            **{key:deepcopy(recipe[key]) for key in FIELDS}, scientific_status=self._status(recipe),
            unit_context=deepcopy(self.unit_context), inference=self._inference(recipe['metadata']['origin']), provenance={}, notation=None,
            presentation=dict(default_view='notation', intents=[]))
        source['provenance'] = self._provenance(source,self.projections(source)['source_definition_sha256'])
        source['notation'] = self._notation(source)
        self.validate(source)
        return source

    @staticmethod
    def _status(recipe):
        return dict(mathematical_class='exact_definition',
            source_precision=deepcopy(recipe['source_precision']),
            evaluation_snapshot=dict(state='not_requested',
                reason='The sum composes the two stored definitions. It requests no numerical evaluation.'),
            inference_status='not_applicable', origin=deepcopy(recipe['metadata']['origin']))

    @staticmethod
    def _inference(origin):
        return dict(status='not_applicable', reason='No inference or covariance is derived for the sum.',
                    origin=deepcopy(origin))

    def _provenance(self, source, definition_sha):
        refs = operand_references(source)
        origin = source['metadata']['origin']
        references = [*refs, self.provider_reference]
        return dict(producer_id='mathematical_model_provider', producer_version=VERSION,
            sources=deepcopy(references), origin=deepcopy(origin),
            transformations=[dict(operation_id='quantity_pointwise_addition', operation_version=VERSION,
                implementation_sha256=self.source_sha256, inputs=deepcopy(references),
                result_definition_sha256=definition_sha, qualification='exact_identity')])

    def _check_shape(self, source):
        definition = source['definition']
        operators = self.catalog.validate_nodes(encoded({'nodes':definition['nodes']}))
        if (definition['kind'] != 'expression_ast' or definition['binders'] or definition['root_node_id'] != 'sum'
                or definition['output_symbol_ids'] != ['response']
                or [(n['id'],n['operator_id'],n['children']) for n in definition['nodes']]
                   != [('left',REFERENCE,[]),('right',REFERENCE,[]),('sum',ADD,['left','right'])]
                or set(operators['operator_ids']) != {REFERENCE,ADD}
                or source['constants'] or source['parameters'] or source['convergence']['claims']
                or source['scientific_assumptions']):
            fail('ResultDefinition', 'The mixed quantity result must be exactly two ordered Function references and their sum.')
        refs = operand_references(source)
        if len({ref['id'] for ref in refs}) != 2:
            fail('OperandSource', 'The pointwise addition needs two distinct canonical Dataset identities.')
        for ref in refs:
            if (ref['kind'] != 'canonical_dataset'
                    or not self.codec._tcl.getboolean(self.codec._tcl.call('::GX::_datasetRevisionPortableIdentifies',
                                                                         ref['revision'],ref['id'],ref['content_sha256']))):
                fail('OperandSource', 'A pointwise source does not identify its exact original Dataset revision.')
        origin = source['metadata']['origin']
        if origin != dict(kind='derived',method_id=OPERATION,sources=refs,
                          statement='Pointwise addition of the two cited scalar Functions.'):
            fail('Provenance', 'The mixed result must retain both exact ordered operand citations.')
        if source['scientific_status']['source_precision']['origin'] != origin:
            fail('ScientificStatus', 'Source precision must preserve the same derived operand custody.')
        citations=source['metadata']['references']
        if (len(citations)!=2 or any(row['label']!=ref['id'] or not re.fullmatch(
                r'urn:uuid:[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}#revision=[1-9][0-9]{0,18}',row['identifier'])
                for row,ref in zip(citations,refs))):
            fail('OperandIdentity', 'Both committed operands require their original Function instance and revision citation.')
        if ([(row['id'],row['role']) for row in source['symbols']] != [('u','free_input'),('response','output')]
                or any(row['origin'] != origin or row['type']['kind'] != 'scalar' or row['type']['number_kind'] != 'real'
                       for row in source['symbols'])):
            fail('OperandSignature', 'The mixed result must retain the common scalar signature.')
        for symbol in source['symbols']:
            self.authority.unit(symbol['type']['unit'])
        coordinate=source['symbols'][0]['type']['unit']
        for slot, kind in (('definition','mathematical_definition'),('admitted_evaluation','declared_admission')):
            domain=source['domains'][slot]
            if (domain['status']!='available' or domain['origin']!=origin or domain['coverage']['sources']!=refs
                    or domain['coverage']['kind']!=kind or domain['coordinate_order']!=['u']
                    or domain['coordinates']!=[dict(role='independent',symbol_id='u',unit=coordinate)]
                    or domain['representation']['kind']!='cartesian_regions' or not domain['representation']['regions']):
                fail('DomainProfileUnavailable', 'The committed result must retain its qualified common-coordinate regions.')
        if any(source['domains'][slot]['status']=='available' for slot in ('training','held_validation','requested_query_or_sample')):
            fail('DomainProfileUnavailable', 'Operand training and evaluation requests cannot be attributed to this result.')
        policy = source['evaluation_policy']
        if (policy['default_action'] != 'notation_only' or policy['precision_intent'] != 'binary64'
                or (policy['operations'] and (policy['operations'] != ['evaluate'] or not self.sampling_declared))):
            fail('EvaluationPolicy', 'The sum requires an explicitly declared sampling policy.')
        if source['scientific_status'] != self._status(self.recipe(source)) or source['inference'] != self._inference(origin):
            fail('ScientificStatus', 'The mixed result cannot claim new inference or qualifications.')

    def _notation(self, source):
        # Native canonical JSON sorts object keys. Scientific slot order is an
        # explicit presentation choice and must survive that binary roundtrip.
        domains = source['domains']
        order = ('definition', 'admitted_evaluation', 'training', 'held_validation',
                 'requested_query_or_sample')
        view=dict(source, domains={slot:domains[slot] for slot in order})
        return serialize(self,view)

    def validate(self, source):
        self.authority.assert_current()
        self.catalog.validate_document(encoded(source), OBJECT, self.rows[OBJECT]['sha256'])
        if source['provider']!=self.binding:
            fail('ProviderBinding', 'The source differs from the installed mixed quantity provider.')
        self.authority.check_source_context(source['unit_context'])
        self._check_shape(source)
        identities=self.projections(source)
        if (source['provenance']!=self._provenance(source,identities['source_definition_sha256'])
                or source['notation']!=self._notation(source)
                or source['presentation']!=dict(default_view='notation', intents=[])):
            fail('NotationCorrespondence', 'The native notation and derivation must correspond to the closed source.')
        if len(encoded(source))>self.operation['budget']['max_output_bytes']:
            fail('OperationOutputBudget', 'The complete mixed quantity source exceeds its output allowance.')
        return dict(schema='gxtxt.quantity-pointwise-sum.data-receipt.v1', **identities,
                    complete_source_Unit_binding_domain_notation_checked=True)


class LiveReferencedSum:
    """Reconstruct the exact result recipe from the two independently admitted carriers."""
    def __init__(self, owner, operands):
        self.owner = owner
        if {item[0].binding['provider_id'] for item in operands}!=OPERAND_PROVIDERS:
            fail('OperandFamily', 'Select one admitted accepted fit and one declared physical Function.')
        self.operands = [(item[3],item[4]) for item in operands]
        self.operators = {identity:owner.catalog._operators[identity].schema_sha256 for identity in (REFERENCE, ADD)}

    def recipe(self, title):
        return referenced_sum_recipe(self.owner.codec,self.owner.catalog,self.operators,self.operands,title)

    def result(self, title):
        return self.owner.construct_from_operands(self.recipe(title))

    def validate(self, source):
        if self.owner.recipe(source)!=self.recipe(source['metadata']['title']):
            fail('OperandSource', 'The result differs from its live admitted Functions or their exact common domain.')
        return self.owner.validate(source)

    def projections(self, source):
        return self.owner.projections(source)


def committed_referenced_sum(owner, source):
    """The original Dataset read supplies the complete committed bytes."""
    return owner
