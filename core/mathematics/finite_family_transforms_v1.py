"""Bounded recipe transformations retaining finite terms and declared traversal."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy

from finite_index_law_v1 import _integer, check_finite_index_law
from finite_polynomial_program_v1 import fail
from scalar_semantics_v1 import check_scalar


ADD = 'gxtxt.math.arithmetic.add.v1'
SUBTRACT = 'gxtxt.math.arithmetic.subtract.v1'
MULTIPLY = 'gxtxt.math.arithmetic.multiply.v1'
LITERAL = 'gxtxt.math.literal.scalar.v1'
REFERENCE = 'gxtxt.math.symbol.reference.v1'
SUM = 'gxtxt.math.sum.finite.v1'
LIMIT = 2**53


def integer(number):
    return dict(kind='integer',decimal=str(number))


def _fresh(existing, base):
    for count in range(len(existing)+1):
        candidate = f'{base}{count}'
        if candidate not in existing:
            existing.add(candidate)
            return candidate
    raise AssertionError('Finite source identity allocation failed')


def _shape(recipe):
    definition = recipe['definition']
    nodes = {row['id']:row for row in definition['nodes']}
    root = nodes[definition['root_node_id']]
    binders = definition['binders']
    policies = recipe['evaluation_policy']['finite_policies']
    if root['operator_id']!=SUM or len(binders)!=1 or len(policies)!=1:
        fail('FiniteFamily', 'Algebra requires one admitted finite binder and its policy')
    binder, = binders
    policy = policies[0]['policy']
    if (binder['semantics']['kind']!='finite_integer_range' or policy['term_count']<1
            or recipe['evaluation_policy']['operations']!=['evaluate']
            or recipe['evaluation_policy']['precision_intent']!='binary64'):
        fail('FiniteFamily', 'Choose a nonempty finite source with admitted binary64 sampling')
    check_finite_index_law(policy)
    if recipe['convergence']['claims'] or recipe['scientific_assumptions']:
        fail('FiniteFamily', 'Evidence-bearing transformations require their separate rule')
    return root,binder,policy,nodes


def _node(recipe, pins, identity, operation, children, attributes=None):
    recipe['definition']['nodes'].append(dict(id=identity,operator_id=operation,
        operator_schema_sha256=pins[operation], children=list(children), attributes=attributes or {}))


def _body(root, binder, policy, body):
    root['children'] = [body]
    binder['semantics']['body_node_id'] = body
    scope, = binder['scope_map']
    scope['root_node_id'] = body
    policy['binder']['body_root_node_id'] = body


def scale(recipe, scalar, pins):
    if check_scalar(scalar)['kind'] not in ('integer','rational','decimal','binary32','binary64'):
        fail('FiniteScale', 'Scale requires a finite declared dimensionless real scalar')
    out = deepcopy(recipe)
    root,binder,policy,nodes = _shape(out)
    names = set(nodes)
    factor = _fresh(names,'scale_factor_')
    product = _fresh(names,'scaled_term_')
    _node(out,pins,factor,LITERAL,[],dict(value=deepcopy(scalar)))
    _node(out,pins,product,MULTIPLY,[factor,root['children'][0]])
    _body(root,binder,policy,product)
    if scalar['kind'] not in out['source_precision']['representations']:
        out['source_precision']['representations'].append(scalar['kind'])
    if scalar['kind'] in ('binary32','binary64') or scalar['kind']=='decimal' and scalar['qualification']!='exact':
        out['source_precision']['source_exactness']='mixed'
    return out


def _shift_tables(out, policy, offset):
    for binding in policy['coefficient_bindings']:
        binding['index_origin'] = integer(_integer(binding['index_origin'])+offset)
    for parameter in out['parameters']:
        value = parameter['value']
        if value['kind'] != 'indexed_dense':
            continue
        axis, = value['axes']
        start = _integer(axis['origin'])+offset
        if max(abs(start),abs(start+axis['length']-1))>LIMIT:
            fail('IndexPrecision','The reindexed coefficient axis exceeds exact binary64 indices')
        axis['origin'] = integer(start)
        for position, component in enumerate(value['components_row_major']):
            component['indices'] = [integer(start+position)]


def reindex(recipe, factor, offset, pins):
    factor,offset = _integer(factor),_integer(offset)
    magnitude=abs(factor)
    if not 1<=magnitude<=2**20 or magnitude & (magnitude-1) or abs(offset)>LIMIT:
        fail('FiniteReindex', 'Use a nonzero power-of-two integer factor and bounded integer offset')
    out=deepcopy(recipe)
    root,binder,policy,nodes=_shape(out)
    direct = {row['id'] for row in nodes.values()
              if row['operator_id']==REFERENCE and row['attributes']['symbol_id']==binder['semantics']['index_symbol_id']}
    lookups = {i for row in nodes.values() if row['operator_id']=='gxtxt.math.parameter.indexed.v1' for i in row['children']}
    if policy['coefficient_bindings'] and factor!=1:
        fail('FiniteReindex','An indexed coefficient table currently permits only an exact integer shift')
    def mapped(k):
        y=factor*k+offset
        if max(abs(k),abs(factor*k),abs(y))>LIMIT:
            fail('IndexPrecision','The affine map or its inverse exceeds exact binary64 integers')
        return y
    bounds=policy['range']
    change={edge:integer(mapped(_integer(bounds[edge]))) for edge in ('lower','upper')}
    change['step']=integer(factor*_integer(bounds['step']))
    if abs(_integer(change['step']))>LIMIT:
        fail('IndexPrecision','The mapped step exceeds exact binary64 integers')
    bounds.update(change)
    binder['semantics']['range']=deepcopy(bounds)
    traversal=policy['traversal']
    traversal['direction']='ascending' if _integer(change['step'])>0 else 'descending'
    if traversal['order_policy']=='explicit_permutation':
        traversal['permutation']=[integer(mapped(_integer(value))) for value in traversal['permutation']]
    _shift_tables(out,policy,offset)
    index=policy['binder']['symbol_id']
    next(s for s in out['symbols'] if s['id']==index)['label']='j'
    used_direct = set()
    for row in nodes.values():
        if row['operator_id']!='gxtxt.math.parameter.indexed.v1':
            used_direct.update(direct.intersection(row['children']))
    if used_direct and (offset or factor!=1):
        names=set(nodes)
        shifted=_fresh(names,'original_index_')
        ref=deepcopy(nodes[next(iter(sorted(used_direct)))])
        ref['id']=shifted
        out['definition']['nodes'].append(ref)
        if offset:
            constant=_fresh(names,'index_offset_')
            delta=_fresh(names,'index_delta_')
            _node(out,pins,constant,LITERAL,[],dict(value=integer(offset)))
            _node(out,pins,delta,SUBTRACT,[shifted,constant])
            shifted=delta
        if factor!=1:
            inverse=_fresh(names,'index_inverse_')
            old_index=_fresh(names,'index_product_')
            typed = integer(-1) if factor==-1 else dict(kind='rational',numerator=str(1 if factor>0 else -1),denominator=str(magnitude))
            _node(out,pins,inverse,LITERAL,[],dict(value=typed))
            _node(out,pins,old_index,MULTIPLY,[shifted,inverse])
            shifted=old_index
            if typed['kind']=='rational' and 'rational' not in out['source_precision']['representations']:
                out['source_precision']['representations'].append('rational')
        for node in nodes.values():
            if node['operator_id']!='gxtxt.math.parameter.indexed.v1':
                node['children']=[shifted if value in used_direct else value for value in node['children']]
        out['definition']['nodes'] = [node for node in out['definition']['nodes']
                                    if node['id'] not in used_direct-lookups]
        _body(root,binder,policy,root['children'][0])
    check_finite_index_law(policy)
    return out


def combine(left, right, pins):
    out=deepcopy(left)
    other=deepcopy(right)
    lroot,lb,lp,ln=_shape(out)
    rroot,rb,rp,rn=_shape(other)
    if (out['domains']!=other['domains']
            or any(lp[key]!=rp[key] for key in ('range','traversal','term_count','accumulation','empty_range_policy'))
            or lp.get('empty_identity')!=rp.get('empty_identity')):
        fail('FiniteCombinePolicy','Combine requires identical declared range, domains, traversal and accumulation')
    identities={}
    symbols={row['id'] for row in out['symbols']}
    for row in other['symbols']:
        if row['role'] in ('free_input','output','bound_index'):
            target, = [item for item in out['symbols'] if item['role']==row['role']]
            if row['type']!=target['type']:
                fail('FiniteCombineUnit','Combine requires the same original input, term-output and index types and Units')
            identities[row['id']]=target['id']
        else:
            name=_fresh(symbols,'right_symbol_')
            identities[row['id']]=name
            row['id']=name
            out['symbols'].append(row)
    for item in other['parameters']:
        saved = item['symbol_id']
        item['symbol_id']=identities[saved]
        value=item['value']
        components=(value['components_row_major'] if value['kind']=='indexed_dense' else [value['component']])
        for component in components:
            component['unit_ref']['symbol_id']=item['symbol_id']
        if value['kind']=='indexed_dense':
            for axis in value['axes']:
                axis['index_symbol_id']=identities[axis['index_symbol_id']]
        out['parameters'].append(item)
    out['constants'].extend(dict(symbol_id=identities[row['symbol_id']]) for row in other['constants'])
    for binding in rp['coefficient_bindings']:
        binding['symbol_id']=identities[binding['symbol_id']]
        lp['coefficient_bindings'].append(binding)
    node_names=set(ln)
    node_ids={identity:_fresh(node_names,'right_node_') for identity in rn if identity!=rroot['id']}
    for identity,name in node_ids.items():
        node=rn[identity]
        node['id']=name
        node['children']=[node_ids[child] for child in node['children']]
        if 'symbol_id' in node['attributes']:
            old=node['attributes']['symbol_id']
            node['attributes']['symbol_id']=identities[old]
        out['definition']['nodes'].append(node)
    body=_fresh(node_names,'combined_term_')
    _node(out,pins,body,ADD,[lroot['children'][0],node_ids[rroot['children'][0]]])
    _body(lroot,lb,lp,body)
    for key in out['evaluation_policy']['budgets']:
        if key!='cancellation_required':
            out['evaluation_policy']['budgets'][key]=min(out['evaluation_policy']['budgets'][key],
                                                         other['evaluation_policy']['budgets'][key])
    for key in lp['work_budget']:
        lp['work_budget'][key]=min(lp['work_budget'][key],rp['work_budget'][key])
    right_precision=other['source_precision']
    left_precision=out['source_precision']
    left_precision['representations']=list(dict.fromkeys(left_precision['representations']+right_precision['representations']))
    if left_precision['source_exactness']!=right_precision['source_exactness']:
        left_precision['source_exactness']='mixed'
    check_finite_index_law(lp)
    return out
