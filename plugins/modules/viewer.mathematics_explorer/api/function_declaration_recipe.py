"""Project a saved Mathematics declaration through the registered scalar AST contract."""
# SPDX-License-Identifier: GPL-3.0-or-later
from decimal import Decimal
import math
import struct


def declaration_provider(handoff):
    units = handoff['units']
    return ('function.quantity_real_ast_v1' if any(unit != '1' for unit in units.values())
            else 'function.scalar_real_ast_v1')


def binary(value):
    value = float(value)
    if not math.isfinite(value):
        raise ValueError('The mathematical declaration contains a nonfinite value.')
    return dict(kind='binary64', bits=struct.pack('>d', value).hex())


class Declaration:
    def __init__(self, handoff, context):
        if (handoff['schema'] != 'gxtxt.mathematics.function-handoff.v1'
                or context['provider']['provider_id'] != declaration_provider(handoff)):
            raise ValueError('Choose a saved Mathematics Function and the registered declaration constructor.')
        self.source = handoff
        self.sample_operations = [
            'evaluate' for dependency in context['provider']['required_apis']
            if context['provider']['provider_id'] == 'function.quantity_real_ast_v1'
            and dependency['api_id'] == 'NUMERIC_API_v1'
            and dependency['capabilities'] == ['safe_mathematical_expressions']
        ]
        self.ref = handoff['reference']
        self.operators = {row['operator_id']:row['schema_sha256'] for row in context['operators']}
        self.context_id = context['unit_context']['fingerprint_sha256']
        self.origin = dict(kind='declared', sources=[], statement='Declared in the saved Mathematics Explorer Workspace.')
        self.nodes = []
        self.symbols = {}
        self.parameters = []
        self.constants = []
        self.references = {}
        self.definitions = {}
        self.constant_index = 0
        self.symbol('x','x','free_input',handoff['units']['x'])

    def unit(self, name):
        return dict(unit_id=name, registry_context_sha256=self.context_id, quantity_semantics='linear')

    def symbol(self, ident, label, role, unit):
        row = dict(id=ident, label=label, role=role, origin=self.origin, type=dict(
            kind='scalar', number_kind='real', shape=[], unit=self.unit(unit), precision_intent='binary64'))
        self.symbols[ident] = row
        return row

    def fresh(self, base):
        reserved = set(self.source['units']) | set(self.symbols)
        name = base
        i = 0
        while name in reserved:
            i += 1
            name = base+str(i)
        return name

    def node(self, op, children=(), **attributes):
        operator = 'gxtxt.math.' + op + '.v1'
        if operator not in self.operators:
            raise ValueError('The installed mathematical notation cannot represent '+op+'.')
        name = 'n' + str(len(self.nodes))
        self.nodes.append(dict(id=name, operator_id=operator, operator_schema_sha256=self.operators[operator],
                               children=list(children), attributes=attributes))
        return name

    def constant(self, ident, label, value, unit):
        row = self.symbol(ident,label,'constant',unit)
        row['declared_assignment'] = dict(kind='scalar', value=binary(value))
        self.constants.append(dict(symbol_id=ident))
        return self.node('constant.reference', symbol_id=ident)

    def lookup(self, ident, program):
        if ident in self.references:
            return self.references[ident]
        if ident == 'x':
            ref = self.node('symbol.reference',symbol_id='x')
        elif ident in program['constant_values']:
            ref = self.constant(ident,ident,program['constant_values'][ident],'1')
        elif ident in self.source['values']:
            self.symbol(ident,ident,'parameter',self.source['units'][ident])
            component = dict(component_id=ident, indices=[], unit_ref=dict(symbol_id=ident,logical_flat_index=0),
                             fit_role='fixed', covariance_binding=dict(kind='not_applicable',
                                 reason='The value is a saved Mathematics parameter.'))
            self.parameters.append(dict(symbol_id=ident,declaration_role='fixed',constraint_node_ids=[],
                                        value=dict(kind='scalar',value=binary(self.source['values'][ident]),component=component),
                                        origin=self.origin))
            ref = self.node('parameter.reference',symbol_id=ident)
        elif ident in self.source['definitions']:
            ref = self.program(self.source['definitions'][ident])
        else:
            raise ValueError('No saved declaration owns mathematical symbol '+ident+'.')
        self.references[ident] = ref
        return ref

    def program(self, program):
        stack = []
        operations = {'+':'add','-':'subtract','*':'multiply','/':'divide','^':'power','u-':'negative','u+':'positive'}
        for token in program['postfix']:
            k, name, arity = token['kind'], token['text'], token['arity']
            if k == 'id':
                stack.append(self.lookup(name,program))
            elif k == 'num':
                decimal = Decimal(name)
                value = float(decimal)
                if value.is_integer() and abs(value) <= 2**53 and decimal == int(value):
                    literal = dict(kind='integer', decimal=str(int(value)))
                else:
                    literal = binary(value)
                stack.append(self.node('literal.scalar',value=literal))
            else:
                if not 1 <= arity <= len(stack):
                    raise ValueError('The saved expression has an invalid operand count.')
                if k == 'op' and name in operations:
                    op = 'arithmetic.' + operations[name]
                elif k == 'func' and name in ('sin','cos','tan','exp','log','log10','sqrt','abs') and arity == 1:
                    op = 'function.' + name
                else:
                    raise ValueError('The installed scalar Function cannot represent the Numeric operation '+name+'.')
                children = stack[-arity:]
                del stack[-arity:]
                stack.append(self.node(op,children))
        if len(stack) != 1:
            raise ValueError('Expected one scalar output from the saved Numeric expression.')
        return stack[0]

    def domain(self, slot, regions, unit):
        return dict(status='available',domain_id='domain.'+slot,coordinates=[dict(symbol_id='x',
                    unit=self.unit(unit),role='independent')],coordinate_order=['x'],frame_id='mathematics_workspace',
                    orientation='direct',representation=dict(kind='cartesian_regions', regions=regions),
                    coverage=dict(kind='mathematical_definition' if slot=='definition' else 'declared_admission',
                                  qualified_statement='Connected intervals of the selected saved Function.',sources=[]),
                    origin=self.origin)

    def recipe(self):
        fn, = [fn for fn in self.source['declaration']['functions'] if fn['id']==self.ref['function_id']]
        branches = [b for b in self.source['branches'] if b['regions']]
        if not branches:
            raise ValueError('The selected Function has no admitted interval in the saved domain.')
        units = {b['program']['output_unit'] for b in branches}
        if len(units) != 1:
            raise ValueError('Branches with different output units require an explicit common output conversion.')
        output = self.fresh('response')
        self.symbol(output,fn['label'] or fn['id'],'output',units.pop())
        regions = []
        choices = []
        for branch in branches:
            body = self.program(branch['program'])
            tests = []
            for region in branch['regions']:
                interval = dict(symbol_id='x')
                clauses = []
                for edge in ('lower','upper'):
                    interval[edge] = dict(kind='finite',value=binary(region[edge]))
                    closed = interval[edge+'_closed'] = region[edge+'_closed']
                    if len(branches)>1:
                        ident = self.fresh('boundary'+str(self.constant_index))
                        self.constant_index += 1
                        bound = self.constant(ident,ident,region[edge],self.source['units']['x'])
                        comparison = ('greater' if edge=='lower' else 'less') + ('_equal' if closed else '')
                        clauses.append(self.node('relation.'+comparison,(self.lookup('x',branch['program']),bound)))
                regions.append(dict(intervals=[interval],exclusions=[]))
                if clauses:
                    tests.append(self.node('condition.and',clauses))
            if tests:
                condition = tests[0]
                for alternative in tests[1:]:
                    condition = self.node('condition.or',(condition,alternative))
                choices.append(self.node('piecewise.branch',(condition,body),branch_id=branch['id']))
        root = self.node('piecewise',choices,selection_policy='disjoint_domains',unmatched_policy='undefined') if choices else body
        domains = {k:self.domain(k,regions,self.source['units']['x']) for k in ('definition','admitted_evaluation')}
        for key,status in [('training','not_applicable'),('held_validation','not_applicable'),
                           ('requested_query_or_sample','not_requested')]:
            domains[key] = dict(status=status,reason='This Workspace declares the Function independently of observations or queries.',origin=self.origin)
        identity = self.ref
        citation = 'urn:gxtxt:workspace:{document_id}:{generation}:{revision}:{workspace_sha256}#function={function_id}'.format(**identity)
        return dict(schema='gxtxt.mathematical.ast-recipe.v1',definition=dict(kind='expression_ast',root_node_id=root,
                    nodes=self.nodes,binders=[],output_symbol_ids=[output]), symbols=list(self.symbols.values()),
                    constants=self.constants,parameters=self.parameters,domains=domains,
                    source_precision=dict(source_exactness='approximate',representations=['binary64','integer'],
                                          rounding_policy='original_binary_state',origin=self.origin),
                    evaluation_policy=dict(default_action='notation_only',operations=self.sample_operations,precision_intent='binary64',
                        budgets=dict(max_terms=0,max_samples=4096,max_primitive_work=1000000,max_retained_bytes=8388608,
                                     timeout_ms=30000,cancellation_required=True),assumptions=[],finite_policies=[]),
                    convergence=dict(claims=[]),scientific_assumptions=[],metadata=dict(
                        title=fn['label'] or fn['id'], description='Mathematics Explorer declaration from '+self.source['declaration']['title']+'.',
                        tags=['mathematics','declared'],references=[dict(label='Saved Mathematics Function',identifier=citation)],
                        origin=self.origin))
