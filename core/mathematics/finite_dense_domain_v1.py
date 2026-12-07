"""Check the lexical, dimensional and Cartesian meaning of a dense-coefficient finite polynomial."""
# SPDX-License-Identifier: GPL-3.0-or-later
from definition_graph_v1 import DefinitionGraph
from domain_semantics_v1 import _Request, DomainSemanticError
from finite_dense_coefficients_v1 import OPERATOR, bind_dense_coefficients
from finite_sum_domain_v1 import ARITY, SUM
from ordered_scalar_v1 import BoundedRealArithmetic, OrderedRealContext
from unit_type_semantics_v1 import _scalar, _promote


BINARY = {'gxtxt.math.arithmetic.add.v1':'+', 'gxtxt.math.arithmetic.subtract.v1':'-',
          'gxtxt.math.arithmetic.multiply.v1':'*'}
REFERENCES = {'gxtxt.math.symbol.reference.v1':('free_input','bound_index'),
              'gxtxt.math.parameter.reference.v1':('parameter',), 'gxtxt.math.constant.reference.v1':('constant',)}


def reject(code, message):
    raise DomainSemanticError(code, message)


class DensePolynomialDomain(_Request):
    """Use the original interval and membership rules on the actual coordinate declarations."""
    def __init__(self, source, authority, *, maximum_work=1000000):
        if type(maximum_work) is not int or not 1 <= maximum_work <= 1000000:
            reject('DomainWorkBudget', 'The finite domain requires a bounded validation allowance')
        self.source, self.authority, self.maximum_work = source, authority, maximum_work
        self.tables, self.relationships = bind_dense_coefficients(source, authority, maximum_work=maximum_work)
        definition = source['definition']
        self.nodes = {r['id']:r for r in definition['nodes']}
        self.graph = DefinitionGraph(definition['nodes'],definition['root_node_id'])
        self.symbols = {r['id']:r for r in source['symbols']}
        self.order, self.arithmetic = OrderedRealContext(), BoundedRealArithmetic()
        self.work = sum(len(t.values) for t in self.tables.values())
        self.cuts = {}
        self.parameters = {}
        self.node_types, self.plans = {}, {}
        # All recursive walks below follow this acyclic, depth-checked source graph.
        signature = {}
        constants = set()
        params = {p['symbol_id']:p for p in source['parameters']}
        declared_constants = [row['symbol_id'] for row in source['constants']]
        for symbol in source['symbols']:
            identity, role, typ = symbol['id'], symbol['role'], symbol['type']
            if identity in self.tables:
                continue
            if (typ['kind'] != 'scalar' or typ['number_kind'] not in ('integer','real')
                    or role not in ('bound_index','free_input','output','constant','parameter')):
                reject('FinitePolynomialSymbol', 'The dense finite polynomial requires real scalar operands or bound vectors')
            number, unit = typ['number_kind'], authority.unit(typ['unit'])
            signature[identity] = _scalar(number,unit)
            if role == 'bound_index' and (number != 'integer' or authority.power(unit,1,1)['dimension_key'] != '1'):
                reject('IndexType','The finite binder requires a dimensionless integer')
            value = None
            if role == 'constant':
                constants.add(identity)
                if symbol.get('declared_assignment',{}).get('kind') != 'scalar':
                    reject('FinitePolynomialConstant','A constant must own its declared scalar value')
                value = symbol['declared_assignment']['value']
            elif 'declared_assignment' in symbol:
                reject('FinitePolynomialAssignment','Only a constant may own an initial scalar assignment')
            if role == 'parameter':
                p = params.get(identity, {})
                val = p.get('value',{})
                if (p.get('declaration_role') != 'fixed' or p['constraint_node_ids'] or val.get('kind') != 'scalar'
                        or val['component']['fit_role'] != 'fixed' or val['component']['indices']
                        or val['component']['covariance_binding']['kind'] != 'not_applicable'
                        or val['component']['unit_ref'] != {'symbol_id':identity,'logical_flat_index':0}):
                    reject('ParameterComponent','A scalar coefficient requires its own fixed component and Unit reference')
                value = self.parameters[identity] = val['value']
            if value is not None:
                self.scalar(value)
                if number == 'integer' and value['kind'] != 'integer':
                    reject('AssignmentType','A coefficient value cannot narrow its declared number kind')
        if len(declared_constants) != len(constants) or set(declared_constants) != constants:
            reject('FinitePolynomialConstant','Constant declarations must identify every current constant exactly once')
        if set(params) != set(self.tables) | set(self.parameters):
            reject('ParameterSymbol','A Parameter declaration has no matching source Symbol')
        free = [s['id'] for s in self.symbols.values() if s['role'] == 'free_input']
        outputs = [s['id'] for s in self.symbols.values() if s['role'] == 'output']
        bound = [s['id'] for s in self.symbols.values() if s['role'] == 'bound_index']
        binder = definition['binders'][0]
        if (len(free) != 1 or len(outputs) != 1 or definition['output_symbol_ids'] != outputs
                or bound != [binder['semantics']['index_symbol_id']]):
            reject('FinitePolynomialSignature','The sum must bind one index and retain one free input and output')
        self.coordinate, self.output = free[0], outputs[0]
        self.root = definition['root_node_id']
        self.body = self.nodes[self.root]['children'][0]
        self._infer(self.root,signature)
        result, expected = self.node_types[self.root], signature[self.output]
        self.output_plan = authority.arithmetic('+',expected['unit'],result['unit'])
        if expected['number_kind'] == 'integer' and (result['number_kind'] != 'integer' or not self.output_plan['right_scale'].is_integer()):
            reject('OutputType','The output declaration would narrow a real result')
        self.policy = source['evaluation_policy']['finite_policies'][0]['policy']
        if 'empty_identity' in self.policy:
            authority.arithmetic('+',result['unit'],authority.unit(self.policy['empty_identity']['unit']))
        self.domains = {key:self.domain(row,key) for key,row in source['domains'].items()}
        self._check_domains()
        authority.assert_current()

    def _infer(self, identity, signature):
        if identity in self.node_types:
            return self.node_types[identity]
        self.charge()
        node = self.nodes[identity]
        op, attrs = node['operator_id'], node['attributes']
        expected = 1 if op in (OPERATOR,SUM) else ARITY.get(op)
        if len(node['children']) != expected or (op == SUM and identity != self.root):
            reject('FinitePolynomialOperator','The summand requires an unsupported operation or arity')
        children = [self._infer(child,signature) for child in node['children']]
        if op == OPERATOR:
            table = self.tables[attrs['symbol_id']]
            value = _scalar(table.number_kind,table.unit)
        elif op in REFERENCES:
            symbol = attrs['symbol_id']
            if symbol not in signature or self.symbols[symbol]['role'] not in REFERENCES[op]:
                reject('FinitePolynomialReference','A scalar reference must name its declared operand')
            value = signature[symbol]
        elif op == 'gxtxt.math.literal.scalar.v1':
            scalar = attrs['value']
            self.scalar(scalar)
            value = _scalar('integer' if scalar['kind']=='integer' else 'real','1')
        elif op in BINARY:
            left,right = children
            plan = self.authority.arithmetic(BINARY[op],left['unit'],right['unit'])
            # Multiplying by a pure number preserves the stored coefficient Unit.
            # Obtain the identity scales from the same Registry. Converting a
            # millivolt value to volts and back would round each term prematurely.
            units = (left['unit'],right['unit'])
            if BINARY[op] == '*' and '1' in units:
                dimensionless = units.index('1')
                operand = units[1-dimensionless]
                identity_plan = self.authority.arithmetic('+',operand,operand)
                pure_scale = plan[('left_scale','right_scale')[dimensionless]]
                if pure_scale == 1.0 and identity_plan['dimension_key'] == plan['dimension_key']:
                    plan = identity_plan
            kind = _promote(left,right)
            if kind == 'integer' and any(not plan[k].is_integer() for k in ('left_scale','right_scale')):
                kind = 'real'
            value = _scalar(kind,plan['output_unit'])
            self.plans[identity] = plan
        else:
            # The remaining allowed operations are unary sign and the root sum.
            value = children[0]
        self.node_types[identity] = value
        return value

    def _check_domains(self):
        stated = self.domains['definition']
        if stated is None or stated['order'] != (self.coordinate,):
            reject('FinitePolynomialCoordinate','The definition must give a Cartesian set for the free input')
        active = [row for row in self.domains.values() if row is not None]
        if len({row['id'] for row in active}) != len(active):
            reject('DomainIdentity','Declared domain slots require distinct identities')
        for row in active:
            self.compatible(stated,row)
        if 2*len(self.cuts[self.coordinate])+1 > min(65536,self.maximum_work):
            reject('DomainCellBudget','The Cartesian partition exceeds its allowed work')
        admitted, query = self.domains['admitted_evaluation'],self.domains['requested_query_or_sample']
        self.membership_cells = self.cells = 0
        for _, representative in self.atoms(self.coordinate):
            point = {self.coordinate:representative}
            inside = self.inside(stated,point)
            allowed = admitted is not None and self.inside(admitted,point)
            if (allowed and not inside) or (query is not None and self.inside(query,point) and not allowed):
                reject('DomainInclusion','Declared query and admission sets must lie within their enclosing domains')
            self.membership_cells += 1
            self.cells += int(inside)

    def receipt(self):
        return dict(schema='gxtxt.math.dense-finite-polynomial-domain.v1',coordinate=self.coordinate,
            domain_relationships_valid=True,total_real_polynomial=True,binding_policy=self.relationships,
            coefficient_shapes={k:len(t.values) for k,t in self.tables.items()},coefficient_values_checked=True,
            scalar_unit_types=dict(graph=self.graph.receipt(),inferred_node_types=self.node_types,
                                   original_Unit_plans=self.plans,output_conversion_plan=self.output_plan),
            membership_cells_classified=self.membership_cells,definition_cells_proved=self.cells,
            primitive_proof_work=self.work,numeric_samples_evaluated=0,execution_authorized=False,
            mathematical_admission=False)
