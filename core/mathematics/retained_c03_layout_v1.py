"""Closed presentation adapter for a qualified retained C02/C03 source pair.

Callers must first obtain the source through the original complete-function
admission owner and retain its exact bytes/lifetime. This formatter checks its
own correspondence and budgets; it grants no mathematical or access authority.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import hashlib
import json
from pathlib import Path

from ordered_scalar_v1 import OrderedRealContext
from formula_layout_v1 import fail

ADAPTER = 'gxtxt.retained-c03.layout-adapter.v1'
SCHEMA = 'gxtxt.mathematics.retained-presentation-plan.v1'


def prepare(source, identities, codec, framework):
    """Derive edges/text from actual C03 content, never parse its LaTeX."""
    framework=Path(framework)
    if type(source) is not dict or source.get('schema')!='gxtxt.mathematical.function.proposal.v4':
        fail('RetainedSource','Expected a qualified complete retained function')
    if type(identities) is not dict or set(identities)!={'object_schema_id','source_definition_sha256',
            'source_metadata_sha256','source_view_sha256','source_projection_id','mathematical_admission'}:
        fail('RetainedSource','Expected the original complete source identities')
    raw=json.dumps(source,ensure_ascii=False,separators=(',',':'),allow_nan=False).encode('utf-8')
    if len(raw)>16777216:fail('WorkLimit','Retained source exceeds the original carrier budget')
    projector=framework/'core/mathematics/source_projection_v1.tcl'
    codec._tcl.call('source',str(projector))
    projected=codec._tcl.call('::GX::MathematicalSource::project',raw,'urn:gxtxt:p012:proposal:c02-object:v4')
    for key in ('source_definition_sha256','source_metadata_sha256','source_view_sha256','source_projection_id'):
        actual=str(codec._tcl.call('dict','get',projected,key))
        if identities[key]!=actual:fail('RetainedSource','Retained source differs from its qualified projection')
    if identities['object_schema_id']!='urn:gxtxt:p012:proposal:c02-object:v4':
        fail('RetainedSource','Unsupported complete-function schema')
    notation=source.get('notation',{})
    serializer=notation.get('serializer',{})
    expected=hashlib.sha256((framework/'core/mathematics/retained_polynomial_notation_v1.py').read_bytes()).hexdigest()
    if (notation.get('schema')!='gxtxt.mathematical.notation.proposal.v4' or
            serializer!={'id':'gxtxt.retained-polynomial.notation.v1','version':'1.0.0','implementation_sha256':expected}):
        fail('RetainedSerializer','Retained notation requires its actual installed serializer identity')
    for key in ('source_definition_sha256','source_view_sha256','source_projection_id'):
        if notation.get(key)!=identities[key]:fail('RetainedSource','C03 source identities differ from the complete source')
    nodes=notation.get('nodes')
    if type(nodes) is not list or not 1<=len(nodes)<=8192:
        fail('WorkLimit','Retained notation exceeds the original occurrence budget')
    symbols={}
    for symbol in source.get('symbols',[]):
        if type(symbol) is not dict or type(symbol.get('id')) is not str or type(symbol.get('label')) is not str:
            fail('RetainedSymbol','Expected actual current symbol identities and labels')
        if symbol['id'] in symbols:fail('RetainedSymbol','Duplicate retained symbol identity')
        symbols[symbol['id']]=symbol['label']
    adapted={};original={};order=OrderedRealContext();text_bytes=0
    for node in nodes:
        if type(node) is not dict or set(node)!={'id','kind','content','primary_source','context_sources'}:
            fail('RetainedNode','Unexpected retained notation fields')
        identity=node['id'];kind=node['kind'];content=node['content']
        if type(identity) is not str or not identity or len(identity)>128 or identity in adapted or type(content) is not dict:
            fail('RetainedNode','Retained occurrence identities must be unique and bounded')
        if (type(node['primary_source']) is not dict or type(node['context_sources']) is not list or
                len(node['context_sources'])>32):fail('RetainedAnchor','Invalid retained source anchors')
        if len(json.dumps([node['primary_source'],node['context_sources']],ensure_ascii=False).encode())>16384:
            fail('WorkLimit','Retained occurrence anchors exceed their budget')
        children=[];display=deepcopy(content)
        if kind=='symbol':
            if set(content)!={'symbol_id'} or content['symbol_id'] not in symbols:fail('RetainedSymbol','Retained symbol is absent')
            display['label']=symbols[content['symbol_id']]
        elif kind=='literal':
            if set(content)!={'value'} or content['value'].get('kind') not in ('integer','rational','binary64'):
                fail('RetainedScalar','This retained scalar has no exact formatter')
            value=content['value'];fraction=order.value(value)
            display['exact_display']={'numerator':str(fraction.numerator),'denominator':str(fraction.denominator),
                                     'negative_zero':value.get('kind')=='binary64' and value.get('bits')=='8000000000000000'}
        elif kind=='operator':
            if set(content)!={'glyph'} or content['glyph'] not in ('+','−','=','·',','):
                fail('RetainedOperator','Unsupported retained operator glyph')
        elif kind=='text':
            if set(content)!={'text','role'} or content['role']!='qualification' or type(content['text']) is not str:
                fail('RetainedText','Expected literal retained qualification text')
        elif kind=='row':
            if set(content)!={'items'} or type(content['items']) is not list:fail('RetainedEdge','Invalid retained row')
            children=content['items']
        elif kind=='fraction':
            if set(content)!={'numerator_id','denominator_id'}:fail('RetainedEdge','Invalid retained fraction')
            children=[content['numerator_id'],content['denominator_id']]
        elif kind=='delimited':
            if set(content)!={'body_id','delimiter'} or content['delimiter']!='parentheses':fail('RetainedEdge','Unsupported retained delimiter')
            children=[content['body_id']]
        elif kind=='scripts':
            if set(content)!={'base_id','superscript_id'}:fail('RetainedEdge','Invalid retained scripts')
            children=[content['base_id'],content['superscript_id']]
        elif kind=='aligned':
            if set(content)!={'rows'} or type(content['rows']) is not list or not 1<=len(content['rows'])<=128:
                fail('RetainedEdge','Invalid retained aligned rows')
            for row in content['rows']:
                if type(row) is not dict or set(row)!={'left_id','relation','right_id'} or row['relation']!='=':
                    fail('RetainedEdge','Unsupported retained aligned relation')
                children.extend([row['left_id'],row['right_id']])
        elif kind=='matrix':
            if (set(content)!={'row_count','column_count','cells'} or
                    any(type(content[k]) is not int or not 1<=content[k]<=128 for k in ('row_count','column_count')) or
                    type(content['cells']) is not list or len(content['cells'])!=content['row_count']):
                fail('RetainedEdge','Invalid retained matrix shape')
            for row in content['cells']:
                if type(row) is not list or len(row)!=content['column_count']:fail('RetainedEdge','Retained matrix row differs from its shape')
                children.extend(row)
        else:fail('RetainedNode','This retained notation kind has no presentation formatter')
        # The retained degree63 expression has253 expanded children. Its own
        # bounded profile supports256; the legacy generated-plan cap stays128.
        if len(children)>256 or any(type(n) is not str for n in children):fail('WorkLimit','Retained child list exceeds its256-child profile')
        adapted[identity]=dict(id=identity,kind='retained_'+kind,content=display,children=list(children),
            primary_source=deepcopy(node['primary_source']),context_sources=deepcopy(node['context_sources']))
        original[identity]=node
    root=notation.get('root_id');visiting=set();visited=set()
    def linear(identity,depth=0):
        nonlocal text_bytes
        if depth>64:fail('WorkLimit','Retained notation exceeds depth64')
        if identity not in adapted or identity in visiting or identity in visited:
            fail('RetainedEdge','Retained notation has an absent, cyclic or repeated occurrence')
        visiting.add(identity);node=adapted[identity];kind=original[identity]['kind'];content=node['content']
        values=[linear(child,depth+1) for child in node['children']]
        if kind=='symbol':text=content['label']
        elif kind=='literal':
            display=content['exact_display'];a,b=display['numerator'],display['denominator']
            text='-0' if display['negative_zero'] else a if b=='1' else a+'/'+b
        elif kind=='operator':text=content['glyph']
        elif kind=='text':text=content['text']
        elif kind=='row':text=' '.join(values)
        elif kind=='fraction':text='('+values[0]+')/('+values[1]+')'
        elif kind=='delimited':text='('+values[0]+')'
        elif kind=='scripts':text=values[0]+'^'+values[1]
        elif kind=='aligned':text='; '.join(values[i]+' = '+values[i+1] for i in range(0,len(values),2))
        else:
            columns=content['column_count']
            text='['+','.join('['+','.join(values[i:i+columns])+']' for i in range(0,len(values),columns))+']'
        size=len(text.encode('utf-8'));text_bytes+=size
        if size>262144 or text_bytes>2097152:fail('WorkLimit','Retained accessible text exceeds original budgets')
        node['linear']=text;visiting.remove(identity);visited.add(identity)
        return text
    text=linear(root)
    if len(visited)!=len(adapted) or text!=notation.get('linear_text'):
        fail('RetainedCorrespondence','Retained presentation must preserve every occurrence and exact original accessible text')
    latex=notation.get('latex',{}).get('display')
    if type(latex) is not str or len(latex.encode('utf-8'))>262144:fail('WorkLimit','Retained LaTeX exceeds its original budget')
    return dict(schema=SCHEMA,nodes=list(adapted.values()),root_id=root,linear=text,latex=latex,
        source_identities=deepcopy(identities),notation_source=dict(schema=notation['schema'],serializer=deepcopy(serializer),
            adapter=dict(id=ADAPTER,implementation_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest())))
