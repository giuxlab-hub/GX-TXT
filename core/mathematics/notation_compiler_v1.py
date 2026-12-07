"""Generate bounded source-derived notation and safe LaTeX, never evaluate it.

This is an internal generated-plan proposal, distinct from sealed C03v3. Full
source/provider/type/unit/binder/domain/retained admission precedes production
use. Cached notation/LaTeX in source data is never an authority.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import json
from pathlib import Path
import re

from definition_graph_v1 import DefinitionGraph
from scalar_semantics_v1 import check_scalar


class NotationError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def fail(code, message):
    raise NotationError(code, message)


GREEK = dict(zip("αβγδεζηθικλμνξπρστυφχψωΓΔΘΛΞΠΣΦΨΩ",
                ("alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi pi rho sigma tau upsilon phi chi psi omega Gamma Delta Theta Lambda Xi Pi Sigma Phi Psi Omega").split()))
ESCAPE = {"\\": r"\textbackslash{}", "{": r"\{", "}": r"\}", "$": r"\$", "&": r"\&", "#": r"\#", "%": r"\%", "_": r"\_", "^": r"\textasciicircum{}", "~": r"\textasciitilde{}"}
ESCAPE.update({"<":r"\textless{}",">":r"\textgreater{}","|":r"\textbar{}",
               '"':r"\texttt{\char34}","'":r"\textquotesingle{}","`":r"\textasciigrave{}","-":"{-}"})


def text_tex(value, *, wrap=False):
    if type(value) is not str or len(value.encode("utf-8")) > 4096:
        fail("TextLimit", "Notation text exceeds its bounded source-preserving formatter")
    result = []
    run=0
    for character in value:
        if character in GREEK:
            result.append("\\ensuremath{\\" + GREEK[character] + "}")
        elif 32 <= ord(character) <= 126:
            result.append(ESCAPE.get(character, character))
        else:
            fail("TextUnavailable", "A source character needs an admitted additional font/LaTeX policy")
        run=0 if character==" " else run+1
        if wrap and run==16:
            result.append(r"\hspace{0pt}");run=0
    if wrap:
        # A fixed LaTeX paragraph box wraps source prose without shrinking it.
        # Zero-width glue also bounds unbroken source identifiers; it inserts
        # no character, macro name or filename supplied by the source.
        return r"\text{\parbox{0.80\linewidth}{\raggedright "+"".join(result)+r"\strut}}"
    return r"\text{" + "".join(result) + "}"


def symbol_tex(label):
    if type(label) is str and re.fullmatch("[A-Za-z]", label):
        return label
    if label in GREEK:
        return "\\" + GREEK[label]
    return text_tex(label)


class Compiler:
    def __init__(self, codec, framework):
        self.codec = codec
        self.framework = Path(framework)
        projector = self.framework / "core/mathematics/source_projection_v1.tcl"
        self.projector_sha256 = hashlib.sha256(projector.read_bytes()).hexdigest()
        codec._tcl.call("source", str(projector))

    def _new(self, kind, primary, children, content, latex, linear):
        if len(self.nodes) >= 8192 or len(latex.encode("utf-8")) > 262144:
            fail("WorkLimit", "Notation expansion exceeds its occurrence/LaTeX budget")
        identity = "n" + str(len(self.nodes))
        node = {"id": identity, "kind": kind, "primary_source": primary,
                "children": children, "content": content, "linear": linear}
        size = len(json.dumps(node, ensure_ascii=False, separators=(",", ":")).encode("utf-8"))
        self.plan_bytes += size
        self.text_bytes += len(latex.encode("utf-8")) + len(linear.encode("utf-8"))
        if self.plan_bytes > 8388608 or self.text_bytes > 2097152:
            fail("WorkLimit", "Notation plan exceeds its aggregate generation budget")
        self.nodes.append(node)
        return {"id": identity, "latex": latex, "linear": linear}

    def _token(self, node, role, ordinal, primary, value, display, contexts=()):
        if len(self.tokens) >= 32768:
            fail("WorkLimit", "Notation token count exceeds its budget")
        token = {"notation_node_id": node["id"], "role": role, "ordinal": ordinal,
                 "primary_source": primary, "context_sources": list(contexts),
                 "semantic_value": value, "display_text": display}
        self.plan_bytes += len(json.dumps(token, ensure_ascii=False, separators=(",", ":")).encode("utf-8"))
        if self.plan_bytes > 8388608:
            fail("WorkLimit", "Notation tokens exceed their aggregate budget")
        self.tokens.append(token)

    def _anchor(self, identity, path):
        self.graph.occurrence(self.root, path, identity)
        return {"kind": "definition_node", "node_id": identity, "root_node_id": self.root, "child_path": list(path)}

    def _symbol(self, identity):
        if identity not in self.symbols:
            fail("SymbolMissing", "Notation references an absent Symbol declaration")
        return self.symbols[identity]

    def _symbol_tex(self, symbol):
        label = symbol_tex(symbol["label"])
        if symbol["label"] in self.colliding_labels:
            return r"\underbrace{"+label+r"}_{"+text_tex("Symbol ID: "+symbol["id"])+"}"
        return label

    def _symbol_linear(self, symbol):
        return json.dumps(symbol["label"],ensure_ascii=False)+" {Symbol ID: "+json.dumps(symbol["id"],ensure_ascii=False)+"}"

    def _value_field(self, primary, value, role, contexts=()):
        latex, linear = self._scalar_text(value)
        node = self._new("source_field",primary,[],{"value":value,"role":role},latex,linear)
        self._token(node,role,0,primary,value,linear,contexts)
        return node

    def _scalar_text(self, value):
        check_scalar(value)
        kind = value["kind"]
        if kind == "integer": return value["decimal"], value["decimal"]
        if kind == "rational":
            return r"\frac{"+value["numerator"]+"}{"+value["denominator"]+"}", value["numerator"]+"/"+value["denominator"]
        if kind == "decimal":
            body = value["coefficient"]+r"\cdot10^{"+str(value["exponent"])+"}"
            return r"\underbrace{"+body+r"}_{\text{"+value["qualification"]+" decimal}}", value["coefficient"]+"*10^"+str(value["exponent"])+" ("+value["qualification"]+" decimal)"
        if kind in ("binary32", "binary64"):
            width, fraction, bias = (32,23,127) if kind == "binary32" else (64,52,1023)
            bits = int(value["bits"],16);sign = "-" if bits >> (width-1) else ""
            exponent = (bits >> fraction) & (255 if width==32 else 2047)
            mantissa = bits & ((1<<fraction)-1)
            if exponent: mantissa += 1<<fraction
            power = (exponent-bias if exponent else 1-bias)-fraction
            body = sign+str(mantissa)+(r"\cdot2^{"+str(power)+"}" if mantissa else "")
            return r"\underbrace{"+body+r"}_{\text{stored "+kind+"}}", sign+str(mantissa)+("*2^"+str(power) if mantissa else "")+" (stored "+kind+")"
        if kind == "complex":
            real, rl = self._scalar_text(value["real"]);imaginary, il = self._scalar_text(value["imaginary"])
            return r"\left("+real+r"\right)+\mathrm{i}\left("+imaginary+r"\right)", "("+rl+")+i*("+il+")"
        fail("ScalarUnavailable", "This scalar requires an admitted named-constant serializer context")

    def _field(self, pointer, value, role, contexts):
        primary = {"kind": "definition_field", "pointer": pointer}
        if type(value) is dict and "kind" in value:
            latex, linear = self._scalar_text(value)
        elif type(value) is bool:
            linear = "included" if value else "excluded";latex = text_tex(linear)
        elif type(value) is str:
            linear = value;latex = text_tex(value)
        else: fail("FieldUnavailable", "Notation field has no admitted inert formatter")
        node = self._new("source_field", primary, [], {"value": value, "role": role}, latex, linear)
        self._token(node, role, 0, primary, value, linear, contexts)
        return node

    def _render(self, identity, path):
        self.work += 1
        if self.work > 8192:
            fail("WorkLimit", "Shared source expands beyond the notation occurrence budget")
        source = self.source_nodes[identity];operator = source["operator_id"];attributes = source["attributes"]
        primary = self._anchor(identity, path)
        child_ids = source["children"]
        children = [self._render(child, path+[number]) for number, child in enumerate(child_ids)]
        operator_context = [primary]
        if operator == "gxtxt.math.literal.scalar.v1":
            value = attributes["value"];latex, linear = self._scalar_text(value)
            node = self._new("literal",primary,[],{"value":value},latex,linear)
            self._token(node,"value",0,primary,value,linear)
            return node
        if operator == "gxtxt.math.symbol.reference.v1":
            symbol = self._symbol(attributes["symbol_id"]);label = self._symbol_linear(symbol)
            node = self._new("symbol",primary,[],{"symbol_id":symbol["id"],"label":symbol["label"]},self._symbol_tex(symbol),label)
            self._token(node,"symbol",0,primary,symbol["id"],label,[{"kind":"symbol","symbol_id":symbol["id"]}])
            return node
        binary = {"gxtxt.math.arithmetic.add.v1":("+","+"),"gxtxt.math.arithmetic.subtract.v1":("-","-"),"gxtxt.math.arithmetic.multiply.v1":(r"\cdot","*"),"gxtxt.math.relation.equal.v1":("=","="),"gxtxt.math.relation.not_equal.v1":(r"\ne","≠"),"gxtxt.math.relation.less.v1":("<","<"),"gxtxt.math.relation.less_equal.v1":(r"\le","≤"),"gxtxt.math.relation.greater.v1":(">",">"),"gxtxt.math.relation.greater_equal.v1":(r"\ge","≥")}
        if operator in binary:
            if len(children)!=2:fail("Arity","Notation operator arity differs from its source contract")
            tex,display = binary[operator]
            latex = r"\left("+children[0]["latex"]+r"\right)"+tex+r"\left("+children[1]["latex"]+r"\right)"
            linear = "("+children[0]["linear"]+")"+display+"("+children[1]["linear"]+")"
        elif operator in ("gxtxt.math.arithmetic.divide.v1","gxtxt.math.arithmetic.power.v1"):
            if len(children)!=2:fail("Arity","Notation operator arity differs from its source contract")
            if operator.endswith("divide.v1"):
                latex = r"\frac{"+children[0]["latex"]+"}{"+children[1]["latex"]+"}";display="/"
            else:
                latex = r"\left("+children[0]["latex"]+r"\right)^{"+children[1]["latex"]+"}";display="^"
            linear="("+children[0]["linear"]+")"+display+"("+children[1]["linear"]+")"
        elif operator in ("gxtxt.math.arithmetic.positive.v1","gxtxt.math.arithmetic.negative.v1"):
            if len(children)!=1:fail("Arity","Unary notation has the wrong source arity")
            display="+" if operator.endswith("positive.v1") else "-"
            latex=display+r"\left("+children[0]["latex"]+r"\right)";linear=display+"("+children[0]["linear"]+")"
        elif operator in {"gxtxt.math.function."+name+".v1" for name in ("sin","cos","tan","exp","log","log10","sqrt","abs")}:
            if len(children)!=1:fail("Arity","Function notation has the wrong source arity")
            name=operator.split(".")[-2];display=name
            if name=="sqrt":latex=r"\sqrt{"+children[0]["latex"]+"}"
            elif name=="abs":latex=r"\left|"+children[0]["latex"]+r"\right|"
            else:latex=(r"\log_{10}" if name=="log10" else "\\"+name)+r"\left("+children[0]["latex"]+r"\right)"
            linear=name+"("+children[0]["linear"]+")"
        elif operator in ("gxtxt.math.sum.finite.v1","gxtxt.math.series.formal.v1"):
            if len(children)!=1:fail("Arity","Sum/series notation has the wrong source arity")
            binder_id=attributes["binder_id"]
            if binder_id not in self.binders:fail("BinderMissing","Sum notation references an absent binder")
            index,binder=self.binders[binder_id];semantics=binder["semantics"]
            if semantics.get("body_node_id")!=child_ids[0]:fail("BinderBody","Notation binder body differs from the actual operator child")
            formal=operator.endswith("series.formal.v1")
            if semantics.get("kind")!=("formal_integer_series" if formal else "finite_integer_range"):
                fail("BinderKind","Notation operator and exact binding kind disagree")
            symbol=self._symbol(semantics["index_symbol_id"])
            context=[{"kind":"binder","binder_id":binder_id},primary]
            prefix="/binders/"+str(index)+"/semantics/"
            index_primary={"kind":"definition_field","pointer":prefix+"index_symbol_id"}
            index_part=self._new("bound_variable",index_primary,[],{"symbol_id":symbol["id"],"label":symbol["label"]},self._symbol_tex(symbol),self._symbol_linear(symbol))
            self._token(index_part,"index",0,index_primary,symbol["id"],self._symbol_linear(symbol),context+[{"kind":"symbol","symbol_id":symbol["id"]}])
            if formal:
                if semantics["upper_bound"]!={"kind":"positive_infinity"}:fail("SeriesBound","Formal series must preserve its actual infinite bound")
                lower=self._field(prefix+"lower_index",semantics["lower_index"],"lower",context)
                upper=self._new("source_field",{"kind":"definition_field","pointer":prefix+"upper_bound"},[],{"value":semantics["upper_bound"]},r"\infty","positive infinity")
                self._token(upper,"upper",0,{"kind":"definition_field","pointer":prefix+"upper_bound"},semantics["upper_bound"],"∞",context)
                step=self._field(prefix+"step",semantics["step"],"step",context)
                fields=[index_part,lower,upper,step]
                script=index_part["latex"]+r"\in\operatorname{Progression}\left(\text{start}="+lower["latex"]+r",\text{step}="+step["latex"]+r"\right)"
                latex=r"\sum_{\substack{"+script+"}}^{"+upper["latex"]+r"}\left("+children[0]["latex"]+r"\right)"
                claim_id=semantics["convergence_claim_id"]
                claims=[(i,entry) for i,entry in enumerate(self.source["convergence"]["claims"]) if entry["claim_id"]==claim_id]
                if len(claims)!=1:fail("ConvergenceMissing","Formal series requires its exact scoped convergence record")
                claim_index,claim=claims[0];scope=claim["scope"]
                if scope.get("kind")!="binder" or scope.get("binder_id")!=binder_id or scope.get("node_id")!=identity or scope.get("definition_root_node_id")!=self.root:
                    fail("ConvergenceScope","Notation convergence claim belongs to another source scope")
                classification=claim["claim"]["classification"]
                qualifier="Convergence: "+classification
                self._qualification(qualifier,{"kind":"metadata","section":"convergence","pointer":"/claims/"+str(claim_index)+"/claim/classification"},"convergence_status",classification)
                self._convergence_qualifiers(claim_index,claim["claim"])
            else:
                range=semantics["range"]
                fields=[index_part]+[self._field(prefix+"range/"+key,range[key],role,context) for key,role in (("lower","lower"),("upper","upper"),("step","step"),("lower_inclusive","lower_inclusion"),("upper_inclusive","upper_inclusion"))]
                lower,upper,step,first,last=fields[1:]
                script=index_part["latex"]+r"\in\operatorname{IndexRange}\left(\substack{\text{start}="+lower["latex"]+r",\text{stop}="+upper["latex"]+r",\text{step}="+step["latex"]+r"\\\text{start }"+first["latex"]+r",\text{stop }"+last["latex"]+r"}\right)"
                latex=r"\sum_{\substack{"+script+r"}}\left("+children[0]["latex"]+r"\right)"
            linear=("formal series" if formal else "finite sum")+"("+", ".join(field["linear"] for field in fields)+"; "+children[0]["linear"]+")"
            return self._new("series" if formal else "sum",primary,[field["id"] for field in fields]+[child["id"] for child in children],{"binder_id":binder_id,"range_formatter":"explicit_declared_traversal.v1"},latex,linear)
        elif operator=="gxtxt.math.piecewise.branch.v1":
            if len(children)!=2:fail("Arity","Piecewise branch requires exact predicate and value")
            return self._new("branch",primary,[child["id"] for child in children],{"branch_id":attributes["branch_id"]},children[1]["latex"]+" & "+children[0]["latex"],children[1]["linear"]+" if "+children[0]["linear"])
        elif operator=="gxtxt.math.piecewise.v1":
            if not children or any(self.node_by_id(child["id"])["kind"]!="branch" for child in children):fail("PiecewiseShape","Piecewise notation requires source branch children")
            if attributes.get("unmatched_policy")!="undefined" or attributes.get("selection_policy") not in ("disjoint_domains","first_match"):
                fail("PiecewisePolicy","This piecewise policy requires another admitted formatter")
            declaration_index=self.node_indices[identity]
            policy_anchor={"kind":"definition_field","pointer":"/nodes/"+str(declaration_index)+"/attributes/unmatched_policy"}
            otherwise=self._field(policy_anchor["pointer"],"undefined","otherwise",operator_context)
            latex=r"\begin{cases}"+r"\\".join(child["latex"] for child in children)+r"\\"+otherwise["latex"]+r" & \text{otherwise}\end{cases}"
            linear="piecewise in source order: "+"; ".join(child["linear"] for child in children)+"; otherwise undefined"
            self._qualification("Branch policy: "+attributes["selection_policy"],{"kind":"definition_field","pointer":"/nodes/"+str(declaration_index)+"/attributes/selection_policy"},"branch_policy",attributes["selection_policy"])
            node=self._new("piecewise",primary,[child["id"] for child in children]+[otherwise["id"]],{"selection_policy":attributes["selection_policy"]},latex,linear)
            for number,branch_id in enumerate(child_ids):
                branch=self.source_nodes[branch_id];branch_anchor=self._anchor(branch_id,path+[number])
                for slot,role in ((0,"case_predicate"),(1,"case_value")):
                    target=branch["children"][slot]
                    self._token(node,role,number,self._anchor(target,path+[number,slot]),target,target,[branch_anchor])
            return node
        else:fail("OperatorUnavailable","Source operator has no admitted builtin notation template")
        node=self._new("operator",primary,[child["id"] for child in children],{"operator_id":operator},latex,linear)
        self._token(node,"operator",0,primary,operator,display)
        return node

    def node_by_id(self,identity):
        return self.nodes[int(identity[1:])]

    def _qualification(self, text, primary, role, semantic):
        node=self._new("qualification",primary,[],{"text":text},text_tex(text,wrap=True),text)
        self._token(node,role,0,primary,semantic,text)
        self.qualifiers.append(node)
        return node

    def _domain(self,name,label,domain=None,section="domains",pointer=None):
        domain=self.source["domains"][name] if domain is None else domain
        base="/"+name if pointer is None else pointer
        if domain.get("status")!="available":
            fail("DomainUnavailable","Notation requires an explicit available definition/admitted domain")
        representation=domain["representation"]
        if representation.get("kind")!="cartesian_regions":fail("DomainUnavailable","This domain needs an additional registered notation formatter")
        region_tex=[];region_linear=[];interval_nodes=[]
        for region_index,region in enumerate(representation["regions"]):
            if region.get("exclusions"):fail("DomainUnavailable","Domain exclusions must not be omitted from notation")
            interval_tex=[];interval_linear=[]
            for interval_index,interval in enumerate(region["intervals"]):
                symbol=self._symbol(interval["symbol_id"])
                def bound(value):
                    if value["kind"]=="finite":return self._scalar_text(value["value"])
                    if value["kind"]=="negative_infinity":return r"-\infty","-infinity"
                    if value["kind"]=="positive_infinity":return r"\infty","infinity"
                    fail("DomainUnavailable","Unsupported source domain bound")
                lower,ll=bound(interval["lower"]);upper,ul=bound(interval["upper"])
                left="[" if interval["lower_closed"] else "(";right="]" if interval["upper_closed"] else ")"
                number_kind=symbol["type"]["number_kind"]
                if number_kind not in ("real","integer"):fail("DomainUnavailable","Ordered intervals need a real or integer coordinate formatter")
                interval_tex.append(self._symbol_tex(symbol)+r"\in"+(r"\mathbb{Z}\cap" if number_kind=="integer" else "")+left+lower+","+upper+right)
                interval_linear.append(self._symbol_linear(symbol)+" in "+left+ll+","+ul+right+(" intersect integers" if number_kind=="integer" else ""))
                interval_pointer=base+"/representation/regions/"+str(region_index)+"/intervals/"+str(interval_index)
                primary={"kind":"metadata","section":section,"pointer":interval_pointer}
                part=self._new("domain_interval",primary,[],{"interval":interval},interval_tex[-1],interval_linear[-1])
                interval_nodes.append(part["id"])
                self._token(part,"domain_interval",0,primary,interval,interval_linear[-1],[{"kind":"symbol","symbol_id":symbol["id"]}])
            region_tex.append(r"\left("+r",\quad ".join(interval_tex)+r"\right)")
            region_linear.append(" and ".join(interval_linear))
        if not region_tex:fail("DomainUnavailable","Empty domain needs an explicit source formatter")
        primary={"kind":"metadata","section":section,"pointer":base}
        latex=text_tex(label)+r"\quad"+r"\;\text{or}\;".join(region_tex)
        node=self._new("domain",primary,interval_nodes,{"domain_id":domain["domain_id"],
            "region_semantics":"cartesian_union.v1",
            "region_interval_counts":[len(region["intervals"]) for region in representation["regions"]]},latex,label+": "+" or ".join(region_linear))
        self.qualifiers.append(node)

    def _convergence_qualifiers(self,index,claim):
        prefix="/claims/"+str(index)+"/claim/"
        scope=self.source["convergence"]["claims"][index]["scope"]
        scope_text="Convergence scope: binder "+scope["binder_id"]+", node "+scope["node_id"]+", root "+scope["definition_root_node_id"]
        self._qualification(scope_text,{"kind":"metadata","section":"convergence","pointer":"/claims/"+str(index)+"/scope"},"convergence_scope",scope)
        def emit(field,text,role):
            return self._qualification(text,{"kind":"metadata","section":"convergence","pointer":prefix+field},role,claim[field])
        for field,label in (("spatial_mode","Convergence spatial mode"),("term_mode","Convergence term mode")):
            emit(field,label+": "+claim[field],"convergence_"+field)
        domain=claim["domain"]
        if domain["status"]=="available":
            self._domain(None,"Convergence claim domain",domain,"convergence",prefix+"domain")
        else:
            emit("domain","Convergence claim domain: "+domain["status"]+"; "+domain["reason"],"convergence_domain_status")
        for ordinal,assumption in enumerate(claim["assumptions"]):
            self._qualification("Convergence assumption: "+assumption,{"kind":"metadata","section":"convergence","pointer":prefix+"assumptions/"+str(ordinal)},"convergence_assumption",assumption)
        for ordinal,evidence in enumerate(claim["evidence"]):
            text="Convergence evidence ("+evidence["kind"]+", "+evidence["method_id"]+"): "+evidence["statement"]
            self._qualification(text,{"kind":"metadata","section":"convergence","pointer":prefix+"evidence/"+str(ordinal)},"convergence_evidence",evidence)
        assessment=claim["error_assessment"]
        if assessment["kind"]!="unavailable":fail("ConvergenceUnavailable","An error-expression assessment needs its source-bound formatter")
        emit("error_assessment","Convergence error assessment unavailable: "+assessment["reason"],"convergence_error_assessment")

    def _declaration(self,index,symbol,role_label):
        primary={"kind":"symbol","symbol_id":symbol["id"]}
        unit=symbol["type"]["unit"]["unit_id"];number_kind=symbol["type"]["number_kind"]
        number_tex={"integer":r"\mathbb{Z}","real":r"\mathbb{R}","complex":r"\mathbb{C}"}
        if number_kind not in number_tex:fail("DeclarationUnavailable","Unsupported scalar number kind")
        latex=self._symbol_tex(symbol)+r"\in"+number_tex[number_kind]+r"\quad["+text_tex(unit)+r"]\quad"+text_tex(role_label)
        linear=self._symbol_linear(symbol)+" ["+unit+"], "+role_label+", "+number_kind
        children=[];assignment=symbol.get("declared_assignment");parameter_tokens=[]
        if assignment is not None:
            if assignment.get("kind")!="scalar":fail("AssignmentUnavailable","This declared assignment needs its registered formatter")
            anchor={"kind":"source_field","pointer":"/symbols/"+str(index)+"/declared_assignment/value"}
            value=self._value_field(anchor,assignment["value"],"declared_assignment",[primary]);children.append(value["id"])
            latex+=r"\quad "+self._symbol_tex(symbol)+"="+value["latex"]
            linear+="; "+self._symbol_linear(symbol)+" = "+value["linear"]
        if symbol["id"] in self.parameter_rows:
            if assignment is not None:fail("AssignmentAmbiguous","Parameter value must have one authoritative owner")
            row_index,row=self.parameter_rows[symbol["id"]];value=row["value"]
            if value.get("kind")!="scalar" or row["constraint_node_ids"] or row["declaration_role"] not in ("fixed","fixed_index_bound"):
                fail("AssignmentUnavailable","This parameter profile needs its complete registered formatter")
            component=value["component"]
            if component["covariance_binding"]["kind"]!="not_applicable":fail("AssignmentUnavailable","Parameter covariance needs its complete registered formatter")
            if component["indices"] or component["unit_ref"]!={"symbol_id":symbol["id"],"logical_flat_index":0} or component["fit_role"]!="fixed":
                fail("AssignmentUnavailable","This parameter component needs its complete registered formatter")
            anchor={"kind":"source_field","pointer":"/parameters/"+str(row_index)+"/value/value"}
            part=self._value_field(anchor,value["value"],"parameter_assignment",[primary]);children.append(part["id"])
            latex+=r"\quad "+self._symbol_tex(symbol)+"="+part["latex"]+r"\quad"+text_tex(row["declaration_role"])
            linear+="; "+self._symbol_linear(symbol)+" = "+part["linear"]+"; "+row["declaration_role"]
            component_text="component "+component["component_id"]+", "+component["fit_role"]+", unit Symbol "+symbol["id"]+"[0]"
            latex+=r"\quad"+text_tex(component_text);linear+="; "+component_text
            parameter_tokens=[("parameter_declaration_role","/parameters/"+str(row_index)+"/declaration_role",row["declaration_role"],row["declaration_role"]),
                              ("parameter_component","/parameters/"+str(row_index)+"/value/component",component,component_text)]
        node=self._new("symbol_declaration",primary,children,{"symbol_id":symbol["id"],"label":symbol["label"],"unit_id":unit,"role":symbol["role"],"number_kind":number_kind},latex,linear)
        self._token(node,"declaration_symbol",0,primary,symbol["id"],self._symbol_linear(symbol))
        for field,role,value in (("unit/unit_id","declared_unit",unit),("number_kind","scalar_number_kind",number_kind)):
            self._token(node,role,0,{"kind":"source_field","pointer":"/symbols/"+str(index)+"/type/"+field},value,value,[primary])
        for role,pointer,value,display in parameter_tokens:
            self._token(node,role,0,{"kind":"source_field","pointer":pointer},value,display,[primary])
        self.qualifiers.append(node)

    def compile(self,json_bytes,object_schema_id):
        self.nodes=[];self.tokens=[];self.qualifiers=[];self.plan_bytes=0;self.text_bytes=0;self.work=0
        self.source=self.codec.decode(json_bytes)
        raw=self.codec._tcl.call("::GX::MathematicalSource::project",json_bytes,object_schema_id)
        identities={str(key):str(self.codec._tcl.call("dict","get",raw,key)) for key in self.codec._tcl.splitlist(self.codec._tcl.call("dict","keys",raw))}
        definition=self.source["definition"];self.root=definition["root_node_id"]
        self.graph=DefinitionGraph(definition["nodes"],self.root)
        self.source_nodes={node["id"]:node for node in definition["nodes"]}
        self.node_indices={node["id"]:index for index,node in enumerate(definition["nodes"])}
        symbols=self.source["symbols"]
        if type(symbols) is not list or len(symbols)>256:fail("Symbols","Source Symbol declaration budget is invalid")
        self.symbols={symbol["id"]:symbol for symbol in symbols}
        if len(self.symbols)!=len(symbols):fail("Symbols","Duplicate Symbol identities cannot be rendered")
        labels=[symbol["label"] for symbol in symbols]
        self.colliding_labels={label for label in labels if labels.count(label)>1}
        self.parameter_rows={row["symbol_id"]:(index,row) for index,row in enumerate(self.source["parameters"])}
        if len(self.parameter_rows)!=len(self.source["parameters"]):fail("AssignmentAmbiguous","Duplicate parameter value owners")
        for identity in self.parameter_rows:
            if self._symbol(identity)["role"]!="parameter":fail("AssignmentAmbiguous","A parameter value must reference a parameter Symbol")
        for row in self.source["constants"]:
            symbol=self._symbol(row["symbol_id"])
            if symbol["role"]!="constant" or "declared_assignment" not in symbol:fail("AssignmentUnavailable","Constant membership needs its authoritative declared value formatter")
        self.binders={binder["binder_id"]:(index,binder) for index,binder in enumerate(definition["binders"])}
        if len(self.binders)!=len(definition["binders"]):fail("Binders","Duplicate binder identities cannot be rendered")
        body=self._render(self.root,[])
        self._domain("definition","Definition domain")
        self._domain("admitted_evaluation","Admitted query domain")
        if definition["kind"]=="expression_ast":
            outputs=definition["output_symbol_ids"]
            if len(outputs)!=1:fail("OutputsUnavailable","Multiple-output notation requires its registered formatter")
            output=self._symbol(outputs[0]);order=self.source["domains"]["definition"]["coordinate_order"]
            if len(set(order))!=len(order) or set(order)!={symbol["id"] for symbol in symbols if symbol["role"]=="free_input"}:fail("InputOrder","Function arguments must preserve the source coordinate order")
            inputs=[self._symbol(identity) for identity in order]
            lhs=self._symbol_tex(output)+"("+",".join(self._symbol_tex(symbol) for symbol in inputs)+")"
            signature_primary={"kind":"definition_field","pointer":"/output_symbol_ids/0"}
            signature=self._new("function_signature",signature_primary,[],{"output_symbol_id":output["id"],"output_label":output["label"],"input_symbol_ids":order,"input_labels":[symbol["label"] for symbol in inputs]},lhs,self._symbol_linear(output)+"("+",".join(self._symbol_linear(symbol) for symbol in inputs)+")")
            self._token(signature,"output_symbol",0,signature_primary,output["id"],self._symbol_linear(output),[{"kind":"symbol","symbol_id":output["id"]}])
            for index,symbol in enumerate(inputs):
                self._token(signature,"signature_input",index,{"kind":"symbol","symbol_id":symbol["id"]},symbol["id"],self._symbol_linear(symbol),[{"kind":"metadata","section":"domains","pointer":"/definition/coordinate_order/"+str(index)}])
            equation=lhs+"="+body["latex"]
            equation_node=self._new("definition_equation",{"kind":"definition_field","pointer":""},[signature["id"],body["id"]],{"definition_kind":"expression_ast"},equation,signature["linear"]+" := "+body["linear"])
            self._token(equation_node,"definition_relation",0,{"kind":"definition_field","pointer":"/kind"},"expression_ast","=")
        elif definition["kind"]=="formal_relation":equation=body["latex"];equation_node=body
        else:fail("ModelUnavailable","Retained numerical models require their complete producer-profile serializer")
        role_labels={"free_input":"input","output":"output","bound_index":"index","parameter":"parameter","constant":"constant"}
        for index,symbol in enumerate(symbols):
            if symbol["role"] not in role_labels or symbol["type"].get("kind")!="scalar":fail("DeclarationUnavailable","This Symbol declaration needs its registered notation formatter")
            self._declaration(index,symbol,role_labels[symbol["role"]])
        status=self.source["scientific_status"]
        labels={"mathematical_class":{"exact_definition":"Exact definition","formal_object":"Formal","finite_approximation":"Finite approximation","retained_fitted_model":"Retained fitted model"},"evaluation_snapshot":{"not_requested":"Not evaluated","formal_only":"Not evaluated (formal)"}}
        for field,role in (("mathematical_class","mathematical_class"),("evaluation_snapshot","evaluation_state")):
            value=status[field] if field!="evaluation_snapshot" else status[field]["state"]
            pointer="/"+field+("/state" if field=="evaluation_snapshot" else "")
            if value not in labels[field]:fail("StatusUnavailable","This scientific status needs an admitted qualifier formatter")
            self._qualification(labels[field][value],{"kind":"metadata","section":"scientific_status","pointer":pointer},role,value)
        precision=status["source_precision"]
        for field,label in (("source_exactness","Source precision"),("rounding_policy","Source rounding"),("representations","Source representations")):
            value=precision[field];display=", ".join(value) if type(value) is list else value
            self._qualification(label+": "+display,{"kind":"metadata","section":"scientific_status","pointer":"/source_precision/"+field},"source_"+field,value)
        assumption_regions=[]
        assumptions=self.source["scientific_assumptions"]
        if len(assumptions)>256 or len({item["id"] for item in assumptions})!=len(assumptions):fail("Assumptions","Source assumptions must have bounded unique identities")
        for index,assumption in enumerate(self.source["scientific_assumptions"]):
            node=self._qualification(assumption["statement"],{"kind":"metadata","section":"scientific_assumptions","pointer":"/"+str(index)+"/statement"},"assumption_statement",assumption["statement"])
            region={"assumption_id":assumption["id"],"notation_node_id":node["id"]}
            if "domain_id" in assumption:
                domain_id=assumption["domain_id"]
                scope=self._qualification("Assumption "+assumption["id"]+" applies to domain: "+domain_id,{"kind":"metadata","section":"scientific_assumptions","pointer":"/"+str(index)+"/domain_id"},"assumption_scope",domain_id)
                region["scope_notation_node_id"]=scope["id"]
            assumption_regions.append(region)
        snippet=equation
        if self.qualifiers:snippet=r"\begin{gathered}"+equation+r"\\"+r"\\".join(node["latex"] for node in self.qualifiers)+r"\end{gathered}"
        if len(snippet.encode("utf-8"))>262144:fail("OutputLimit","LaTeX snippet exceeds256KiB")
        scene=self._new("scene",{"kind":"complete_source_view","sha256":identities["source_view_sha256"],"projection_id":identities["source_projection_id"]},[equation_node["id"]]+[node["id"] for node in self.qualifiers],{},snippet,equation_node["linear"]+"; "+"; ".join(node["linear"] for node in self.qualifiers))
        return {"schema":"gxtxt.mathematics.generated-notation.proposal.v1","source_identities":identities,
                "serializer":{"id":"gxtxt.mathematics.source-notator.v1","implementation_sha256":hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),"projector_sha256":self.projector_sha256},
                "root_id":scene["id"],"nodes":self.nodes,"tokens":self.tokens,"assumption_regions":assumption_regions,
                "latex":snippet,"latex_packages":["amsmath","amssymb"],"linear":scene["linear"],
                "full_source_type_unit_binding_domain_provider_admission":False,"mathematical_admission":False}
