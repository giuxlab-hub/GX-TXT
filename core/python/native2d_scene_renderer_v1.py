#!/usr/bin/env python3
"""Bounded host raster compositing of Native2D device primitives.

The caller supplies a private render plan; geometry/calibration/view decisions
already came from Native2D. No plugin code or archive content is executed.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import argparse
import base64
import math
import io
import hashlib
import os
import re
import stat
import sys
from collections import OrderedDict
from functools import lru_cache
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

# Worker-owned inputs are admitted by decoded size below before allocating
# their pixel buffer. Pillow's fixed pixel threshold need not impose a
# separate ceiling on user-configured scientific images.
Image.MAX_IMAGE_PIXELS = None
DEFAULT_REFERENCE_MIB = 1024

@lru_cache(maxsize=None)
def axis_font(size):
    for name in ('DejaVuSans.ttf', 'arial.ttf'):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def axis_label(canvas, row):
    x, y = map(float, row[2].split())
    text = base64.b64decode(row[3]).decode('utf-8')
    if len(row) < 6:
        ImageDraw.Draw(canvas).text((x,y), text, fill=rgba(row[1]))
        return
    size = max(6, min(96, round(float(row[5]))))
    font = axis_font(size)
    anchor = {'n': 'mt', 'ne': 'rt', 'nw': 'lt', 'e': 'rm', 'w': 'lm', 's': 'mb', 'sw': 'lb', 'se': 'rb', 'center': 'mm'}.get(row[4], 'lt')
    rotation = float(row[6]) if len(row) > 6 else 0.0
    if not math.isfinite(rotation):
        raise ValueError("Axis text rotation must be finite")
    if rotation:
        if len(row) > 7:
            raise ValueError("Annotation background requires unrotated text")
        # Native's rotated axis title is center-anchored. Preserve its exact
        # device center while rendering a bounded local text layer.
        if row[4] != 'center':
            raise ValueError("Rotated axis text requires a center anchor")
        left, top, right, bottom = font.getbbox(text)
        layer = Image.new('RGBA', (max(1, right-left+8), max(1, bottom-top+8)))
        ImageDraw.Draw(layer).text((4-left, 4-top), text, font=font, fill=rgba(row[1]))
        layer = layer.rotate(rotation, expand=True, resample=Image.Resampling.BICUBIC)
        canvas.alpha_composite(layer, (round(x-layer.width/2), round(y-layer.height/2)))
    else:
        draw = ImageDraw.Draw(canvas)
        if len(row) > 7:
            left, top, right, bottom = draw.textbbox((x, y), text, font=font, anchor=anchor)
            # Replace the covered pixels with the actual canvas background,
            # including its alpha, before painting the unchanged glyph color.
            draw.rectangle((left-1, top-1, right+1, bottom+1), fill=rgba(row[7]))
        draw.text((x,y), text, font=font, anchor=anchor, fill=rgba(row[1]))


def rgba(text):
    values = [float(value) for value in text.split()]
    return tuple(round(max(0, min(1, value)) * 255) for value in values)


class ReferenceRasterCache:
    def __init__(self):
        self.allocation = 0
        self.entries = OrderedDict()
        self.max_entries = 256
        self.max_bytes = 1024 * 1024 * 1024
        self.reference_mib = DEFAULT_REFERENCE_MIB

    def configure(self, entries, mib):
        if entries < 0 or mib < 0:
            raise ValueError("Invalid reference raster cache budget")
        self.max_entries = entries
        self.max_bytes = mib * 1048576
        self.evict()

    def evict(self):
        while ((self.max_entries and len(self.entries) > self.max_entries)
               or (self.max_bytes and self.allocation > self.max_bytes)):
            _, (_, size) = self.entries.popitem(last=False)
            self.allocation -= size

    def lookup(self, path):
        # The host provides immutable managed resources, so a warm camera
        # frame can reuse decoded RGBA directly without reopening the file.
        found = self.entries.get(path)
        if found is not None:
            check_reference_size(found[0].size, self.reference_mib)
            self.entries.move_to_end(path)
            return found[0]
        raster = reference_pixels(path, self.reference_mib)
        size = raster.width * raster.height * 4
        if not self.max_bytes or size <= self.max_bytes:
            self.entries[path] = (raster, size)
            self.allocation += size
            self.evict()
        return raster


def check_reference_size(size, mib):
    width, height = size
    byte_count = width * height * 4
    if (mib < 0 or not 1 <= width <= 2147483647 or not 1 <= height <= 2147483647
            or byte_count > sys.maxsize):
        raise ValueError("Native2D reference raster dimensions cannot be represented")
    if mib and byte_count > mib * 1048576:
        raise ValueError(f"Native2D reference raster requires {byte_count} RGBA bytes, exceeding the configured {mib} MiB source budget")


def reference_pixels(path, mib=DEFAULT_REFERENCE_MIB):
    with Image.open(path) as image:
        check_reference_size(image.size, mib)
        return image.convert("RGBA")


def display_png(source_path, output_path, width, height, expected_sha, allocation_id,
                reference_mib=DEFAULT_REFERENCE_MIB, encoded_mib=512):
    """One bounded RGBA8 display file; original scientific samples stay untouched."""
    if (type(width) is not int or type(height) is not int
            or reference_mib < 0 or encoded_mib < 0
            or not isinstance(expected_sha, str)
            or re.fullmatch(r'[0-9a-f]{64}', expected_sha) is None
            or not isinstance(allocation_id, str)
            or re.fullmatch(r'resource-[0-9a-f]{32}', allocation_id) is None):
        raise ValueError('Invalid bounded display image request')
    check_reference_size((width, height), reference_mib)
    target = Path(os.path.abspath(output_path))
    if (target.name != 'display.png' or target.parent.name != allocation_id
            or any(parent.is_symlink() for parent in target.parents)):
        raise ValueError('Display output must stay in its allocated envelope')
    directory = os.open(target.parent, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        owner = os.fstat(directory)
        if (not stat.S_ISDIR(owner.st_mode) or owner.st_uid != os.getuid()
                or stat.S_IMODE(owner.st_mode) != 0o700 or os.listdir(directory)):
            raise ValueError('Display envelope must be an empty private directory')
        source_fd = os.open(source_path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
        with os.fdopen(source_fd, 'rb') as source:
            before = os.fstat(source.fileno())
            if (not stat.S_ISREG(before.st_mode) or not 1 <= before.st_size < sys.maxsize
                    or encoded_mib and before.st_size > encoded_mib * 1048576):
                raise ValueError('Original display source exceeds its encoded file budget')
            def version(info):
                return (info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns)

            # Decode the exact bytes that passed validation. A private snapshot
            # avoids rereading the original for both decoding and the final SHA.
            encoded = source.read(before.st_size + 1)
            if len(encoded) != before.st_size or version(before) != version(os.fstat(source.fileno())):
                raise ValueError('Original display source changed during acquisition')
            if hashlib.sha256(encoded).hexdigest() != expected_sha:
                raise ValueError('Original display source SHA differs')
            with Image.open(io.BytesIO(encoded)) as header:
                if header.getexif().get(274, 1) != 1:
                    raise ValueError('Nonidentity stored image orientation is not admitted for display conversion')
                if header.size != (width, height):
                    raise ValueError('Original display dimensions differ from Native2D')
                pixels = header.convert('RGBA')
                if pixels.mode != 'RGBA' or pixels.size != (width, height):
                    raise ValueError('Decoded display dimensions differ from Native2D')
            del encoded
            if version(before) != version(os.fstat(source.fileno())):
                raise ValueError('Original display source changed during decoding')
        maximum = 5 * width * height + 65536
        output_fd = os.open('display.png', os.O_WRONLY | os.O_CREAT | os.O_EXCL
                            | os.O_NOFOLLOW, 0o600, dir_fd=directory)
        with os.fdopen(output_fd, 'wb') as output:
            class BoundedOutput:
                def __init__(self):
                    self.size = 0
                def write(self, data):
                    if self.size + len(data) > maximum:
                        raise ValueError('Display PNG exceeds its allocated output bound')
                    written = output.write(data)
                    self.size += written
                    return written
                def flush(self):
                    output.flush()
            bounded = BoundedOutput()
            # Existing Pillow RGBA conversion is display-only. Strip container
            # metadata rather than introducing profile/orientation transforms.
            pixels.save(bounded, 'PNG', optimize=False, compress_level=6,
                        icc_profile=None, exif=b'')
            output.flush()
            info = os.fstat(output.fileno())
            if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or info.st_size > maximum:
                raise ValueError('Display output file exceeds its allocation contract')
        return dict(width=width, height=height, source_sha256=expected_sha,
                    output_bytes=info.st_size, representation='display_RGBA8')
    finally:
        os.close(directory)


def composite_image(canvas, path, opacity, frame, cache):
    source = cache.lookup(path)
    x0, y0, ax, ay, bx, by = frame
    det = ax * by - ay * bx
    if not math.isfinite(det) or abs(det) < 1e-20:
        raise ValueError("singular reference raster device transform")
    # Inverse device mapping only: uniform world calibration belongs to C.
    # The affine image occupies a bounded device rectangle. Composite that
    # rectangle directly, so a small reference does not allocate and scan a
    # full-size temporary canvas every time it moves.
    ax_span, ay_span = ax * source.width, ay * source.width
    bx_span, by_span = bx * source.height, by * source.height
    left = max(0, math.floor(x0 + min(0, ax_span) + min(0, bx_span)) - 1)
    top = max(0, math.floor(y0 + min(0, ay_span) + min(0, by_span)) - 1)
    right = min(canvas.width, math.ceil(x0 + max(0, ax_span) + max(0, bx_span)) + 1)
    bottom = min(canvas.height, math.ceil(y0 + max(0, ay_span) + max(0, by_span)) + 1)
    if left >= right or top >= bottom:
        return
    offset_x, offset_y = x0 - left, y0 - top
    coefficients = (by / det, -bx / det, (-by*offset_x + bx*offset_y)/det,
                    -ay / det, ax / det, (ay*offset_x - ax*offset_y)/det)
    warped = source.transform((right-left, bottom-top), Image.Transform.AFFINE, coefficients,
                              resample=Image.Resampling.BILINEAR)
    if opacity != 1:
        alpha = warped.getchannel("A").point(lambda value: round(value * opacity))
        warped.putalpha(alpha)
    canvas.alpha_composite(warped, (left, top))

class PrimitiveLayer:
    def __init__(self, layer):
        self.target = layer
        self.scratch = None
        self.draw = None

    def painter(self):
        if self.draw is None:
            self.scratch = Image.new("RGBA", self.target.size)
            self.draw = ImageDraw.Draw(self.scratch)
        return self.draw

    def composite(self, bounds, padding=0):
        left = max(0, math.floor(bounds[0]) - padding)
        top = max(0, math.floor(bounds[1]) - padding)
        right = min(self.target.width, math.ceil(bounds[2]) + padding + 1)
        bottom = min(self.target.height, math.ceil(bounds[3]) + padding + 1)
        if left < right and top < bottom:
            box = (left, top, right, bottom)
            self.target.alpha_composite(self.scratch, (left, top), box)
            self.scratch.paste((0, 0, 0, 0), box)


def frame_size(header):
    width, height = map(int, header[1:3])
    if not 16 <= width <= 2147483647 or not 16 <= height <= 2147483647:
        raise ValueError("Native2D frame dimensions cannot be represented")
    frame_mib = int(header[6]) if len(header) > 6 else 512
    frame_bytes = width * height * 4
    if frame_mib < 0 or frame_bytes > sys.maxsize:
        raise ValueError("Invalid Native2D frame memory requirement")
    if frame_mib and frame_bytes > frame_mib * 1048576:
        raise ValueError(f"Native2D RGBA frame requires {frame_bytes} bytes, exceeding the configured {frame_mib} MiB frame budget")
    return width, height


def render_text(plan, output, cache=None, compress_level=6):
    rows = [line.split("\t") for line in plan.splitlines()]
    if cache is None:
        cache = ReferenceRasterCache()
    if len(rows[0]) > 5:
        cache.configure(*map(int, rows[0][5].split()))
    cache.reference_mib = int(rows[0][7]) if len(rows[0]) > 7 else DEFAULT_REFERENCE_MIB
    width, height = frame_size(rows[0])
    canvas = Image.new("RGBA", (width, height), rgba(rows[0][3]))
    clip = tuple(map(float, rows[0][4].split()))
    layer = Image.new("RGBA", canvas.size)
    primitives = PrimitiveLayer(layer)
    for row in rows[1:]:
        if row[0] == "image":
            path = base64.b64decode(row[1], validate=True).decode("utf-8")
            composite_image(layer, path, float(row[2]), list(map(float, row[3].split())), cache)
        elif row[0] == "line":
            xy = list(map(float, row[3].split()))
            if len(xy) % 2 or len(xy) > 131072:
                raise ValueError("invalid bounded primitive")
            if len(xy) >= 4:
                xs, ys = xy[::2], xy[1::2]
                points = list(zip(xs, ys))
                stroke = max(1, round(float(row[2])))
                style = int(row[4]) if len(row) > 4 else 0
                color = rgba(row[1])
                draw = primitives.painter()
                if style == 0:
                    draw.line(points, fill=color, width=stroke, joint="curve")
                else:
                    # Carry dash phase across the sampled Native path, rather
                    # than restarting at each segment and changing its style.
                    dash, gap = (6., 3.) if style == 1 else (1., 3.)
                    phase = 0.
                    for start, end in zip(points, points[1:]):
                        dx, dy = end[0]-start[0], end[1]-start[1]
                        length = math.hypot(dx, dy); position = 0.
                        while position < length:
                            on = phase < dash
                            step = min(length-position, (dash if on else dash+gap)-phase)
                            if on and step > 0:
                                a = (start[0]+dx*position/length, start[1]+dy*position/length)
                                b = (start[0]+dx*(position+step)/length, start[1]+dy*(position+step)/length)
                                draw.line((a,b), fill=color, width=stroke)
                            position += step; phase = (phase+step) % (dash+gap)
                primitives.composite((min(xs), min(ys), max(xs), max(ys)), stroke + 2)
        elif row[0] == "point":
            x, y = map(float, row[3].split());radius = float(row[2])
            box = (x-radius, y-radius, x+radius, y+radius)
            primitives.painter().ellipse(box, fill=rgba(row[1]))
            primitives.composite(box)
        elif row[0] == "label":
            continue
        elif row[0] == "text":
            x, y = map(float, row[2].split())
            text = base64.b64decode(row[3], validate=True).decode("utf-8")
            draw = primitives.painter()
            draw.text((x,y), text, fill=rgba(row[1]))
            primitives.composite(draw.textbbox((x,y), text), 2)
        else:
            raise ValueError("unknown render primitive")
    # Pillow's rectangle truncates device coordinates and includes both
    # endpoints. Composite that same region directly without a full-frame
    # mask, channel extraction, or temporary alpha image.
    if clip[2] < clip[0]:
        raise ValueError("x1 must be greater than or equal to x0")
    if clip[3] < clip[1]:
        raise ValueError("y1 must be greater than or equal to y0")
    x0, y0, x1, y1 = map(int, clip)
    left, top = max(0, x0), max(0, y0)
    right, bottom = min(width, x1 + 1), min(height, y1 + 1)
    if left < right and top < bottom:
        canvas.alpha_composite(layer, (left, top), (left, top, right, bottom))
    for row in rows[1:]:
        if row[0] == "label":
            axis_label(canvas, row)
    canvas.save(output, "PNG", optimize=False, compress_level=compress_level)


def render(plan, output):
    render_text(Path(plan).read_text(encoding="utf-8"), output)


def worker():
    # A single host-owned process, with one in-flight request. Geometry and
    # calibration remain Native decisions encoded in the shared render plan.
    cache = ReferenceRasterCache()
    for line in sys.stdin:
        try:
            plan = base64.b64decode(line.strip(), validate=True).decode("utf-8")
            result = io.BytesIO()
            # This lossless frame is consumed immediately by the viewer.
            render_text(plan, result, cache, compress_level=3)
            reply = base64.b64encode(result.getvalue()).decode("ascii")
        except Exception as error:
            reply = "ERROR " + base64.b64encode(str(error).encode()).decode("ascii")
        print(reply, flush=True)


def render_pdf(plan, output):
    """Vector PDF from the same Native presentation plan used by previews."""
    from reportlab.pdfgen import canvas as pdfcanvas
    from reportlab.lib.utils import ImageReader
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.ttfonts import TTFont
    rows = [line.split("\t") for line in Path(plan).read_text(encoding="utf-8").splitlines()]
    width, height = frame_size(rows[0])
    sources = ReferenceRasterCache()
    if len(rows[0]) > 5:
        sources.configure(*map(int, rows[0][5].split()))
    sources.reference_mib = int(rows[0][7]) if len(rows[0]) > 7 else DEFAULT_REFERENCE_MIB
    c = pdfcanvas.Canvas(output, pagesize=(width, height), pageCompression=1)
    c.setTitle("GX-TXT Curve Workbench graphics")
    bg = list(map(float, rows[0][3].split()))
    c.setFillColorRGB(*bg[:3]); c.rect(0, 0, width, height, stroke=0, fill=1)
    x0, y0, x1, y1 = map(float, rows[0][4].split())
    c.saveState()
    p = c.beginPath(); p.rect(x0, height-y1, x1-x0, y1-y0); c.clipPath(p, stroke=0)
    font = Path("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf")
    if font.exists():
        pdfmetrics.registerFont(TTFont("GXText", str(font))); c.setFont("GXText", 10)
    else:
        c.setFont("Helvetica", 10)
    for row in rows[1:]:
        if row[0] == "label": continue
        if row[0] == "image":
            layer = Image.new("RGBA", (width, height))
            composite_image(layer, base64.b64decode(row[1]).decode(), float(row[2]), list(map(float, row[3].split())), sources)
            c.drawImage(ImageReader(layer), 0, 0, width, height, mask="auto")
        else:
            color = list(map(float, row[1].split()))
            # Native styles may target a dark interactive canvas. Preserve hue
            # but cap luminance on paper so white/light geometry remains legible.
            luminance = .2126*color[0]+.7152*color[1]+.0722*color[2]
            if sum(bg[:3])/3 > .8 and luminance > .65:
                color[:3] = [v*.45/luminance for v in color[:3]]
            c.setStrokeColorRGB(*color[:3]); c.setFillColorRGB(*color[:3])
            c.setStrokeAlpha(color[3]); c.setFillAlpha(color[3])
            if row[0] == "line":
                xy = list(map(float, row[3].split()))
                if len(xy) < 4: continue
                p = c.beginPath(); p.moveTo(xy[0], height-xy[1])
                for x,y in zip(xy[2::2], xy[3::2]): p.lineTo(x, height-y)
                c.setLineWidth(float(row[2]))
                style = int(row[4]) if len(row)>4 else 0
                c.setDash([] if style==0 else ([6,3] if style==1 else [1,3]))
                c.drawPath(p)
            elif row[0] == "point":
                x,y = map(float,row[3].split()); c.circle(x,height-y,float(row[2]),stroke=0,fill=1)
            elif row[0] == "text":
                x,y = map(float,row[2].split()); c.drawString(x,height-y-10,base64.b64decode(row[3]).decode("utf-8"))
            else: raise ValueError("unknown PDF primitive")
    c.restoreState();c.setFont("GXText" if font.exists() else "Helvetica",10)
    for row in rows[1:]:
        if row[0] == "label":
            x,y=map(float,row[2].split());color=list(map(float,row[1].split()))
            text=base64.b64decode(row[3]).decode("utf-8")
            size=max(6,min(96,float(row[5]))) if len(row)>5 else 10
            face="GXText" if font.exists() else "Helvetica"
            anchor=row[4] if len(row)>4 else 'nw'
            rotation=float(row[6]) if len(row)>6 else 0
            if not math.isfinite(rotation): raise ValueError("Axis text rotation must be finite")
            width_text=pdfmetrics.stringWidth(text,face,size)
            ascent,descent=pdfmetrics.getAscentDescent(face,size)
            dx=-width_text if anchor in ('e','ne','se') else (-width_text/2 if anchor in ('n','s','center') else 0)
            dy=-ascent if anchor in ('n','ne','nw') else (-descent if anchor in ('s','sw','se') else -(ascent+descent)/2)
            c.saveState();c.setFillColorRGB(*color[:3]);c.setFillAlpha(color[3])
            c.translate(x,height-y);c.rotate(rotation);c.setFont(face,size)
            if len(row) > 7:
                if rotation: raise ValueError("Annotation background requires unrotated text")
                plate=list(map(float,row[7].split()))
                # The existing PDF page background is opaque RGB.
                c.setFillColorRGB(*plate[:3]);c.setFillAlpha(1)
                c.rect(dx-1,dy+descent-1,width_text+2,ascent-descent+2,stroke=0,fill=1)
                c.setFillColorRGB(*color[:3]);c.setFillAlpha(color[3])
            c.drawString(dx,dy,text);c.restoreState()
    c.showPage(); c.save()


def main():
    if sys.argv[1:] == ["worker"]:
        worker()
        return
    parser = argparse.ArgumentParser();parser.add_argument("operation", choices=("render", "pdf", "info", "display_png"))
    parser.add_argument("input");parser.add_argument("output", nargs="?")
    parser.add_argument('--width', type=int);parser.add_argument('--height', type=int)
    parser.add_argument('--sha256');parser.add_argument('--allocation-id')
    parser.add_argument('--reference-mib', type=int, default=DEFAULT_REFERENCE_MIB)
    parser.add_argument('--encoded-mib', type=int, default=512)
    args = parser.parse_args()
    if args.operation == 'display_png':
        from gxtxt_job_supervisor import request_process_group, tcl_result
        request_process_group()
        try:
            result = display_png(args.input, args.output, args.width, args.height,
                                 args.sha256, args.allocation_id, args.reference_mib, args.encoded_mib)
            print(tcl_result(dict(ok=1, result=result)), flush=True)
        except Exception as error:
            print(tcl_result(dict(ok=0, error=str(error))), flush=True)
            raise SystemExit(1)
        return
    if args.operation == "info":
        with Image.open(args.input) as image:
            check_reference_size(image.size, args.reference_mib)
            print(f"{image.width} {image.height}")
    elif args.operation == "pdf":
        render_pdf(args.input, args.output)
    else:
        render(args.input, args.output)


if __name__ == "__main__":
    main()
