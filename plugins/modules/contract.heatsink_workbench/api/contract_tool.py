# SPDX-License-Identifier: GPL-3.0-only
"""Host adapter for the shared heatsink contract and presentation fields."""
from pathlib import Path
from zipfile import BadZipFile, ZipFile
import hashlib
import json
import sys
import time

sys.path.insert(0,str(Path(__file__).resolve().parents[2]/'domain.electronics/api'))
import heatsink
from packages import project_package, run_generator

SECTIONS = 'materials','finish','mounting','thermal','fan','heat_pipes','geometry'
COOLING_LABELS = dict(unspecified='Unspecified', passive='Passive', forced_air='Forced air',
                      liquid='Liquid', two_phase_transport='Two-phase transport')


def project(entry):
    fields = entry['fields']
    if fields.get('component_kind') != 'heatsink':
        raise ValueError('Choose a Heatsink record')
    project_package(fields)
    heatsink.validate_entry(entry)
    return entry


def display(entry):
    fields = entry['fields']
    sink = fields['heatsink']
    return dict(name=entry['label'], manufacturer=fields.get('manufacturer',''),
                mpn=fields.get('mpn',''), family=fields.get('subcategory',''),
                cooling=COOLING_LABELS[sink.get('cooling','unspecified')], **sink['dimensions_mm'],
                **{key: sink.get('physical',{}).get(key,'') for key in ('mass_g','volume_mm3','surface_area_mm2')},
                physical_source=sink.get('physical',{}).get('source',''),
                **{key: json.dumps(sink.get(key, [] if key=='heat_pipes' else {}),ensure_ascii=False,indent=2)
                   for key in SECTIONS})


def revise(request):
    entry = request['entry']
    editor = request['values']
    fields = entry['fields']
    sink = fields['heatsink']
    entry['label'] = editor['name']
    for key in ('manufacturer','mpn'):
        if editor[key].strip():
            fields[key] = editor[key].strip()
        else:
            fields.pop(key,None)
    fields['subcategory'] = editor['family'].strip() or 'Heatsink'
    sink['cooling'] = {label: key for key,label in COOLING_LABELS.items()}[editor['cooling']]
    sink['dimensions_mm'] = {key: float(editor[key]) for key in ('length','width','height') if editor[key]!=''}
    physical = {key: float(editor[key]) for key in ('mass_g','volume_mm3','surface_area_mm2') if editor[key]!=''}
    if physical:
        physical['source'] = editor['physical_source']
    sink['physical'] = physical
    for key in SECTIONS:
        try:
            sink[key] = json.loads(editor[key])
        except ValueError as error:
            raise ValueError(f'Invalid {key.replace("_"," ")} JSON: {error}') from None
    return project(entry)


def archive_record(path):
    # Reuse the canonical portable reader for path, role and hash validation.
    sys.path.insert(0, str(Path(__file__).resolve().parents[4] / 'core/python'))
    from portable_resource_v1 import MANIFEST, MAX_MANIFEST, inspect_zip, read_json_member

    with ZipFile(path) as archive:
        # Identify the contract before hashing an unrelated portable resource.
        header = read_json_member(archive, MANIFEST, MAX_MANIFEST)
        if not isinstance(header, dict) or header.get('resource_type') != 'dataset':
            raise ValueError('Choose an exported Heatsink Dataset ZIP.')
        registry = read_json_member(archive, 'dataset/registry.json')
        if not isinstance(registry, dict) or registry.get('contract') != heatsink.CONTRACT:
            raise ValueError('The ZIP contains a different Dataset contract. Choose a Heatsink Dataset.')
        manifest = inspect_zip(archive)
        payload = next(file for file in manifest['files'] if file['role'] == 'canonical_payload')
        if not 0 < payload['size'] <= 16 * 1024 * 1024:
            raise ValueError('The archived Heatsink definition exceeds 16 MiB.')
        content = archive.read(payload['path'])
        if hashlib.sha256(content).hexdigest() != payload['sha256']:
            raise ValueError('The archived Heatsink definition changed during reading.')
        return project(json.loads(content.decode('utf-8')))


def main():
    job = sys.argv[1]
    entry = archive_record(sys.argv[2]) if job == 'open_archive' else json.load(sys.stdin)
    if job=='display':
        result=display(entry)
    elif job=='revise':
        result=revise(entry)
    elif job == 'open_archive':
        result = entry
    elif job=='validate':
        result=project(entry)
    elif job=='fan_surface':
        fields=project(entry)['fields']
        fan_id, role, output = sys.argv[2:5]
        run_generator(fields['package_model'],'--fan-surface',fan_id,role,output)
        result={'fan':fan_id,'role':role,'length_unit':'mm'}
    elif job=='save':
        result=project(entry)
        result['session_edit']={'updated_at':time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()),
                                'tool':'Heatsink Workbench'}
    else:
        raise ValueError('Unknown heatsink operation')
    print(json.dumps(result,ensure_ascii=False,allow_nan=False,separators=(',',':')))


if __name__=='__main__':
    try:
        main()
    except (ValueError, TypeError, KeyError, AttributeError, OverflowError, OSError, BadZipFile) as error:
        sys.exit(str(error))
