"""Extend the native C03 layout with lexical subscripts and ordered wrapped qualifiers."""
# SPDX-License-Identifier: GPL-3.0-or-later
from ast_indexed_c03_layout_v1 import prepare
from formula_layout_v1 import Layout, fail


class IndexedLayout(Layout):
    def compile_c03(self, source, identities, codec, framework):
        if hasattr(self,'used'):
            if hasattr(self,'result'):
                del self.result
            fail('State','Each formula layout owns one source snapshot; create a fresh layout')
        self.used = True
        self.ast_c03 = True
        plan = prepare(source,identities,codec,framework)
        self.notation_source = plan['notation_source']
        return self._compile_nodes(plan)

    def _render(self, identity, size, level=0, depth=0, reading_width=None):
        previous = getattr(self,'_subscript',False)
        node = self.nodes[identity]
        self._subscript = node['kind'] == 'ast_scripts' and 'subscript_id' in node['content']
        try:
            return super()._render(identity,size,level,depth,reading_width)
        finally:
            self._subscript = previous

    def _power(self, base, script, size):
        if not self._subscript:
            return super()._power(base,script,size)
        shift = max(self._constant(size,'subscript_shift_down'),script.ascent-self._constant(size,'subscript_top_max'))
        return self._combine([(base,0,0),(script,base.width,shift)],base.width+script.width)

    def _flow(self, boxes, size, width):
        if any(part.descent > size*0.6 for part in boxes):
            return self._stack(boxes,size,size/6)
        return super()._flow(boxes,size,width)
