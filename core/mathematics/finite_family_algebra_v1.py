"""Build and revalidate finite Algebra results from canonical source operands."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import hashlib
import json
from pathlib import Path

from ast_function_semantics_v1 import encoded
from finite_family_transforms_v1 import combine, reindex, scale
from finite_polynomial_program_v1 import fail
from finite_sum_source_v3 import FiniteSumFunction, VERSION


OPERATIONS = {
    'combine': ('gxtxt.finite-family.combine.v1', ('left','right')),
    'scale': ('gxtxt.finite-family.scale.v1', ('source','factor')),
    'reindex': ('gxtxt.finite-family.reindex.v1', ('source','factor','offset')),
}
DIGEST = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
ARGUMENTS_LABEL = 'Finite transform declaration'


def operand_references(source, mode):
    operation,_ = OPERATIONS[mode]
    rows = [row for row in source['provenance']['transformations'] if row['operation_id']==operation]
    if not rows:
        return None
    if len(rows)!=1:
        fail('OperandSource','A finite result must bind a single finite transformation')
    refs = rows[0]['inputs']
    if (len(refs)!=(2 if mode=='combine' else 1)
            or any(ref.get('kind')!='canonical_dataset' for ref in refs)):
        fail('OperandSource','The finite transformation has the wrong canonical operand declarations')
    return refs


def stored_options(source, mode):
    references = source['metadata']['references']
    if not references or references[-1]['label']!=ARGUMENTS_LABEL:
        fail('OperandSource','A finite result must retain the actual transformation arguments')
    value=references[-1]['identifier']
    if not 1<=len(value)<=2048:
        fail('OperandSource','The finite transformation arguments exceed their source limit')
    try:
        declared=json.loads(value)
    except ValueError as error:
        fail('OperandSource',str(error))
    expected = set(OPERATIONS[mode][1]) - {'left','right','source'}
    if type(declared) is not dict or set(declared)!=expected or encoded(declared).decode()!=value:
        fail('OperandSource','The finite transformation arguments differ from the exact declaration')
    return declared


class FiniteFamilyOwner(FiniteSumFunction):
    def __init__(self, owner, mode, options, references, instances):
        super().__init__(owner.codec,owner.catalog,list(owner.rows.values()),owner.declaration,owner.authority,owner.framework)
        self.mode=mode
        self.options=deepcopy(options)
        self.references=deepcopy(references)
        self.instances=deepcopy(instances)
        self.operation=OPERATIONS[mode][0]

    def _metadata(self, title):
        citations=[dict(label=ref['id'],identifier=instance)
                   for ref,instance in zip(self.references,self.instances,strict=True)]
        citations.append(dict(label=ARGUMENTS_LABEL,identifier=encoded(self.options).decode()))
        description = {
            'combine':'Add corresponding source terms in their shared declared traversal. No floating reassociation is implied.',
            'scale':'Scale each source term by the declared dimensionless factor before ordered accumulation.',
            'reindex':'Change the integer coordinate of every term while retaining its source association and visit order.',
        }[self.mode]
        return dict(title=title,description=description,tags=['finite',self.mode],references=citations,
                    origin=dict(kind='declared',sources=[],statement='Bounded finite Algebra result.'))

    def _provenance(self, source, definition_sha):
        value=super()._provenance(source,definition_sha)
        value['transformations'].append(dict(operation_id=self.operation,operation_version=VERSION,
            implementation_sha256=DIGEST,inputs=deepcopy(self.references),
            result_definition_sha256=definition_sha,qualification='exact_identity'))
        value['origin']=dict(kind='derived',method_id=self.operation,sources=deepcopy(self.references),
                             statement='Retain the original operands and exact term transformation.')
        return value

    def validate(self, source):
        if source['identity']['scientific_revision']!=1 or any(
                citation.startswith('urn:uuid:'+source['identity']['instance_id']+'#') for citation in self.instances):
            fail('ResultIdentity','A finite transform needs its own original result identity')
        if source['metadata']!=self._metadata(source['metadata']['title']):
            fail('ResultMetadata','A finite result must retain its canonical operand and argument citations')
        return super().validate(source)


class Live(FiniteFamilyOwner):
    def __init__(self, owner, operands, mode, options):
        templates, references, citations = [], [], []
        for admitted, source, ref, carrier in operands:
            if (not isinstance(admitted,FiniteSumFunction) or source['unit_context']!=owner.unit_context
                    or ref.get('kind')!='canonical_dataset' or type(carrier) is not bytes
                    or hashlib.sha256(carrier).hexdigest()!=ref.get('content_sha256')):
                fail('OperandSource','Use the admitted original finite operands and physical Unit context')
            raw=owner.codec._tcl.call('::GX::workspaceNative','mathematical_carrier_decode',carrier)
            if owner.codec.decode(str(raw).encode())!=source:
                fail('OperandSource','The complete finite carrier differs from its admitted original source')
            admitted.validate(source)
            template=admitted.recipe(source)
            template['definition']['binders'][0]['rule']=deepcopy(owner.binder_rule)
            templates.append(template)
            references.append(ref)
            identity=source['identity']
            citations.append('urn:uuid:'+identity['instance_id']+'#revision='+str(identity['scientific_revision']))
        super().__init__(owner,mode,options,references,citations)
        pins={key.split('urn:gxtxt:p012:proposal:operator:')[1].removesuffix(':v1').replace('-', '.'):row['sha256']
              for key,row in owner.rows.items() if key.startswith('urn:gxtxt:p012:proposal:operator:')}
        pins={'gxtxt.math.'+key+'.v1':value for key,value in pins.items()}
        if mode=='combine':
            self.template=combine(*templates,pins)
        elif mode=='scale':
            self.template=scale(templates[0],options['factor'],pins)
        else:
            self.template=reindex(templates[0],options['factor'],options['offset'],pins)

    def result(self,title):
        return self.construct(dict(self.template,metadata=self._metadata(title)))

    def validate(self,source):
        if self.recipe(source)!=dict(self.template,metadata=self._metadata(source['metadata']['title'])):
            fail('ResultDefinition','The finite result differs from the actual original operands and transform')
        return super().validate(source)


def stored(owner, source, mode):
    refs=operand_references(source,mode)
    options=stored_options(source,mode)
    citations=source['metadata']['references'][:-1]
    if len(citations)!=len(refs) or any(citation['label']!=ref['id'] or
            not citation['identifier'].startswith('urn:uuid:') for citation,ref in zip(citations,refs,strict=True)):
        fail('OperandSource','The stored finite result must cite each original operand identity')
    return FiniteFamilyOwner(owner,mode,options,refs,[citation['identifier'] for citation in citations])
