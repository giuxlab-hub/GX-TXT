"""Bind ordered canonical piecewise operands to an exact guarded sum."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
from pathlib import Path
import re

from ast_function_v1 import fail
from ast_function_semantics_v1 import encoded
from definition_graph_v1 import DefinitionGraph
from piecewise_function_source_v1 import PiecewiseFunction, PROVIDER

OPERATION = 'gxtxt.piecewise.pointwise-add.v1'
VERSION = '1.0.0'
PLUS = 'gxtxt.math.arithmetic.add.v1'
AND = 'gxtxt.math.condition.and.v1'
BRANCH = 'gxtxt.math.piecewise.branch.v1'
ROOT = 'gxtxt.math.piecewise.v1'
MAX_PAIRS = 32


def operand_references(source):
    steps = source.get('provenance', {}).get('transformations', [])
    if not steps or steps[-1].get('operation_id') != OPERATION:
        return None
    references = steps[-1].get('inputs')
    if not isinstance(references, list) or len(references) != 2:
        fail('OperandSource', 'The piecewise sum requires two ordered canonical Dataset references')
    for row in references:
        if (not isinstance(row, dict) or set(row) != {'kind', 'id', 'revision', 'content_sha256'}
                or row['kind'] != 'canonical_dataset' or not isinstance(row['id'], str)
                or not 1 <= len(row['id']) <= 128 or not isinstance(row['revision'], str)
                or not row['revision'] or not isinstance(row['content_sha256'], str)
                or not re.fullmatch('[0-9a-f]{64}', row['content_sha256'])):
            fail('OperandSource', 'A piecewise operand lacks its exact canonical Dataset identity')
    return references


def eligible(source, current_manifest):
    policy = source['evaluation_policy']
    return (source['provider']['provider_id'] == PROVIDER
            and source['provider']['manifest_sha256'] == current_manifest
            and policy['precision_intent'] == 'binary64' and 'evaluate' in policy['operations']
            and source['domains']['admitted_evaluation']['status'] == 'available')


def _new_node(owner, identity, operator, children, attributes=None):
    name = operator.removeprefix('gxtxt.math.').removesuffix('.v1').replace('.', '-')
    schema = 'urn:gxtxt:p012:proposal:operator:' + name + ':v1'
    return dict(id=identity, operator_id=operator, operator_schema_sha256=owner.rows[schema]['sha256'],
                children=children, attributes={} if attributes is None else attributes)


def _recipe(owner, left, right):
    a, b = owner.recipe(left), owner.recipe(right)
    for key in ('domains', 'convergence', 'scientific_assumptions', 'source_precision'):
        if a[key] != b[key]:
            fail('OperandDeclaration', 'Piecewise addition requires matching declarations for ' + key)
    if a['convergence']['claims'] or a['scientific_assumptions']:
        fail('OperandQualification', 'Qualified source claims require a separate composition rule')
    coordinates = a['domains']['definition']['coordinate_order']
    if len(coordinates) != 1:
        fail('OperandSignature', 'Piecewise addition requires one common named coordinate')
    coordinate, = coordinates
    symbols = [{row['id']: row for row in source['symbols']} for source in (left, right)]
    outputs = [rows[source['definition']['output_symbol_ids'][0]]
               for rows, source in zip(symbols, (left, right))]
    if (symbols[0][coordinate] != symbols[1][coordinate] or outputs[0]['type'] != outputs[1]['type']
            or any(len(source['definition']['output_symbol_ids']) != 1 for source in (left, right))):
        fail('OperandUnit', 'Piecewise addition requires the same coordinate declaration and output type')
    used = {coordinate, symbols[0][coordinate]['label']}
    parameters, constants, declared, nodes, branch_sets, policies = [], [], [deepcopy(symbols[0][coordinate])], [], [], []
    for side, recipe, source, declarations, output in zip(('left','right'), (a,b), (left,right), symbols, outputs):
        policy = recipe['evaluation_policy']
        if policy['finite_policies'] or source['definition']['binders']:
            fail('OperandQualification', 'Piecewise addition requires its original unbound scalar declarations')
        policies.append(policy['budgets'])
        mapping = {coordinate: coordinate}
        for index, (identity, entry) in enumerate(declarations.items()):
            if identity in (coordinate, output['id']):
                continue
            if entry['role'] not in ('constant','parameter'):
                fail('OperandSignature', 'Only original fixed declarations may accompany a coordinate')
            name = f'{side}_{index}'
            while name in used:
                name += '_'
            used.add(name)
            mapping[identity] = name
            declared.append(dict(deepcopy(entry), id=name, label=name))
        for row in recipe['constants']:
            constants.append(dict(deepcopy(row), symbol_id=mapping[row['symbol_id']]))
        for row in recipe['parameters']:
            new = deepcopy(row)
            name = mapping[row['symbol_id']]
            new['symbol_id'] = name
            new['value']['component']['unit_ref']['symbol_id'] = name
            parameters.append(new)

        definition = source['definition']
        originals = {row['id']: row for row in definition['nodes']}
        root = originals[definition['root_node_id']]
        branches = [originals[identity] for identity in root['children']]
        omitted = {root['id'], *root['children']}
        ids = {identity: f'{side}_n{index}' for index, identity in enumerate(originals) if identity not in omitted}
        for identity, result_id in ids.items():
            node = deepcopy(originals[identity])
            node['id'] = result_id
            if any(child not in ids for child in node['children']):
                fail('OperandDefinition', 'Nested references to a top-level piecewise branch are unavailable')
            node['children'] = [ids[child] for child in node['children']]
            if 'symbol_id' in node['attributes']:
                symbol = node['attributes']['symbol_id']
                if symbol not in mapping:
                    fail('OperandDefinition', 'The expression references a non-input symbol')
                node['attributes']['symbol_id'] = mapping[symbol]
            nodes.append(node)
        branch_sets.append([(ids[row['children'][0]], ids[row['children'][1]])
                            for row in branches])

    pair_count = len(branch_sets[0]) * len(branch_sets[1])
    if not 1 <= pair_count <= MAX_PAIRS:
        fail('OperationBudget', 'Piecewise addition supports at most 32 ordered branch pairs')
    branch_nodes = []
    # The lexicographic first matching conjunction uses exactly the first
    # admitted branch of each operand, including overlapping guards.
    for i, (a_guard, a_value) in enumerate(branch_sets[0]):
        for j, (b_guard, b_value) in enumerate(branch_sets[1]):
            pair = f'pair_{i+1}_{j+1}'
            guard, value = pair+'_guard', pair+'_value'
            nodes.extend((_new_node(owner, guard, AND, [a_guard,b_guard]),
                          _new_node(owner, value, PLUS, [a_value,b_value]),
                          _new_node(owner, pair, BRANCH, [guard,value], {'branch_id':pair})))
            branch_nodes.append(pair)
    nodes.insert(0, _new_node(owner, 'sum', ROOT, branch_nodes,
                             {'selection_policy':'ordered_first_match','unmatched_policy':'undefined'}))
    output = 'sum_value'
    while output in used:
        output += '_'
    declared.append(dict(deepcopy(outputs[0]), id=output, label=output))
    DefinitionGraph(nodes, 'sum')
    policy = deepcopy(a['evaluation_policy'])
    policy['operations'] = ['evaluate']
    policy['budgets'] = {key:min(value, policies[1][key]) for key,value in policies[0].items()}
    a.update(symbols=declared, constants=constants, parameters=parameters, evaluation_policy=policy,
             definition=dict(kind='expression_ast', root_node_id='sum', nodes=nodes,
                             output_symbol_ids=[output], binders=[]))
    return a


class _Owner(PiecewiseFunction):
    def __init__(self, owner, references, instances):
        super().__init__(owner.codec, owner.catalog, list(owner.rows.values()),
                         owner.declaration, owner.authority, owner.framework)
        self.references, self.instances = deepcopy(references), deepcopy(instances)
        self.operation_sha = sha256(Path(__file__).read_bytes()).hexdigest()

    def metadata(self, title):
        citations = [dict(label=ref['id'], identifier='urn:uuid:'+identity['instance_id']
                         +'#revision='+str(identity['scientific_revision']))
                     for ref,identity in zip(self.references,self.instances)]
        return dict(title=title,description='Sum of two ordered piecewise Datasets on their shared declared domain.',
                    tags=['piecewise','sum'],references=citations,
                    origin=dict(kind='declared',sources=[],statement='The title is supplied by the caller.'))

    def _provenance(self, source, definition_sha):
        value = super()._provenance(source, definition_sha)
        value['transformations'].append(dict(operation_id=OPERATION,operation_version=VERSION,
            implementation_sha256=self.operation_sha,inputs=deepcopy(self.references),
            result_definition_sha256=definition_sha,qualification='exact_identity'))
        value['origin'] = dict(kind='derived',method_id=OPERATION,sources=deepcopy(self.references),
            statement='Each branch sums the first matched original left and right branch on the shared domain.')
        return value

    def validate(self, source):
        if (source['identity']['scientific_revision'] != 1 or
                source['identity']['instance_id'] in {identity['instance_id'] for identity in self.instances}
                or source['metadata'] != self.metadata(source['metadata']['title'])):
            fail('ResultIdentity', 'A piecewise sum requires its own identity and original ordered citations')
        return super().validate(source)


class LivePiecewiseSum(_Owner):
    def __init__(self, owner, operands):
        if len(operands) != 2:
            fail('OperandCount', 'Choose exactly two piecewise Functions')
        sources, references = [], []
        for admitted, source, ref, carrier in operands:
            if (not isinstance(admitted, PiecewiseFunction) or source['unit_context'] != owner.unit_context
                    or not eligible(source, owner.binding['manifest_sha256'])):
                fail('OperandFamily', 'Choose two current piecewise sources with explicit value admission')
            if type(carrier) is not bytes or sha256(carrier).hexdigest() != ref['content_sha256']:
                fail('OperandSource', 'The carried piecewise operand differs from its held Dataset')
            decoded = owner.codec._tcl.call('::GX::workspaceNative','mathematical_carrier_decode',carrier)
            if owner.codec.decode(str(decoded).encode('utf-8')) != source:
                fail('OperandSource', 'The original piecewise carrier differs from its admitted source')
            admitted.validate(source)
            sources.append(source)
            references.append(ref)
        super().__init__(owner, references, [source['identity'] for source in sources])
        self.template = _recipe(owner, *sources)

    def result(self, title):
        return self.construct(dict(self.template, metadata=self.metadata(title)))

    def validate(self, source):
        if self.recipe(source) != dict(self.template, metadata=self.metadata(source['metadata']['title'])):
            fail('ResultDefinition', 'The sum differs from the captured ordered piecewise branches')
        return super().validate(source)


class StoredPiecewiseSum(_Owner):
    def __init__(self, owner, source):
        refs = operand_references(source)
        citations = source['metadata']['references']
        if refs is None or len(citations) != 2:
            fail('OperandSource', 'The stored sum lacks its original ordered operand citations')
        identities = []
        for ref, citation in zip(refs, citations):
            match = re.fullmatch(r'urn:uuid:([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})#revision=([1-9][0-9]{0,18})',
                                 citation.get('identifier',''))
            if match is None or citation.get('label') != ref['id']:
                fail('OperandIdentity', 'The stored sum lacks exact operand identity')
            identities.append(dict(instance_id=match[1],scientific_revision=int(match[2])))
        super().__init__(owner, refs, identities)
        definition = source['definition']
        nodes = {row['id']:row for row in definition['nodes']}
        root = nodes[definition['root_node_id']]
        if (root['operator_id'] != ROOT or root['attributes']['selection_policy'] != 'ordered_first_match'
                or not 1 <= len(root['children']) <= MAX_PAIRS
                or source['evaluation_policy']['operations'] != ['evaluate']):
            fail('ResultDefinition', 'The stored sum lost its original guarded value-only contract')
        for key in root['children']:
            branch = nodes[key]
            if (branch['operator_id'] != BRANCH or len(branch['children']) != 2 or
                    [nodes[child]['operator_id'] for child in branch['children']] != [AND,PLUS]):
                fail('ResultDefinition', 'The stored sum lost an ordered guard and addition pair')
