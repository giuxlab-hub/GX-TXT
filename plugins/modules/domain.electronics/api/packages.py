"""Bridge from immutable component fields to the native package generator."""
# SPDX-License-Identifier: GPL-3.0-only
from pathlib import Path
from copy import deepcopy
import json
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1] / 'native'
LIBRARY_TYPE = 'electronics.packages'
PROVIDER_ID = 'library.electronics.packages'


def catalog():
    return json.loads((ROOT / 'packages.json').read_text(encoding='utf-8'))


def library_records(manager):
    root = manager.managed_root()
    return [
        row for row in manager.load_registry(root)['libraries'].values()
        if row['library_type'] == LIBRARY_TYPE and row['state'] == 'installed'
        and row.get('mode', 'managed') == 'managed'
    ]


def library_action(action, path='', library_id='', version=''):
    import scientific_library_manager as manager

    if action == 'builtins':
        return catalog_choices(builtins_only=True)
    if action == 'definitions':
        definitions, warnings = available_definitions(catalog())
        return {
            'definitions_json': json.dumps(definitions, ensure_ascii=False, sort_keys=True,
                                           separators=(',', ':'), allow_nan=False),
            'warnings': warnings,
        }
    if action == 'list':
        return {'libraries': [manager.public_info(row) for row in library_records(manager)],
                'available': int(LIBRARY_TYPE in manager.providers())}
    if action == 'install':
        return manager.install_or_update(action, path, expected_type=LIBRARY_TYPE, size_limit=1024*1024)
    if action in {'update', 'remove'} and not (library_id and version):
        raise ValueError('Select an installed 3D package library')
    if action == 'update':
        return manager.install_or_update(action, path, library_id, version,
                                         expected_type=LIBRARY_TYPE, size_limit=1024*1024)
    if action == 'remove':
        return manager.remove(library_id, expected_type=LIBRARY_TYPE, expected_version=version)
    raise ValueError('Unknown 3D package library action')


def available_definitions(table):
    import scientific_library_manager as manager

    rows = {}
    warnings = []
    records = library_records(manager)
    # Installed local package definitions belong to the application profile.
    # An older Session's module selection must not hide them from the editor.
    descriptor = ROOT.parents[1] / PROVIDER_ID / 'module.ini'
    provider = manager.providers([descriptor]).get(LIBRARY_TYPE) if records else None
    included = table.get('included_library_payloads', {})
    for record in records:
        identity = record['library_id']
        version = record['version']
        # The catalog retains the original package IDs, so identical former
        # reference archives need no provider or second copy in the chooser.
        if included.get(f'{identity}@{version}') == record['payload_sha256']:
            continue
        try:
            if not provider or record['provider_id'] != provider['provider_id']:
                raise ValueError('The 3D Package Library Provider is unavailable')
            definitions = provider['module'].installed_definitions(manager.managed_root(), record)
        except (OSError, ValueError) as error:
            warnings.append(f"{record['display_name']} ({identity}, {version}): {error}")
            continue
        for key, definition in definitions.items():
            pinned_id = f'{identity}@{version}:{key}'
            rows[pinned_id] = dict(definition, package_library=dict(
                library_id=identity, version=version, package_id=key, name=record['display_name'],
                payload_sha256=record['payload_sha256']))
    return dict(table['package_variants'], **rows), warnings


def catalog_choices(builtins_only=False):
    table = catalog()
    if builtins_only:
        definitions, warnings = table['package_variants'], []
    else:
        definitions, warnings = available_definitions(table)
    choices = []
    for identity, row in definitions.items():
        choice = dict(id=identity, family=row['family'], name=row.get('name', identity),
                      layout=row['layout'], pin_count=row['pin_count'], aliases=row.get('aliases', []))
        if 'package_library' in row:
            library = row['package_library']
            choice.update(library=library['name'], library_id=library['library_id'], version=library['version'])
        choices.append(choice)
    choices.sort(key=lambda row: (row['family'].casefold(), row['name'].casefold(), row['id']))
    return dict(version=table['version'], packages=choices, warnings=warnings)


def package_name(fields, packages=None):
    if packages is None:
        packages, _ = available_definitions(catalog())
    explicit = fields.get('package_definition')
    if explicit:
        if explicit not in packages:
            raise ValueError('Choose an available standard package definition')
        return explicit
    designation = str(fields.get('variant', '')).strip().casefold()
    category = str(fields.get('category', '')).casefold()
    if 'led' in category and designation == '0603':
        return 'LED SMD 0603'
    # Chip heights depend on technology. A distributor's unqualified code is
    # interpreted only for resistor families covered by this nominal catalog.
    if 'resist' not in category and re.fullmatch(r'0[2468]0[1235]|1206|1210|2512', designation):
        return ''
    matches = [name for name, row in packages.items()
               if designation in {row.get('name', name).casefold(), *(item.casefold() for item in row.get('aliases', []))}]
    # Keep established built-in matches. A new alias must identify a unique
    # installed package before it can be used without an explicit selection.
    builtin_matches = [name for name in matches if 'package_library' not in packages[name]]
    if not builtin_matches:
        # Match a dimensioned distributor code only when family, leads and
        # both body dimensions agree with one catalog definition.
        code = re.fullmatch(r'([a-z]+)[\s-]*(\d+)\s*\(?\s*(\d+(?:\.\d+)?)\s*[x×]\s*(\d+(?:\.\d+)?)\s*(?:mm)?\s*\)?', designation)
        if code:
            family, pins, length, width = code.groups()
            builtin_matches = [name for name, row in packages.items()
                               if 'package_library' not in row
                               and row['family'].casefold() == family and row['pin_count'] == int(pins)
                               and (row['parameters_mm']['body_length'], row['parameters_mm']['body_width'])
                               == (float(length), float(width))]
    matches = builtin_matches or matches
    return matches[0] if len(matches) == 1 else ''


def run_generator(recipe, *arguments):
    if not (ROOT / 'component-package').is_file():
        raise ValueError('Build the native component package generator')
    args = [ROOT / 'component-package', *(arg for arg in arguments if arg is not None)]
    try:
        job = subprocess.run(args, input=json.dumps(recipe, ensure_ascii=False, allow_nan=False,
                                                    separators=(',', ':')).encode(),
                             capture_output=True, check=False, timeout=8)
    except (OSError, subprocess.TimeoutExpired) as error:
        raise ValueError('Native component package generation did not complete') from error
    if job.returncode:
        raise ValueError(job.stderr.decode('utf-8', 'replace').strip()[:300] or 'Invalid package parameters')
    return job.stdout


def generate(recipe, path=None):
    return json.loads(run_generator(recipe, path))


def validate_library(rows):
    run_generator({key: dict(row, version=1) for key, row in rows.items()}, '--validate-library')


def catalog_recipe(identity, definition, version):
    recipe = deepcopy(dict(definition, version=version, definition=identity))
    recipe.pop('aliases', None)
    if recipe['parameters_mm'].get('tab_terminal'):
        recipe['tab_terminal'] = recipe['parameters_mm'].pop('tab_terminal')
        if identity == 'SOT-223-4':
            recipe['pin_count'] = 3
    if recipe['parameters_mm'].get('pin_numbers'):
        recipe['pin_numbers'] = recipe['parameters_mm'].pop('pin_numbers')
    return recipe


def catalog_preview(identity, include_terminals=False):
    table = catalog()
    definitions, _ = available_definitions(table)
    if identity not in definitions:
        raise ValueError('This package is no longer available. Refresh the catalog.')
    recipe = catalog_recipe(identity, definitions[identity], table['version'])
    result = dict(recipe_json=json.dumps(recipe, ensure_ascii=False, allow_nan=False),
                parameters_mm=recipe['parameters_mm'], family=recipe['family'],
                pin_count=recipe['pin_count'], source_url=recipe.get('source_url', ''),
                provenance=recipe.get('provenance', ''))
    if include_terminals:
        result['terminals'] = generate(recipe)['terminals']
    return result


def prepare(entry, previous=None):
    fields = entry['fields']
    if not fields.get('manufacturer') and not fields.get('mpn') and not entry.get('label'):
        raise ValueError('Enter a component name for a generic component')
    for key in ('manufacturer', 'mpn'):
        if key in fields and not isinstance(fields[key], str):
            raise ValueError('Manufacturer and MPN must be text when supplied')
    for row in fields.get('properties', []):
        if not isinstance(row, dict) or not str(row.get('source_name', '')).strip():
            raise ValueError('Each property needs a name')
        kind = row.get('data_type')
        if kind == 'boolean' and str(row.get('source_value', '')).lower() not in {'true','false','1','0','yes','no'}:
            raise ValueError('Boolean properties require a true or false value')
        if kind == 'range' and (not isinstance(row.get('minimum'), (int, float))
                or not isinstance(row.get('maximum'), (int, float)) or row['minimum'] > row['maximum']):
            raise ValueError('Ranges require ordered numerical minimum and maximum values')
        if kind == 'dataset_reference' and not all(row.get(key) for key in ('dataset_session','dataset_id','dataset_revision')):
            raise ValueError('Dataset references need the Session, Dataset ID and revision')
    project_package(fields, previous)


def project_package(fields, previous=None):
    if fields.get('component_kind') == 'heatsink':
        from importlib.util import module_from_spec, spec_from_file_location
        path = Path(__file__).with_name('heatsink.py')
        spec = spec_from_file_location('gxtxt_heatsink', path)
        heatsink = module_from_spec(spec)
        spec.loader.exec_module(heatsink)
        try:
            geometry = fields['heatsink']['geometry']
            if geometry['kind'] == 'parametric':
                fields['package_model'] = generate(heatsink.recipe(fields))
            else:
                fields.pop('package_model', None)
        except (KeyError, TypeError, AttributeError) as error:
            raise ValueError(f'Complete the heatsink specification: {error}') from None
        return
    previous = previous or {}
    saved = previous.get('package_model', {})
    explicit = fields.get('package_definition', '')
    same_choice = explicit == previous.get('package_definition', '') and (
        explicit or all(fields.get(key, '') == previous.get(key, '') for key in ('variant', 'category')))
    if same_choice and saved.get('package_library') and saved.get('base_recipe'):
        # A saved model pins the source recipe. Editing other fields or
        # dimensions must still work when its library is updated or removed.
        if fields.get('package_dimensions', []) == previous.get('package_dimensions', []):
            fields['package_model'] = deepcopy(saved)
            return
        recipe = deepcopy(saved['base_recipe'])
    else:
        table = catalog()
        definitions, _ = available_definitions(table)
        definition = package_name(fields, definitions)
        if not definition:
            fields.pop('package_model', None)
            return
        recipe = catalog_recipe(definition, definitions[definition], table['version'])
    if 'package_library' in recipe:
        recipe['base_recipe'] = deepcopy(recipe)
    for parameter in fields.get('package_dimensions', []):
        name = parameter['parameter']
        if name == 'pin_count':
            recipe['pin_count'] = parameter['value']
        elif name in recipe['parameters_mm'] or name in {'tab_length','tab_width','exposed_length','exposed_width','standoff'}:
            recipe['parameters_mm'][name] = parameter['value']
        else:
            raise ValueError('Unknown dimensional parameter '+name)
    fields['package_model'] = generate(recipe)
