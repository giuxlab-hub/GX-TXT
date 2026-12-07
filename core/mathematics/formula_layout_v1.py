"""Internal source-occurrence layout using the original Native2D text owner.

Input is freshly generated notation, never arbitrary LaTeX or cached Dataset
notation. This component does not grant mathematical or provider admission.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from dataclasses import dataclass
import copy
import hashlib
import json
import math
from pathlib import Path
from tkinter import TclError


class LayoutError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def fail(code, message):
    raise LayoutError(code, message)


@dataclass
class Box:
    width: float
    ascent: float
    descent: float
    primitives: list
    occurrences: list


class Layout:
    """One bounded layout; host is the trusted original CORE Bridge adapter."""

    def __init__(self, host, family="Latin Modern Math", pixel_size=24, line_width=900):
        if type(family) is not str or not family or len(family.encode()) > 128:
            fail("Input", "A bounded plain font family is required")
        if type(pixel_size) not in (int, float) or not math.isfinite(pixel_size) or not 8 <= pixel_size <= 96:
            fail("Input", "Formula base size must be finite within 8..96 pixels")
        if type(line_width) not in (int, float) or not math.isfinite(line_width) or not 100 <= line_width <= 4096:
            fail("Input", "Formula reading width must be finite within 100..4096 pixels")
        self.host, self.family, self.size, self.line_width = host, family, float(pixel_size), float(line_width)
        self.measurements, self.fonts, self.glyph_data, self.glyph_metrics = {}, {}, {}, {}
        self.calls, self.hash_bytes = 0, 0

    def _call(self, name, *args):
        self.calls += 1
        if self.calls > 4096:
            fail("WorkLimit", "Formula layout exceeds its native measurement budget")
        return self.host.call("::gx::native2d::" + name, *args)

    def _dict(self, value):
        return self.host.as_dict(value)

    def _font(self, size):
        if size not in self.fonts:
            if len(self.fonts) >= 8:
                fail("WorkLimit", "Formula layout exceeds eight actual font scales")
            raw = self._inspect(size, ord("x"))
            if not self.host.tcl.getboolean(raw["math_table_present"]):
                fail("FontUnavailable", "The actual shaped font has no MATH table")
            constants = {}
            for name, record in self._dict(raw["constants"]).items():
                row = self._dict(record)
                constants[name] = (int(row["value"]), str(row["unit"]))
            self.fonts[size] = constants
        return self.fonts[size]

    def _inspect(self, size, scalar):
        key = size, scalar
        if key not in self.glyph_data:
            raw = self._dict(self._call("math_font_inspect_v1", self.family, size, scalar))
            self._hash_work(raw)
            self.glyph_data[key] = raw
        return self.glyph_data[key]

    def _hash_work(self, raw):
        self.hash_bytes += int(raw["face_blob_bytes"])+int(raw["math_table_bytes"])
        if self.hash_bytes > 67108864:
            fail("WorkLimit", "Formula layout exceeds64MiB of actual font hashing")

    def _glyph(self, scalar, size, minimum_height=0, *, center=None):
        raw = self._inspect(size, scalar)
        if not self.host.tcl.getboolean(raw["math_table_present"]):
            fail("FontUnavailable", "The actual operator font lacks MATH data")
        context = self._dict(raw["context"])
        context = {key: ([int(v) for v in self.host.as_list(value)] if key == "normalized_variation_coordinates" else
                         int(value) if key in ("face_index", "hb_scale_x", "hb_scale_y", "hb_ppem_x", "hb_ppem_y") else str(value))
                   for key, value in context.items()}
        direction = self._dict(raw["vertical"])
        count = len(self.host.as_list(direction["variants"]))
        choices = []
        for index in range(-1, count):
            key = size, scalar, index
            if key not in self.glyph_metrics:
                self._hash_work(raw)
                measured = self._dict(self._call("math_glyph_metrics_v1", self.family, size, scalar, index, "vertical", context))
                self.glyph_metrics[key] = {k: float(v) for k, v in self._dict(measured["bounds"]).items()}
            bounds = self.glyph_metrics[key]
            if bounds["height"] >= minimum_height:
                choices.append((bounds["height"], index, bounds))
        if not choices:
            return self._assembly(raw, context, scalar, size, minimum_height, center)
        _, index, bounds = min(choices, key=lambda item: (item[0], item[1]))
        left = min(0, bounds["x_bearing"])
        width = max(bounds["x_advance"], bounds["x_bearing"]+bounds["width"])-left
        y = 0 if center is None else center-bounds["y_bearing"]-bounds["height"]/2
        primitive = {"type": "math_glyph", "coords": [-left, y], "anchor": "baseline",
                     "font_family": self.family, "font_size": size, "unicode_scalar": scalar,
                     "math_variant_index": index, "math_direction": "vertical", "font_context": context, "fill": "#182a35"}
        return Box(width, max(0, -y-bounds["y_bearing"]), max(0, y+bounds["y_bearing"]+bounds["height"]), [primitive], [])

    def _assembly(self, raw, context, scalar, size, minimum_height, center):
        """Use actual OpenType MATH parts and connector overlaps, bottom to top."""
        direction = self._dict(raw['vertical'])
        parts = [self._dict(part) for part in self.host.as_list(direction['assembly_parts'])]
        if not parts:
            fail('AssemblyUnavailable', 'The actual font has no assembly for this delimiter size')
        overlap = int(direction['min_connector_overlap'])/1024
        if overlap < 0:
            fail('FontUnavailable', 'The actual font has an invalid connector overlap')
        metrics = []
        for index, part in enumerate(parts):
            key = size, scalar, 'assembly', index
            if key not in self.glyph_metrics:
                self._hash_work(raw)
                measured = self._dict(self._call('math_glyph_part_metrics_v1', self.family, size, scalar, index, 'vertical', context))
                if int(measured['glyph']) != int(part['glyph']) or int(measured['assembly_part_index']) != index:
                    fail('FontUnavailable', 'Actual assembly glyph differs from the captured font table')
                self.glyph_metrics[key] = {k: float(v) for k, v in self._dict(measured['bounds']).items()}
            metrics.append(self.glyph_metrics[key])
        extensible = any(int(part['flags']) & 1 for part in parts)
        for repeat in range(1, 129):
            sequence = [index for index, part in enumerate(parts) for _ in range(repeat if int(part['flags']) & 1 else 1)]
            if len(sequence) > 1024:
                fail('WorkLimit', 'Actual glyph assembly exceeds1024 parts')
            positions = [];y = 0
            for ordinal, index in enumerate(sequence):
                if ordinal:
                    previous = parts[sequence[ordinal-1]];current = parts[index]
                    available = min(int(previous['end_connector_length']), int(current['start_connector_length']))/1024
                    advance = int(previous['full_advance'])/1024
                    if available < overlap or advance <= overlap:
                        fail('AssemblyUnavailable', 'Actual adjacent MATH connectors cannot join within the font constraints')
                    y -= advance-overlap
                positions.append((index, y))
            top = min(y+metrics[index]['y_bearing'] for index, y in positions)
            bottom = max(y+metrics[index]['y_bearing']+metrics[index]['height'] for index, y in positions)
            if bottom-top >= minimum_height:break
            if not extensible:
                fail('AssemblyUnavailable', 'The actual font assembly cannot reach the requested delimiter size')
        else:
            fail('WorkLimit', 'Actual glyph assembly exceeds its repeat budget')
        left = min(0, *(metrics[index]['x_bearing'] for index, _ in positions))
        right = max(max(metrics[index]['x_advance'], metrics[index]['x_bearing']+metrics[index]['width']) for index, _ in positions)
        shift = 0 if center is None else center-(top+bottom)/2
        primitives = [dict(type='math_glyph', coords=[-left, y+shift], anchor='baseline', font_family=self.family,
            font_size=size, unicode_scalar=scalar, math_variant_index=-1, math_direction='vertical',
            math_assembly_part_index=index, font_context=context, fill='#182a35') for index, y in positions]
        correction = max(0, int(direction['assembly_italic_correction'])/1024)
        return Box(right-left+correction, max(0, -top-shift), max(0, bottom+shift), primitives, [])

    def _constant(self, size, name, *, percent=False):
        value, unit = self._font(size)[name]
        if unit != ("percent" if percent else "pango_units"):
            fail("FontUnavailable", "Actual MATH constant has an incompatible unit")
        return value if percent else value / 1024

    def _script_size(self, size, level):
        name = "script_percent_scale_down" if level == 0 else "script_script_percent_scale_down"
        percent = self._constant(self.size, name, percent=True)
        if not 1 <= percent <= 100:
            fail("FontUnavailable", "This actual font has no usable script scale")
        # Script-script is relative to the base, not repeatedly multiplied.
        return self.size * percent / 100

    def _text(self, text, size):
        if type(text) is not str or len(text.encode()) > 4096:
            fail("TextLimit", "Formula text exceeds its bounded UTF-8 profile")
        key = size, text
        if key not in self.measurements:
            if len(self.measurements) >= 2048:
                fail("WorkLimit", "Formula layout exceeds its text-run budget")
            raw = self._dict(self._call("text_run_metrics_v1", self.family, size, text))
            baseline = int(raw["baseline_pango"]) / 1024
            logical = {k: int(v) / 1024 for k, v in self._dict(raw["logical_pango"]).items()}
            ink = {k: int(v) / 1024 for k, v in self._dict(raw["ink_pango"]).items()}
            left = min(0, logical["x"], ink["x"])
            right = max(logical["x"] + logical["width"], ink["x"] + ink["width"])
            top = min(logical["y"], ink["y"])
            bottom = max(logical["y"] + logical["height"], ink["y"] + ink["height"])
            primitive = {"type": "text", "coords": [-left, -baseline], "text": text,
                         "font_family": self.family, "font_size": size, "anchor": "nw",
                         "text_engine": "PangoCairo", "text_engine_version": 1, "fill": "#182a35"}
            self.measurements[key] = Box(right-left, max(0, baseline-top), max(0, bottom-baseline), [primitive], [])
        return copy.deepcopy(self.measurements[key])

    @staticmethod
    def _place(box, x, y):
        primitives, occurrences = [], []
        for primitive in box.primitives:
            value = dict(primitive)
            value["coords"] = [number + (x if i % 2 == 0 else y) for i, number in enumerate(primitive["coords"])]
            primitives.append(value)
        for occurrence in box.occurrences:
            value = dict(occurrence)
            value["bounds"] = [number + (x if i % 2 == 0 else y) for i, number in enumerate(occurrence["bounds"])]
            occurrences.append(value)
        return primitives, occurrences

    def _combine(self, placements, width):
        primitives, occurrences, ascent, descent = [], [], 0, 0
        for box, x, y in placements:
            p, o = self._place(box, x, y)
            primitives.extend(p); occurrences.extend(o)
            ascent, descent = max(ascent, box.ascent-y), max(descent, box.descent+y)
        if width > 16384 or ascent+descent > 16384 or len(primitives) > 32768 or len(occurrences) > 16384:
            fail("WorkLimit", "Formula geometry exceeds the bounded canvas profile")
        if sum(primitive["type"] == "math_glyph" for primitive in primitives) > 1024:
            fail("WorkLimit", "Formula exceeds the original painter's1024math glyph limit")
        return Box(width, ascent, descent, primitives, occurrences)

    def _row(self, boxes, gap=0):
        placements, x = [], 0
        for box in boxes:
            placements.append((box, x, 0)); x += box.width + gap
        return self._combine(placements, max(0, x-gap))

    def _fraction(self, numerator, denominator, size):
        axis = self._constant(size, "axis_height")
        rule = self._constant(size, "fraction_rule_thickness")
        if rule <= 0:
            fail("FontUnavailable", "The actual font has no usable fraction rule")
        gap_n = self._constant(size, "fraction_numerator_gap_min")
        gap_d = self._constant(size, "fraction_denominator_gap_min")
        shift_n = self._constant(size, "fraction_numerator_shift_up")
        shift_d = self._constant(size, "fraction_denominator_shift_down")
        if min(gap_n, gap_d, shift_n, shift_d) <= 0:
            fail("FontUnavailable", "The actual font has incomplete fraction spacing")
        y_n = min(-shift_n, -axis-rule/2-gap_n-numerator.descent)
        y_d = max(shift_d, -axis+rule/2+gap_d+denominator.ascent)
        padding = size/8
        width = max(numerator.width, denominator.width)+2*padding
        box = self._combine([(numerator, (width-numerator.width)/2, y_n),
                             (denominator, (width-denominator.width)/2, y_d)], width)
        box.primitives.append({"type": "line", "coords": [0, -axis, width, -axis], "width": rule, "stroke": "#182a35"})
        return box

    def _power(self, base, exponent, size):
        shift = max(self._constant(size, "superscript_shift_up"),
                    base.ascent-self._constant(size, "superscript_baseline_drop_max"),
                    exponent.descent+self._constant(size, "superscript_bottom_min"))
        if shift <= 0:
            fail("FontUnavailable", "The actual font has no usable superscript spacing")
        after = self._constant(size, "space_after_script")
        return self._combine([(base, 0, 0), (exponent, base.width, -shift)], base.width+exponent.width+max(0, after))

    def _group(self, box, size):
        axis = self._constant(size, "axis_height")
        height = 2*max(box.ascent-axis, box.descent+axis)
        left, right = (self._glyph(ord(character), size, height, center=-axis) for character in "()")
        return self._row([left, box, right])

    def _radical(self, body, size):
        gap = self._constant(size, "radical_vertical_gap")
        rule = self._constant(size, "radical_rule_thickness")
        extra = self._constant(size, "radical_extra_ascender")
        if min(gap, rule) <= 0 or extra < 0:
            fail("FontUnavailable", "The actual font has incomplete radical spacing")
        glyph = self._glyph(0x221a, size, body.ascent+body.descent+gap+rule)
        # Connect the added overbar to the chosen radical's top ink. A larger
        # fixed variant may extend farther below the radicand; never crop it.
        y = glyph.ascent-body.ascent-gap-rule
        x = glyph.width-rule/2
        width = x+body.width+size/8
        box = self._combine([(glyph, 0, y), (body, x, 0)], width)
        box.primitives.append({"type": "line", "coords": [x-rule/2, -body.ascent-gap-rule/2, width, -body.ascent-gap-rule/2], "width": rule, "stroke": "#182a35"})
        box.ascent = max(box.ascent, body.ascent+gap+rule+extra)
        return box

    def _prefix_fits(self, text, size, width):
        try:
            return self._text(text, size).width <= width
        except TclError as error:
            # The original text owner distinguishes shaping from input/runtime
            # errors. Only its two exact geometry-capacity refusals mean this
            # candidate is too wide; missing glyphs and other failures remain
            # errors. Never turn an unavailable font into a truncated source.
            code = [str(value) for value in self.host.as_list(self.host.tcl.call("set", "errorCode"))]
            if code == ["GXTXT", "Native2D", "TextRun", "Shaping"] and str(error) in (
                "Native shaped text metrics exceed bounded layout capacity",
                "Detailed text metrics exceed the single-line geometry contract",
            ):
                return False
            raise

    def _paragraph(self, text, size, width=None):
        # Preserve every character, including repeated and leading whitespace.
        # Break only between characters; the accessible value remains exact.
        if len(text.encode()) > 4096:
            fail("TextLimit", "A source qualifier exceeds its fixed profile")
        width = self.line_width if width is None else width
        chunks, remaining = [], text
        while remaining:
            # Grow from a small real run instead of shaping half the entire
            # source before wrapping. A valid4KiB paragraph need not fit in
            # one bounded Native2D text run.
            fit, high = 0, 1
            while self._prefix_fits(remaining[:high], size, width):
                fit = high
                if high == len(remaining):break
                high = min(len(remaining), high*2)
            low, high = fit+1, high-1
            while low <= high:
                middle = (low+high)//2
                if self._prefix_fits(remaining[:middle], size, width):
                    fit, low = middle, middle+1
                else: high = middle-1
            if not fit:fail("TextLimit", "A source character exceeds the reading width")
            if fit < len(remaining):
                # Prefer an existing source-space boundary. Preserve the
                # space on this line; never replace or insert source text.
                boundary = max((i+1 for i, character in enumerate(remaining[:fit]) if character.isspace()), default=0)
                if boundary and remaining[:boundary].strip():fit = boundary
            chunks.append(remaining[:fit]); remaining = remaining[fit:]
        if not chunks:chunks = [""]
        placements, y = [], 0
        for chunk in chunks:
            box = self._text(chunk, size)
            placements.append((box, 0, y)); y += box.ascent+box.descent+size/6
        return self._combine(placements, max(box.width for box, _, _ in placements))

    def _symbol_text(self, label, identity, size, level):
        # Multi-character labels remain visibly literal; their contents cannot
        # impersonate operators or change the operand tree shown on the canvas.
        display = label if len(label) == 1 and label.isalpha() else json.dumps(label, ensure_ascii=False)
        box = self._text(display, size)
        if label in self.collisions:
            badge = self._text("ID: "+identity, self._script_size(size, level))
            box = self._combine([(box, 0, 0), (badge, 0, box.descent+badge.ascent+size/8)], max(box.width, badge.width))
        return box

    def _stack(self, boxes, size, gap=None):
        """Stack actual boxes without losing their source occurrences."""
        placements, y, previous = [], 0, 0
        gap = size/2 if gap is None else gap
        for index, box in enumerate(boxes):
            if index:y += previous+gap+box.ascent
            placements.append((box, 0, y));previous = box.descent
        return self._combine(placements, max(box.width for box in boxes))

    def _flow(self, boxes, size, width):
        """Wrap complete qualification tokens, retaining their exact occurrences."""
        lines, current, length = [], [], 0
        gap = size/6
        for box in boxes:
            if current and length+gap+box.width > width:
                lines.append(self._row(current, gap));current = [];length = 0
            if current:length += gap
            current.append(box);length += box.width
        if current:lines.append(self._row(current, gap))
        return self._stack(lines, size, size/6)

    def _ast_scalar(self, value, size, level):
        """Format exact typed source fields, without parsing their text or TeX."""
        kind = value['kind']
        if kind == 'integer':return self._text(value['decimal'], size)
        if kind == 'rational':
            return self._fraction(self._text(value['numerator'], size), self._text(value['denominator'], size), size)
        script = self._script_size(size, level)
        if kind == 'decimal':
            base = value['coefficient'];radix = '10';power = value['exponent']
            qualifier = value['qualification']+' decimal'
        elif kind in ('binary32', 'binary64'):
            width, fraction, bias = (32, 23, 127) if kind == 'binary32' else (64, 52, 1023)
            bits = int(value['bits'], 16);exponent = (bits >> fraction) & (255 if width == 32 else 2047)
            mantissa = bits & ((1 << fraction)-1)
            if exponent:mantissa += 1 << fraction
            base = ('-' if bits >> (width-1) else '')+str(mantissa)
            radix = '2';power = (exponent-bias if exponent else 1-bias)-fraction
            qualifier = 'stored '+kind
        else:fail('AstScalar', 'This AST scalar needs its own typed layout formatter')
        number = self._text(base, size)
        if kind == 'decimal' or mantissa:
            number = self._row([number, self._text('·', size),
                self._power(self._text(radix, size), self._text(str(power), script), size)], size/8)
        return self._row([number, self._text('('+qualifier+')', script)], size/6)

    def _ast_sum_boxes(self, content, lower, upper, body, size, level):
        script = self._script_size(size, level)
        index = self._symbol_text(content['index_label'], content['index_symbol_id'], script, level+1)
        # An IndexRange stop need not be included and its step need not be one.
        # Show those actual declarations instead of conventional inclusive limits.
        rows = [self._row([index, self._text('∈ declared '+content['form'], script)], script/5),
                self._row([self._text('start ', script), lower, self._text(', stop ', script), upper]),
                self._row([self._text('step ', script), self._ast_scalar(content['range_step'], script, level+1)])]
        inclusion = ('start included' if content['lower_inclusive'] else 'start excluded')+'; '+(
            'infinite upper bound' if content['form'] == 'formal series' else
            'stop included' if content['upper_inclusive'] else 'stop excluded')
        rows.append(self._text(inclusion, script))
        limits = self._stack(rows, script, script/6)
        operator = self._glyph(0x2211, size, self._constant(size, 'display_operator_min_height'))
        width = max(operator.width, limits.width)
        drop = max(self._constant(size, 'lower_limit_baseline_drop_min'),
                   operator.descent+self._constant(size, 'lower_limit_gap_min')+limits.ascent)
        sum_box = self._combine([(operator, (width-operator.width)/2, 0),
                                 (limits, (width-limits.width)/2, drop)], width)
        return self._row([sum_box, self._group(body, size)], size/3)

    def _ast_piecewise(self, children, size, child):
        expressions = [child(i) for i in range(0, len(children), 2)]
        conditions = [child(i) for i in range(1, len(children), 2)]
        expressions.append(self._text('undefined', size))
        conditions.append(self._text('otherwise', size))
        left = max(box.width for box in expressions);join = self._text('if', size)
        placements, y, previous, width = [], 0, 0, 0
        for i, (expression, condition) in enumerate(zip(expressions, conditions)):
            if i:y += previous+size/2+max(expression.ascent, condition.ascent)
            x = left+size/2
            placements.extend([(expression, 0, y), (condition, x+join.width+size/3, y)])
            if i < len(expressions)-1:placements.append((join, x, y))
            width = max(width, x+join.width+size/3+condition.width)
            previous = max(expression.descent, condition.descent, join.descent)
        cases = self._combine(placements, width)
        axis = self._constant(size, 'axis_height')
        cases = self._combine([(cases, 0, -axis-(cases.descent-cases.ascent)/2)], cases.width)
        height = 2*max(cases.ascent-axis, cases.descent+axis)
        brace = self._glyph(ord('{'), size, height, center=-axis)
        return self._row([brace, cases], size/5)

    def _render(self, identity, size, level=0, depth=0, reading_width=None):
        if depth > 64:
            fail("WorkLimit", "Formula notation exceeds depth64")
        self.work += 1
        if self.work > 8192:
            fail("WorkLimit", "Formula notation exceeds8192occurrences")
        node = self.nodes[identity]; kind, content = node["kind"], node["content"]
        children = node["children"]
        reading_width = self.line_width if reading_width is None else reading_width
        child = lambda i, s=size, l=level, w=reading_width: self._render(children[i], s, l, depth+1, w)
        ast = kind.startswith('ast_') and getattr(self, 'ast_c03', False)
        if kind.startswith('retained_') and getattr(self,'retained_c03',False) or ast:
            subtype=kind[4:] if ast else kind[len('retained_'):]
            if subtype=='symbol':
                label=content['label']
                # Retained C03 emits multi-character labels as literal TeX
                # text, without quotation marks or subscript interpretation.
                if len(label)==1 or label in self.collisions:
                    box=self._symbol_text(label,content['symbol_id'],size,level)
                else:box=self._text(label,size)
            elif subtype=='literal':
                if ast:box=self._ast_scalar(content['value'],size,level)
                else:
                    display=content['exact_display'];a,b=display['numerator'],display['denominator']
                    if display['negative_zero']:box=self._text('-0',size)
                    elif b=='1':box=self._text(a,size)
                    else:box=self._fraction(self._text(a,size),self._text(b,size),size)
            elif subtype=='operator':box=self._text(content['glyph'],size)
            elif subtype=='text':box=self._paragraph(content['text'],size,reading_width)
            elif subtype=='row':
                parts=[child(i) for i in range(len(children))]
                if ast and content['document_root']:box=self._stack(parts,size)
                elif ast and content['wrap_tokens']:box=self._flow(parts,size,reading_width)
                else:box=self._row(parts,size/6)
            elif subtype=='fraction':box=self._fraction(child(0),child(1),size)
            elif subtype=='delimited':
                body=child(0)
                if ast and content['delimiter']=='absolute':
                    axis=self._constant(size,'axis_height');height=2*max(body.ascent-axis,body.descent+axis)
                    line=self._glyph(ord('|'),size,height,center=-axis)
                    box=self._row([line,body,line],size/10)
                else:box=self._group(body,size)
            elif subtype=='scripts':box=self._power(child(0),child(1,self._script_size(size,level),level+1),size)
            elif subtype=='radical' and ast:box=self._radical(child(0),size)
            elif subtype=='operator_name' and ast:
                box=self._text('log' if content['name']=='log10' else content['name'],size)
                if content['name']=='log10':
                    exponent=self._text('10',self._script_size(size,level))
                    shift=max(self._constant(size,'subscript_shift_down'),
                        exponent.ascent-self._constant(size,'subscript_top_max'))
                    box=self._combine([(box,0,0),(exponent,box.width,shift)],box.width+exponent.width)
            elif subtype=='application' and ast:
                arguments=[]
                for i in range(1,len(children)):
                    if i>1:arguments.append(self._text(',',size))
                    arguments.append(child(i))
                box=self._row([child(0),self._group(self._row(arguments,size/8),size)],size/10)
            elif subtype=='sum' and ast:
                # Preserve the original occurrence depth for all three children.
                script=self._script_size(size,level)
                lower,upper,body=child(0,script,level+1),child(1,script,level+1),child(2)
                box=self._ast_sum_boxes(content,lower,upper,body,size,level)
            elif subtype=='piecewise' and ast:box=self._ast_piecewise(children,size,child)
            elif subtype=='aligned':
                left=[child(i,w=max(100,reading_width*.4)) for i in range(0,len(children),2)]
                left_width=max(part.width for part in left);equal=self._text('=',size)
                right=[child(i,w=max(100,reading_width-left_width-equal.width-size)) for i in range(1,len(children),2)]
                placements=[];y=0;width=0;last_descent=0
                for i,(a,b) in enumerate(zip(left,right)):
                    ascent=max(a.ascent,b.ascent,equal.ascent)
                    if i:y+=last_descent+size/2+ascent
                    x=left_width+size/3
                    placements.extend([(a,left_width-a.width,y),(equal,x,y),(b,x+equal.width+size/3,y)])
                    width=max(width,x+equal.width+size/3+b.width)
                    last_descent=max(a.descent,b.descent,equal.descent)
                box=self._combine(placements,width)
            elif subtype=='matrix':
                columns=content['column_count'];rows=content['row_count']
                cells=[child(i) for i in range(len(children))]
                widths=[max(cells[r*columns+c].width for r in range(rows)) for c in range(columns)]
                placements=[];y=0;last_descent=0
                for r in range(rows):
                    row=cells[r*columns:(r+1)*columns];ascent=max(v.ascent for v in row)
                    if r:y+=last_descent+size/3+ascent
                    x=0
                    for c,value in enumerate(row):
                        placements.append((value,x+(widths[c]-value.width)/2,y));x+=widths[c]+size/2
                    last_descent=max(v.descent for v in row)
                grid=self._combine(placements,sum(widths)+size/2*(columns-1))
                axis=self._constant(size,'axis_height')
                grid=self._combine([(grid,0,-axis-(grid.descent-grid.ascent)/2)],grid.width)
                height=2*max(grid.ascent-axis,grid.descent+axis)
                brackets=[self._glyph(ord(character),size,height,center=-axis) for character in '[]']
                box=self._row([brackets[0],grid,brackets[1]])
            else:fail('RetainedNode','Unsupported retained presentation node')
        elif kind in ("symbol", "bound_variable"):
            box = self._symbol_text(content["label"], content["symbol_id"], size, level)
        elif kind == "literal":
            value = content["value"]
            if value["kind"] == "integer": box = self._text(value["decimal"], size)
            elif value["kind"] == "rational":box = self._fraction(self._text(value["numerator"], size), self._text(value["denominator"], size), size)
            else:fail("ScalarUnavailable", "This exact scalar needs its typed layout formatter")
        elif kind == "operator":
            operator = content["operator_id"]
            allowed = {"gxtxt.math."+domain+"."+name+".v1" for domain, names in (
                ("arithmetic", ("add", "subtract", "multiply", "divide", "power", "positive", "negative")),
                ("relation", ("equal", "not_equal", "less", "less_equal", "greater", "greater_equal")),
                ("function", ("sin", "cos", "tan", "exp", "log", "log10", "sqrt"))) for name in names}
            if operator not in allowed:fail("OperatorUnavailable", "No typed layout formatter is registered for this exact operator ID")
            binary = {"add": "+", "subtract": "−", "multiply": "·", "equal": "=", "not_equal": "≠", "less": "<", "less_equal": "≤", "greater": ">", "greater_equal": "≥"}
            name = operator.split(".")[-2]
            if name in binary and len(children) == 2:
                box = self._row([self._group(child(0), size), self._text(binary[name], size), self._group(child(1), size)], size/6)
            elif name == "divide" and len(children) == 2:box = self._fraction(child(0), child(1), size)
            elif name == "power" and len(children) == 2:
                box = self._power(self._group(child(0), size), child(1, self._script_size(size, level), level+1), size)
            elif name in ("positive", "negative") and len(children) == 1:
                box = self._row([self._text("+" if name == "positive" else "−", size), self._group(child(0), size)])
            elif name in ("sin", "cos", "tan", "exp", "log", "log10") and len(children) == 1:
                label = self._text("log" if name == "log10" else name, size)
                if name == "log10":fail("SubscriptUnavailable", "This formatter requires an actual subscript box")
                box = self._row([label, self._group(child(0), size)], size/10)
            elif name == "sqrt" and len(children) == 1:box = self._radical(child(0), size)
            else:fail("OperatorUnavailable", "This source operator has no accepted typed layout formatter")
        elif kind == "qualification":box = self._paragraph(content["text"], size, reading_width)
        elif kind == "domain_interval":box = self._paragraph(node["linear"], size, reading_width)
        elif kind == "symbol_declaration" and not children:box = self._paragraph(node["linear"], size, reading_width)
        elif kind == "domain":
            counts = content.get("region_interval_counts")
            if content.get("region_semantics") != "cartesian_union.v1" or type(counts) is not list or not counts or any(type(n) is not int or n < 1 or n > 128 for n in counts) or sum(counts) != len(children):
                fail("DomainUnavailable", "Exact nonempty source region grouping is required")
            if any(self.nodes[identity]["kind"] != "domain_interval" for identity in children):
                fail("DomainUnavailable", "A cartesian region must retain its actual interval children")
            header = self._paragraph(node["linear"].split(":", 1)[0]+":", size, reading_width)
            placements, y, width = [(header, 0, 0)], header.descent+size/6, header.width
            ordinal = 0
            for region, count in enumerate(counts):
                if region:
                    join = self._text("OR", size); y += join.ascent
                    placements.append((join, 0, y)); y += join.descent+size/6; width = max(width, join.width)
                if len(counts) > 1:
                    label = self._paragraph("Region "+str(region+1)+" (all constraints):", size, reading_width-size/2); y += label.ascent
                    placements.append((label, size/2, y)); y += label.descent+size/6; width = max(width, size/2+label.width)
                for interval_number in range(count):
                    join = self._text("AND ", size) if interval_number else None
                    expected_anchor = {"kind": "metadata", "section": node["primary_source"]["section"],
                                       "pointer": node["primary_source"]["pointer"]+"/representation/regions/"+str(region)+"/intervals/"+str(interval_number)}
                    if self.nodes[children[ordinal]]["primary_source"] != expected_anchor:
                        fail("DomainUnavailable", "Interval source anchors differ from exact region/interval order")
                    if join:
                        y += join.ascent
                        placements.append((join, size/2, y)); y += join.descent+size/6
                        width = max(width, size/2+join.width)
                    interval = child(ordinal, w=reading_width-size/2); ordinal += 1
                    y += interval.ascent
                    placements.append((interval, size/2, y)); y += interval.descent+size/6
                    width = max(width, size/2+interval.width)
            box = self._combine(placements, width)
        elif kind == "scene":
            placements, y, width = [], 0, 0
            for i in range(len(children)):
                box = child(i)
                if i: y += box.ascent
                placements.append((box, 0, y)); width = max(width, box.width)
                y += box.descent + size/2
            box = self._combine(placements, width)
        elif kind == "definition_equation" and len(children) == 2:
            box = self._row([child(0), self._text("=", size), child(1)], size/6)
        elif kind == "function_signature":
            boxes = [self._symbol_text(content["output_label"], content["output_symbol_id"], size, level), self._text("(", size)]
            for i, label in enumerate(content["input_labels"]):
                if i:boxes.append(self._text(",", size))
                boxes.append(self._symbol_text(label, content["input_symbol_ids"][i], size, level))
            boxes.append(self._text(")", size))
            box = self._row(boxes)
        else:fail("NodeUnavailable", "This generated notation kind needs its typed layout formatter")
        box.occurrences.append({"notation_node_id": identity, "primary_source": copy.deepcopy(node["primary_source"]),
                                "bounds": [0, -box.ascent, box.width, box.descent], "depth": depth,
                                "accessible_text": node["linear"], "children": list(children)})
        if getattr(self,'retained_c03',False) or getattr(self,'ast_c03',False):
            box.occurrences[-1]['context_sources']=copy.deepcopy(node['context_sources'])
        return box

    def compile(self, plan):
        if hasattr(self, "used"):
            if hasattr(self, "result"):del self.result
            fail("State", "Each formula layout owns one source snapshot; create a fresh layout")
        self.used = True
        if type(plan) is not dict or plan.get("schema") != "gxtxt.mathematics.generated-notation.proposal.v1":
            fail("Input", "Expected newly generated typed notation")
        serializer = plan.get("serializer", {})
        expected = hashlib.sha256(Path(__file__).with_name("notation_compiler_v1.py").read_bytes()).hexdigest()
        if serializer.get("id") != "gxtxt.mathematics.source-notator.v1" or serializer.get("implementation_sha256") != expected:
            fail("SourceChanged", "Notation was generated by a different source-notator implementation")
        return self._compile_nodes(plan)

    def compile_c03(self, source, identities, codec, framework):
        """Present qualified C03 through its distinct typed source adapter.

        The caller owns complete-function admission and source/Unit lifetime.
        Layout retains those source identities and grants no admission itself.
        """
        if hasattr(self,'used'):
            if hasattr(self,'result'):del self.result
            fail('State','Each formula layout owns one source snapshot; create a fresh layout')
        self.used=True
        serializer=source.get('notation',{}).get('serializer',{}).get('id')
        if serializer=='gxtxt.ast-function.notation.v1':
            from ast_c03_layout_v1 import prepare
            self.ast_c03=True
        else:
            from retained_c03_layout_v1 import prepare
            self.retained_c03=True
        plan=prepare(source,identities,codec,framework)
        self.notation_source=plan['notation_source']
        return self._compile_nodes(plan)

    def _compile_nodes(self, plan):
        nodes = plan.get("nodes")
        if type(nodes) is not list or not 1 <= len(nodes) <= 8192:
            fail("Input", "Expected bounded notation nodes")
        self.nodes = {}
        accessible_bytes = 0
        for node in nodes:
            expected_fields={"id", "kind", "primary_source", "children", "content", "linear"}
            if getattr(self,'retained_c03',False) or getattr(self,'ast_c03',False):expected_fields.add('context_sources')
            if type(node) is not dict or set(node) != expected_fields:
                fail("Input", "Malformed generated notation node")
            identity = node["id"]
            if type(identity) is not str or identity in self.nodes or len(identity) > 128:
                fail("Input", "Notation identities must be unique and bounded")
            child_limit=256 if getattr(self,'retained_c03',False) or getattr(self,'ast_c03',False) else 128
            if type(node["children"]) is not list or len(node["children"]) > child_limit:
                fail("Input", "Notation child list exceeds its profile")
            if type(node["linear"]) is not str or len(node["linear"].encode()) > 262144:
                fail("Input", "Notation accessible value exceeds its profile")
            accessible_bytes += len(node["linear"].encode())
            if accessible_bytes > 2097152:
                fail("WorkLimit", "Notation accessible values exceed their aggregate2MiB profile")
            self.nodes[identity] = node
        incoming = {identity: 0 for identity in self.nodes}
        for node in nodes:
            for identity in node["children"]:
                if type(identity) is not str or identity not in self.nodes:
                    fail("Input", "Notation references an absent child")
                incoming[identity] += 1
        root = plan.get("root_id")
        if root not in self.nodes or incoming[root] or any(n != 1 for identity, n in incoming.items() if identity != root):
            fail("Input", "Notation must be one expanded occurrence tree")
        # Detect disconnected cycles as well as repeated occurrence references.
        visited, pending = set(), [root]
        while pending:
            identity = pending.pop()
            if identity in visited:fail("Input", "Notation has a repeated or cyclic occurrence")
            visited.add(identity); pending.extend(self.nodes[identity]["children"])
        if len(visited) != len(nodes):fail("Input", "Notation contains unreachable nodes")
        labels = {}
        for node in nodes:
            if node["kind"] in ("symbol", "bound_variable",'retained_symbol','ast_symbol'):
                content = node["content"]
                labels.setdefault(content["label"], set()).add(content["symbol_id"])
            if node["kind"] == "function_signature":
                content = node["content"]
                for label, identity in zip([content["output_label"]]+content["input_labels"], [content["output_symbol_id"]]+content["input_symbol_ids"]):
                    labels.setdefault(label, set()).add(identity)
        self.collisions = {label for label, identities in labels.items() if len(identities) > 1}
        self.work = 0
        box = self._render(root, self.size)
        margin = self.size/2
        width, height = box.width+2*margin, box.ascent+box.descent+2*margin
        pixels_w, pixels_h = math.ceil(width), math.ceil(height)
        if pixels_w > 16384 or pixels_h > 16384 or pixels_w*pixels_h > 100000000:
            fail("WorkLimit", "Formula extent including margins exceeds the original Native2D export profile")
        primitives, occurrences = self._place(box, margin, margin+box.ascent)
        self.result = {"schema": "gxtxt.mathematics.layout.proposal.v1", "source_identities": copy.deepcopy(plan["source_identities"]),
                       "root_id": root, "width": width, "height": height,
                       "primitives": primitives, "occurrences": occurrences, "accessible_text": plan["linear"],
                       "mathematical_admission": False, "layout_complete_for_all_operators": False}
        if getattr(self,'retained_c03',False):
            self.result['schema']='gxtxt.mathematics.retained-layout.v1'
            self.result['notation_source']=copy.deepcopy(self.notation_source)
        elif getattr(self,'ast_c03',False):
            self.result['schema']='gxtxt.mathematics.ast-layout.v1'
            self.result['notation_source']=copy.deepcopy(self.notation_source)
        return copy.deepcopy(self.result)

    def hit(self, x, y):
        if type(x) not in (int, float) or type(y) not in (int, float) or not math.isfinite(x) or not math.isfinite(y):
            fail("Input", "Selection coordinates must be finite")
        if not hasattr(self, "result"):fail("State", "No completed formula layout exists")
        hits = [row for row in self.result["occurrences"] if row["bounds"][0] <= x <= row["bounds"][2] and row["bounds"][1] <= y <= row["bounds"][3]]
        if not hits:return None
        return copy.deepcopy(max(hits, key=lambda row: row["depth"]))
