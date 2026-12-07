"""Native notation for the fitted Fourier provider's inclusive, unit-step harmonic sum."""
# SPDX-License-Identifier: GPL-3.0-or-later
import struct

from indexed_formula_layout_v1 import IndexedLayout


class FourierLayout(IndexedLayout):
    def _ast_sum_boxes(self, content, lower, upper, body, size, level):
        if (content['form'] != 'finite sum' or not content['lower_inclusive'] or not content['upper_inclusive']
                or content['range_step'] != {'kind':'integer','decimal':'1'}):
            return super()._ast_sum_boxes(content,lower,upper,body,size,level)
        script = self._script_size(size,level)
        index = self._symbol_text(content['index_label'],content['index_symbol_id'],script,level+1)
        subscript = self._row([index,self._text('=',script),lower],script/12)
        sigma = self._glyph(0x2211,size,self._constant(size,'display_operator_min_height'))
        width = max(sigma.width,subscript.width,upper.width)
        below = max(self._constant(size,'lower_limit_baseline_drop_min'),
                    sigma.descent+self._constant(size,'lower_limit_gap_min')+subscript.ascent)
        above = sigma.ascent+size/9+upper.descent
        limits = self._combine([(sigma,(width-sigma.width)/2,0),
                                (subscript,(width-subscript.width)/2,below),
                                (upper,(width-upper.width)/2,-above)],width)
        return self._row([limits,self._group(body,size)],size/5)

    def _ast_scalar(self, value, size, level):
        if value['kind'] == 'binary64':
            number, = struct.unpack('>d',bytes.fromhex(value['bits']))
            return self._text(repr(number),size)
        return super()._ast_scalar(value,size,level)
