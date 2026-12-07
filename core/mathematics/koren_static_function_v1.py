"""Construct and check the retained static 6BX7-GT Function."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
from copy import deepcopy
from hashlib import sha256
from pathlib import Path
import math
import uuid

from ast_function_notation_v1 import NOTATION, _Tree
from ast_function_semantics_v1 import OBJECT, encoded
from notation_compiler_v1 import symbol_tex, text_tex
from koren_static_model_v1 import (
    ADAPTER, CHART, FROZEN_FIT, INPUTS, MODEL_SOURCE, PARAMETERS, PROVIDER, SOURCES,
    THETA, TRAINING_SOURCE, binary64,
)
from provider_manifest_v1 import ProviderManifest
from retained_state_transport_v1 import PROJECTION, SCHEMA, TARGET, RetainedState
from unit_type_semantics_v1 import OriginalUnitAuthority, check_scalar_unit_types

VERSION = '1.0.0'
FAMILY = 'gxtxt.family.static-vacuum-triode'
RULE = 'gxtxt.rule.koren-static-6bx7.v1'
REQUEST = 'urn:gxtxt:mathematics:koren-static-6bx7-request:v1'
SERIALIZER = 'gxtxt.koren-static-6bx7.notation.v1'
MODEL_ADAPTER = dict(kind='provider_model', id='triode.koren_v1.spice', revision='1',
                     content_sha256=SOURCES[ADAPTER])
REFERENCES = (MODEL_SOURCE, MODEL_ADAPTER, FROZEN_FIT, CHART, TRAINING_SOURCE)

DESCRIPTION = ('Static plate current from the installed Koren 6BX7-GT evaluator at its frozen fitted coefficients. '
               'The ordered anode-to-cathode and grid-to-cathode voltages are in volts. The result is in milliamperes.')
HELD_REASON = 'Held manufacturer curve readings are separate scientific evidence.'


def held_statement(domain):
    return 'Held validation domain: '+domain['status'].replace('_', ' ')+'. '+domain['reason']


def origin():
    return dict(kind='declared', sources=[deepcopy(FROZEN_FIT)],
                statement='Projection of the frozen published static 6BX7-GT model. No fit was performed.')


def absent(reason):
    return dict(status='not_applicable', reason=reason, origin=origin())


def expression_view(source):
    definition = dict(source['definition'], kind='expression_ast')
    definition.pop('retained_model')
    return dict(source, definition=definition)


class _KorenTree(_Tree):
    # The labels abbreviate concrete source occurrences. They are not new
    # Function inputs or model Parameters.
    relations = (('E1', 'E_1', (1, 0, 1, 0)), ('z', 'z', (1, 0, 1, 0, 1, 0, 0, 0)))

    def label(self, identity, label, path):
        return self.node('text', dict(text=label, role='source_label'),
                         self.anchor(identity, path), symbol_tex(label), label)

    def expression(self, identity, path):
        for target, label, _ in self.relations:
            if identity == target:
                return self.label(identity, label, path)
        return super().expression(identity, path)

    def declarations(self):
        self.relation_tex = []
        for identity, label, path in self.relations:
            primary = self.anchor(identity, path)
            left = self.label(identity, label, path)
            right = super().expression(identity, list(path))
            relation = self.node('aligned', dict(rows=[dict(left_id=left[0], relation='=', right_id=right[0])]),
                                 primary, left[1]+'='+right[1], left[2]+' = '+right[2])
            self.qualifiers.append(relation)
            self.relation_tex.append(relation[1])
        for identity in (*INPUTS, 'ia'):
            symbol = self.symbols[identity]
            self.qualify(symbol['label']+' in '+symbol['type']['unit']['unit_id']+'.',
                         dict(kind='symbol_unit', symbol_id=identity, logical_flat_index=0))
        for identity in ('Vref', 'mAref', *PARAMETERS):
            unit = dict(kind='symbol_unit', symbol_id=identity, logical_flat_index=0)
            source = self.symbols[identity]
            if identity in PARAMETERS:
                value = next(row['value'] for row in self.source['parameters'] if row['symbol_id'] == identity)
                anchor = dict(kind='parameter_component', symbol_id=identity,
                              component_id=value['component']['component_id'])
            else:
                value = source['declared_assignment']
                anchor = dict(kind='constant', symbol_id=identity)
            right = self.literal(value['value'], anchor, [unit])
            if source['role'] == 'constant':
                unit_id = source['type']['unit']['unit_id']
                suffix = self.node('text', dict(text=unit_id, role='source_label'), unit, text_tex(unit_id), unit_id)
                right = self.row([right, suffix], anchor, [unit])
            left = self.symbol(identity)
            self.qualifiers.append(self.node('aligned', dict(rows=[dict(left_id=left[0], relation='=', right_id=right[0])]),
                                             anchor, left[1]+'='+right[1], left[2]+' = '+right[2], [unit]))

    def metadata(self):
        domains = self.source['domains']
        admitted = domains['admitted_evaluation']
        anchor = dict(kind='domain', domain_id=admitted['domain_id'])
        for interval in admitted['representation']['regions'][0]['intervals']:
            symbol = self.symbols[interval['symbol_id']]
            lower, upper = (self.formatter._scalar_text(interval[key]['value'])[1] for key in ('lower', 'upper'))
            self.qualify(symbol['label']+' in ['+lower+', '+upper+'] V.', anchor)
        self.qualify(admitted['coverage']['qualified_statement'], anchor)
        training = domains['training']
        self.qualify(training['coverage']['qualified_statement'],
                     dict(kind='domain', domain_id=training['domain_id']))
        # Unavailable C02 domains have no C03 domain anchor. The authored
        # description contains this exact status statement as well.
        self.qualify(held_statement(domains['held_validation']),
                     dict(kind='metadata', section='metadata', pointer='/description'))

    def build(self):
        notation = super().build()
        notation['latex']['inline'] = (r'\begin{gathered}'+r'\\'.join(
            [notation['latex']['inline'], *self.relation_tex])+r'\end{gathered}')
        return notation


class KorenStaticFunction:
    """Project exact frozen model custody into the existing C02/C03 owners."""

    def __init__(self, codec, catalog, metadata, declaration, authority, framework, model):
        if type(declaration) is not ProviderManifest or type(authority) is not OriginalUnitAuthority:
            raise ValueError('Koren construction requires the original provider and Unit Registry owners.')
        self.codec, self.catalog, self.authority = codec, catalog, authority
        self.model, self.framework, self.declaration = model, Path(framework), declaration
        self.rows = {row['schema_id']: row for row in metadata['schemas']}
        self.operators = {row['operator_id']: row['schema_sha256'] for row in metadata['operators']}
        for identity in (OBJECT, NOTATION, SCHEMA, TARGET, REQUEST):
            catalog.resolve_document_reference(identity, self.rows[identity]['sha256'])
        self.context = authority.export_source_context()
        self.implementation = sha256(Path(__file__).read_bytes()).hexdigest()
        value = declaration.declaration()
        if (value['provider_id'] != PROVIDER or value['provider_version'] != VERSION or value['family_id'] != FAMILY
                or value['implementation_sha256'] != self.implementation
                or value['notation']['serializer_id'] != SERIALIZER
                or value['notation']['serializer_source_sha256'] != self.implementation):
            raise ValueError('The declaration does not identify the exact fixed Koren Function owner.')
        dependencies = [row['reference'] for row in value['pinned_dependencies']]
        if [row for row in dependencies if row['id'] in (MODEL_SOURCE['id'], MODEL_ADAPTER['id'])] != [
                MODEL_SOURCE, MODEL_ADAPTER]:
            raise ValueError('Koren requires the original model evaluator and SPICE adapter identities.')
        self.binding = dict(provider_id=PROVIDER, provider_version=VERSION, family_id=FAMILY,
            manifest_sha256=declaration.receipt()['manifest_raw_sha256'], implementation_sha256=self.implementation,
            required_apis=[dict(api_id=api['api_id'], minimum_version=api['minimum_api_version'],
                                capabilities=api['capabilities']) for api in value['required_apis']],
            dependencies=dependencies)
        codec._tcl.call('source', str(self.framework/'core/mathematics/source_projection_v1.tcl'))

    def _unit(self, unit):
        reference = dict(unit_id=unit, registry_context_sha256=self.context['fingerprint_sha256'],
                         quantity_semantics='linear')
        self.authority.unit(reference)
        return reference

    def _symbol(self, name, label, role, unit, assignment=None):
        result = dict(id=name, label=label, role=role, origin=origin(), type=dict(
            kind='scalar', number_kind='real', shape=[], unit=self._unit(unit), precision_intent='binary64'))
        if assignment is not None:
            result['declared_assignment'] = dict(kind='scalar', value=binary64(assignment))
        return result

    def _parameter(self, name, value):
        component = dict(component_id=name, indices=[], unit_ref=dict(symbol_id=name, logical_flat_index=0),
                         fit_role='fixed', covariance_binding=dict(
                             kind='not_applicable', reason='Fixed published fitted value; covariance unavailable.'))
        return dict(symbol_id=name, declaration_role='fixed', value=dict(kind='scalar', value=binary64(value),
            component=component), constraint_node_ids=[], origin=origin())

    def _retained(self):
        retained = [
            ('parameters', self.model.parameter_bytes, 'binary64', 'numeric_array', [1, 5]),
            ('training_hull', self.model.hull_bytes, 'binary64', 'numeric_array', [len(self.model.vertices), 2]),
        ]
        fields, blocks = [], []
        for key, raw, dtype, kind, shape in retained:
            digest = sha256(raw).hexdigest()
            fields.append(dict(name=key, value=dict(kind=kind, block_id=key)))
            blocks.append(dict(block_id=key, dtype=dtype, shape=shape, logical_order='row_major',
                byte_order='little_endian', component_order='real_then_imaginary_per_element',
                decoded_byte_count=len(raw), decoded_sha256=digest,
                chunks=[dict(index=0, decoded_offset=0, decoded_byte_count=len(raw), decoded_sha256=digest,
                             data_base64=base64.b64encode(raw).decode('ascii'))]))
        state = dict(kind='scalar_struct', fields=fields)
        projection = dict(projection=PROJECTION, state=state,
                          blocks=[{k: v for k, v in row.items() if k != 'chunks'} for row in blocks])
        return dict(schema='gxtxt.complete_retained_state.proposal.v1',
            construction_status='synthetic_declared_unaccepted',
            state_profile=dict(id=PROVIDER, version=VERSION, profile_sha256=self.binding['manifest_sha256']),
            owner=dict(api_id='NUMERIC_API_v1', evaluate_operation_id='koren_static_evaluate',
                       restore=dict(kind='direct_state_original_evaluator'),
                       implementation_source=deepcopy(MODEL_SOURCE)),
            dependencies=[dict(dependency_id='model.koren', role='numeric_owner', source=deepcopy(MODEL_SOURCE))],
            state=state, blocks=blocks, total_decoded_byte_count=sum(len(row[1]) for row in retained),
            state_projection_sha256=self.codec.digest_value(projection))

    def _definition(self):
        nodes = []

        def node(identity, operator, *children, **attributes):
            op = 'gxtxt.math.'+operator+'.v1'
            nodes.append(dict(id=identity, operator_id=op, operator_schema_sha256=self.operators[op],
                              children=list(children), attributes=attributes))
            return identity

        vak, vgk = (node(symbol, 'symbol.reference', symbol_id=symbol) for symbol in INPUTS)
        for name in PARAMETERS:
            node(name, 'parameter.reference', symbol_id=name)
        for name in ('Vref', 'mAref'):
            node(name, 'constant.reference', symbol_id=name)
        for name, value in (('one', 1), ('two', 2), ('gain', 2000)):
            node(name, 'literal.scalar', value=dict(kind='integer', decimal=str(value)))
        va = node('normalized.plate', 'arithmetic.divide', vak, 'Vref')
        vg = node('normalized.grid', 'arithmetic.divide', vgk, 'Vref')
        squared = node('plate.squared', 'arithmetic.power', va, 'two')
        den2 = node('denominator.squared', 'arithmetic.add', 'Kvb', squared)
        den = node('denominator', 'function.sqrt', den2)
        mu_inverse = node('mu.inverse', 'arithmetic.divide', 'one', 'mu')
        grid_term = node('grid.term', 'arithmetic.divide', vg, den)
        inner = node('grid.bias', 'arithmetic.add', mu_inverse, grid_term)
        z = node('z', 'arithmetic.multiply', 'Kp', inner)
        abs_z = node('z.absolute', 'function.abs', z)
        positive_z = node('z.nonnegative', 'arithmetic.divide',
                          node('z.plus_absolute', 'arithmetic.add', z, abs_z), 'two')
        exp_term = node('stable.exp', 'function.exp', node('z.negative_absolute', 'arithmetic.negative', abs_z))
        log_term = node('stable.log', 'function.log', node('stable.one_plus_exp', 'arithmetic.add', 'one', exp_term))
        softplus = node('stable.softplus', 'arithmetic.add', positive_z, log_term)
        plate_gain = node('plate.gain', 'arithmetic.divide', va, 'Kp')
        energy = node('E1', 'arithmetic.multiply', plate_gain, softplus)
        power = node('E1.exponent', 'arithmetic.power', energy, 'Ex')
        current = node('current.model_number', 'arithmetic.divide',
                       node('current.numerator', 'arithmetic.multiply', 'gain', power), 'Kg1')
        root = node('root', 'arithmetic.multiply', 'mAref', current)
        self.catalog.validate_nodes(encoded(dict(nodes=nodes)))
        return dict(kind='retained_numeric_model', root_node_id=root, nodes=nodes, output_symbol_ids=['ia'],
                    binders=[], retained_model=self._retained())

    def _domain(self, kind, statement, *, training=False):
        if training:
            reference = dict(TRAINING_SOURCE, content_sha256=self.model.hull_sha256, id='GXTXT.6BX7-GT.hull.439')
            representation = dict(kind='convex_hull_resource', source=reference, coordinate_order=list(INPUTS),
                vertex_count=len(self.model.vertices), classification_owner_id=RULE)
        else:
            intervals = [dict(symbol_id=name, lower=dict(kind='finite', value=binary64(lower)),
                              upper=dict(kind='finite', value=binary64(upper)), lower_closed=True, upper_closed=True)
                         for name, (lower, upper) in zip(INPUTS, self.model.bounds, strict=True)]
            representation = dict(kind='cartesian_regions', regions=[dict(intervals=intervals, exclusions=[])])
        return dict(status='available', domain_id='koren.'+kind, coordinate_order=list(INPUTS),
            coordinates=[dict(symbol_id=name, unit=self._unit('V'), role='independent') for name in INPUTS],
            frame_id='koren.physical_electrode_voltages', orientation='direct', representation=representation,
            coverage=dict(kind=kind, qualified_statement=statement, sources=[deepcopy(TRAINING_SOURCE)]), origin=origin())

    def projections(self, source):
        tcl = self.codec._tcl
        result = tcl.call('::GX::MathematicalSource::project', encoded(source), OBJECT)
        return {str(key): str(tcl.call('dict','get',result,key)) for key in tcl.splitlist(tcl.call('dict','keys',result))}

    def _assemble(self, title, allow_sampling, identity, *, verify_documents=True):
        # In the fixed envelope the original denominator floor and E1 clip
        # leave the mathematical value unchanged. The original executable
        # still performs both safeguards. Keep the compact notation exact.
        mu, kp, kvb, kg1, exponent = THETA
        grid_limit = max(abs(value) for value in self.model.bounds[1])
        if (self.model.bounds[0][0] <= 0 or kvb <= float.fromhex('0x1.0p-52')
                or min(mu, kp, kg1, exponent) <= 0 or kp*(1/mu+grid_limit/math.sqrt(kvb)) >= 600):
            raise ValueError('The fixed Koren parameters and domain do not justify the compact static equation.')
        symbols = [self._symbol('vak', 'V_ak', 'free_input', 'V'),
                   self._symbol('vgk', 'V_gk', 'free_input', 'V'),
                   self._symbol('ia', 'I_a', 'output', 'mA'),
                   self._symbol('Vref', 'V_ref', 'constant', 'V', 1.),
                   self._symbol('mAref', 'mA_ref', 'constant', 'mA', 1.)]
        # Fitted coefficients belong to the original numerical law evaluated on
        # volt-valued numbers; physical input and output scaling is explicit.
        symbols.extend(self._symbol(name, name, 'parameter', '1') for name in PARAMETERS)
        domains = dict(
            definition=self._domain('mathematical_definition', 'Fixed static mathematical envelope in V.'),
            admitted_evaluation=self._domain('declared_admission',
                'Bounded closed voltage envelope. Outside the training hull is extrapolation without an accuracy claim.'),
            requested_query_or_sample=absent('No samples are stored in this Function.'),
            training=self._domain('convex_hull',
                'Closed convex hull of the 439-row packaged reference in V_ak and V_gk order. The retained vertices are binary64.',
                training=True),
            held_validation=absent(HELD_REASON))
        source = dict(
            schema='gxtxt.mathematical.function.proposal.v4', identity=deepcopy(identity), provider=deepcopy(self.binding),
            definition=self._definition(), symbols=symbols, constants=[dict(symbol_id=name) for name in ('Vref', 'mAref')],
            parameters=[self._parameter(name, value) for name, value in zip(PARAMETERS, THETA, strict=True)], domains=domains,
            scientific_status=dict(mathematical_class='retained_numerical_model', source_precision=dict(
                source_exactness='approximate', representations=['integer','binary64'],
                rounding_policy='original_binary_state', origin=origin()),
                evaluation_snapshot=dict(state='not_requested', reason='No stored numerical samples.'),
                inference_status='not_applicable', origin=origin()),
            evaluation_policy=dict(default_action='notation_only', operations=['evaluate'] if allow_sampling else [],
                precision_intent='binary64', budgets=dict(max_terms=0, max_samples=2048, max_primitive_work=1000000,
                    max_retained_bytes=65536, timeout_ms=30000, cancellation_required=True), assumptions=[], finite_policies=[]),
            convergence=dict(claims=[]), unit_context=deepcopy(self.context),
            inference=absent('The frozen coefficients were retained without a new fit or covariance.'),
            scientific_assumptions=[], provenance={}, metadata=dict(title=title,
                description=DESCRIPTION+' '+held_statement(domains['held_validation']),
                tags=['6BX7-GT','static_triode','Koren'], references=[dict(label=ref['id'], identifier='sha256:'+ref['content_sha256']) for ref in REFERENCES], origin=origin()),
            notation=None, presentation=dict(default_view='notation', intents=[]))
        proof = check_scalar_unit_types(expression_view(source), self.authority)
        current_scale = self.authority.arithmetic('+', 'mA', 'A')
        if proof['output_conversion_plan'] != current_scale or current_scale['right_scale'] != 1000.:
            raise ValueError('Koren must preserve the original ampere-to-milliampere Unit conversion.')
        sources = deepcopy(list(REFERENCES))
        source['provenance'] = dict(producer_id=PROVIDER, producer_version=VERSION, sources=sources,
            transformations=[dict(operation_id='retained_model_projection', operation_version=VERSION,
                implementation_sha256=self.implementation, inputs=sources,
                result_definition_sha256=self.projections(source)['source_definition_sha256'],
                qualification='retained_model_projection')], origin=origin())
        projection = self.projections(source)
        notation = _KorenTree(self, expression_view(source)).build()
        notation.update(source_definition_sha256=projection['source_definition_sha256'],
                        source_projection_id=projection['source_projection_id'], source_view_sha256=projection['source_view_sha256'],
                        serializer=dict(id=SERIALIZER, version=VERSION, implementation_sha256=self.implementation),
                        qualification='Static Koren equation on the held voltage envelope. The graph uses max(z,0) as (z+abs(z))/2. '
                                      'The original evaluator retains stable log1p and both clipping guards. '
                                      'The authenticated envelope makes the denominator floor and E1 clip inactive.')
        source['notation'] = notation
        if verify_documents:
            self.catalog.validate_document(encoded(notation), NOTATION, self.rows[NOTATION]['sha256'])
            self.catalog.validate_document(encoded(source), OBJECT, self.rows[OBJECT]['sha256'])
        return source

    def construct(self, request):
        if (type(request) is not dict or set(request) != {'title','allow_sampling'}
                or type(request['title']) is not str or not 1 <= len(request['title']) <= 256
                or type(request['allow_sampling']) is not bool):
            raise ValueError('The fixed Koren Function request accepts a bounded title and a sampling intent.')
        self.authority.assert_current()
        return self._assemble(request['title'], request['allow_sampling'],
                              dict(instance_id=str(uuid.uuid4()), scientific_revision=1))

    def recipe(self, source):
        return dict(title=source['metadata']['title'], allow_sampling=source['evaluation_policy']['operations'] == ['evaluate'])

    def validate(self, source):
        raw = encoded(source)
        self.authority.check_source_context(source['unit_context'])
        if getattr(self, '_checked_source', None) == raw:
            return deepcopy(self._checked_receipt)
        self.catalog.validate_document(raw, OBJECT, self.rows[OBJECT]['sha256'])
        if source['provider'] != self.binding or source != self._assemble(**self.recipe(source), identity=source['identity'], verify_documents=False):
            raise ValueError('Stored Koren source, exact coefficients, hull, Units or notation differ from the installed owner.')
        retained = source['definition']['retained_model']
        state = RetainedState(self.codec, self.catalog, encoded(retained),
                              self.rows[SCHEMA]['sha256'], self.rows[TARGET]['sha256'])
        if state.block_bytes('parameters') != self.model.parameter_bytes or state.block_bytes('training_hull') != self.model.hull_bytes:
            raise ValueError('Stored Koren parameter or training hull bytes changed.')
        self.authority.assert_current()
        receipt = dict(**self.projections(source), retained_state_projection_sha256=state.projection_sha256,
                       coordinate_order=list(INPUTS), coordinate_units=['V','V'], response_unit='mA',
                       training_rows=self.model.training_rows, training_hull_sha256=self.model.hull_sha256,
                       complete_source_Unit_binding_domain_notation_checked=True, mathematical_dataset_admission=False)
        # Repeated return-wire checks reuse only the same immutable source
        # bytes within this one held owner. Live Unit and file guards still run.
        self._checked_source, self._checked_receipt = raw, receipt
        return deepcopy(receipt)
