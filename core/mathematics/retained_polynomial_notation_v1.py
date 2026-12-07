"""Fresh C03v4 for the complete fixed retained-polynomial source profile.

This is an actual typed C03 tree and its matching safe LaTeX, not a renamed
internal layout plan. All current Parameters and original state fields remain
addressable. The original scalar/escaping owners retain their representation
and budget rules; scientific and publication authority stays with the caller.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import hashlib
from pathlib import Path

from notation_compiler_v1 import Compiler, symbol_tex, text_tex
from ordered_scalar_v1 import OrderedRealContext

SERIALIZER = 'gxtxt.retained-polynomial.notation.v1'
VERSION = '1.0.0'


class _Tree:
    def __init__(self, owner, source, state, proof):
        self.owner,self.source,self.state,self.proof=owner,source,state,proof
        self.nodes=[];self.text_bytes=0
        self.order=OrderedRealContext()
        self.formatter=Compiler(owner.codec,owner.framework)
        self.root_anchor={'kind':'definition_node','node_id':'poly.retained',
                          'root_node_id':'poly.retained','child_path':[]}
        self.symbols={r['id']:r for r in source['symbols']}

    def node(self, kind, content, primary, latex, linear, contexts=()):
        from retained_polynomial_function_v1 import fail
        self.text_bytes+=len(latex.encode('utf-8'))+len(linear.encode('utf-8'))
        if len(self.nodes)>=8192 or self.text_bytes>2097152 or len(latex.encode('utf-8'))>262144:
            fail('NotationBudget','Retained notation exceeds original occurrence/text ceilings')
        node={'id':'n'+str(len(self.nodes)),'kind':kind,'content':content,
              'primary_source':deepcopy(primary),'context_sources':deepcopy(list(contexts))}
        self.nodes.append(node)
        return node['id'],latex,linear

    def symbol(self, identity):
        return self.node('symbol',{'symbol_id':identity},{'kind':'symbol','symbol_id':identity},
                         symbol_tex(self.symbols[identity]['label']),self.symbols[identity]['label'])

    def operator(self, glyph):
        return self.node('operator',{'glyph':glyph},self.root_anchor,
            {'+':'+','−':'-','=':'=','·':r'\cdot',',':','}[glyph],glyph)

    def row(self, children, primary=None, contexts=()):
        return self.node('row',{'items':[r[0] for r in children]},primary or self.root_anchor,
                         ' '.join(r[1] for r in children),' '.join(r[2] for r in children),contexts)

    def text(self, value, primary, contexts=()):
        return self.node('text',{'text':value,'role':'qualification'},primary,text_tex(value),value,contexts)

    def literal(self, field, index=0, *, parameter=None):
        target=self.owner.target(self.state,field,index)
        value=self.state.select(target).finite_scalar()
        contexts=[]
        if parameter:
            contexts=[{'kind':'parameter_component','symbol_id':parameter,'component_id':parameter},
                      {'kind':'symbol_unit','symbol_id':parameter,'logical_flat_index':0}]
        if value['kind']=='binary64':
            fraction=self.order.value(value)
            exact=({'kind':'integer','decimal':str(fraction.numerator)} if fraction.denominator==1 else
                   {'kind':'rational','numerator':str(fraction.numerator),'denominator':str(fraction.denominator)})
            latex,linear=self.formatter._scalar_text(exact)
            if value['bits']=='8000000000000000':latex=linear='-0'
        else:latex,linear=self.formatter._scalar_text(value)
        return self.node('literal',{'value':value},target,latex,linear,contexts)

    def normalized(self):
        numerator=self.row([self.symbol('x'),self.operator('−'),self.literal('x_center',parameter='center')])
        denominator=self.literal('x_scale',parameter='scale')
        fraction=self.node('fraction',{'numerator_id':numerator[0],'denominator_id':denominator[0]},
            self.root_anchor,r'\frac{'+numerator[1]+'}{'+denominator[1]+'}',
            '('+numerator[2]+')/('+denominator[2]+')')
        return self.node('delimited',{'body_id':fraction[0],'delimiter':'parentheses'},self.root_anchor,
                         r'\left('+fraction[1]+r'\right)','('+fraction[2]+')')

    def expression(self):
        result=[]
        for index in range(self.proof.degree+1):
            if index:result.append(self.operator('+'))
            result.append(self.literal('scaled_coefficients',index,parameter='q.'+str(index)))
            exponent=self.proof.degree-index
            if exponent:
                result.append(self.operator('·'))
                base=self.normalized()
                power=self.node('literal',{'value':{'kind':'integer','decimal':str(exponent)}},
                    self.root_anchor,str(exponent),str(exponent),
                    [self.owner.target(self.state,'degree',0),
                     {'kind':'parameter_component','symbol_id':'q.'+str(index),'component_id':'q.'+str(index)}])
                result.append(self.node('scripts',{'base_id':base[0],'superscript_id':power[0]},
                    self.root_anchor,'{'+base[1]+'}^{'+power[1]+'}',base[2]+'^'+power[2]))
        return self.row(result)

    def state_vector(self, field):
        anchor=self.owner.target(self.state,field)
        leaf=self.state.select(anchor);descriptor=self.state.block_descriptor(leaf['block_id'])
        rows,cols=descriptor['shape'];cells=[];latex=[];linear=[]
        for row in range(rows):
            parts=[self.literal(field,row*cols+col) for col in range(cols)]
            cells.append([p[0] for p in parts]);latex.append('&'.join(p[1] for p in parts))
            linear.append('['+','.join(p[2] for p in parts)+']')
        return self.node('matrix',{'row_count':rows,'column_count':cols,'cells':cells},anchor,
            r'\begin{bmatrix}'+r'\\'.join(latex)+r'\end{bmatrix}','['+','.join(linear)+']')

    def build(self):
        pairs=[(self.symbol('y'),self.expression())]
        for row in self.source['parameters']:
            identity=row['symbol_id']
            if identity.startswith('q.'):
                value=self.literal('scaled_coefficients',int(identity.split('.')[1]),parameter=identity)
            else:value=self.literal('x_center' if identity=='center' else 'x_scale',parameter=identity)
            pairs.append((self.symbol(identity),value))
        for field,label in [('coefficients','validated derived physical coefficients'),
                            ('scaled_coefficients','current scaled coefficients')]:
            anchor=self.owner.target(self.state,field)
            pairs.append((self.text(label,anchor),self.state_vector(field)))
        degree_anchor=self.owner.target(self.state,'degree',0)
        pairs.append((self.text('retained coefficient order',degree_anchor),self.literal('degree')))
        for field in ('kind','scaling'):
            anchor=self.owner.target(self.state,field);leaf=self.state.select(anchor)
            value=self.state.block_bytes(leaf['block_id']).decode('utf-8')
            pairs.append((self.text(field,anchor),self.text(value,anchor)))
        for slot in ('definition','admitted_evaluation','requested_query_or_sample'):
            domain=self.source['domains'][slot];interval=domain['representation']['regions'][0]['intervals'][0]
            anchor={'kind':'domain','domain_id':domain['domain_id']}
            left=self.formatter._scalar_text(interval['lower']['value'])
            right=self.formatter._scalar_text(interval['upper']['value'])
            text=slot+' closed support ['+left[1]+', '+right[1]+']; declared, not training coverage'
            pairs.append((self.text(slot,anchor),self.text(text,anchor)))
        status_anchor={'kind':'metadata','section':'scientific_status','pointer':''}
        pairs.append((self.text('scientific status',status_anchor),self.text('Declared retained numerical model; not evaluated; no accepted fit.',status_anchor)))
        precision_anchor={'kind':'metadata','section':'scientific_status','pointer':'/source_precision'}
        pairs.append((self.text('source precision',precision_anchor),self.text('Original binary64 bits; displayed numbers are exact stored values, not physical exactness or evaluation accuracy.',precision_anchor)))
        infer_anchor={'kind':'metadata','section':'inference','pointer':''}
        pairs.append((self.text('inference',infer_anchor),self.text('Not applicable; no observations or covariance.',infer_anchor)))
        unit_anchor={'kind':'symbol_unit','symbol_id':'x','logical_flat_index':0}
        pairs.append((self.text('quantity context',unit_anchor),self.text('Dimensionless Unit 1; complete current original Unit Registry context.',unit_anchor)))
        identities=self.owner.projections(self.source)
        root=self.node('aligned',{'rows':[{'left_id':left[0],'relation':'=','right_id':right[0]} for left,right in pairs]},
            self.root_anchor,r'\begin{aligned}'+r'\\'.join(left[1]+'&='+right[1] for left,right in pairs)+r'\end{aligned}',
            '; '.join(left[2]+' = '+right[2] for left,right in pairs))
        return {'schema':'gxtxt.mathematical.notation.proposal.v4',
            'source_definition_sha256':identities['source_definition_sha256'],
            'source_projection_id':identities['source_projection_id'],'source_view_sha256':identities['source_view_sha256'],
            'serializer':{'id':SERIALIZER,'version':VERSION,
                          'implementation_sha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest()},
            'root_id':root[0],'nodes':self.nodes,'linear_text':root[2],
            'latex':{'inline':root[1],'display':root[1],'packages':['amsmath','amssymb']},
            'qualification':'Current stored binary64 model values; powers are derived as retained degree minus the coefficient ordinal; declared support; original Numeric evaluation remains approximate and separately guarded.',
            'assumptions':[],'layout_budget':{'max_occurrences':8192,'max_input_text_scalars':262144,
                'max_shaped_glyphs':262144,'max_primitives':262144}}


def serialize(owner, source, state, proof):
    from retained_polynomial_function_v1 import NOTATION, encoded
    notation=_Tree(owner,source,state,proof).build()
    owner.catalog.validate_document(encoded(notation),NOTATION,owner.rows[NOTATION]['sha256'])
    return notation
