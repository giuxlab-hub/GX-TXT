# SPDX-License-Identifier: GPL-3.0-or-later
"""Validate molecular Library entries against their original scientific resources."""
import base64
import math
import re
import tempfile
from pathlib import Path

import molecule_io


def _manual_coordinates(raw, frames, fields):
    dimension = fields['dimensionality']
    # Keep planar 3D conformers valid. An explicit source dimension is
    # stronger evidence than the absence of out-of-plane coordinates.
    text = raw.decode('latin-1')  # SDfile structural markers and identifiers use ASCII.
    records = [part for part in re.split(r'(?m)^\s*\$\$\$\$[ \t]*\r?$\n?', text) if part.strip()]
    for source, (_, atoms, _) in zip(records, frames, strict=True):
        lines = source.splitlines()
        if not lines[3].rstrip().endswith('V2000'):
            raise ValueError('Manual molecular SDF admission supports V2000 connection tables')
        if not any(line.rstrip() == 'M  END' for line in lines[4:]):
            raise ValueError('An SDF structure requires its connection-table terminator')
        mark = lines[1][20:22].lower()
        if mark in {'2d', '3d'} and mark != dimension:
            raise ValueError('Declared dimensionality conflicts with the original SDF header')
        for _, x, y, z, _ in atoms:
            if not all(math.isfinite(value) for value in (x, y, z)):
                raise ValueError('SDF atom coordinates must be finite')
            if dimension == '2d' and z != 0:
                raise ValueError('A 2D structure contains an out-of-plane coordinate')
    # PubChem embeds its identifiers as optional SDfile data fields.
    for key, declared in [('PUBCHEM_COMPOUND_CID', fields['identifiers'].get('cid')),
                          ('PUBCHEM_CONFORMER_ID', fields.get('conformer_id'))]:
        if declared is None or declared == '':
            continue
        for value in re.findall(r'(?m)^>[^\r\n]*<' + key + r'>[^\r\n]*\r?\n([^\r\n]+)', text):
            if value.strip() != str(declared):
                raise ValueError(f'Declared identifier conflicts with {key} in the original SDF')


def validate_entry(entry, framework):
    fields = entry['fields']
    if fields['coordinate_unit'] != 'angstrom' or fields['dimensionality'] not in {'2d', '3d'}:
        raise ValueError('Structure requires explicit source angstrom units and 2d/3d dimensionality')
    resources = [r for r in entry.get('resources', []) if
                 r.get('media_type') == 'chemical/x-mdl-sdfile' and r.get('availability') == 'local']
    if not resources:
        raise ValueError('A molecular Structure Library entry requires actual admitted SDF bytes')
    for resource in resources:
        raw = base64.b64decode(resource['data_base64'], validate=True)
        with tempfile.TemporaryDirectory(prefix='gxtxt-library-molecule-admission-') as temporary:
            path = Path(temporary) / 'source.sdf'
            path.write_bytes(raw)
            frames = molecule_io.read_sdf(path)
        if entry.get('provenance', {}).get('method') in {'manual', 'clipboard'}:
            if resource.get('role') != 'molecular_structure':
                raise ValueError('A manual SDF must use the molecular_structure role')
            _manual_coordinates(raw, frames, fields)
        if 'validated_atoms' in fields and fields['validated_atoms'] != len(frames[0][1]):
            raise ValueError('Structure atom count conflicts with original validated coordinates')
        if 'validated_bonds' in fields and fields['validated_bonds'] != len(frames[0][2]):
            raise ValueError('Structure bond count conflicts with original validated bonds')
