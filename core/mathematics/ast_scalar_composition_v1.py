"""Compose authenticated scalar Functions on a proved common Cartesian domain."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
from pathlib import Path

from ast_function_v1 import fail
from ast_pointwise_addition_v1 import AstSum, SumOwner, encoded
from ast_scalar_quotient_v1 import INSTANCE, ScalarOperation, checked_references
from definition_graph_v1 import DefinitionGraph
from domain_semantics_v1 import Interval, _Request

OPERATION = 'gxtxt.ast.compose.v1'
SYMBOL = 'gxtxt.math.symbol.reference.v1'


def operand_references(source):
    return checked_references(source, OPERATION)


def covers(domain, image):
    """Check enclosure, including one-sided and open interval ends."""
    if domain.lower is not None:
        if image.lower is None or image.lower < domain.lower:
            return False
        if image.lower == domain.lower and image.lower_closed and not domain.lower_closed:
            return False
    if domain.upper is not None:
        if image.upper is None or image.upper > domain.upper:
            return False
        if image.upper == domain.upper and image.upper_closed and not domain.upper_closed:
            return False
    return True


def prove_inner_image(owner, outer, inner, coordinate):
    # AstSum already checked exact agreement of both original domain declarations.
    proof = _Request(inner, owner.authority)
    inner_root = inner['definition']['root_node_id']
    for slot, declaration in outer['domains'].items():
        domain = proof.domain(declaration, slot)
        if domain is None:
            continue
        if domain['order'] != (coordinate,) or len(domain['regions']) != 1:
            fail('CompositionDomain', 'Choose one univariate interval per declared domain')
        region, exclusions = domain['regions'][0]
        if exclusions:
            fail('CompositionDomain', 'Composition needs a proved preimage for excluded regions')
        interval = region[coordinate]
        # Partition at the original domain boundaries. Each representative selects
        # an exact Cartesian cell. The proof uses its entire range.
        for cell, representative in proof.atoms(coordinate):
            if not interval.contains(representative):
                continue
            value = proof.infer(inner_root, {coordinate: cell}, {})
            if not isinstance(value, tuple) or not isinstance(value[0], Interval) or not covers(interval, value[0]):
                fail('CompositionImage', 'The inner Function image must lie in the outer Function domain for ' + slot)
    owner.authority.assert_current()


def substitute_argument(outer, inner, coordinate, output):
    """Replace only references to the free coordinate. Retain shared subexpressions."""
    outer_nodes = outer['nodes']
    inner_nodes = inner['nodes']
    inner_ids = {node['id']: 'i' + str(i) for i, node in enumerate(inner_nodes)}
    inner_root = inner_ids[inner['root_node_id']]
    outer_ids = {}
    replaced = set()
    for i, node in enumerate(outer_nodes):
        if node['operator_id'] == SYMBOL and node['attributes']['symbol_id'] == coordinate:
            outer_ids[node['id']] = inner_root
            replaced.add(node['id'])
        else:
            outer_ids[node['id']] = 'o' + str(i)

    def remap(nodes, mapping):
        return [dict(deepcopy(node), id=mapping[node['id']], children=[mapping[k] for k in node['children']])
                for node in nodes]

    nodes = remap((node for node in outer_nodes if node['id'] not in replaced), outer_ids)
    if replaced:
        nodes.extend(remap(inner_nodes, inner_ids))
    root = outer_ids[outer['root_node_id']]
    DefinitionGraph(nodes, root)
    return dict(kind='expression_ast', root_node_id=root, nodes=nodes, binders=[], output_symbol_ids=[output])


class Composition(ScalarOperation):
    operation = OPERATION
    name = 'composition'
    implementation = Path(__file__)

    def _provenance(self, source, definition_sha):
        result = super()._provenance(source, definition_sha)
        result['origin']['statement'] = 'The outer and inner Functions are cited in application order.'
        return result


class ScalarComposition(Composition, AstSum):
    def __init__(self, owner, operands):
        super().__init__(owner, operands)
        outer, inner = [operand[1] for operand in operands]
        inputs = [row for row in outer['symbols'] if row['role'] == 'free_input']
        outputs = [row for row in inner['symbols'] if row['role'] == 'output']
        if len(inputs) != 1 or len(outputs) != 1 or inputs[0]['type'] != outputs[0]['type']:
            fail('CompositionSignature', 'The outer Function needs one free coordinate with the inner result type and Unit')
        coordinate = inputs[0]['id']
        prove_inner_image(owner, outer, inner, coordinate)
        output, = self.template['definition']['output_symbol_ids']
        self.template['definition'] = substitute_argument(outer['definition'], inner['definition'], coordinate, output)
        self.operation_digest = sha256(self.implementation.read_bytes()).hexdigest()


class StoredScalarComposition(Composition, SumOwner):
    def __init__(self, owner, source):
        refs = operand_references(source)
        citations = source['metadata']['references']
        if refs is None or len(citations) != len(refs) or source['definition']['binders']:
            fail('OperandSource', 'Stored composition requires two source citations and a capture-free scalar definition')
        instances = []
        for ref, citation in zip(refs, citations, strict=True):
            match = INSTANCE.fullmatch(citation.get('identifier', ''))
            if match is None or ref['id'] != citation.get('label'):
                fail('OperandIdentity', 'Both original Dataset and Function identities must match their ordered citations')
            instances.append(dict(instance_id=match[1], scientific_revision=int(match[2])))
        super().__init__(owner, refs, instances)
        self.operation_digest = sha256(self.implementation.read_bytes()).hexdigest()
