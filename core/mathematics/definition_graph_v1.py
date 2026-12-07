"""Bounded DAG and exact occurrence checks after full installed-node schemas.

No expression evaluation, binder/capture proof, source permission or notation
fidelity is established here. The common owner binds this gate to its immutable
native-decoded source and complete admission context.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import re


class GraphSemanticError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def _fail(code, message):
    raise GraphSemanticError(code, message)


def _identity(value):
    return type(value) is str and re.fullmatch(r"[A-Za-z][A-Za-z0-9_.:-]{0,127}", value) is not None


class DefinitionGraph:
    """Retain immutable IDs/edges, never unfold shared expression occurrences."""
    def __init__(self, nodes, root_node_id):
        if type(nodes) is not list or not 1 <= len(nodes) <= 8192:
            _fail("NodeLimit", "Definition requires one to8192 nodes")
        if not _identity(root_node_id):
            _fail("RootIdentity", "Definition root requires its exact typed identifier")
        edges = {}
        edge_count = 0
        for node in nodes:
            if type(node) is not dict or not _identity(node.get("id")):
                _fail("NodeIdentity", "Definition node requires its exact typed identifier")
            identity = node["id"]
            if identity in edges:
                _fail("NodeDuplicate", "Definition contains duplicate node identities")
            children = node.get("children")
            if type(children) is not list or len(children) > 128 or any(not _identity(child) for child in children):
                _fail("ChildIdentity", "Definition children require at most128 exact typed identifiers")
            edge_count += len(children)
            if edge_count > 131072:
                _fail("EdgeLimit", "Definition exceeds the shared structural edge budget")
            edges[identity] = tuple(children)
        if root_node_id not in edges:
            _fail("RootMissing", "Definition root is absent from its node snapshot")
        if any(child not in edges for children in edges.values() for child in children):
            _fail("ChildMissing", "Definition references a node outside its snapshot")
        color = {root_node_id: 1}
        heights = {}
        postorder = []
        stack = [(root_node_id, iter(edges[root_node_id]))]
        while stack:
            current, children = stack[-1]
            try:
                child = next(children)
            except StopIteration:
                height = 1 + max((heights[child] for child in edges[current]), default=0)
                if height > 64:
                    _fail("DepthLimit", "Definition path exceeds64 nodes")
                heights[current] = height
                postorder.append(current)
                color[current] = 2
                stack.pop()
                continue
            state = color.get(child, 0)
            if state == 1:
                _fail("Cycle", "Definition contains a directed cycle")
            if state == 0:
                if len(stack) >= 64:
                    _fail("DepthLimit", "Definition path exceeds64 nodes")
                color[child] = 1
                stack.append((child, iter(edges[child])))
        if len(color) != len(edges):
            _fail("Unreachable", "Definition contains nodes outside its declared root")
        # Store only immutable source graph projections. Caller list mutations
        # cannot change a previously checked occurrence or child ordinal.
        self._edges = edges
        self._root = root_node_id
        self._postorder = tuple(postorder)
        self._height = heights[root_node_id]
        self._edge_count = edge_count

    def receipt(self):
        return {"schema": "gxtxt.math.definition-graph-check.v1", "root_node_id": self._root,
                "node_count": len(self._edges), "edge_count": self._edge_count,
                "maximum_path_nodes": self._height, "graph_valid": True,
                "mathematical_admission": False}

    def occurrence(self, definition_root_id, child_ordinal_path, expected_node_id):
        """Resolve one source occurrence, retaining each exact child ordinal."""
        if definition_root_id != self._root or not _identity(expected_node_id):
            _fail("OccurrenceRoot", "Occurrence must name this exact definition root and typed target")
        if type(child_ordinal_path) not in (tuple, list) or len(child_ordinal_path) > 63:
            _fail("OccurrencePath", "Occurrence path must contain at most63 exact child ordinals")
        current = self._root
        for ordinal in child_ordinal_path:
            if type(ordinal) is not int or ordinal < 0 or ordinal >= len(self._edges[current]):
                _fail("OccurrencePath", "Occurrence child ordinal is invalid for its exact source node")
            current = self._edges[current][ordinal]
        if current != expected_node_id:
            _fail("OccurrenceTarget", "Occurrence path does not reach its claimed source node")
        return {"definition_root_id": self._root, "child_ordinal_path": list(child_ordinal_path),
                "node_id": current, "mathematical_admission": False}
