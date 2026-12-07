"""Retain canonical source identities and transformations for lexical Algebra results."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import re

from ast_function_semantics_v1 import encoded
from ast_function_v1 import AstFunction, fail
from ast_lexical_transforms_v1 import rename_symbol, substitute_coordinate
from finite_sum_source_v3 import FiniteSumFunction


OPERATIONS = {
    'rename': ('gxtxt.ast.rename-symbol.v1', ('source','symbol_id','new_symbol_id','label')),
    'substitute': ('gxtxt.ast.substitute-coordinate.v1', ('source','replacement','symbol_id')),
}
SCALAR = 'function.scalar_real_ast_v1'
FINITE = 'function.finite_sum_v1'
CITATION = 'Lexical transformation arguments'
SYMBOL_ID = re.compile(r'[A-Za-z][A-Za-z0-9_.:-]{0,127}')
INSTANCE = re.compile(r'urn:uuid:[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}#revision=[1-9][0-9]{0,18}')
DIGEST = hashlib.sha256(Path(__file__).with_name('ast_lexical_transforms_v1.py').read_bytes()).hexdigest()


def _options(mode, values):
    fields = set(OPERATIONS[mode][1]) - {'source','replacement'}
    if type(values) is not dict or set(values) != fields:
        fail('AlgebraInput', 'The lexical operation requires its declared arguments')
    for name in fields - {'label'}:
        if type(values[name]) is not str or not SYMBOL_ID.fullmatch(values[name]):
            fail('SymbolIdentity', 'Choose an exact declared mathematical Symbol ID')
    if 'label' in fields:
        label = values['label']
        if type(label) is not str or not label.strip() or len(label) > 256:
            fail('SymbolLabel', 'Supply a mathematical Symbol label of one to 256 characters')
    return deepcopy(values)


def operand_references(source, mode):
    operation = OPERATIONS[mode][0]
    steps = source['provenance']['transformations']
    selected = [step for step in steps if step['operation_id'] == operation]
    if not selected:
        # Preserve dispatch to the other supported operation or an ordinary source.
        # A source that still identifies this derivation must supply its exact step.
        origin = source['provenance'].get('origin', {})
        metadata = source['metadata']
        claims = origin.get('method_id') == operation or (
            metadata.get('tags') == ['algebra', mode] and any(
                citation.get('label') == CITATION for citation in metadata.get('references', [])))
        if claims:
            fail('OperandSource', 'The declared lexical derivation lost its final transformation')
        return None
    if len(selected) != 1 or selected[0] != steps[-1]:
        fail('OperandSource', 'The retained lexical result must identify its final transformation')
    refs = selected[0]['inputs']
    if len(refs) != (1 if mode == 'rename' else 2):
        fail('OperandSource', 'The lexical result has the wrong operand count')
    for ref in refs:
        _check_reference(ref)
    return refs


def _check_reference(ref):
    if (type(ref) is not dict or set(ref) != {'kind','id','revision','content_sha256'}
            or ref['kind'] != 'canonical_dataset' or type(ref['id']) is not str or not 1 <= len(ref['id']) <= 128
            or type(ref['revision']) is not str or not ref['revision'] or type(ref['content_sha256']) is not str
            or not re.fullmatch(r'[0-9a-f]{64}',ref['content_sha256'])):
        fail('OperandSource', 'The result requires each original Dataset ID, revision and carrier digest')


def stored_options(source, mode):
    citations = source['metadata']['references']
    if not citations or citations[-1]['label'] != CITATION:
        fail('OperandSource', 'The stored lexical result is missing its transformation arguments')
    value = citations[-1]['identifier']
    if type(value) is not str or len(value) > 2048:
        fail('OperandSource', 'The stored transformation arguments exceed their declaration')
    try:
        options = _options(mode, json.loads(value))
    except (TypeError, ValueError) as error:
        fail('OperandSource', str(error))
    if encoded(options).decode('utf-8') != value:
        fail('OperandSource', 'The transformation arguments must retain their canonical encoding')
    return options


class LexicalOperation:
    def __init__(self, owner, mode, options, refs, instances):
        super().__init__(owner.codec,owner.catalog,list(owner.rows.values()),owner.declaration,owner.authority,owner.framework)
        self.mode = mode
        self.options = _options(mode,options)
        self.references = deepcopy(refs)
        self.instances = tuple(instances)
        self.operation = OPERATIONS[mode][0]
        self.template = None

    def _metadata(self, title):
        citations = [dict(label=ref['id'],identifier=instance)
                     for ref,instance in zip(self.references,self.instances,strict=True)]
        citations.append(dict(label=CITATION,identifier=encoded(self.options).decode('utf-8')))
        statement = ('Rename one mathematical Symbol and preserve its lexical scope.' if self.mode == 'rename'
                     else 'Replace a free coordinate with the second Function expression within the proved domains.')
        return dict(title=title,description=statement,tags=['algebra',self.mode],references=citations,
                    origin=dict(kind='declared',sources=[],statement='Source-linked lexical Algebra operation.'))

    def _provenance(self, source, definition_sha):
        data = super()._provenance(source,definition_sha)
        statement = ('The original symbol and its renamed occurrences have the same mathematical role.'
                     if self.mode == 'rename' else 'The new expression is the exact capture-free substitution of the cited second operand into the first.')
        data['transformations'].append(dict(operation_id=self.operation,operation_version='1.0.0',
            implementation_sha256=DIGEST,inputs=deepcopy(self.references),
            result_definition_sha256=definition_sha,qualification='exact_identity'))
        data['origin'] = dict(kind='derived',method_id=self.operation,sources=deepcopy(self.references),statement=statement)
        return data

    def result(self, title):
        if self.template is None:
            fail('OperandSource', 'Construct the result from its original canonical operands')
        return self.construct(dict(self.template,metadata=self._metadata(title)))

    def validate(self, source):
        identity=source['identity']
        if identity['scientific_revision'] != 1 or any(
                ref.startswith('urn:uuid:'+identity['instance_id']+'#') for ref in self.instances):
            fail('ResultIdentity','The lexical result requires its own immutable scientific identity')
        expected=self._metadata(source['metadata']['title'])
        if source['metadata'] != expected:
            fail('ResultMetadata','The precise source references and transformation arguments must be retained')
        if self.template is not None and self.recipe(source) != dict(self.template,metadata=expected):
            fail('ResultDefinition','The derived definition differs from the original captured operands')
        if self.mode == 'rename':
            result=next((s for s in source['symbols'] if s['id']==self.options['new_symbol_id']),None)
            if (not result or result['role'] not in ('free_input','bound_variable','bound_index')
                    or result['label']!=self.options['label']):
                fail('ResultSymbol','The stored result lost the renamed mathematical Symbol')
        return super().validate(source)


class ScalarLexical(LexicalOperation, AstFunction):
    """Apply the original scalar construction and notation owners."""


class FiniteLexical(LexicalOperation, FiniteSumFunction):
    """Apply the original indexed construction, policy and notation owners."""


def _verifier(owner, mode, options, refs, instances):
    pid=owner.binding['provider_id']
    if pid == FINITE:
        return FiniteLexical(owner,mode,options,refs,instances)
    if pid == SCALAR:
        return ScalarLexical(owner,mode,options,refs,instances)
    fail('OperandFamily','This lexical operation requires a scalar AST or finite-sum result provider')



def _bind_derived_recipe(owner, admitted, recipe):
    """Bind only a new recipe after its immutable source has been admitted."""
    for binder in recipe['definition']['binders']:
        original, current = admitted.binder_rule, owner.binder_rule
        if (binder['rule'] != original
                or {key:value for key,value in original.items() if key != 'provider_source'} !=
                   {key:value for key,value in current.items() if key != 'provider_source'}
                or {key:value for key,value in original['provider_source'].items() if key != 'content_sha256'} !=
                   {key:value for key,value in current['provider_source'].items() if key != 'content_sha256'}):
            fail('BinderRule', 'The admitted lexical rule is incompatible with the current result provider')
        binder['rule'] = deepcopy(current)
    return recipe


def live(owner, inputs, mode, options):
    if len(inputs) != (1 if mode == 'rename' else 2):
        fail('OperandCount','Supply the original Function and any declared replacement Function')
    refs,instances=[],[]
    for i,(admitted,source,ref,carrier) in enumerate(inputs):
        _check_reference(ref)
        expected = owner.binding['provider_id'] if i == 0 else SCALAR
        if (source['provider']['provider_id'] != expected or source['unit_context'] != owner.unit_context
                or type(carrier) is not bytes or hashlib.sha256(carrier).hexdigest() != ref['content_sha256']):
            fail('OperandSource','Choose the original admitted Function with its current original Unit context and exact carrier')
        decoded=owner.codec._tcl.call('::GX::workspaceNative','mathematical_carrier_decode',carrier)
        if owner.codec.decode(str(decoded).encode('utf-8')) != source:
            fail('OperandSource','The mathematical source differs from its captured native carrier')
        admitted.validate(source)
        refs.append(ref)
        identity=source['identity']
        instances.append(f"urn:uuid:{identity['instance_id']}#revision={identity['scientific_revision']}")
    result=_verifier(owner,mode,options,refs,instances)
    source=inputs[0][1]
    if mode == 'rename':
        result.template=rename_symbol(owner.recipe(source),options['symbol_id'],options['new_symbol_id'],options['label'])
    else:
        result.template=substitute_coordinate(owner,source,inputs[1][1],options['symbol_id'])
    result.template=_bind_derived_recipe(owner,inputs[0][0],result.template)
    return result


def stored(owner, source, mode):
    refs=operand_references(source,mode)
    options=stored_options(source,mode)
    citations=source['metadata']['references'][:-1]
    if refs is None or len(refs)!=len(citations):
        fail('OperandSource','Each retained operand needs its original scientific identity')
    for ref,citation in zip(refs,citations,strict=True):
        if ref['id']!=citation['label'] or not INSTANCE.fullmatch(citation['identifier']):
            fail('OperandSource','The stored Dataset and Function identities differ from the original citations')
    return _verifier(owner,mode,options,refs,[c['identifier'] for c in citations])
