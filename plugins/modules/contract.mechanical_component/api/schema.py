# SPDX-License-Identifier: GPL-3.0-only
"""Validation of a portable mechanical definition, including its mesh recipe."""
import json
import math
import re
import sys
from pathlib import Path

SCHEMA = 'gxtxt.mechanical.component.v1'
KEY = re.compile(r'[A-Za-z0-9][A-Za-z0-9_.-]{0,127}\Z')
COLOR = re.compile(r'#[a-fA-F0-9]{6}\Z')


def require(ok, message):
    if not ok:
        raise ValueError(message)


def number(value, label, low=-1e6, high=1e6):
    require(type(value) in (int, float) and math.isfinite(value) and low <= value <= high,
            f'{label} must be a finite number between {low:g} and {high:g}')
    return value


def vector(value, label, size=3, low=-1e6, high=1e6):
    require(isinstance(value, list) and len(value) == size, f'{label} requires {size} values')
    return [number(item, label, low, high) for item in value]


def rows(value, label, limit):
    require(isinstance(value, list) and len(value) <= limit, f'{label} requires an array of up to {limit} entries')
    for item in value:
        require(isinstance(item, dict), f'{label} entries must be objects')
    return value


def keyed(value, label, limit):
    items = rows(value, label, limit)
    ids = set()
    for item in items:
        identity = item.get('id')
        require(isinstance(identity, str) and KEY.fullmatch(identity) and identity not in ids,
                f'{label} identifiers must be valid and unique')
        ids.add(identity)
    return items


def label(value, field):
    require(isinstance(value, str) and value.strip() and len(value) <= 512,
            f'{field} requires a non-empty label')


def physical(items):
    for prop in rows(items, 'Physical properties', 1000):
        label(prop.get('name'), 'Property name')
        label(prop.get('domain'), 'Property domain')
        require('value' in prop, 'Physical property has no value')
        require(type(prop['value']) in (int, float, str, bool, list, dict), 'Invalid property value')
        if type(prop['value']) in (int, float):
            require(math.isfinite(prop['value']), 'Property value must be finite')
        for field in ('unit', 'source', 'conditions'):
            if field in prop:
                label(prop[field], field)


def validate(model):
    require(isinstance(model, dict) and model.get('schema') == SCHEMA, 'Expected a Mechanical Component v1 definition')
    require(isinstance(model.get('id'), str) and KEY.fullmatch(model['id']), 'Invalid component identifier')
    for field in ('name', 'category'):
        label(model.get(field), field.capitalize())
    require(model.get('coordinates') == 'right-handed-mm-z-outward', 'Unsupported local coordinate convention')
    vector(model.get('dimensions_mm'), 'Nominal dimensions', low=0.001)
    materials = model.get('materials')
    require(isinstance(materials, dict) and 1 <= len(materials) <= 64, 'Define at least one material')
    for identity, material in materials.items():
        require(KEY.fullmatch(identity) and isinstance(material, dict), 'Invalid material identifier or definition')
        label(material.get('name'), 'Material name')
        require(isinstance(material.get('color'), str) and COLOR.fullmatch(material['color']),
                f'{identity} requires an RGB color in #RRGGBB form')
        if 'finish' in material:
            label(material['finish'], 'Surface finish')
        physical(material.get('properties', []))
    physical(model.get('properties', []))
    mounting = model.get('mounting', {})
    require(isinstance(mounting, dict), 'Mounting must be an object')
    if 'mode' in mounting:
        label(mounting['mode'], 'Mounting style')
    for group, items in [('surfaces', mounting.get('surfaces', [])), ('fixings', mounting.get('fixings', [])),
                         ('passages', model.get('passages', [])), ('attachments', model.get('attachments', []))]:
        for row in keyed(items, group, 512):
            vector(row.get('position_mm'), f'{group} position')
            if group == 'attachments':
                label(row.get('kind'), 'Attachment kind')
                continue
            field = 'normal' if group == 'surfaces' else 'axis'
            direction = vector(row.get(field), field, low=-1, high=1)
            require(abs(math.hypot(*direction) - 1) < 1e-5, f'{field} must have unit length')
            if group == 'surfaces':
                vector(row.get('size_mm'), 'Surface size', 2, 0.001)
            else:
                number(row.get('diameter_mm'), 'Opening diameter', 0.001)
    geometry = model.get('geometry')
    require(isinstance(geometry, dict), 'Missing geometry recipe')
    parts = keyed(geometry.get('parts'), 'Geometry parts', 512)
    require(parts, 'A component requires at least one geometry part')
    for part in parts:
        require(isinstance(part.get('material'), str) and part['material'] in materials, 'Unknown geometry material')
        vector(part.get('origin_mm'), 'Part origin')
        vector(part.get('rotation_deg', [0, 0, 0]), 'Part rotation', low=-360, high=360)
        shape = part.get('shape')
        if shape == 'box':
            vector(part.get('size_mm'), 'Box size', low=0.001)
        elif shape in ('round', 'hex', 'arc'):
            outer = number(part.get('outer_mm'), 'Outer radius', 0.01)
            number(part.get('inner_mm', 0), 'Inner radius', 0, outer - 0.001)
            number(part.get('height_mm'), 'Height', 0.001)
            if shape == 'arc':
                number(part.get('sweep_deg'), 'Arc sweep', 1, 359.999)
            else:
                number(part.get('bevel_mm', 0), 'Bevel', 0, min((outer-part.get('inner_mm', 0))*.49, part['height_mm']*.49))
        else:
            raise ValueError('Unknown geometry shape')
    return model


def validate_entry(entry, framework):
    fields = entry['fields']
    model = validate(fields.get('definition'))
    require(fields.get('category') == model['category'], 'Catalog category must match definition')


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in ('validate', 'display'):
        raise ValueError('Use the validate or display operation')
    model = validate(json.load(sys.stdin))
    if sys.argv[1] == 'display':
        edited = ('dimensions_mm', 'materials', 'properties', 'mounting', 'passages', 'attachments', 'geometry')
        model = {key: json.dumps(model.get(key, {} if key == 'mounting' else []),
                                ensure_ascii=False, indent=2 if key != 'dimensions_mm' else None)
                 for key in edited}
    print(json.dumps(model, ensure_ascii=False, allow_nan=False, separators=(',', ':')))


if __name__ == '__main__':
    try:
        main()
    except (ValueError, KeyError, TypeError, OverflowError) as error:
        sys.exit(str(error))
