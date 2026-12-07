"""Read-only Giux Lab Inventory v2 source for Scientific Libraries."""
# SPDX-License-Identifier: GPL-3.0-only
import base64
import hashlib
from html.parser import HTMLParser
import importlib.util
import json
import math
from pathlib import Path
import re
from urllib.parse import urlencode

from scientific_library_records import canonical
from scientific_library_sources import InventoryAuthenticationError, inventory_token, request

CONNECTOR_ID = 'source.giux_inventory'
HOST = 'magazzino.giux-lab.it'
API = f'https://{HOST}/llm/api/v2/'
ASSET_BUDGET = 24 * 1024 * 1024
IMAGE_TYPES = {'.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg',
               '.gif': 'image/gif', '.webp': 'image/webp'}


def endpoint(name, **query):
    return API + name + '.php' + ('?' + urlencode(query) if query else '')


def fetch(url, maximum=4 * 1024 * 1024, accept='application/json'):
    token = inventory_token()
    if not token:
        raise InventoryAuthenticationError('Save the issued token in Warehouse token.')
    try:
        return request(url, allowed_hosts={HOST}, headers={'X-LLM-Token': token, 'Accept': accept},
                       maximum=maximum)
    except ValueError as error:
        if str(error).startswith(('Source HTTP 401;', 'Source HTTP 403;')):
            raise InventoryAuthenticationError(
                'Giux Lab Inventory rejected the token. Save a current token in Warehouse token.') from None
        raise


def query(name, **parameters):
    try:
        result = json.loads(fetch(endpoint(name, **parameters)))
    except (UnicodeError, json.JSONDecodeError):
        raise ValueError('Inventory API returned an unreadable JSON response') from None
    if not isinstance(result, dict) or result.get('error'):
        raise ValueError('Inventory API rejected the request')
    return result


def records_api():
    path = Path(__file__).resolve().parents[2] / 'domain.electronics/api/records.py'
    spec = importlib.util.spec_from_file_location('giux_inventory_electronics_records', path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def search(text, limit=50):
    """Use server-side filters and count pages on the actual inventory response."""
    text = text.strip()
    if not text:
        raise ValueError('Enter a term, inventory code, manufacturer, category or family')
    page_match = re.search(r'(?:^|\s)page:([1-9][0-9]{0,4})$', text, re.IGNORECASE)
    page = int(page_match[1]) if page_match else 1
    term = text[:page_match.start()].strip() if page_match else text
    filters = {'code': 'inventory_code', 'mpn': 'mpn', 'manufacturer': 'manufacturer'}
    key, separator, value = term.partition(':')
    key = key.strip().lower()
    value = value.strip()
    parameters = {}
    if separator and key in {'category', 'family'} and value:
        place = 'categories' if key == 'category' else 'families'
        if value.isascii() and value.isdecimal():
            identifier = int(value)
        else:
            data = query(place, slug=value, limit=2)
            matches = data.get('results', [])
            if len(matches) != 1:
                return []
            identifier = matches[0]['id']
        parameters[key + '_id'] = identifier
    elif separator and key in filters and value:
        parameters[filters[key]] = value
    elif term:
        parameters['q'] = term
    limit = min(int(limit), 50)
    response = query('components', limit=limit, offset=(page - 1) * limit, **parameters)
    rows = response.get('results')
    if not isinstance(rows, list):
        raise ValueError('Inventory component search did not return a result list')
    entries = []
    for row in rows:
        context = [row.get('inventory_code'), row.get('name'), row.get('category_name')]
        if row.get('quantity') is not None:
            context.append(f"Stock {row['quantity']}")
        if response.get('has_more'):
            context.append(f'Page {page}, next page:{page + 1}')
        entries.append(dict(entry_id=str(row['id']), metadata=dict(
            display_summary=' · '.join(str(value) for value in context if value),
            label=row.get('name'), inventory_code=row.get('inventory_code'),
            manufacturer=row.get('manufacturer'), mpn=row.get('part_number'),
            category=row.get('category_name'), family=row.get('family_name'),
            quantity=row.get('quantity'), page=page, total=response.get('total'),
            next_page=page + 1 if response.get('has_more') else None),
            provenance=dict(source_id=CONNECTOR_ID, source_url=endpoint('components', id=row['id']))))
    return entries


def catalog_page(selection, limit, continuation):
    """Return one provider page, keeping the filters and Warehouse revision pinned."""
    kind = selection['catalog']
    filters = {'categories': set(), 'families': {'category_id'},
               'components': {'category_id', 'family_id', 'q'}}
    if not isinstance(kind, str) or kind not in filters or set(selection) - (filters[kind] | {'catalog', 'revision'}):
        raise ValueError('Invalid Inventory catalog request')
    parameters = {key: selection[key] for key in filters[kind] if key in selection}
    for key, value in parameters.items():
        if key == 'q':
            if not isinstance(value, str) or len(value) > 200:
                raise ValueError('Catalog search is limited to 200 characters')
        elif type(value) is not int or value < 1:
            raise ValueError('Invalid category or family identifier')
    selector = hashlib.sha256(canonical([kind, parameters, limit])).hexdigest()[:16]
    revision = selection.get('revision', '')
    if not isinstance(revision, str) or (revision and not re.fullmatch(r'[A-Za-z0-9._-]{1,96}', revision)):
        raise ValueError('Invalid Warehouse revision')
    offset = 0
    if continuation:
        match = re.fullmatch(r'([A-Za-z0-9._-]{1,96}):([1-9][0-9]{0,8}):([a-f0-9]{16})', continuation)
        if not match or match[3] != selector or (revision and match[1] != revision):
            raise ValueError('Start the catalog search again after changing its filters')
        revision, offset = match[1], int(match[2])
    if revision:
        parameters['warehouse_revision'] = revision
    data = query(kind, limit=limit, offset=offset, **parameters)
    source_revision = data.get('warehouse_revision')
    rows = data.get('results')
    total = data.get('total')
    if (not isinstance(rows, list) or type(total) is not int or total < 0 or len(rows) > limit
            or not isinstance(source_revision, str) or not re.fullmatch(r'[A-Za-z0-9._-]{1,96}', source_revision)
            or (revision and revision != source_revision) or (data.get('has_more') and not rows)):
        raise ValueError('Catalog changed or returned an invalid page. Reload the catalog.')
    result = dict(total=total, records=[_catalog_row(kind, row, source_revision) for row in rows])
    if data.get('has_more'):
        result['continuation'] = f'{source_revision}:{offset + len(rows)}:{selector}'
    return result


def _catalog_row(kind, row, revision):
    columns = {'categories': ('name', 'parent_id'), 'families': ('name', 'category_id'),
               'components': ('name', 'inventory_code', 'manufacturer', 'part_number', 'quantity', 'category_name', 'family_name')}
    return dict(entry_id=str(row['id']), metadata={key: row.get(key) for key in columns[kind]},
                provenance=dict(source_id=CONNECTOR_ID, warehouse_revision=revision))


class PlainText(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.parts = []

    def handle_data(self, data):
        self.parts.append(data)

    def handle_endtag(self, tag):
        if tag in {'h2', 'h3', 'p', 'li', 'ul', 'ol', 'div', 'br'}:
            self.parts.append('\n')


def plain(value):
    parser = PlainText()
    parser.feed(str(value or ''))
    return '\n'.join(line.strip() for line in ''.join(parser.parts).splitlines() if line.strip())


def claim(domain, source, name, value, unit='', field='', category='Inventory specifications'):
    # Keep the Warehouse value and unit even when a numeric projection is possible.
    item = dict(source_name=name, source_value=value, unit=unit, category=category,
                source_id=CONNECTOR_ID, source_url=source,
                property_id=domain.stable('property', CONNECTOR_ID, field or name, value, unit))
    item['data_type'] = 'boolean' if type(value) is bool else 'text'
    return item


def technical_claim(domain, source, row):
    values = row.get('multiple_options') or []
    value = ' · '.join(str(option.get('option_label') or option.get('option_value') or '')
                       for option in values if isinstance(option, dict)) if values else None
    for key in ('selected_option_label', 'selected_option_value', 'value_decimal', 'value_integer',
                'value_boolean', 'value_text', 'value_date', 'value_url'):
        if value is None and row.get(key) is not None:
            value = row[key]
    if value is None:
        return None
    item = claim(domain, source, row.get('field_label') or row.get('field_name') or 'Technical value',
                 value, row.get('field_unit') or '', str(row.get('field_id', '')))
    if row.get('field_type') == 'boolean' and value in (0, 1, '0', '1', False, True):
        item.update(data_type='boolean', source_value=value in (1, '1', True))
    elif row.get('value_decimal') is not None or row.get('value_integer') is not None:
        number = float(value)
        if math.isfinite(number):
            item.update(data_type='number', value=number)
    return item


def models_for(detail, revision):
    component = detail['component']
    component_id = component['id']
    direct_url = endpoint('models', component_id=component_id, include_text=1)
    found = {model['id']: (model, direct_url) for model in detail.get('simulation_models', [])}
    diagnostics = []
    for key, identifier in (('component_id', component_id), ('family_id', component.get('family_id'))):
        if not identifier:
            continue
        filters = {key: identifier, 'include_text': 1, 'warehouse_revision': revision}
        try:
            data = query('models', **filters)
        except ValueError as error:
            if str(error).startswith('Source HTTP 409'):
                raise
            diagnostics.append(f'Could not retrieve {key.replace("_id", "")} models: {error}')
            continue
        if data.get('warehouse_revision') != revision or not isinstance(data.get('results'), list):
            raise ValueError('Inventory model data is unavailable for the current Warehouse revision')
        for model in data['results']:
            if model.get(key) == identifier and model.get('component_id') in (None, component_id):
                found[model['id']] = (model, endpoint('models', **{key: identifier}, include_text=1))
    return list(found.values()), diagnostics


def descriptor(model, url):
    parameters = ' · '.join(str(model[key]) for key in ('accuracy', 'source_type', 'entry_name', 'notes')
                            if model.get(key))
    return dict(name=model.get('title') or model.get('entry_name') or 'Simulation model',
                format='SPICE', type=model.get('model_type') or '', simulator=model.get('simulator') or '',
                parameters=parameters, terminals=str(model.get('pin_order') or ''), source=url)


def media_items(groups):
    for name, items in groups.items():
        if not isinstance(items, list):
            continue
        for item in items:
            filename = Path(item.get('original_filename') or item.get('title') or 'asset').name
            extension = Path(filename).suffix.lower() or ('.' + str(item.get('extension') or '').lower())
            mime = item.get('mime_type') or 'application/octet-stream'
            locator = {'images': 'image', 'datasheets': 'datasheet'}.get(name, 'ecad')
            if name == 'images':
                role = 'drawing' if item.get('role') in {'drawing', 'pinout', 'footprint'} else 'photo'
            elif name == 'datasheets':
                role = 'datasheet'
            elif extension in {'.step', '.stp'}:
                role, mime = 'step_model', 'model/step'
            elif extension == '.kicad_mod':
                role, mime = 'footprint_file', 'application/vnd.kicad.footprint'
            elif extension == '.pdf':
                role = 'document'
            else:
                role = 'ecad_file'
            url = endpoint('media-file', type=locator, id=int(item['id']))
            yield dict(url=url, role=role, title=item.get('title') or filename, original_filename=filename,
                       media_type=mime, inventory_media=item, is_primary=bool(item.get('is_main')),
                       availability='external', source_id=CONNECTOR_ID), extension


def checked_media(raw, resource, extension):
    # Use content signatures so an API error page cannot become a document or model.
    metadata = resource['inventory_media']
    length = str(metadata.get('file_size') or '')
    if length.isascii() and length.isdecimal() and int(length) != len(raw):
        raise ValueError('Received file size differs from the Inventory record')
    digest = metadata.get('sha256_hash')
    if digest and digest.lower() != hashlib.sha256(raw).hexdigest():
        raise ValueError('Received file checksum differs from the Inventory record')
    if extension in IMAGE_TYPES:
        signatures = {'.png': b'\x89PNG\r\n\x1a\n', '.jpg': b'\xff\xd8\xff', '.jpeg': b'\xff\xd8\xff',
                      '.gif': b'GIF8', '.webp': b'RIFF'}
        if raw.startswith(signatures[extension]) and (extension != '.webp' or raw[8:12] == b'WEBP'):
            return IMAGE_TYPES[extension]
    elif extension == '.pdf' and raw.startswith(b'%PDF-'):
        return 'application/pdf'
    elif extension in {'.stp', '.step'} and raw.lstrip().startswith(b'ISO-10303-21;'):
        return 'model/step'
    elif extension == '.kicad_mod' and raw.lstrip().startswith((b'(footprint ', b'(module ')):
        return 'application/vnd.kicad.footprint'
    elif (resource['role'] == 'ecad_file' and raw and not raw.lstrip().startswith((b'<', b'{', b'['))
          and length == str(len(raw))):
        return resource['media_type']
    raise ValueError('Received file does not match the advertised asset format')


def local_resource(resource, raw, media_type):
    return dict(resource, availability='local', media_type=media_type, size_bytes=len(raw),
                sha256=hashlib.sha256(raw).hexdigest(), data_base64=base64.b64encode(raw).decode('ascii'))


def read(entry_id, options=None):
    options = options or {}
    if not isinstance(entry_id, str) or not re.fullmatch(r'[1-9][0-9]{0,11}', entry_id):
        raise ValueError('Choose an exact Inventory component from the search results')
    result = query('components', id=entry_id)
    detail = result.get('result', {})
    component = detail.get('component', {})
    if str(component.get('id')) != entry_id:
        raise ValueError('Inventory returned a different or unavailable component')
    revision = result.get('warehouse_revision')
    if not isinstance(revision, str) or not revision:
        raise ValueError('Inventory response does not identify a Warehouse revision')
    source = endpoint('components', id=entry_id)
    inventory_code = component.get('inventory_code') or ''
    domain = records_api()
    models, diagnostics = models_for(detail, revision)
    properties = [item for row in detail.get('technical_values', [])
                  if (item := technical_claim(domain, source, row)) is not None]
    for key, label in (('inventory_code', 'Inventory code'), ('quantity', 'In stock'),
                       ('minimum_quantity', 'Minimum quantity'), ('location_text', 'Inventory location'),
                       ('stock_notes', 'Stock notes'), ('family_name', 'Component family'),
                       ('price', 'Original purchase price'), ('purchase_date', 'Purchase date'),
                       ('product_link', 'Supplier product page')):
        value = component.get(key)
        if value is not None and value != '':
            item = claim(domain, source, label, value, field=key, category='Warehouse')
            if type(value) is int:
                item.update(data_type='number', value=value)
            properties.append(item)
    package = next((str(item['source_value']) for item in properties
                    if item['source_name'].strip().casefold() in {'package', 'case / package', 'package / case'}), '')
    fields = dict(manufacturer=component.get('manufacturer') or '', mpn=component.get('part_number') or '',
                  category=component.get('category_name') or '', subcategory=component.get('family_name') or '',
                  description=component.get('name') or '', variant=package or component.get('variant_label') or '',
                  supplier=component.get('supplier') or '', supplier_sku=inventory_code,
                  notes=plain(component.get('notes')), properties=properties,
                  simulation_models=[descriptor(model, url) for model, url in models],
                  original_text=canonical(detail).decode('utf-8'))
    if fields['supplier'].casefold() == 'lcsc' and re.fullmatch(r'C[1-9][0-9]*', inventory_code):
        fields['lcsc_part_number'] = inventory_code
    fingerprint = hashlib.sha256(canonical([detail, models])).hexdigest()
    entry = domain.entry('electronics.component', fields, CONNECTOR_ID, entry_id,
                         component.get('name') or fields['mpn'] or inventory_code or entry_id)
    entry['content_contract'] = 'electronics.component.record'
    entry['provenance'].update(source_url=source, inventory_code=inventory_code, warehouse_revision=revision,
                               original_record_sha256=fingerprint)
    bundle = dict(schema='gxtxt.library_source_bundle.v1', source_id=CONNECTOR_ID,
                  source_record_sha256=fingerprint, primary_entry_id=entry['entry_id'],
                  entries=[dict(library_type='electronics.components', entry=entry)], suggestions=[],
                  merge_component=True)
    download = options.get('download_assets') is True and entry['entry_id'] in options.get('selected_ids', [])
    preview = options.get('transient_asset_entry_id') == entry['entry_id']
    remaining = ASSET_BUDGET
    assets = list(media_items(detail.get('media', {})))
    primary = next((asset for asset, _ in assets if asset['role'] == 'photo' and asset['is_primary']), None)
    if not primary:
        primary = next((asset for asset, _ in assets if asset['role'] == 'photo'), None)
    if primary:
        primary['primary'] = True
    for asset, extension in assets:
        projected = asset
        if download or (preview and asset is primary):
            try:
                if remaining <= 0:
                    raise ValueError('Selected component files exceed the import byte budget')
                raw = fetch(asset['url'], remaining, '*/*')
                projected = local_resource(asset, raw, checked_media(raw, asset, extension))
                remaining -= len(raw)
                if preview and not download:
                    bundle['preview_assets'] = [dict(projected, entry_id=entry['entry_id'])]
                    projected = asset
            except ValueError as error:
                projected = dict(asset, download_status='unavailable', diagnostic=str(error))
        entry['resources'].append(projected)
    for model, url in models:
        info = descriptor(model, url)
        asset = dict(role='spice_model', url=url, title=info['name'], availability='external',
                     media_type='application/vnd.gxtxt.spice-model', source_id=CONNECTOR_ID,
                     original_filename=f"inventory-model-{model['id']}.lib",
                     inventory_model={key: value for key, value in model.items() if key != 'model_text'})
        if model.get('model_text'):
            raw = model['model_text'].encode('utf-8')
            if download and len(raw) <= remaining:
                asset = local_resource(asset, raw, asset['media_type'])
                remaining -= len(raw)
            elif download:
                asset.update(download_status='unavailable', diagnostic='Selected component files exceed the import byte budget')
        else:
            asset.update(download_status='unavailable', diagnostic='Inventory exposes model metadata without model text')
        entry['resources'].append(asset)
    title = ' · '.join(item for item in (inventory_code, fields['manufacturer'], fields['mpn']) if item)
    bundle['preview_summary'] = (f"{title or entry['label']}\nProperties {len(properties)} · Media files {len(assets)}"
                                 f" · Simulation models {len(models)}")
    if diagnostics:
        bundle['preview_summary'] += '\n' + '\n'.join(diagnostics)
    return bundle
