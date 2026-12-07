"""Project an admitted physical expression into requests for the original Numeric owner."""
# SPDX-License-Identifier: GPL-3.0-or-later
from fractions import Fraction
from math import isfinite
import struct
import re

from domain_semantics_v1 import _point
from quantity_real_ast_function_v1 import QuantityRanges

PROVIDER = 'function.quantity_real_ast_v1'
PREFIX = 'gxtxt.math.'
BINARY = {'arithmetic.add': '+', 'arithmetic.subtract': '-', 'arithmetic.multiply': '*', 'arithmetic.divide': '/'}
UNARY = {'arithmetic.positive': '+', 'arithmetic.negative': '-'}
REFERENCES = {'symbol.reference', 'constant.reference', 'parameter.reference'}


def _binary64(scalar, order):
    """Keep signed zero and refuse an inexact implicit scalar conversion."""
    if scalar['kind'] == 'binary64':
        result, = struct.unpack('>d', bytes.fromhex(scalar['bits']))
    elif scalar['kind'] == 'binary32':
        result, = struct.unpack('>f', bytes.fromhex(scalar['bits']))
    else:
        exact = order.value(scalar)
        result = float(exact)
        if not isfinite(result) or Fraction.from_float(result) != exact:
            raise ValueError('The expression literal cannot be represented exactly as binary64.')
    if not isfinite(result):
        raise ValueError('This Numeric expression requires finite real values.')
    return result


def _requests(source, authority, coordinates, *, max_work=None, max_bytes=None):
    """Build Numeric calls only. Source admission and execution permission belong to the caller."""
    if source['provider']['provider_id'] != PROVIDER or source['definition']['kind'] != 'expression_ast':
        raise ValueError('Expected the declared physical expression Function.')
    budgets = source['evaluation_policy']['budgets']
    if not 1 <= len(coordinates) <= min(4096, budgets['max_samples']):
        raise ValueError('The sample count exceeds the registered physical expression budget.')
    if any(type(x) is not float or not isfinite(x) for x in coordinates):
        raise ValueError('Coordinates require finite binary64 values.')
    work_limit = budgets['max_primitive_work']
    byte_limit = budgets['max_retained_bytes']
    domain = QuantityRanges(source, authority, work_limit if max_work is None else min(max_work, work_limit))
    if max_bytes is not None:
        byte_limit = min(byte_limit, max_bytes)
    outputs = source['definition']['output_symbol_ids']
    allowed = domain.domain(source['domains']['admitted_evaluation'], 'admitted_evaluation')
    if allowed is None or len(allowed['order']) != 1 or len(outputs) != 1:
        raise ValueError('The expression requires a single independent coordinate and a scalar response.')
    independent, = allowed['order']
    output_unit = domain.symbols[outputs[0]]['type']['unit']['unit_id']
    indices = {node['id']:i for i,node in enumerate(source['definition']['nodes'])}
    root = source['definition']['root_node_id']
    has_branches = any(row['operator_id'] == PREFIX+'piecewise.v1' for row in domain.nodes.values())

    def program(x):
        leaves = {}
        visited = {}
        guards = {}
        def expression(identity):
            if identity in visited:
                return visited[identity]
            domain.charge()
            node = domain.nodes[identity]
            op = node['operator_id'].removeprefix(PREFIX).removesuffix('.v1')
            children = node['children']
            attrs = node['attributes']
            if op == 'piecewise':
                if attrs != {'selection_policy':'disjoint_domains','unmatched_policy':'undefined'}:
                    raise ValueError('The physical evaluator requires disjoint defined branches.')
                selected = []
                for bid in children:
                    branch = domain.nodes[bid]
                    if branch['operator_id'] != PREFIX+'piecewise.branch.v1':
                        raise ValueError('Expected a typed piecewise branch.')
                    predicate, value = branch['children']
                    choice = domain.infer(predicate, {independent:_point(x)}, guards)
                    if type(choice) is not bool:
                        raise ValueError('The branch guard has no exact truth value at this coordinate.')
                    if choice:
                        selected.append(value)
                if len(selected) != 1:
                    raise ValueError('The coordinate requires exactly one matching branch.')
                text = expression(selected[0])
            elif op in BINARY and len(children) == 2:
                text = '(' + expression(children[0]) + BINARY[op] + expression(children[1]) + ')'
            elif op in UNARY and len(children) == 1:
                text = '(' + UNARY[op] + expression(children[0]) + ')'
            elif op == 'function.exp' and len(children) == 1:
                text = 'exp(' + expression(children[0]) + ')'
            elif (op in REFERENCES or op == 'literal.scalar') and not children:
                text = 'v'+str(indices[identity])
                if op == 'literal.scalar':
                    leaves[text] = ('1', _binary64(attrs['value'], domain.order))
                else:
                    symbol_id = attrs['symbol_id']
                    symbol = domain.symbols[symbol_id]
                    unit = symbol['type']['unit']['unit_id']
                    if symbol_id == independent:
                        leaves[text] = (unit, None)
                    else:
                        scalar = domain.parameters[symbol_id] if symbol_id in domain.parameters else symbol['declared_assignment']['value']
                        leaves[text] = (unit, _binary64(scalar, domain.order))
            else:
                raise ValueError('No registered physical Numeric projection for '+node['operator_id'])
            if len(text) > 8192 or len(leaves) > 64:
                raise ValueError('The projected expression exceeds the original Numeric grammar limits.')
            visited[identity] = text
            return text
        expression_text = expression(root)
        return expression_text, leaves

    plain = None if has_branches else program(None)
    groups = {}
    retained_bytes = 16 * len(coordinates)
    for index, value in enumerate(coordinates):
        exact = Fraction.from_float(value)
        if not domain.inside(allowed, {independent:exact}):
            raise ValueError('Coordinate '+str(index+1)+' is outside the admitted physical Function domain.')
        if domain.has_sampled_divisors:
            point = {independent:_point(exact)}
            truth = {}
            if has_branches:
                domain.infer(root,point,truth)
            try:
                domain.check_sampled_divisors(point,truth)
            except ValueError as error:
                raise ValueError(f'Physical Function coordinate {index+1} ({value!r} {allowed["units"][independent]}): {error}') from error
        text, leaves = plain if plain is not None else program(exact)
        if text not in groups:
            tokens = re.findall(r'exp|v[0-9]+|[()+*/-]', text)
            if len(tokens) > 1024:
                raise ValueError('The selected branch exceeds the original Numeric expression token limit.')
            retained_bytes += len(text) + sum(len(name) + len(unit) + 8 for name,(unit,_) in leaves.items())
            if retained_bytes > byte_limit:
                raise ValueError('The physical expression exceeds its retained-byte budget.')
            groups[text] = (leaves, [], len(tokens))
        leaves, positions, tokens = groups[text]
        domain.charge(tokens)
        positions.append(index)
    plans = []
    for text,(leaves, positions, _) in groups.items():
        values = {}
        units = {}
        for name,(unit,value) in leaves.items():
            units[name] = unit
            values[name] = [coordinates[i] for i in positions] if value is None else value
        if all(value is not None for unit,value in leaves.values()):
            # The Numeric owner evaluates a constant expression for each requested row.
            name = next(iter(values))
            values[name] = [values[name]] * len(positions)
        plans.append(dict(positions=positions, expression=text, symbols=values, symbol_units=units, output_unit=output_unit))
    authority.assert_current()
    return plans


def stored_sample_requests(source, authority, coordinates, **limits):
    policy = source['evaluation_policy']
    if (policy['operations'] != ['evaluate'] or policy['precision_intent'] != 'binary64'
            or policy['default_action'] != 'notation_only'):
        raise ValueError('This stored Function has no declared binary64 sampling operation.')
    return _requests(source, authority, coordinates, **limits)
