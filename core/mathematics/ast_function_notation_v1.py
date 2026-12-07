"""Build actual C03v4 occurrences and safe LaTeX from the same AST source.

This is a typed producer, not a renamed internal notation plan. The original
scalar and text formatters are shared; no expression parser or evaluator is
introduced. The caller owns complete C01/source/Unit/rule admission and must
compare fresh notation before exposing an existing function source.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import hashlib
from pathlib import Path

from definition_graph_v1 import DefinitionGraph
from notation_compiler_v1 import Compiler, symbol_tex, text_tex
from ast_function_semantics_v1 import encoded

NOTATION = 'urn:gxtxt:p012:proposal:c03-notation:v4'
SERIALIZER = 'gxtxt.ast-function.notation.v1'


class AstNotationError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def fail(code, message):
    raise AstNotationError(code, message)


class _Tree:
    def __init__(self, owner, source):
        self.owner, self.source = owner, source
        definition = source['definition']
        self.root = definition['root_node_id']
        self.graph = DefinitionGraph(definition['nodes'], self.root)
        self.definition_nodes = {row['id']: row for row in definition['nodes']}
        self.indices = {row['id']: i for i, row in enumerate(definition['nodes'])}
        self.symbols = {row['id']: row for row in source['symbols']}
        labels = [row['label'] for row in source['symbols']]
        self.collisions = {label for label in labels if labels.count(label) > 1}
        self.binders = {row['binder_id']: (i, row) for i, row in enumerate(definition['binders'])}
        self.policies = {row['policy_id']: (i, row) for i, row in enumerate(source['evaluation_policy']['finite_policies'])}
        self.formatter = Compiler(owner.codec, owner.framework)
        self.nodes, self.qualifiers, self.assumptions = [], [], []
        self.active_contexts = []
        self.text_bytes = self.work = 0

    def anchor(self, identity, path):
        self.graph.occurrence(self.root, path, identity)
        return dict(kind='definition_node', node_id=identity, root_node_id=self.root, child_path=list(path))

    def node(self, kind, content, primary, latex, linear, contexts=()):
        self.text_bytes += len(latex.encode('utf-8')) + len(linear.encode('utf-8'))
        if len(self.nodes) >= 8192 or self.text_bytes > 2097152 or len(latex.encode('utf-8')) > 262144:
            fail('NotationBudget', 'AST notation exceeds its occurrence/text profile')
        identity = 'n' + str(len(self.nodes))
        combined = []
        for context in [*self.active_contexts, *contexts]:
            if context not in combined:
                combined.append(context)
        if len(combined) > 32:
            fail('NotationBudget', 'A notation occurrence exceeds its source context allowance')
        self.nodes.append(dict(id=identity, kind=kind, content=content,
            primary_source=deepcopy(primary), context_sources=deepcopy(combined)))
        return identity, latex, linear

    def symbol(self, identity, primary=None, contexts=()):
        symbol = self.symbols[identity]
        label = symbol['label']
        latex = symbol_tex(label)
        linear = label
        if label in self.collisions:
            latex = r'\underbrace{'+latex+r'}_{'+text_tex('Symbol ID: '+identity)+'}'
            linear += ' {Symbol ID: '+identity+'}'
        return self.node('symbol', dict(symbol_id=identity), primary or dict(kind='symbol', symbol_id=identity),
                         latex, linear, contexts)

    def literal(self, value, primary, contexts=()):
        latex, linear = self.formatter._scalar_text(value)
        return self.node('literal', dict(value=deepcopy(value)), primary, latex, linear, contexts)

    def text(self, value, primary, contexts=(), role='qualification'):
        if not value:
            fail('Text', 'A notation text occurrence must have source content')
        return self.node('text', dict(text=value, role=role), primary,
                         text_tex(value, wrap=True), value, contexts)

    def glyph(self, value, primary, contexts=()):
        latex = {'−': '-', '·': r'\cdot', '≠': r'\ne', '≤': r'\le',
                 '≥': r'\ge', '∧': r'\land', '∨': r'\lor', '∞': r'\infty'}.get(value, value)
        return self.node('operator', dict(glyph=value), primary, latex, value, contexts)

    def row(self, parts, primary, contexts=()):
        if not parts:
            fail('Row', 'A typed notation row cannot be empty')
        # Keep C03's per-row limit without discarding declarations or qualifiers.
        while len(parts) > 256:
            parts = [self.row(parts[i:i+256], primary, contexts) for i in range(0, len(parts), 256)]
        return self.node('row', dict(items=[part[0] for part in parts]), primary,
                         ' '.join(part[1] for part in parts), ' '.join(part[2] for part in parts), contexts)

    def parentheses(self, value, primary):
        return self.node('delimited', dict(body_id=value[0], delimiter='parentheses'), primary,
                         r'\left(' + value[1] + r'\right)', '(' + value[2] + ')')

    def qualify(self, value, primary, contexts=()):
        part = self.text(value, primary, contexts)
        self.qualifiers.append(part)
        return part

    def expression(self, identity, path):
        self.work += 1
        if self.work > 8192:
            fail('NotationBudget', 'AST occurrence expansion exceeds its profile')
        source = self.definition_nodes[identity]
        op, attrs, children = source['operator_id'], source['attributes'], source['children']
        primary = self.anchor(identity, path)
        if op == 'gxtxt.math.literal.scalar.v1':
            return self.literal(attrs['value'], primary)
        if op == 'gxtxt.math.literal.boolean.v1':
            return self.text('true' if attrs['value'] else 'false', primary, role='source_label')
        if op in {'gxtxt.math.symbol.reference.v1', 'gxtxt.math.constant.reference.v1', 'gxtxt.math.parameter.reference.v1'}:
            return self.symbol(attrs['symbol_id'], primary, [dict(kind='symbol', symbol_id=attrs['symbol_id'])])
        if op in {'gxtxt.math.sum.finite.v1', 'gxtxt.math.series.formal.v1', 'gxtxt.math.series.partial_sum.v1'}:
            return self.summation(source, path)
        if op == 'gxtxt.math.piecewise.v1':
            cases, latex, linear = [], [], []
            for i, branch_id in enumerate(children):
                branch = self.definition_nodes[branch_id]
                if branch['operator_id'] != 'gxtxt.math.piecewise.branch.v1' or len(branch['children']) != 2:
                    fail('Piecewise', 'Typed cases require exact original predicate/value branches')
                condition = self.expression(branch['children'][0], path+[i, 0])
                value = self.expression(branch['children'][1], path+[i, 1])
                branch_anchor = self.anchor(branch_id, path+[i])
                for part in (condition, value):
                    contexts = self.nodes[int(part[0][1:])]['context_sources']
                    if branch_anchor not in contexts:
                        contexts.append(branch_anchor)
                cases.append(dict(expression_id=value[0], condition_id=condition[0]))
                latex.append(value[1] + ' & ' + condition[1])
                linear.append(value[2] + ' if ' + condition[2])
            if attrs['unmatched_policy'] != 'undefined':
                fail('Piecewise', 'A different unmatched policy needs its registered serializer')
            policy_anchor = dict(kind='definition_field', pointer='/nodes/'+str(self.indices[identity])+'/attributes/selection_policy')
            self.qualify('Branch selection: '+attrs['selection_policy']+'; unmatched points are undefined.', policy_anchor)
            return self.node('piecewise', dict(cases=cases, otherwise=dict(kind='undefined')), primary,
                r'\begin{cases}' + r'\\'.join(latex) + r'\\\text{undefined} & \text{otherwise}\end{cases}',
                '; '.join(linear)+'; otherwise undefined')
        binary = {
            'gxtxt.math.arithmetic.add.v1': '+', 'gxtxt.math.arithmetic.subtract.v1': '−',
            'gxtxt.math.arithmetic.multiply.v1': '·', 'gxtxt.math.relation.equal.v1': '=',
            'gxtxt.math.relation.not_equal.v1': '≠', 'gxtxt.math.relation.less.v1': '<',
            'gxtxt.math.relation.less_equal.v1': '≤', 'gxtxt.math.relation.greater.v1': '>',
            'gxtxt.math.relation.greater_equal.v1': '≥', 'gxtxt.math.condition.and.v1': '∧',
            'gxtxt.math.condition.or.v1': '∨',
        }
        parts = [self.expression(child, path+[i]) for i, child in enumerate(children)]
        if op in binary and len(parts) == 2:
            return self.row([self.parentheses(parts[0], primary), self.glyph(binary[op], primary),
                             self.parentheses(parts[1], primary)], primary)
        if op == 'gxtxt.math.arithmetic.divide.v1' and len(parts) == 2:
            return self.node('fraction', dict(numerator_id=parts[0][0], denominator_id=parts[1][0]), primary,
                r'\frac{'+parts[0][1]+'}{'+parts[1][1]+'}', '('+parts[0][2]+')/('+parts[1][2]+')')
        if op == 'gxtxt.math.arithmetic.power.v1' and len(parts) == 2:
            base = self.parentheses(parts[0], primary)
            return self.node('scripts', dict(base_id=base[0], superscript_id=parts[1][0]), primary,
                             '{'+base[1]+'}^{'+parts[1][1]+'}', base[2]+'^('+parts[1][2]+')')
        if op in {'gxtxt.math.arithmetic.positive.v1', 'gxtxt.math.arithmetic.negative.v1'} and len(parts) == 1:
            return self.row([self.glyph('+' if op.endswith('positive.v1') else '−', primary),
                             self.parentheses(parts[0], primary)], primary)
        names = {'gxtxt.math.function.'+name+'.v1': name for name in ('sin','cos','tan','exp','log','log10','sqrt','abs')}
        if op in names and len(parts) == 1:
            name, operand = names[op], parts[0]
            if name == 'sqrt':
                return self.node('radical', dict(radicand_id=operand[0]), primary,
                                 r'\sqrt{'+operand[1]+'}', 'sqrt('+operand[2]+')')
            if name == 'abs':
                return self.node('delimited', dict(body_id=operand[0], delimiter='absolute'), primary,
                                 r'\left|'+operand[1]+r'\right|', 'abs('+operand[2]+')')
            function = self.node('operator_name', dict(operator_id=op), primary,
                                 r'\log_{10}' if name == 'log10' else '\\'+name, name)
            return self.node('application', dict(function_id=function[0], arguments=[operand[0]]), primary,
                             function[1]+r'\left('+operand[1]+r'\right)', name+'('+operand[2]+')')
        if op == 'gxtxt.math.condition.not.v1' and len(parts) == 1:
            return self.row([self.text('not', primary, role='condition_label'), self.parentheses(parts[0], primary)], primary)
        if op == 'gxtxt.math.formal.qualify.v1' and len(parts) == 1:
            self.qualify('Formal qualification under assumptions: '+', '.join(attrs['assumption_ids'])+'.', primary)
            return parts[0]
        fail('OperatorUnavailable', 'The source operator has no registered typed AST notation template')

    def summation(self, source, path):
        identity, op = source['id'], source['operator_id']
        primary = self.anchor(identity, path)
        contexts = []
        partial = op == 'gxtxt.math.series.partial_sum.v1'
        series, body_path = source, path+[0]
        if partial:
            series = self.definition_nodes[source['children'][0]]
            if series['operator_id'] != 'gxtxt.math.series.formal.v1':
                fail('PartialSum', 'A partial sum must select its actual formal series')
            contexts.append(self.anchor(series['id'], path+[0]))
            body_path = path+[0, 0]
        binder_id = series['attributes']['binder_id']
        index, binder = self.binders[binder_id]
        semantics = binder['semantics']
        contexts.append(dict(kind='binder', binder_id=binder_id))
        formal = op == 'gxtxt.math.series.formal.v1'
        if partial:
            policy_index, selected = self.policies[source['attributes']['finite_policy_id']]
            if selected['binder_id'] != binder_id or selected['policy_id'] not in semantics['finite_policy_ids']:
                fail('PartialSum', 'A finite prefix cannot select another binder or policy')
            bounds = selected['policy']['range']
            pointer = '/finite_policies/'+str(policy_index)+'/policy/range'
            anchor = dict(kind='metadata', section='evaluation_policy', pointer=pointer)
            contexts.append(dict(kind='metadata', section='evaluation_policy', pointer='/finite_policies/'+str(policy_index)))
            self.qualify('Finite prefix only; no value or convergence of the infinite series is asserted.', primary, contexts)
        elif formal:
            bounds = dict(lower=semantics['lower_index'], step=semantics['step'], upper=semantics['upper_bound'],
                          lower_inclusive=True, upper_inclusive=False)
            anchor = dict(kind='definition_field', pointer='/binders/'+str(index)+'/semantics')
        else:
            bounds = semantics['range']
            anchor = dict(kind='definition_field', pointer='/binders/'+str(index)+'/semantics/range')
        previous_contexts = self.active_contexts
        self.active_contexts = [*previous_contexts, *contexts]
        try:
            body = self.expression(semantics['body_node_id'], body_path)
        finally:
            self.active_contexts = previous_contexts
        def field(name):
            return dict(anchor, pointer=anchor['pointer']+'/'+name)
        lower = self.literal(bounds['lower'], field('lower_index' if formal else 'lower'), contexts)
        upper = self.glyph('∞', field('upper_bound'), contexts) if formal else self.literal(bounds['upper'], field('upper'), contexts)
        step = self.literal(bounds['step'], field('step'), contexts)
        traversal = [self.text('Declared index traversal; step', anchor, contexts), step]
        for name, label in [('lower_inclusive', 'lower'), ('upper_inclusive', 'upper')]:
            if formal:
                value = 'lower included' if name == 'lower_inclusive' else 'infinite upper bound'
                primary_field = field('lower_index' if name == 'lower_inclusive' else 'upper_bound')
            else:
                value = label+(' included' if bounds[name] else ' excluded')
                primary_field = field(name)
            traversal.append(self.text(value, primary_field, contexts))
        self.qualifiers.append(self.row(traversal, anchor, contexts))
        index_symbol = semantics['index_symbol_id']
        index_label = symbol_tex(self.symbols[index_symbol]['label'])
        if self.symbols[index_symbol]['label'] in self.collisions:
            index_label = r'\underbrace{'+index_label+r'}_{'+text_tex('Symbol ID: '+index_symbol)+'}'
        if formal:
            script = index_label+r'\in\operatorname{Progression}\left(\text{start}='+lower[1]+r',\text{step}='+step[1]+r'\right)'
            latex = r'\sum_{\substack{'+script+'}}^{'+upper[1]+r'}\left('+body[1]+r'\right)'
        else:
            script = index_label+r'\in\operatorname{IndexRange}\left(\substack{\text{start}='+lower[1]+r',\text{stop}='+upper[1]+r',\text{step}='+step[1]+r'\\\text{start '+('included' if bounds['lower_inclusive'] else 'excluded')+r'},\text{stop '+('included' if bounds['upper_inclusive'] else 'excluded')+r'}}\right)'
            latex = r'\sum_{\substack{'+script+r'}}\left('+body[1]+r'\right)'
        return self.node('sum', dict(binder_id=binder_id, body_id=body[0], index_symbol_id=index_symbol,
                                    lower_id=lower[0], upper_id=upper[0]), primary,
            latex,
            ('formal series' if formal else 'finite prefix' if partial else 'finite sum')+
            '('+index_symbol+'='+lower[2]+'..'+upper[2]+'; '+body[2]+')', contexts)

    def declarations(self):
        parameter_rows = {row['symbol_id']: row for row in self.source['parameters']}
        for symbol in self.source['symbols']:
            identity, typ = symbol['id'], symbol['type']
            primary = dict(kind='symbol', symbol_id=identity)
            if typ['kind'] == 'boolean':
                self.qualify(symbol['label']+': Boolean; role '+symbol['role']+'.', primary)
                if 'declared_assignment' in symbol:
                    assignment = symbol['declared_assignment']
                    if assignment['kind'] != 'boolean' or symbol['role'] != 'constant':
                        fail('ConstantUnavailable', 'A Boolean constant needs its actual declaration')
                    anchor = dict(kind='constant', symbol_id=identity)
                    value = self.text('true' if assignment['value'] else 'false', anchor, role='source_label')
                    label = self.symbol(identity)
                    self.qualifiers.append(self.node('aligned', dict(rows=[dict(left_id=label[0], relation='=', right_id=value[0])]), anchor,
                        label[1]+'='+value[1], label[2]+' = '+value[2]))
                continue
            unit = dict(kind='symbol_unit', symbol_id=identity, logical_flat_index=0)
            self.qualify(symbol['label']+': '+typ['number_kind']+'; Unit '+typ['unit']['unit_id']+'; role '+symbol['role']+'.', primary, [unit])
            if identity in parameter_rows:
                row = parameter_rows[identity]
                value = row['value']
                if value['kind'] != 'scalar':
                    fail('ParameterUnavailable', 'This serializer requires the actual scalar Parameter value')
                component = dict(kind='parameter_component', symbol_id=identity, component_id=value['component']['component_id'])
                current = self.literal(value['value'], component, [unit])
                declared = self.symbol(identity)
                part = self.node('aligned', dict(rows=[dict(left_id=declared[0], relation='=', right_id=current[0])]), component,
                    declared[1]+'='+current[1], declared[2]+' = '+current[2], [unit])
                self.qualifiers.append(part)
                self.qualify('Current Parameter '+identity+'; '+row['declaration_role']+'; component '+value['component']['component_id']+'.', component, [unit])
            elif 'declared_assignment' in symbol:
                assignment = symbol['declared_assignment']
                if assignment['kind'] != 'scalar':
                    fail('ConstantUnavailable', 'A constant requires its actual scalar declaration')
                anchor = dict(kind='constant', symbol_id=identity)
                value = self.literal(assignment['value'], anchor, [unit])
                label = self.symbol(identity)
                self.qualifiers.append(self.node('aligned', dict(rows=[dict(left_id=label[0], relation='=', right_id=value[0])]), anchor,
                    label[1]+'='+value[1], label[2]+' = '+value[2], [unit]))

    def metadata(self):
        for slot, domain in self.source['domains'].items():
            if domain['status'] != 'available':
                # Unavailable slots have no C03 domain identity. Their exact
                # status/reason remains in C02 inspection; do not invent one or
                # anchor the text to an unrelated metadata section.
                continue
            primary = dict(kind='domain', domain_id=domain['domain_id'])
            if domain['representation']['kind'] != 'cartesian_regions':
                fail('DomainUnavailable', 'This domain requires another registered notation profile')
            parts = []
            for region in domain['representation']['regions']:
                if region['exclusions']:
                    fail('DomainUnavailable', 'Domain exclusions cannot be silently omitted')
                intervals = []
                for interval in region['intervals']:
                    def bound(value):
                        return self.formatter._scalar_text(value['value'])[1] if value['kind'] == 'finite' else value['kind']
                    intervals.append(interval['symbol_id']+' in '+('[' if interval['lower_closed'] else '(')+
                        bound(interval['lower'])+', '+bound(interval['upper'])+(']' if interval['upper_closed'] else ')'))
                parts.append(' and '.join(intervals))
            self.qualify(slot+': '+' or '.join(parts)+'; '+domain['coverage']['kind']+'.', primary)
        for index, entry in enumerate(self.source['evaluation_policy']['finite_policies']):
            policy = entry['policy']
            bounds = policy['range']
            prefix = '/finite_policies/'+str(index)
            anchor = dict(kind='metadata', section='evaluation_policy', pointer=prefix)
            contexts = [dict(kind='binder', binder_id=entry['binder_id'])]
            parts = [self.text('Available finite policy '+entry['policy_id']+'; binder '+entry['binder_id']+'.', anchor, contexts)]
            for key, label in [('lower','lower'),('upper','upper'),('step','step')]:
                field = dict(kind='metadata', section='evaluation_policy', pointer=prefix+'/policy/range/'+key)
                parts += [self.text(label, field, contexts), self.literal(bounds[key], field, contexts)]
            for key, label in [('lower_inclusive','lower'),('upper_inclusive','upper')]:
                field = dict(kind='metadata', section='evaluation_policy', pointer=prefix+'/policy/range/'+key)
                parts.append(self.text(label+(' included' if bounds[key] else ' excluded'), field, contexts))
            self.qualifiers.append(self.row(parts, anchor, contexts))
            for field, label in [('term_count','Term count'),('empty_range_policy','Empty range policy')]:
                self.qualify(label+': '+str(policy[field])+'.',
                    dict(kind='metadata', section='evaluation_policy', pointer=prefix+'/policy/'+field), contexts)
            if 'empty_identity' in policy:
                identity = policy['empty_identity']
                field = dict(kind='metadata', section='evaluation_policy', pointer=prefix+'/policy/empty_identity/value')
                parts = [self.text('Empty sum additive identity', field, contexts), self.literal(identity['value'], field, contexts)]
                unit = dict(kind='metadata', section='evaluation_policy', pointer=prefix+'/policy/empty_identity/unit')
                parts.append(self.text('Unit '+identity['unit']['unit_id'], unit, contexts))
                self.qualifiers.append(self.row(parts, anchor, contexts))
            traversal = policy['traversal']
            self.qualify('Finite traversal: '+traversal['direction']+'; '+traversal['order_policy']+'.',
                dict(kind='metadata', section='evaluation_policy', pointer=prefix+'/policy/traversal'), contexts)
            if traversal['order_policy'] == 'explicit_permutation':
                field = dict(kind='metadata', section='evaluation_policy', pointer=prefix+'/policy/traversal/permutation')
                parts = [self.text('Explicit finite visit order:', field, contexts)]
                for ordinal, value in enumerate(traversal['permutation']):
                    occurrence = dict(field, pointer=field['pointer']+'/'+str(ordinal))
                    parts.append(self.literal(value, occurrence, contexts))
                self.qualifiers.append(self.row(parts, anchor, contexts))
            accumulation = policy['accumulation']
            self.qualify('Declared accumulation intent: '+accumulation['owner_operation_id']+' '+accumulation['owner_version']+
                '; '+accumulation['method']+'; precision '+accumulation['precision']+
                '; nonfinite '+accumulation['nonfinite_policy']+'; overflow '+accumulation['overflow_policy']+
                '; cancellation '+accumulation['cancellation_policy']+'. No execution authority is implied.',
                dict(kind='metadata', section='evaluation_policy', pointer=prefix+'/policy/accumulation'), contexts)
        status = self.source['scientific_status']
        self.qualify('Mathematical class: '+status['mathematical_class'],
            dict(kind='metadata', section='scientific_status', pointer='/mathematical_class'))
        precision = status['source_precision']
        self.qualify('Source precision: '+precision['source_exactness']+'; representations '+
            ', '.join(precision['representations'])+'; rounding '+precision['rounding_policy']+'.',
            dict(kind='metadata', section='scientific_status', pointer='/source_precision'))
        snapshot = status['evaluation_snapshot']
        self.qualify('Evaluation: '+snapshot['state']+'; '+snapshot['reason'],
            dict(kind='metadata', section='scientific_status', pointer='/evaluation_snapshot'))
        self.qualify('Inference status: '+status['inference_status'],
            dict(kind='metadata', section='scientific_status', pointer='/inference_status'))
        for index, claim in enumerate(self.source['convergence']['claims']):
            scope = claim['scope']
            label = 'Convergence: '+claim['claim']['classification']+'; scope '+scope['kind']
            for key in ('definition_root_node_id', 'node_id', 'binder_id'):
                if key in scope:
                    label += '; '+key+' '+scope[key]
            self.qualify(label,
                         dict(kind='metadata', section='convergence', pointer='/claims/'+str(index)))
            prefix = '/claims/'+str(index)+'/claim/'
            value = claim['claim']
            for field, label in [('spatial_mode','Spatial mode'),('term_mode','Term mode')]:
                self.qualify(label+': '+value[field]+'.', dict(kind='metadata', section='convergence', pointer=prefix+field))
            domain = value['domain']
            if domain['status'] == 'available':
                if domain['representation']['kind'] != 'cartesian_regions' or any(region['exclusions'] for region in domain['representation']['regions']):
                    fail('ConvergenceUnavailable', 'Convergence domain requires its complete registered formatter')
                boxes = []
                for region in domain['representation']['regions']:
                    intervals = []
                    for interval in region['intervals']:
                        def limit(bound):
                            return self.formatter._scalar_text(bound['value'])[1] if bound['kind'] == 'finite' else bound['kind']
                        intervals.append(interval['symbol_id']+' in '+('[' if interval['lower_closed'] else '(')+limit(interval['lower'])+', '+limit(interval['upper'])+(']' if interval['upper_closed'] else ')'))
                    boxes.append(' and '.join(intervals))
                label = 'Convergence domain '+domain['domain_id']+': '+' or '.join(boxes)+'.'
            else:
                label = 'Convergence domain: '+domain['status']+'; '+domain['reason']
            self.qualify(label, dict(kind='metadata', section='convergence', pointer=prefix+'domain'))
            for ordinal, assumption in enumerate(value['assumptions']):
                self.qualify('Convergence assumption: '+assumption, dict(kind='metadata', section='convergence', pointer=prefix+'assumptions/'+str(ordinal)))
            for ordinal, evidence in enumerate(value['evidence']):
                self.qualify('Convergence evidence ('+evidence['kind']+', '+evidence['method_id']+'): '+evidence['statement'],
                    dict(kind='metadata', section='convergence', pointer=prefix+'evidence/'+str(ordinal)))
            assessment = value['error_assessment']
            if assessment['kind'] != 'unavailable':
                fail('ConvergenceUnavailable', 'An error expression requires its complete registered formatter')
            self.qualify('Convergence error assessment unavailable: '+assessment['reason'], dict(kind='metadata', section='convergence', pointer=prefix+'error_assessment'))
        for index, row in enumerate(self.source['scientific_assumptions']):
            label = 'Assumption '+row['id']+': '+row['statement']
            if 'domain_id' in row:
                label += '; domain '+row['domain_id']
            part = self.qualify(label, dict(kind='metadata', section='scientific_assumptions', pointer='/'+str(index)))
            self.assumptions.append(dict(assumption_id=row['id'], notation_node_id=part[0]))
        inference = self.source['inference']
        if inference['status'] != 'not_applicable':
            fail('InferenceUnavailable', 'Inferred results require their actual scientific serializer')
        self.qualify('Inference: not applicable; '+inference['reason'], dict(kind='metadata', section='inference', pointer=''))
        provenance = self.source['provenance']
        self.qualify('Declared by '+provenance['producer_id']+' '+provenance['producer_version']+'.',
                     dict(kind='metadata', section='provenance', pointer=''))
        for index, row in enumerate(provenance['sources']):
            self.qualify('Source '+row['kind']+': '+row['id']+'; revision '+row['revision']+'.',
                         dict(kind='metadata', section='provenance', pointer='/sources/'+str(index)))
        for index, row in enumerate(provenance['transformations']):
            self.qualify('Transformation '+row['operation_id']+' '+row['operation_version']+'; '+row['qualification']+'.',
                         dict(kind='metadata', section='provenance', pointer='/transformations/'+str(index)))

    def build(self):
        definition = self.source['definition']
        body = self.expression(self.root, [])
        primary = self.anchor(self.root, [])
        if definition['kind'] == 'expression_ast':
            if len(definition['output_symbol_ids']) != 1:
                fail('OutputUnavailable', 'This serializer requires one actual function output')
            output = self.symbol(definition['output_symbol_ids'][0])
            order = self.source['domains']['definition']['coordinate_order']
            inputs = [self.symbol(identity) for identity in order]
            if not inputs:
                fail('SignatureUnavailable', 'This initial function profile requires declared input coordinates')
            signature = self.node('application', dict(function_id=output[0], arguments=[part[0] for part in inputs]), primary,
                output[1]+'('+','.join(part[1] for part in inputs)+')', output[2]+'('+','.join(part[2] for part in inputs)+')')
            equation = self.node('aligned', dict(rows=[dict(left_id=signature[0], relation='=', right_id=body[0])]), primary,
                                 signature[1]+'='+body[1], signature[2]+' := '+body[2])
        elif definition['kind'] == 'formal_relation':
            equation = body
        else:
            fail('DefinitionUnavailable', 'Retained models require their distinct serializer')
        self.declarations()
        self.metadata()
        root = self.row([equation]+self.qualifiers, primary)
        identities = self.owner.projections(self.source)
        display = r'\begin{gathered}'+equation[1]+r'\\'+r'\\'.join(part[1] for part in self.qualifiers)+r'\end{gathered}'
        return dict(schema='gxtxt.mathematical.notation.proposal.v4',
            source_definition_sha256=identities['source_definition_sha256'],
            source_projection_id=identities['source_projection_id'], source_view_sha256=identities['source_view_sha256'],
            serializer=dict(id=SERIALIZER, version='1.0.0', implementation_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest()),
            root_id=root[0], nodes=self.nodes, linear_text=root[2],
            latex=dict(inline=equation[1], display=display, packages=['amsmath','amssymb']),
            qualification='Source-derived definition and current declarations; explicit traversal/branch policies; no numerical evaluation or convergence assertion.',
            assumptions=self.assumptions,
            layout_budget=dict(max_occurrences=8192, max_input_text_scalars=262144,
                               max_shaped_glyphs=262144, max_primitives=262144))


def serialize(owner, source):
    value = _Tree(owner, source).build()
    owner.catalog.validate_document(encoded(value), NOTATION, owner.rows[NOTATION]['sha256'])
    return value
