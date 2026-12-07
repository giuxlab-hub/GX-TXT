"""Typed presentation of an already admitted AST Function C02/C03 pair.

Derive every display edge from the actual notation content. Do not parse TeX,
execute expressions, admit mathematics or replace the original read owner.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import hashlib
import json
from pathlib import Path

from formula_layout_v1 import fail
from notation_compiler_v1 import Compiler

ADAPTER = 'gxtxt.ast-c03.layout-adapter.v1'
SCHEMA = 'gxtxt.mathematics.ast-presentation-plan.v1'
NAMES = {'gxtxt.math.function.'+name+'.v1': name
         for name in ('sin', 'cos', 'tan', 'exp', 'log', 'log10')}


def prepare(source, identities, codec, framework):
    """Check presentation correspondence; the caller retains scientific custody."""
    framework = Path(framework)
    if (type(source) is not dict or source.get('schema') != 'gxtxt.mathematical.function.proposal.v4'
            or source.get('definition', {}).get('kind') != 'expression_ast'):
        fail('AstSource', 'Expected an admitted complete AST Function')
    fields = {'object_schema_id', 'source_definition_sha256', 'source_metadata_sha256',
              'source_view_sha256', 'source_projection_id', 'mathematical_admission'}
    if type(identities) is not dict or set(identities) != fields:
        fail('AstSource', 'Expected the original complete source identities')
    if identities['object_schema_id'] != 'urn:gxtxt:p012:proposal:c02-object:v4':
        fail('AstSource', 'Unsupported complete Function schema')
    raw = json.dumps(source, ensure_ascii=False, separators=(',', ':'), allow_nan=False).encode('utf-8')
    if len(raw) > 16777216:
        fail('WorkLimit', 'AST source exceeds the original carrier profile')
    codec._tcl.call('source', str(framework/'core/mathematics/source_projection_v1.tcl'))
    projected = codec._tcl.call('::GX::MathematicalSource::project', raw, identities['object_schema_id'])
    for key in fields - {'object_schema_id', 'mathematical_admission'}:
        if identities[key] != str(codec._tcl.call('dict', 'get', projected, key)):
            fail('AstSource', 'AST presentation differs from its admitted source projection')
    notation = source['notation']
    serializer = notation.get('serializer', {})
    expected = dict(id='gxtxt.ast-indexed-function.notation.v1', version='1.0.0',
        implementation_sha256=hashlib.sha256((framework/'core/mathematics/ast_indexed_notation_v1.py').read_bytes()).hexdigest())
    if notation.get('schema') != 'gxtxt.mathematical.notation.proposal.v4' or serializer != expected:
        fail('AstSerializer', 'AST notation requires its actual installed serializer')
    for key in ('source_definition_sha256', 'source_view_sha256', 'source_projection_id'):
        if notation.get(key) != identities[key]:
            fail('AstSource', 'C03 source identities differ from the complete source')
    nodes = notation.get('nodes')
    if type(nodes) is not list or not 1 <= len(nodes) <= 8192:
        fail('WorkLimit', 'AST notation exceeds the original occurrence profile')
    symbols = {row['id']: row for row in source['symbols']}
    if len(symbols) != len(source['symbols']):
        fail('AstSymbol', 'AST Symbol identities must be unique')
    labels = {}
    for identity, symbol in symbols.items():
        labels.setdefault(symbol['label'], set()).add(identity)
    collisions = {label for label, ids in labels.items() if len(ids) > 1}
    definition = {row['id']: row for row in source['definition']['nodes']}
    formatter = Compiler(codec, framework)
    root = notation.get('root_id')
    adapted = {}
    for node in nodes:
        if type(node) is not dict or set(node) != {'id', 'kind', 'content', 'primary_source', 'context_sources'}:
            fail('AstNode', 'Unexpected AST notation fields')
        identity, kind, content = node['id'], node['kind'], node['content']
        if (type(identity) is not str or not identity or len(identity) > 128 or identity in adapted
                or type(content) is not dict or type(node['primary_source']) is not dict
                or type(node['context_sources']) is not list or len(node['context_sources']) > 32):
            fail('AstNode', 'AST occurrence identities and source anchors must be bounded')
        if len(json.dumps([node['primary_source'], node['context_sources']], ensure_ascii=False).encode()) > 16384:
            fail('WorkLimit', 'AST occurrence source anchors exceed their budget')
        display = deepcopy(content)
        children = []
        if kind == 'symbol':
            if set(content) != {'symbol_id'} or content['symbol_id'] not in symbols:
                fail('AstSymbol', 'AST notation references an absent Symbol')
            display['label'] = symbols[content['symbol_id']]['label']
        elif kind == 'literal':
            if set(content) != {'value'} or content['value'].get('kind') not in ('integer', 'rational', 'decimal', 'binary32', 'binary64'):
                fail('AstScalar', 'This AST scalar requires another typed formatter')
            display['scalar_text'] = formatter._scalar_text(content['value'])[1]
        elif kind == 'operator':
            if set(content) != {'glyph'} or content['glyph'] not in ('+', '−', '=', '·', '≠', '<', '≤', '>', '≥', '∧', '∨', '∞'):
                fail('AstOperator', 'Unsupported AST operator glyph')
        elif kind == 'operator_name':
            if set(content) != {'operator_id'} or content['operator_id'] not in NAMES:
                fail('AstOperator', 'Unsupported exact AST function operator')
            display['name'] = NAMES[content['operator_id']]
        elif kind == 'text':
            if (set(content) != {'text', 'role'} or type(content['text']) is not str or not content['text']
                    or content['role'] not in ('qualification', 'source_label', 'condition_label')):
                fail('AstText', 'Expected literal typed AST text')
        elif kind == 'row':
            if set(content) != {'items'} or type(content['items']) is not list or not content['items']:
                fail('AstEdge', 'Invalid AST row')
            children = content['items']
            display['document_root'] = identity == root
            display['wrap_tokens'] = node['primary_source'].get('kind') in ('metadata', 'definition_field', 'domain', 'binder')
        elif kind == 'fraction':
            if set(content) != {'numerator_id', 'denominator_id'}:
                fail('AstEdge', 'Invalid AST fraction')
            children = [content['numerator_id'], content['denominator_id']]
        elif kind == 'scripts':
            if set(content) not in ({'base_id', 'superscript_id'}, {'base_id', 'subscript_id'}):
                fail('AstEdge', 'Invalid AST script')
            script = 'subscript_id' if 'subscript_id' in content else 'superscript_id'
            children = [content['base_id'], content[script]]
        elif kind == 'delimited':
            if set(content) != {'body_id', 'delimiter'} or content['delimiter'] not in ('parentheses', 'absolute'):
                fail('AstEdge', 'Unsupported AST delimiters')
            children = [content['body_id']]
        elif kind == 'radical':
            if set(content) != {'radicand_id'}:
                fail('AstEdge', 'Invalid AST radical')
            children = [content['radicand_id']]
        elif kind == 'application':
            if (set(content) != {'function_id', 'arguments'} or type(content['arguments']) is not list
                    or not 1 <= len(content['arguments']) <= 128):
                fail('AstEdge', 'Invalid AST application')
            children = [content['function_id'], *content['arguments']]
        elif kind == 'aligned':
            if set(content) != {'rows'} or type(content['rows']) is not list or not 1 <= len(content['rows']) <= 128:
                fail('AstEdge', 'Invalid AST aligned rows')
            for row in content['rows']:
                if type(row) is not dict or set(row) != {'left_id', 'relation', 'right_id'} or row['relation'] != '=':
                    fail('AstEdge', 'Unsupported AST aligned relation')
                children.extend([row['left_id'], row['right_id']])
            display['definition_equation'] = node['primary_source'] == dict(kind='definition_node',
                node_id=source['definition']['root_node_id'], root_node_id=source['definition']['root_node_id'], child_path=[])
        elif kind == 'sum':
            if set(content) != {'binder_id', 'body_id', 'index_symbol_id', 'lower_id', 'upper_id'}:
                fail('AstEdge', 'Invalid AST summation')
            if content['index_symbol_id'] not in symbols:
                fail('AstSymbol', 'Summation index Symbol is absent')
            source_node = definition.get(node['primary_source'].get('node_id'), {})
            forms = {'gxtxt.math.sum.finite.v1': 'finite sum', 'gxtxt.math.series.formal.v1': 'formal series',
                     'gxtxt.math.series.partial_sum.v1': 'finite prefix'}
            if source_node.get('operator_id') not in forms:
                fail('AstSum', 'Summation must retain its actual source operator')
            display['form'] = forms[source_node['operator_id']]
            display['index_label'] = symbols[content['index_symbol_id']]['label']
            binders = [b for b in source['definition']['binders'] if b['binder_id'] == content['binder_id']]
            if len(binders) != 1:
                fail('AstSum', 'Summation requires its actual declared binder')
            semantics = binders[0]['semantics']
            if display['form'] == 'finite prefix':
                policies = [p for p in source['evaluation_policy']['finite_policies']
                            if p['policy_id'] == source_node['attributes']['finite_policy_id']]
                if len(policies) != 1 or policies[0]['binder_id'] != content['binder_id']:
                    fail('AstSum', 'Finite prefix requires its actual selected policy')
                bounds = policies[0]['policy']['range']
            elif display['form'] == 'formal series':
                bounds = dict(step=semantics['step'], lower_inclusive=True, upper_inclusive=False)
            else:
                bounds = semantics['range']
            display['range_step'] = deepcopy(bounds['step'])
            display['lower_inclusive'] = bounds['lower_inclusive']
            display['upper_inclusive'] = bounds['upper_inclusive']
            children = [content['lower_id'], content['upper_id'], content['body_id']]
        elif kind == 'piecewise':
            if (set(content) != {'cases', 'otherwise'} or content['otherwise'] != dict(kind='undefined')
                    or type(content['cases']) is not list or not 1 <= len(content['cases']) <= 128):
                fail('AstPiecewise', 'Invalid AST ordered piecewise cases')
            for case in content['cases']:
                if type(case) is not dict or set(case) != {'expression_id', 'condition_id'}:
                    fail('AstPiecewise', 'Invalid AST predicate and value pair')
                children.extend([case['expression_id'], case['condition_id']])
        else:
            fail('AstNode', 'This AST notation kind requires its own typed formatter')
        if len(children) > 256 or any(type(child) is not str for child in children):
            fail('WorkLimit', 'AST child list exceeds its original profile')
        adapted[identity] = dict(id=identity, kind='ast_'+kind, content=display, children=list(children),
            primary_source=deepcopy(node['primary_source']), context_sources=deepcopy(node['context_sources']))
    visiting, visited = set(), set()
    text_bytes = 0
    def linear(identity, depth=0):
        nonlocal text_bytes
        if depth > 64:
            fail('WorkLimit', 'AST notation exceeds depth64')
        if identity not in adapted or identity in visiting or identity in visited:
            fail('AstEdge', 'AST notation has an absent, cyclic or repeated occurrence')
        visiting.add(identity)
        node = adapted[identity];kind = node['kind'][4:];content = node['content']
        values = [linear(child, depth+1) for child in node['children']]
        if kind == 'symbol':
            text = content['label']
            if text in collisions:text += ' {Symbol ID: '+content['symbol_id']+'}'
        elif kind == 'literal':text = content['scalar_text']
        elif kind == 'operator':text = content['glyph']
        elif kind == 'operator_name':text = content['name']
        elif kind == 'text':text = content['text']
        elif kind == 'row':text = ' '.join(values)
        elif kind == 'fraction':text = '('+values[0]+')/('+values[1]+')'
        elif kind == 'scripts':text = values[0]+('_(' if 'subscript_id' in content else '^(')+values[1]+')'
        elif kind == 'delimited':text = ('abs(' if content['delimiter'] == 'absolute' else '(')+values[0]+')'
        elif kind == 'radical':text = 'sqrt('+values[0]+')'
        elif kind == 'application':text = values[0]+'('+','.join(values[1:])+')'
        elif kind == 'aligned':
            relation = ' := ' if content['definition_equation'] else ' = '
            text = '; '.join(values[i]+relation+values[i+1] for i in range(0, len(values), 2))
        elif kind == 'sum':text = content['form']+'('+content['index_symbol_id']+'='+values[0]+'..'+values[1]+'; '+values[2]+')'
        else:text = '; '.join(values[i]+' if '+values[i+1] for i in range(0, len(values), 2))+'; otherwise undefined'
        size = len(text.encode('utf-8'));text_bytes += size
        if size > 262144 or text_bytes > 2097152:
            fail('WorkLimit', 'AST accessible text exceeds the original profile')
        node['linear'] = text;visiting.remove(identity);visited.add(identity)
        return text
    text = linear(root)
    if len(visited) != len(adapted) or text != notation.get('linear_text'):
        fail('AstCorrespondence', 'AST presentation must preserve every occurrence and exact accessible text')
    latex = notation.get('latex', {}).get('display')
    if type(latex) is not str or len(latex.encode('utf-8')) > 262144:
        fail('WorkLimit', 'AST LaTeX exceeds its original budget')
    return dict(schema=SCHEMA, nodes=list(adapted.values()), root_id=root, linear=text, latex=latex,
        source_identities=deepcopy(identities), notation_source=dict(schema=notation['schema'], serializer=deepcopy(serializer),
            adapter=dict(id=ADAPTER, implementation_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest())))
