"""Compose original guarded piecewise branches through exact multiplication."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import copy, deepcopy
from hashlib import sha256
from pathlib import Path
import json
import re

from ast_function_semantics_v1 import encoded
from ast_function_v1 import fail
from definition_graph_v1 import DefinitionGraph
from piecewise_addition_v1 import (AND, BRANCH, MAX_PAIRS, ROOT, LivePiecewiseSum,
                                   _Owner, _new_node, _recipe, eligible)
from piecewise_function_source_v1 import PiecewiseFunction
from scalar_semantics_v1 import check_scalar


OPERATIONS = {
    'multiply': ('gxtxt.piecewise.pointwise-multiply.v1', ('left','right')),
    'scale': ('gxtxt.piecewise.scale.v1', ('source','factor')),
}
QUALIFIED_ADDITION_MANIFEST = '84ee7853001e6dd365df0bfaefe682657a9f6ce7d8037f78e30605f20adb8267'
MULTIPLY = 'gxtxt.math.arithmetic.multiply.v1'
LITERAL = 'gxtxt.math.literal.scalar.v1'
ARGUMENTS = 'Piecewise transform declaration'


def continued_addition(owner, inputs):
    manifests = {source['provider']['manifest_sha256'] for _, source, _, _ in inputs}
    if manifests == {QUALIFIED_ADDITION_MANIFEST}:
        # Check the exact previous operands with the original addition owner.
        # Its constructor independently rebinds the result to the installed declaration.
        admitted_owner = copy(owner)
        admitted_owner.binding = dict(owner.binding, manifest_sha256=QUALIFIED_ADDITION_MANIFEST)
        return LivePiecewiseSum(admitted_owner, inputs)
    return LivePiecewiseSum(owner, inputs)


def operand_references(source, mode):
    steps = source.get('provenance', {}).get('transformations', [])
    if not steps or steps[-1].get('operation_id') != OPERATIONS[mode][0]:
        return None
    refs = steps[-1].get('inputs', [])
    if len(refs) != (2 if mode=='multiply' else 1) or any(
            row['kind'] != 'canonical_dataset' or not row['id'] or not row['revision']
            or not re.fullmatch('[0-9a-f]{64}',row['content_sha256']) for row in refs):
        fail('OperandSource', 'The piecewise result lacks the exact canonical operands')
    return refs


def stored_options(source, mode):
    if mode == 'multiply':
        return {}
    references = source['metadata']['references']
    if not references:
        fail('OperandSource', 'The piecewise Scale factor lacks its source declaration')
    entry = references[-1]
    if entry['label'] != ARGUMENTS or not 1 <= len(entry['identifier']) <= 2048:
        fail('OperandSource', 'The piecewise Scale factor lacks its bounded source declaration')
    opts = json.loads(entry['identifier'])
    if type(opts) is not dict or set(opts) != {'factor'} or encoded(opts).decode() != entry['identifier']:
        fail('OperandSource', 'The stored piecewise Scale factor differs from its declaration')
    return opts


def _multiply(owner, left, right):
    if any(source['evaluation_policy']['assumptions'] for source in (left,right)):
        fail('OperandQualification','Qualified evaluation assumptions require a separate product rule')
    recipe = _recipe(owner,left,right)
    definition = recipe['definition']
    nodes = {row['id']:row for row in definition['nodes']}
    old_root = definition['root_node_id']
    root = nodes[old_root]
    for identity in root['children']:
        value = nodes[identity]['children'][1]
        nodes[value] = _new_node(owner,value,MULTIPLY,nodes[value]['children'])
    root_id = 'product'
    while root_id in nodes:
        root_id += '_'
    root['id'] = root_id
    definition['root_node_id'] = root_id
    definition['nodes'] = list(nodes.values())
    previous, = definition['output_symbol_ids']
    output = next(symbol for symbol in recipe['symbols'] if symbol['id'] == previous)
    used = {symbol[key] for symbol in recipe['symbols'] if symbol is not output for key in ('id','label')}
    label = 'product_value'
    while label in used:
        label += '_'
    output.update(id=label,label=label)
    definition['output_symbol_ids'] = [label]
    DefinitionGraph(definition['nodes'],root_id)
    return recipe


def _scale(owner, source, factor):
    scalar = check_scalar(factor)
    if scalar['kind'] not in ('integer','rational','decimal','binary32','binary64'):
        fail('PiecewiseScale','Scale requires a finite declared dimensionless real scalar')
    recipe = owner.recipe(source)
    policy = recipe['evaluation_policy']
    if recipe['scientific_assumptions'] or recipe['convergence']['claims'] or policy['assumptions'] or policy['finite_policies']:
        fail('OperandQualification','Qualified source claims require a separate Scale rule')
    definition = recipe['definition']
    nodes = {row['id']:row for row in definition['nodes']}
    root = nodes[definition['root_node_id']]
    def fresh(name):
        while name in nodes:
            name += '_'
        return name
    factor_id = fresh('scale_factor')
    nodes[factor_id] = _new_node(owner,factor_id,LITERAL,[],{'value':deepcopy(factor)})
    for index,identity in enumerate(dict.fromkeys(root['children'])):
        branch = nodes[identity]
        scaled = fresh(f'scale_branch_{index+1}')
        nodes[scaled] = _new_node(owner,scaled,MULTIPLY,[factor_id,branch['children'][1]])
        branch['children'][1] = scaled
    definition['nodes'] = list(nodes.values())
    DefinitionGraph(definition['nodes'],definition['root_node_id'])
    recipe['evaluation_policy']['operations'] = ['evaluate']
    precision = recipe['source_precision']
    if scalar['kind'] not in precision['representations']:
        precision['representations'].append(scalar['kind'])
    approximate_factor = scalar['kind'] in ('binary32','binary64') or (
        scalar['kind']=='decimal' and scalar['qualification']!='exact')
    if approximate_factor and precision['source_exactness']=='exact':
        precision['source_exactness']='mixed'
    return recipe


class _Transform(_Owner):
    def __init__(self, owner, references, instances, mode, options):
        super().__init__(owner,references,instances)
        self.mode, self.options = mode, deepcopy(options)
        self.operation = OPERATIONS[mode][0]
        self.operation_sha = sha256(Path(__file__).read_bytes()).hexdigest()

    def metadata(self,title):
        value = super().metadata(title)
        value['description'] = ('Product of two ordered piecewise Datasets on the shared domain.'
                                if self.mode=='multiply' else 'Dimensionless scaling of each original selected branch.')
        value['tags'] = ['piecewise',self.mode]
        if self.mode == 'scale':
            value['references'].append(dict(label=ARGUMENTS,identifier=encoded(self.options).decode()))
        return value

    def _provenance(self,source,definition_sha):
        value = super()._provenance(source,definition_sha)
        value['transformations'][-1]['operation_id'] = self.operation
        value['origin']['method_id'] = self.operation
        value['origin']['statement'] = ('The product uses both original first matching branches.'
                                       if self.mode=='multiply' else 'Scale preserves both original branch priority and the declared factor.')
        return value


class Live(_Transform):
    def __init__(self,owner,inputs,mode,options):
        sources, refs = [], []
        for admitted, source, ref, carrier in inputs:
            if (not isinstance(admitted,PiecewiseFunction) or source['unit_context'] != owner.unit_context
                    or not eligible(source,owner.binding['manifest_sha256']) or
                    type(carrier) is not bytes or sha256(carrier).hexdigest()!=ref['content_sha256']):
                fail('OperandSource','Use exact current eligible piecewise operands in the original Unit context')
            text = owner.codec._tcl.call('::GX::workspaceNative','mathematical_carrier_decode',carrier)
            if owner.codec.decode(str(text).encode('utf-8')) != source:
                fail('OperandSource','A piecewise carrier differs from its admitted source')
            admitted.validate(source)
            sources.append(source)
            refs.append(ref)
        super().__init__(owner,refs,[source['identity'] for source in sources],mode,options)
        self.template = (_multiply(owner,*sources) if mode=='multiply'
                         else _scale(owner,sources[0],options['factor']))

    def result(self,title):
        return self.construct(dict(self.template,metadata=self.metadata(title)))

    def validate(self,source):
        if self.recipe(source) != dict(self.template,metadata=self.metadata(source['metadata']['title'])):
            fail('ResultDefinition','The piecewise result differs from the original ordered operands and factor')
        return super().validate(source)


class Stored(_Transform):
    def __init__(self,owner,source,mode):
        refs = operand_references(source,mode)
        options = stored_options(source,mode)
        references = source['metadata']['references']
        if refs is None or len(references) != len(refs)+(mode=='scale'):
            fail('OperandIdentity','The piecewise result lacks the ordered operand citations')
        instances = []
        for ref,cite in zip(refs,references):
            match = re.fullmatch(r'urn:uuid:([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})#revision=([1-9][0-9]{0,18})',
                                 cite['identifier'])
            if match is None or cite['label'] != ref['id']:
                fail('OperandIdentity','The piecewise result lost its original operand identity')
            instances.append(dict(instance_id=match[1],scientific_revision=int(match[2])))
        super().__init__(owner,refs,instances,mode,options)
        definition=source['definition']
        nodes={row['id']:row for row in definition['nodes']}
        root=nodes[definition['root_node_id']]
        if (root['operator_id'] != ROOT or not 1 <= len(root['children']) <= MAX_PAIRS
                or source['evaluation_policy']['operations']!=['evaluate']):
            fail('ResultDefinition','The stored transformation requires bounded guarded value evaluation')
        if mode=='multiply' and root['attributes']['selection_policy']!='ordered_first_match':
            fail('ResultDefinition','The stored product lost its original ordering')
        for identity in root['children']:
            branch=nodes[identity]
            if branch['operator_id']!=BRANCH or len(branch['children'])!=2:
                fail('ResultDefinition','The stored transformation lost its guarded branch')
            guard,value=(nodes[child] for child in branch['children'])
            if value['operator_id']!=MULTIPLY or len(value['children'])!=2:
                fail('ResultDefinition','The stored transformation lost its branch multiplication')
            if mode=='multiply' and guard['operator_id']!=AND:
                fail('ResultDefinition','The stored product lost its original paired guard')
            if mode=='scale':
                factor=nodes[value['children'][0]]
                if factor['operator_id']!=LITERAL or factor['attributes']['value']!=options['factor']:
                    fail('ResultDefinition','The stored piecewise Scale factor changed')
