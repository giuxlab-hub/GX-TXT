"""Exact bounded Cartesian-domain and first real-expression preimage checks.

Original native/full-schema, binding and scalar/Unit/type gates precede this
component. No expression parser, numerical sampling or provider authority is
introduced. Atom representatives classify rectangular membership only; interval
proofs, never representative values, establish expression guards.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from dataclasses import dataclass
from fractions import Fraction
from itertools import product
from math import prod

from definition_graph_v1 import DefinitionGraph
from finite_index_law_v1 import check_finite_index_law
from ordered_scalar_v1 import OrderedRealContext, BoundedRealArithmetic
from unit_type_semantics_v1 import OriginalUnitAuthority


class DomainSemanticError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def _fail(code, message):
    raise DomainSemanticError(code, message)


@dataclass(frozen=True)
class Interval:
    lower: object
    upper: object
    lower_closed: bool = False
    upper_closed: bool = False

    def contains(self, value):
        return ((self.lower is None or value>self.lower or self.lower_closed and value==self.lower)
                and (self.upper is None or value<self.upper or self.upper_closed and value==self.upper))

    def positive(self):
        return self.lower is not None and (self.lower>0 or self.lower==0 and not self.lower_closed)

    def nonnegative(self):
        return self.lower is not None and self.lower>=0

    def nonzero(self):
        return self.positive() or self.upper is not None and (self.upper<0 or self.upper==0 and not self.upper_closed)

    def point(self):
        return self.lower is not None and self.lower==self.upper and self.lower_closed and self.upper_closed


WHOLE = Interval(None,None)
def _point(value):return Interval(value,value,True,True)


class _Request:
    def __init__(self, source, authority, maximum_work=1000000):
        if type(authority) is not OriginalUnitAuthority:
            _fail("UnitAuthority", "Domain checks require the actual original Unit authority")
        authority.check_source_context(source["unit_context"])
        if type(maximum_work) is not int or not 1 <= maximum_work <= 1000000:
            _fail("DomainWorkBudget", "Exact domain proof requires a bounded original work allowance")
        self.maximum_work = maximum_work
        self.source = source;self.authority = authority
        self.order = OrderedRealContext()
        self.arithmetic = BoundedRealArithmetic()
        self.symbols = {s["id"]:s for s in source["symbols"]}
        self.nodes = {n["id"]:n for n in source["definition"]["nodes"]}
        self.graph = DefinitionGraph(source["definition"]["nodes"],source["definition"]["root_node_id"])
        self.binders = {b["binder_id"]:b for b in source["definition"]["binders"]}
        self.policies = {row["policy_id"]:row for row in source["evaluation_policy"]["finite_policies"]}
        self.parameters = {}
        for parameter in source["parameters"]:
            identity = parameter["symbol_id"]
            if identity in self.parameters:
                _fail("DomainParameter", "A fixed Parameter requires one current scalar owner")
            symbol = self.symbols.get(identity)
            if (symbol is None or symbol["role"] != "parameter" or "declared_assignment" in symbol or
                    parameter["declaration_role"] not in ("fixed", "fixed_index_bound") or
                    parameter["constraint_node_ids"] or parameter["value"]["kind"] != "scalar"):
                _fail("DomainParameter", "Exact Parameter bounds require an unconstrained fixed current scalar value, never an initial assignment")
            self.parameters[identity] = parameter["value"]["value"]
        self.bound_indices = {};self.empty_binders=set()
        self.work = 0; self.cells = 0; self.membership_cells = 0
        self.cuts = {}

    def charge(self, count=1):
        self.work += count
        if self.work>self.maximum_work:_fail("DomainWorkBudget", "Exact domain validation exceeds its primitive-work bound")

    def scalar(self, value):
        return self.order.value(value)

    def exact(self, name, left, right=None):
        return self.arithmetic.operation(name,left,right)

    def negative(self, interval):
        return Interval(self.exact("negative",interval.upper) if interval.upper is not None else None,
                        self.exact("negative",interval.lower) if interval.lower is not None else None,
                        interval.upper_closed,interval.lower_closed)

    def interval(self, row):
        lower = row["lower"];upper = row["upper"]
        if lower["kind"]=="positive_infinity" or upper["kind"]=="negative_infinity":
            _fail("DomainOrder", "An interval cannot start at positive infinity or end at negative infinity")
        lo = self.scalar(lower["value"]) if lower["kind"]=="finite" else None
        hi = self.scalar(upper["value"]) if upper["kind"]=="finite" else None
        if lo is not None and hi is not None and lo>hi:
            _fail("DomainOrder", "Exact lower endpoint exceeds upper endpoint")
        for value in (lo,hi):
            if value is not None:self.cuts[row["symbol_id"]].add(value)
        return Interval(lo,hi,row["lower_closed"],row["upper_closed"])

    def domain(self, row, slot):
        if row["status"]!="available":return None
        coords = row["coordinates"];ids = [r["symbol_id"] for r in coords]
        if len(set(ids))!=len(ids) or set(ids)!=set(row["coordinate_order"]):
            _fail("DomainCoordinate", "Coordinates must uniquely match the complete declared order")
        units = {}
        for coordinate in coords:
            identity = coordinate["symbol_id"]
            if identity not in self.symbols:_fail("DomainCoordinate", "Domain references an undeclared Symbol")
            symbol = self.symbols[identity];typ = symbol["type"]
            if typ["kind"]!="scalar" or typ["number_kind"] not in ("integer","real"):
                _fail("DomainProfileUnavailable", "Cartesian real-domain proof needs real or integer coordinate Symbols")
            if typ["number_kind"]=="integer":
                _fail("DomainProfileUnavailable", "Discrete-coordinate domain partitions require their lattice profile")
            if symbol["role"] not in ("free_input","time","state","generalized_coordinate","generalized_velocity","parameter"):
                _fail("DomainCoordinate", "Domain coordinate role has no supported source meaning")
            coordinate_role={"independent":"free_input", "time":"time", "state":"state",
                             "generalized_coordinate":"generalized_coordinate", "generalized_velocity":"generalized_velocity",
                             "family_control":"parameter", "bound_index":"bound_index"}[coordinate["role"]]
            if symbol["role"]!=coordinate_role:
                _fail("DomainCoordinate", "Domain coordinate role differs from its authoritative Symbol role")
            unit = self.authority.unit(coordinate["unit"])
            if coordinate["unit"]!=typ["unit"]:
                _fail("DomainUnit", "Coordinate and Symbol must use identical original coordinates in this exact profile")
            units[identity] = unit
            self.cuts.setdefault(identity,{Fraction(0)})
        representation = row["representation"]
        if representation["kind"]!="cartesian_regions":
            _fail("DomainProfileUnavailable", "This profile proves Cartesian regions with Cartesian exclusions")
        def box(intervals):
            if len(intervals)!=len(ids) or {i["symbol_id"] for i in intervals}!=set(ids):
                _fail("DomainCoordinate", "Every Cartesian box must specify each coordinate exactly once")
            return {i["symbol_id"]:self.interval(i) for i in intervals}
        regions=[]
        for region in representation["regions"]:
            regions.append((box(region["intervals"]),tuple(box(e["intervals"]) for e in region["exclusions"])))
        return {"id":row["domain_id"],"slot":slot,"order":tuple(row["coordinate_order"]),
                "frame":row["frame_id"],"orientation":row["orientation"],"units":units,"regions":tuple(regions)}

    def inside(self, domain, values):
        def box(row):
            for identity,interval in row.items():
                self.charge()
                if not interval.contains(values[identity]):return False
            return True
        return any(box(outer) and not any(box(exclusion) for exclusion in exclusions)
                   for outer,exclusions in domain["regions"])

    def compatible(self, left, right):
        if any(left[k]!=right[k] for k in ("order","frame","orientation","units")):
            _fail("DomainFrame", "Compared domains require identical coordinate order, frame, orientation and original units")

    def atoms(self, identity):
        cuts = sorted(self.cuts[identity]);result=[]
        if not cuts:return [(WHOLE,Fraction(0))]
        result.append((Interval(None,cuts[0]),self.exact("add",cuts[0],Fraction(-1))))
        for index,value in enumerate(cuts):
            result.append((_point(value),value))
            if index+1<len(cuts):
                next_value=cuts[index+1]
                middle=self.exact("divide",self.exact("add",value,next_value),Fraction(2))
                result.append((Interval(value,next_value),middle))
        result.append((Interval(cuts[-1],None),self.exact("add",cuts[-1],Fraction(1))))
        return result

    def guard(self, name, left, right):
        # Endpoints are exact. Open touching endpoints establish strict order.
        def less(a,b):
            if a.upper is not None and b.lower is not None and (a.upper<b.lower or a.upper==b.lower and not(a.upper_closed and b.lower_closed)):return True
            if a.lower is not None and b.upper is not None and a.lower>=b.upper:return False
            return None
        if name in ("greater","greater_equal"):
            left,right=right,left;name="less" if name=="greater" else "less_equal"
        if name=="less":answer=less(left,right)
        elif name=="less_equal":
            opposite=less(right,left);answer=None if opposite is None else not opposite
        else:
            if left.point() and right.point():answer=left.lower==right.lower
            elif less(left,right) is True or less(right,left) is True:answer=False
            else:answer=None
            if name=="not_equal" and answer is not None:answer=not answer
        if answer is None:_fail("DomainPredicateUnavailable", "No exact constant-truth proof for a predicate on this whole cell")
        return answer

    def infer(self, identity, coordinates, memo):
        self.charge()
        if identity in memo:return memo[identity]
        node=self.nodes[identity];a=node["attributes"]
        op=node["operator_id"].removeprefix("gxtxt.math.").removesuffix(".v1")
        def child(index):return self.infer(node["children"][index],coordinates,memo)
        def numeric(value):
            if type(value) is not tuple or len(value)!=2 or type(value[0]) is not Interval:
                _fail("DomainType", "A numeric domain rule requires its typed scalar range")
            return value
        if op=="literal.scalar":
            v=self.scalar(a["value"]);answer=(_point(v),a["value"]["kind"]=="integer")
        elif op=="literal.boolean":answer=a["value"]
        elif op in ("symbol.reference","constant.reference","parameter.reference"):
            symbol=self.symbols[a["symbol_id"]];identity_symbol=symbol["id"]
            if identity_symbol in coordinates:answer=(coordinates[identity_symbol],False)
            elif identity_symbol in self.bound_indices:answer=(self.bound_indices[identity_symbol],True)
            elif identity_symbol in self.parameters:
                value=self.parameters[identity_symbol];answer=(_point(self.scalar(value)),value["kind"]=="integer")
            elif "declared_assignment" in symbol and symbol["declared_assignment"]["kind"]=="scalar":
                value=symbol["declared_assignment"]["value"];answer=(_point(self.scalar(value)),value["kind"]=="integer")
            elif symbol.get("declared_assignment",{}).get("kind")=="boolean":
                answer=symbol["declared_assignment"]["value"]
            else:_fail("DomainValueUnavailable", "Source reference has no exact coordinate, bound index or fixed scalar assignment")
        elif op.startswith("relation."):
            left,_=numeric(child(0));right,_=numeric(child(1));answer=self.guard(op.split('.')[1],left,right)
        elif op in ("condition.and","condition.or","condition.not"):
            values=[self.infer(i,coordinates,memo) for i in node["children"]]
            if any(type(v) is not bool for v in values):_fail("DomainType", "Logical predicates require Boolean ranges")
            answer=not values[0] if op=="condition.not" else all(values) if op=="condition.and" else any(values)
        elif op=="piecewise":
            matches=[]
            for branch_id in node["children"]:
                branch=self.nodes[branch_id]
                if branch["operator_id"]!="gxtxt.math.piecewise.branch.v1":_fail("DomainType", "Piecewise child is not a branch")
                condition=self.infer(branch["children"][0],coordinates,memo)
                if type(condition) is not bool:_fail("DomainType", "Branch predicate lacks exact truth over this whole cell")
                if condition:matches.append(branch)
            if len(matches)>1 and a["selection_policy"]=="disjoint_domains":
                _fail("PiecewiseOverlap", "Declared disjoint branches overlap in the stated definition domain")
            if not matches:_fail("PiecewiseCoverage", "Stated definition domain contains an unmatched undefined point or cell")
            answer=self.infer(matches[0]["children"][1],coordinates,memo)
        elif op=="series.partial_sum":
            series=self.nodes[node["children"][0]]
            if series["operator_id"]!="gxtxt.math.series.formal.v1":
                _fail("DomainPartialSum", "A finite prefix requires its actual formal series descriptor")
            binder_id=series["attributes"]["binder_id"]
            semantics=self.binders[binder_id]["semantics"]
            selected=self.policies[a["finite_policy_id"]]
            if selected["binder_id"]!=binder_id or a["finite_policy_id"] not in semantics["finite_policy_ids"]:
                _fail("DomainPartialSum", "A finite prefix must select its own binder's declared policy")
            policy=selected["policy"];law=check_finite_index_law(policy)
            if not law["term_count"]:
                if self.authority.unit(policy["empty_identity"]["unit"])!="1":
                    _fail("DomainUnit", "Empty prefix identity must retain the original dimensionless Unit")
                answer=(_point(Fraction(0)),True)
            else:
                bounds=policy["range"];lo=self.scalar(bounds["lower"]);step=self.scalar(bounds["step"])
                first=self.exact("add",lo,self.exact("multiply",Fraction(law["first_anchor_offset"]),step))
                last=self.exact("add",lo,self.exact("multiply",Fraction(law["last_anchor_offset"]),step))
                index_symbol=semantics["index_symbol_id"]
                previous=self.bound_indices.get(index_symbol)
                self.bound_indices[index_symbol]=Interval(min(first,last),max(first,last),True,True)
                try:
                    # The series is a descriptor here, not an infinite value.
                    # A fresh memo prevents body ranges from another prefix or
                    # a separate formal occurrence being reused at this bound.
                    numeric(self.infer(semantics["body_node_id"],coordinates,{}))
                    answer=(WHOLE,False)
                finally:
                    if previous is None:self.bound_indices.pop(index_symbol,None)
                    else:self.bound_indices[index_symbol]=previous
        elif op in ("sum.finite","series.formal","formal.qualify"):
            if op=="sum.finite" and a["binder_id"] in self.empty_binders:
                answer=(_point(Fraction(0)),True)
            else:
                numeric(child(0));answer=(WHOLE,False)
        elif op in ("arithmetic.positive","arithmetic.negative"):
            value,integer=numeric(child(0));answer=(value if op.endswith('positive') else self.negative(value),integer)
        elif op.startswith("arithmetic."):
            left,li=numeric(child(0));right,ri=numeric(child(1));name=op.split('.')[1]
            if name in ("add","subtract"):
                if name=="subtract":right=self.negative(right)
                lo=self.exact("add",left.lower,right.lower) if left.lower is not None and right.lower is not None else None
                hi=self.exact("add",left.upper,right.upper) if left.upper is not None and right.upper is not None else None
                answer=(Interval(lo,hi,left.lower_closed and right.lower_closed,left.upper_closed and right.upper_closed),li and ri)
            elif name=="multiply":
                if None in (left.lower,left.upper,right.lower,right.upper):answer=(WHOLE,li and ri)
                else:
                    values=[(self.exact("multiply",x,y),xc and yc) for x,xc in ((left.lower,left.lower_closed),(left.upper,left.upper_closed)) for y,yc in ((right.lower,right.lower_closed),(right.upper,right.upper_closed))]
                    lo=min(v for v,c in values);hi=max(v for v,c in values)
                    # Include zero attained in the interior, even if all box
                    # endpoints are open. Closure must never lose that value.
                    answer=(Interval(lo,hi,any(c for v,c in values if v==lo) or lo==0 and (left.contains(0) or right.contains(0)),any(c for v,c in values if v==hi) or hi==0 and (left.contains(0) or right.contains(0))),li and ri)
            elif name=="divide":
                if not right.nonzero():_fail("OperatorDomain", "Denominator is not proved nonzero on the entire stated domain cell")
                answer=(WHOLE,False)
            elif name=="power":
                if right.point() and right.lower.denominator==1 and abs(right.lower)<=16:
                    exponent=int(right.lower)
                    if exponent<0 and not left.nonzero():_fail("OperatorDomain", "Negative integer power requires nonzero base on the whole cell")
                    if exponent==0:answer=(_point(Fraction(1)),True)
                    elif exponent<0 or None in (left.lower,left.upper):answer=(WHOLE,li and exponent>0)
                    else:
                        values=[(self.exact("power",left.lower,exponent),left.lower_closed),(self.exact("power",left.upper,exponent),left.upper_closed)]
                        if exponent%2==0 and left.contains(0):values.append((Fraction(0),True))
                        lo=min(v for v,c in values);hi=max(v for v,c in values)
                        answer=(Interval(lo,hi,any(c for v,c in values if v==lo),any(c for v,c in values if v==hi)),li)
                elif ri and right.nonnegative():
                    # Named initial nonnegative-integer-monomial convention:
                    # exponent0 gives1, including at base0, as original Numeric.
                    answer=(WHOLE,li)
                elif right.point() and right.lower>0 and left.nonnegative():
                    answer=(Interval(Fraction(0),None,left.contains(0),False),False)
                elif left.positive():answer=(WHOLE,False)
                else:_fail("OperatorDomain", "Real noninteger power needs a proved positive base; no implicit odd-root or complex branch")
            else:_fail("DomainProfileUnavailable", "Arithmetic operator lacks an exact domain rule")
        elif op.startswith("function."):
            value,integer=numeric(child(0));name=op.split('.')[1]
            if name in ("log","log10"):
                if not value.positive():_fail("OperatorDomain", "Real logarithm requires strict positivity over the entire stated domain cell")
                answer=(WHOLE,False)
            elif name=="sqrt":
                if not value.nonnegative():_fail("OperatorDomain", "Real square root requires nonnegative input over the entire stated domain cell")
                answer=(Interval(Fraction(0),None,not value.positive(),False),False)
            elif name=="exp":answer=(Interval(Fraction(0),None),False)
            elif name in ("sin","cos"):answer=(Interval(Fraction(-1),Fraction(1),True,True),False)
            elif name=="abs":
                if value.nonnegative():answer=(value,integer)
                elif value.upper is not None and value.upper<=0:answer=(self.negative(value),integer)
                else:answer=(Interval(Fraction(0),None,True,False),integer)
            else:_fail("DomainProfileUnavailable", "Function requires another exact preimage/branch rule")
        else:_fail("DomainProfileUnavailable", "Operator has no supported real-domain proof rule")
        memo[identity]=answer
        return answer


def check_cartesian_real_domains(source, authority, *, maximum_work=1000000):
    """Prove exact set inclusion/branch/first-real preimages, without sampling."""
    request=_Request(source,authority,maximum_work)
    definition=source["definition"]
    if definition["kind"]!="expression_ast":_fail("DomainProfileUnavailable", "This domain profile requires an expression AST")
    for symbol in source["symbols"]:
        if symbol["type"]["kind"]=="scalar" and symbol["type"]["unit"]["unit_id"]!="1":
            _fail("DomainProfileUnavailable", "Exact range proofs require original dimensionless coordinates for every scalar declaration")
    domains={name:request.domain(row,name) for name,row in source["domains"].items()}
    active=[d for d in domains.values() if d is not None]
    if len({d["id"] for d in active})!=len(active):_fail("DomainIdentity", "Distinct domain slots require unique exact domain identities")
    stated=domains["definition"];admitted=domains["admitted_evaluation"]
    if stated is None:_fail("DomainProfileUnavailable", "Real-domain admission requires an explicit stated definition domain")
    for domain in active:request.compatible(stated,domain)
    # Add literal boundaries before partitioning. This is an exact guard-cell
    # refinement, not a source numeric grid and not an evaluation sample set.
    constants=[]
    for node in request.nodes.values():
        if node["operator_id"]=="gxtxt.math.literal.scalar.v1":constants.append(request.scalar(node["attributes"]["value"]))
    for value in request.parameters.values():constants.append(request.scalar(value))
    for symbol in source["symbols"]:
        assignment=symbol.get("declared_assignment",{})
        if assignment.get("kind")=="scalar":constants.append(request.scalar(assignment["value"]))
    for identity in stated["order"]:request.cuts[identity].update(constants)
    policies={p["policy_id"]:p["policy"] for p in source["evaluation_policy"]["finite_policies"]}
    for binder in request.binders.values():
        semantics=binder["semantics"]
        if semantics["kind"]=="finite_integer_range":
            policy=policies[semantics["finite_policy_id"]];law=check_finite_index_law(policy)
            bounds=semantics["range"];lo=request.scalar(bounds["lower"]);step=request.scalar(bounds["step"])
            if law["term_count"]:
                first=request.exact("add",lo,request.exact("multiply",Fraction(law["first_anchor_offset"]),step))
                last=request.exact("add",lo,request.exact("multiply",Fraction(law["last_anchor_offset"]),step))
                request.bound_indices[semantics["index_symbol_id"]]=Interval(min(first,last),max(first,last),True,True)
            else:
                request.empty_binders.add(binder["binder_id"])
                if authority.unit(policy["empty_identity"]["unit"])!="1":
                    _fail("DomainUnit", "Empty sum identity must use this profile's original dimensionless coordinate")
        elif semantics["kind"]=="formal_integer_series":
            request.bound_indices[semantics["index_symbol_id"]]=Interval(request.scalar(semantics["lower_index"]),None,True,False)
        else:_fail("DomainProfileUnavailable", "Binder needs another original domain profile")
    atoms=[request.atoms(i) for i in stated["order"]]
    if prod(len(a) for a in atoms)>65536:_fail("DomainCellBudget", "Exact Cartesian proof exceeds its cell bound")
    # All inferred coordinate arithmetic in this initial exact profile is in
    # dimensionless original coordinates. Physical quantity proofs require the
    # same original plans plus a separately qualified scale arithmetic profile.
    if any(u!="1" for u in stated["units"].values()):
        _fail("DomainProfileUnavailable", "Physical coordinate range proofs require their original-scale arithmetic profile")
    for cells in product(*atoms):
        values={i:cell[1] for i,cell in zip(stated["order"],cells)}
        coordinates={i:cell[0] for i,cell in zip(stated["order"],cells)}
        request.membership_cells+=1
        inside=request.inside(stated,values)
        if admitted is not None and request.inside(admitted,values) and not inside:
            _fail("DomainInclusion", "Admitted evaluation domain exceeds the exact definition set")
        query=domains.get("requested_query_or_sample")
        if query is not None and request.inside(query,values) and (admitted is None or not request.inside(admitted,values)):
            _fail("DomainInclusion", "Requested query domain exceeds the exact admitted evaluation set")
        if inside:
            request.infer(definition["root_node_id"],coordinates,{})
            request.cells+=1
    authority.assert_current()
    return {"schema":"gxtxt.math.cartesian-real-domain-receipt.v1", "profile":"exact-cartesian-first-real-v1",
            "arithmetic":"exact_rational_bounds", "domain_relationships_valid":True,
            "definition_cells_proved":request.cells,"membership_cells_classified":request.membership_cells,
            "primitive_proof_work":request.work,"ordered_scalars":request.order.receipt(),
            "derived_arithmetic":request.arithmetic.receipt(),
            "nonnegative_integer_monomial_zero_exponent":"one_including_zero_base",
            "numeric_exponent_transport_checked":False,"finite_result_or_precision_checked":False,
            "numeric_samples_evaluated":0,"complex_branch_validity_checked":False,
            "training_or_held_coverage_truth_checked":False,"convergence_truth_checked":False,
            "whole_operation_work_checked":False,"provider_admission":False,"mathematical_admission":False}
