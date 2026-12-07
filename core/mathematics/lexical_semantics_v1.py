"""Common declaration/lexical relationships over a checked expression DAG.

Run after complete installed node/root schema checks. This gate does not
validate provider/rule authority, types, Units, domains, numeric values or
notation, and never grants mathematical admission. The common owner must
bind its receipt to immutable source and all remaining admission gates.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from collections import deque
import re

from definition_graph_v1 import DefinitionGraph


class LexicalSemanticError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def _fail(code, message):
    raise LexicalSemanticError(code, message)


def _id(value):
    return type(value) is str and re.fullmatch(r"[A-Za-z][A-Za-z0-9_.:-]{0,127}", value) is not None


def _ids(values, code):
    if type(values) is not list or len(values) > 8192 or any(not _id(v) for v in values) or len(values) != len(set(values)):
        _fail(code, "Declaration requires bounded unique exact identities")
    return tuple(values)


def check_lexical_bindings(definition, symbols):
    """Prove local identity/scope relationships; no family-name dispatch.

    A scope binder must occur on EVERY root-to-reference path. Propagating
    intersection sets in topological order proves this without unfolding a DAG
    or caching a Boolean from just the first occurrence. Bound declarations use
    distinct immutable IDs; equal labels cannot shadow or capture an ID.
    """
    if type(definition) is not dict or definition.get("kind") != "expression_ast":
        _fail("LexicalProfileUnavailable", "This lexical profile requires a typed expression definition")
    nodes = definition.get("nodes")
    graph = DefinitionGraph(nodes, definition.get("root_node_id"))
    if type(symbols) is not list or len(symbols) > 8192:
        _fail("SymbolLimit", "Supply at most 8192 authoritative Symbol declarations")
    declarations = {}
    for symbol in symbols:
        if type(symbol) is not dict or not _id(symbol.get("id")):
            _fail("SymbolIdentity", "Symbol declaration requires its exact identity")
        identity = symbol["id"]
        if identity in declarations:
            _fail("SymbolDuplicate", "Authoritative Symbol identities must be unique")
        declarations[identity] = symbol
    outputs = _ids(definition.get("output_symbol_ids"), "OutputIdentity")
    if not outputs or any(identity not in declarations or declarations[identity].get("role") != "output" for identity in outputs):
        _fail("OutputIdentity", "Every output must resolve an authoritative output Symbol")
    binders = definition.get("binders")
    if type(binders) is not list or len(binders) > 8192:
        _fail("BinderLimit", "Definition requires at most 8192 binder declarations")
    binder_map = {}
    for binder in binders:
        if type(binder) is not dict or not _id(binder.get("binder_id")):
            _fail("BinderIdentity", "Binder requires its exact identity")
        identity = binder["binder_id"]
        if identity in binder_map:
            _fail("BinderDuplicate", "Binder identities must be unique")
        if binder.get("binding_mode") != "lexical":
            _fail("LexicalProfileUnavailable", "This profile does not establish another binding mode")
        bound = _ids(binder.get("bound_symbol_ids"), "BoundIdentity")
        referenced = _ids(binder.get("referenced_symbol_ids"), "ReferencedIdentity")
        for symbol in bound:
            declaration = declarations.get(symbol)
            if declaration is None or declaration.get("role") not in ("bound_index", "bound_variable"):
                _fail("BinderCapture", "A binder cannot capture a free or undeclared Symbol")
            if declaration.get("scope_owner_binder_id") != identity:
                _fail("ScopeOwner", "Bound Symbol must resolve its exact declared binder owner")
        if any(symbol not in declarations for symbol in referenced):
            _fail("SymbolMissing", "Binder references an undeclared Symbol")
        binder_map[identity] = (binder, bound, referenced)
    for identity, symbol in declarations.items():
        if symbol.get("role") in ("bound_index", "bound_variable"):
            owner = symbol.get("scope_owner_binder_id")
            if owner not in binder_map or identity not in binder_map[owner][1]:
                _fail("ScopeOwner", "Bound Symbol must belong to its declared definition binder")
        elif "scope_owner_binder_id" in symbol:
            _fail("ScopeOwner", "An unbound Symbol cannot claim lexical binder ownership")
    index = {node["id"]: node for node in nodes}
    owners = {}
    enter = {}
    known_binders = {
        "gxtxt.math.sum.finite.v1": "finite_integer_range",
        "gxtxt.math.series.formal.v1": "formal_integer_series",
    }
    for node in nodes:
        attributes = node.get("attributes")
        if type(attributes) is not dict:
            _fail("NodeAttributes", "Node requires its checked typed attributes")
        binder_id = attributes.get("binder_id")
        if binder_id is None:
            continue
        if binder_id not in binder_map:
            _fail("BinderMissing", "A binding operator references an undeclared binder")
        if node.get("operator_id") not in known_binders:
            _fail("LexicalProfileUnavailable", "The binding operator needs another reviewed lexical rule profile")
        if binder_id in owners:
            _fail("BinderOwnerDuplicate", "A binder has more than one distinct operator owner")
        binder, bound, referenced = binder_map[binder_id]
        semantics = binder.get("semantics")
        if type(semantics) is not dict or semantics.get("kind") != known_binders[node["operator_id"]]:
            _fail("BinderSemantics", "Binding operator and declared semantics disagree")
        children = node["children"]
        if len(children) != 1 or semantics.get("body_node_id") != children[0]:
            _fail("BinderBody", "Lexical body must be the actual ordered operator child")
        symbol = semantics.get("index_symbol_id")
        if bound != (symbol,) or declarations[symbol].get("role") != "bound_index":
            _fail("BinderCapture", "An integer-index binder binds exactly its declared index")
        expected_map = [{"root_node_id": children[0], "visible_bound_symbol_ids": [symbol]}]
        if binder.get("scope_map") != expected_map:
            _fail("ScopeMap", "Declared visibility differs from the actual reviewed lexical body edge")
        owners[binder_id] = node["id"]
        enter[(node["id"], 0)] = binder_id
    if set(owners) != set(binder_map):
        _fail("BinderUnused", "Binder declaration has no reachable operator owner")
    indegree = {identity: 0 for identity in index}
    for node in nodes:
        for child in node["children"]:
            indegree[child] += 1
    root = definition["root_node_id"]
    pending = deque([root])
    active = {root: frozenset()}
    # None means the top level; the private sentinel means incoming paths have
    # different immediate parents. A new body edge resets either state to its
    # actual binder, so closed shared subexpressions remain representable.
    ambiguous_parent = object()
    nearest = {root: None}
    parent_claims = 0
    visited = 0
    references = 0
    references_by_operator = {
        "gxtxt.math.symbol.reference.v1": None,
        "gxtxt.math.constant.reference.v1": "constant",
        "gxtxt.math.parameter.reference.v1": "parameter",
        "gxtxt.math.parameter.component.v1": "parameter",
    }
    while pending:
        identity = pending.popleft()
        node = index[identity]
        context = active[identity]
        visited += 1
        operator = node["operator_id"]
        if operator in references_by_operator:
            symbol = node["attributes"].get("symbol_id")
            if symbol not in declarations:
                _fail("SymbolMissing", "Expression references an undeclared authoritative Symbol")
            declaration = declarations[symbol]
            role = references_by_operator[operator]
            if role is not None and declaration.get("role") != role:
                _fail("ReferenceRole", "Typed reference disagrees with its authoritative Symbol role")
            if declaration.get("role") in ("bound_index", "bound_variable") and declaration["scope_owner_binder_id"] not in context:
                _fail("ScopeEscape", "Bound Symbol escapes its lexical owner on at least one source path")
            references += 1
        binder_id = node["attributes"].get("binder_id")
        if binder_id in binder_map:
            binder = binder_map[binder_id][0]
            if "parent_binder_id" in binder:
                claimed_parent = binder["parent_binder_id"]
                if (claimed_parent not in binder_map or claimed_parent == binder_id or
                        nearest[identity] != claimed_parent):
                    _fail("ParentScope", "Declared parent must be the uniform immediate enclosing binder on every source path")
                parent_claims += 1
            for symbol in binder_map[binder_id][2]:
                declaration = declarations[symbol]
                if declaration.get("role") in ("bound_index", "bound_variable") and declaration["scope_owner_binder_id"] not in context:
                    _fail("ScopeEscape", "Binder's external reference escapes its outer lexical context")
        for ordinal, child in enumerate(node["children"]):
            scope = enter.get((identity, ordinal))
            outgoing = context | {scope} if scope is not None else context
            active[child] = active[child] & outgoing if child in active else outgoing
            outgoing_parent = scope if scope is not None else nearest[identity]
            if child not in nearest:
                nearest[child] = outgoing_parent
            elif nearest[child] != outgoing_parent:
                nearest[child] = ambiguous_parent
            indegree[child] -= 1
            if indegree[child] == 0:
                pending.append(child)
    if visited != len(nodes):
        _fail("LexicalGraph", "Lexical dataflow did not cover the complete checked graph")
    return {"schema": "gxtxt.math.lexical-relationship-receipt.v1",
            "node_count": visited, "edge_count": graph.receipt()["edge_count"],
            "symbol_count": len(declarations), "binder_count": len(binders),
            "reference_nodes_checked": references, "parent_claims_checked": parent_claims,
            "all_source_paths_checked": True,
            "lexical_relationships_valid": True, "binder_rule_authority_checked": False,
            "provider_admission": False, "mathematical_admission": False}
