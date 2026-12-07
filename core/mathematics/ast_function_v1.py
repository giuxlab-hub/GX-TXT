"""Construct and verify complete, declared AST function sources.

The installed host owns discovery, source closure, permissions and lifetime.
This data owner reuses the original schema, lexical, Unit, domain and projection
owners. It neither parses expressions nor executes or publishes a function.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import hashlib
from pathlib import Path
import uuid

from ast_function_semantics_v1 import AstSemantics, OBJECT, RECIPE, encoded
from definition_graph_v1 import DefinitionGraph
from scalar_semantics_v1 import check_scalar

VERSION = '1.0.0'
BINDING = 'urn:gxtxt:p012:proposal:binding:v1'
NOTATION = 'urn:gxtxt:p012:proposal:c03-notation:v4'
FIELDS = ('definition', 'symbols', 'constants', 'parameters', 'domains',
          'evaluation_policy', 'convergence', 'scientific_assumptions', 'metadata')


class AstFunctionError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def fail(code, message):
    raise AstFunctionError(code, message)


def origin():
    return dict(kind='declared', sources=[],
                statement='Declared mathematical source; no numerical evaluation, fitting or convergence proof performed.')


class AstFunction:
    """One fixed installed semantic rule and current original Unit capture.

    Recipe fields are actual typed C02 declaration data with explicit original
    Unit references and registered operator pins. No old C02 schema, provider,
    authority, source hash or notation is upgraded or rebound by this owner.
    """
    def __init__(self, codec, catalog, schema_rows, declaration, authority, framework):
        self.codec, self.catalog, self.declaration = codec, catalog, declaration
        self.authority, self.framework = authority, Path(framework)
        self.rows = {row['schema_id']: row for row in schema_rows}
        self.semantics = AstSemantics(codec, catalog, schema_rows, declaration, authority)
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
        self.binder_rule = dict(operator_id='gxtxt.binding.scalar-real-index.v1', operator_version=VERSION,
            schema_sha256=self.rows[BINDING]['sha256'], provider_source=deepcopy(self.provider_reference))
        from ast_function_notation_v1 import SERIALIZER
        self.notation_contract = dict(serializer_id=SERIALIZER, serializer_version=VERSION,
            serializer_source_sha256=hashlib.sha256((self.framework/'core/mathematics/ast_function_notation_v1.py').read_bytes()).hexdigest(),
            definition_schema_ref=OBJECT, notation_schema_ref=NOTATION, contexts=['inline','display'],
            safe_package_ids=['amsmath','amssymb'], source_node_mapping_required=True,
            faithfulness_validator_id='gxtxt.ast-function.current-source-correspondence.v1', max_fragment_bytes=262144)
        if value['notation'] != self.notation_contract:
            fail('NotationContract', 'The installed declaration must bind the exact current AST serializer contract')
        codec._tcl.call('source', str(self.framework/'core/mathematics/source_projection_v1.tcl'))
        self.source_sha256 = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()

    def projections(self, source):
        raw = self.codec._tcl.call('::GX::MathematicalSource::project', encoded(source), OBJECT)
        return {str(key): str(self.codec._tcl.call('dict','get',raw,key))
                for key in self.codec._tcl.splitlist(self.codec._tcl.call('dict','keys',raw))}

    def recipe(self, source):
        result = dict(schema='gxtxt.mathematical.ast-recipe.v1')
        result.update({key: deepcopy(source[key]) for key in FIELDS})
        result['source_precision'] = deepcopy(source['scientific_status']['source_precision'])
        return result

    @staticmethod
    def absent(reason):
        return dict(status='not_applicable', reason=reason, origin=origin())

    def _status(self, recipe):
        nodes = recipe['definition']['nodes']
        root = recipe['definition']['root_node_id']
        DefinitionGraph(nodes, root)
        by_id = {row['id']: row for row in nodes}
        pending, visited = [root], set()
        partial = formal = False
        while pending:
            identity = pending.pop()
            if identity in visited:
                continue
            visited.add(identity)
            node = by_id[identity]
            if node['operator_id'] == 'gxtxt.math.series.partial_sum.v1':
                if len(node['children']) != 1:
                    fail('PartialSumSource', 'A finite prefix requires its exact formal-series descriptor')
                series = by_id[node['children'][0]]
                if series['operator_id'] != 'gxtxt.math.series.formal.v1' or len(series['children']) != 1:
                    fail('PartialSumSource', 'A finite prefix requires its exact formal-series descriptor')
                partial = True
                # A partial sum consumes the formal descriptor, while the body
                # remains live mathematics. A separate direct use of that same
                # series node still has formal meaning and is visited normally.
                pending.extend(series['children'])
            else:
                formal |= node['operator_id'] == 'gxtxt.math.series.formal.v1'
                pending.extend(node['children'])
        precision = recipe['source_precision']
        kind = 'formal_object' if formal else 'finite_approximation' if partial or precision['source_exactness'] != 'exact' else 'exact_definition'
        return dict(mathematical_class=kind, source_precision=deepcopy(precision),
            evaluation_snapshot=dict(state='formal_only' if formal else 'not_requested',
                reason='No numerical evaluation or infinite-series value is supplied by source construction.'),
            inference_status='not_applicable', origin=origin())

    def _check_declarations(self, source):
        # Construction cannot create scientific observations or proof evidence.
        for key in ('training','held_validation'):
            if source['domains'][key]['status'] != 'not_applicable':
                fail('ObservationEvidence', 'Declared construction cannot supply training or held-observation evidence')
        if set(source['domains']) != {'definition','admitted_evaluation','requested_query_or_sample','training','held_validation'}:
            fail('DomainSlots', 'Complete function source requires all five distinct domain slots')
        identities = [row['domain_id'] for row in source['domains'].values() if row['status'] == 'available']
        if len(identities) != len(set(identities)):
            fail('DomainIdentity', 'Distinct function domain slots require distinct actual domain identities')
        for slot, coverage in [('definition','mathematical_definition'),
                               ('admitted_evaluation','declared_admission'),
                               ('requested_query_or_sample','requested_queries')]:
            domain = source['domains'][slot]
            if domain['status'] == 'available' and (domain['coverage']['kind'] != coverage or domain['coverage']['sources']):
                fail('DomainCoverage', 'Each declared domain must retain its actual purpose without invented observational evidence')
        for binder in source['definition']['binders']:
            if binder['rule'] != self.binder_rule:
                fail('BinderRule', 'An indexed definition must retain this exact installed lexical rule and provider binding')
        for entry in source['evaluation_policy']['finite_policies']:
            policy = entry['policy']
            if policy['coefficient_bindings']:
                fail('CoefficientProfileUnavailable', 'Indexed coefficient components require their actual value and notation profile')
            if 'empty_identity' in policy:
                if self.authority.unit(policy['empty_identity']['unit']) != '1':
                    fail('EmptyIdentityUnit', 'An empty sum requires the actual dimensionless additive identity Unit')
        assumptions = source['scientific_assumptions']
        ids = [row['id'] for row in assumptions]
        if len(ids) != len(set(ids)):
            fail('AssumptionIdentity', 'Scientific assumptions require distinct source identities')
        referenced = set(source['evaluation_policy']['assumptions'])
        for row in source['definition']['nodes']:
            if row['operator_id'] == 'gxtxt.math.formal.qualify.v1':
                referenced.update(row['attributes']['assumption_ids'])
        if not referenced <= set(ids):
            fail('AssumptionMissing', 'A formal qualification must select an actual declared scientific assumption')
        domain_ids = set(identities)
        for row in assumptions:
            if 'domain_id' in row and row['domain_id'] not in domain_ids:
                fail('AssumptionDomain', 'A scientific assumption must name an actual source domain')
        for row in source['convergence']['claims']:
            claim = row['claim']
            if (claim['classification'] != 'unknown' or claim['spatial_mode'] != 'not_assessed' or
                    claim['term_mode'] != 'not_assessed' or claim['evidence'] or
                    claim['error_assessment']['kind'] != 'unavailable'):
                fail('ConvergenceEvidence', 'Declared construction cannot manufacture a convergence proof or error bound')
            domain = claim['domain']
            if domain['status'] == 'available' and domain not in source['domains'].values():
                fail('ConvergenceDomain', 'This rule requires convergence qualifications over an exact declared source domain')
        # Only declared origins are accepted by this constructor. References to
        # observations, transforms or accepted fits need their actual producers.
        def declarations(value):
            if isinstance(value, dict):
                if 'origin' in value:
                    row = value['origin']
                    if row['kind'] != 'declared' or row['sources']:
                        fail('DeclarationOrigin', 'This constructor does not grant external scientific source authority')
                for child in value.values():
                    declarations(child)
            elif isinstance(value, list):
                for child in value:
                    declarations(child)
        recipe = self.recipe(source)
        declarations(recipe)
        precision = recipe['source_precision']
        representations = set()
        approximate = False
        def scalars(value):
            nonlocal approximate
            if isinstance(value, dict):
                kind = value.get('kind')
                if kind in {'integer','rational','decimal','binary32','binary64','named_constant','complex'}:
                    # Domain bounds tagged integer do not exist; all matches
                    # here are exact scalar envelopes, never ordinary JSON ints.
                    check_scalar(value)
                    representations.add(kind)
                    approximate |= kind in {'binary32','binary64'} or (kind == 'decimal' and value['qualification'] != 'exact')
                else:
                    for child in value.values():
                        scalars(child)
            elif isinstance(value, list):
                for child in value:
                    scalars(child)
        scalars({key: recipe[key] for key in FIELDS})
        if not representations <= set(precision['representations']) or (approximate and precision['source_exactness'] == 'exact'):
            fail('SourcePrecision', 'Declared precision must cover current scalar representations without claiming approximate data is exact')
        if precision['source_exactness'] not in {'exact','approximate','mixed'}:
            fail('SourcePrecision', 'This declared source profile requires explicit exactness qualification')
        if source['scientific_status'] != self._status(recipe):
            fail('ScientificStatus', 'Scientific status must retain actual formal/finite/declaration and unevaluated meaning')
        if source['inference'] != self.absent('Declared function; no fitted inference, accepted fit or covariance.'):
            fail('InferenceEvidence', 'Source construction cannot supply fitted inference')
        if source['presentation'] != dict(default_view='notation', intents=[]):
            fail('Presentation', 'Source construction supplies notation only; it does not create a Graph or execution intent')

    def _provenance(self, source, definition_sha):
        instance = source['identity']
        recipe = self.recipe(source)
        reference = dict(kind='provider_model', id=instance['instance_id']+':ast-recipe',
            revision=str(instance['scientific_revision']), content_sha256=self.codec.digest_value(recipe))
        references = [deepcopy(self.provider_reference), reference]
        return dict(producer_id='mathematical_model_provider', producer_version=VERSION, sources=references,
            transformations=[dict(operation_id='ast_function_construction', operation_version=VERSION,
                implementation_sha256=self.source_sha256, inputs=deepcopy(references),
                result_definition_sha256=definition_sha, qualification='exact_identity')], origin=origin())

    def construct(self, recipe):
        self.authority.assert_current()
        prepared = self.declaration.prepare_arguments('construct_function', encoded(dict(recipe=recipe)))
        recipe = prepared.named()['recipe']
        source = dict(schema='gxtxt.mathematical.function.proposal.v4',
            identity=dict(instance_id=str(uuid.uuid4()), scientific_revision=1), provider=deepcopy(self.binding),
            **{key: deepcopy(recipe[key]) for key in FIELDS},
            scientific_status=self._status(recipe), unit_context=deepcopy(self.unit_context),
            inference=self.absent('Declared function; no fitted inference, accepted fit or covariance.'),
            provenance={}, notation=None, presentation=dict(default_view='notation', intents=[]))
        definition_sha = self.projections(source)['source_definition_sha256']
        source['provenance'] = self._provenance(source, definition_sha)
        self.semantics.check_draft(source)
        self._check_declarations(source)
        from ast_function_notation_v1 import serialize
        source['notation'] = serialize(self, source)
        self.validate(source)
        return source

    def validate(self, source):
        self.authority.assert_current()
        self.catalog.validate_document(encoded(source), OBJECT, self.rows[OBJECT]['sha256'])
        if source['provider'] != self.binding:
            fail('ProviderBinding', 'Source must preserve the exact installed provider declaration and dependencies')
        local = self.semantics.check_draft(source)
        self._check_declarations(source)
        identities = self.projections(source)
        if source['provenance'] != self._provenance(source, identities['source_definition_sha256']):
            fail('Provenance', 'Source must retain its exact current recipe, constructor and provider identities')
        from ast_function_notation_v1 import serialize
        if source['notation'] != serialize(self, source):
            fail('NotationCorrespondence', 'C03 occurrences, anchors, declarations and LaTeX must match the complete current source')
        if len(encoded(source)) > self.semantics.operation['budget']['max_output_bytes']:
            fail('OperationOutputBudget', 'Complete function source exceeds its declared operation output allowance')
        self.authority.assert_current()
        return dict(schema='gxtxt.ast-function.data-receipt.v1', **identities,
            local_semantics=local, current_parameter_count=len(source['parameters']),
            complete_source_Unit_binding_domain_notation_checked=True,
            source_runtime_permission_checked=False, execution_or_publication_authority=False)
