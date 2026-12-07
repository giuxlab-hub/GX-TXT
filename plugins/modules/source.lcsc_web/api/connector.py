"""Scientific Libraries adapter for public, individually requested LCSC products."""
# SPDX-License-Identifier: GPL-3.0-only
from pathlib import Path
import base64
import hashlib
import importlib.util
import json
import re
import subprocess
from urllib.parse import urlsplit

from scientific_library_manager import now
from scientific_library_records import canonical
from scientific_library_sources import request

CONNECTOR_ID = 'source.lcsc_web'
CATALOG = {'lcsc.com', 'www.lcsc.com'}
ASSET_HOSTS = CATALOG | {'datasheet.lcsc.com', 'assets.lcsc.com', 'static.lcsc.com'}
ROOT = Path(__file__).resolve().parents[1]


def identity(value):
    sku = str(value).strip().upper()
    if not re.fullmatch(r'C[1-9][0-9]{0,11}', sku):
        raise ValueError('Enter an exact LCSC part number such as C25804')
    return sku


def native(operation, data, *arguments):
    worker = ROOT / 'runtime' / 'lcsc-web'
    if not worker.is_file():
        raise ValueError('Build the LCSC Web native parser from its module source')
    try:
        result = subprocess.run([worker, operation, *arguments], input=data, capture_output=True, timeout=12, check=False)
    except (OSError, subprocess.TimeoutExpired) as error:
        raise ValueError('LCSC Web parser could not complete') from error
    if result.returncode:
        raise ValueError(result.stderr.decode('utf-8', 'replace').strip()[:280] or 'LCSC Web parser rejected the response')
    return json.loads(result.stdout)


def domain():
    path = ROOT.parent / 'domain.electronics' / 'api' / 'records.py'
    spec = importlib.util.spec_from_file_location('gxtxt_electronics_public_records', path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def load(sku):
    url = f'https://www.lcsc.com/product-detail/{sku}.html'
    catalog_path = lambda parsed: bool(re.fullmatch(r'/product-detail/[^/?#]{1,300}\.html', parsed.path))
    raw, final = request(url, allowed_hosts=CATALOG, maximum=4*1024*1024, interval=1,
                         headers={'Accept': 'text/html'}, public_redirect=catalog_path, return_url=True)
    product = native('page', raw, sku)
    product['source_url'] = final
    return product


def try_asset(resource, maximum):
    expected = resource['role']
    if maximum <= 0:
        raise ValueError('Selected downloads exceed the source import size budget')
    parsed = urlsplit(resource['url'])
    def permitted(endpoint):
        # Follow only public document paths on the declared media hosts.
        if endpoint.hostname in CATALOG:
            return endpoint.path.lower().endswith(('.pdf', '.jpg', '.jpeg', '.png', '.step', '.stp', '.webp'))
        return not any(endpoint.path.lower().startswith(prefix) for prefix in ('/account', '/login', '/api/'))
    if parsed.hostname not in ASSET_HOSTS or not permitted(parsed):
        raise ValueError('The linked resource remains externally available at its original source')
    raw, final = request(resource['url'], allowed_hosts=ASSET_HOSTS, maximum=maximum, interval=1,
                         headers={'Accept': '*/*'}, public_redirect=permitted, return_url=True)
    info = native('asset', raw)
    media_type, extension = info.pop('media_type'), info.pop('extension')
    if ((expected in {'datasheet', 'document'} and media_type != 'application/pdf')
            or (expected == 'step_model' and media_type != 'model/step')
            or (expected == 'photo' and not media_type.startswith('image/'))):
        raise ValueError('Downloaded resource does not match the advertised document type')
    name = Path(urlsplit(final).path).name
    if not name or Path(name).suffix.lower() not in {extension, '.jpeg', '.stp'}:
        name = expected + extension
    resource.update(info, availability='local', media_type=media_type, original_filename=name,
                    retrieved_url=final, size_bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest(),
                    data_base64=base64.b64encode(raw).decode('ascii'), download_status='complete')
    return len(raw)


def search(query, limit=50):
    sku = identity(query)
    product = load(sku)
    return [dict(entry_id=sku, metadata={key: product[key] for key in ('name', 'manufacturer', 'mpn', 'package')},
                 provenance=dict(source_id=CONNECTOR_ID, source_url=product['source_url']))]


def read(sku, options=None):
    sku = identity(sku)
    options = options or {}
    product = load(sku)
    version_sha = hashlib.sha256(canonical(product)).hexdigest()
    d = domain()
    properties = []
    for row in product['properties']:
        claim = d.property_record(row['name'], row['value'])
        claim.update(property_id=d.stable('property', CONNECTOR_ID, row['name'], row['value']),
                     category='Distributor specifications', origin='distributor', data_type='number' if 'value' in claim else 'text',
                     source_id=CONNECTOR_ID, source_url=product['source_url'], source_evidence=row['evidence'])
        properties.append(claim)
    ordinary = [item for item in product['assets'] if item['role'] != 'step_model']
    bundle = d.bundle(CONNECTOR_ID, sku, product['manufacturer'], product['mpn'], product['category'],
                      properties, product, ordinary)
    bundle['source_record_sha256'] = version_sha
    part = bundle['entries'][0]['entry']
    part['label'] = product['name'] or product['mpn']
    part['fields'].update(description=product['description'], subcategory=product['subcategory'],
                          variant=product['package'], lcsc_part_number=sku)
    import_spec = importlib.util.spec_from_file_location('gxtxt_electronics_packages',
        ROOT.parent / 'domain.electronics' / 'api' / 'packages.py')
    package = importlib.util.module_from_spec(import_spec)
    import_spec.loader.exec_module(package)
    bundle['parametric_package'] = package.package_name(part['fields'])
    part['provenance'].update(source_url=product['source_url'], method='public_product_page')
    listing = bundle['entries'][1]['entry']
    listing['fields']['url'] = product['source_url']
    for model in (item for item in product['assets'] if item['role']=='step_model'):
        item = d.entry('technical.document', dict(title=model['title'] or 'STEP model', document_role='model',
                   source_url=model['url']), CONNECTOR_ID, model['url'], model['title'] or 'STEP model')
        item['resources'] = [dict(model, availability='external')]
        bundle['entries'].append(dict(library_type='technical.resources', entry=item))
        part['relations'].append(dict(relation_type='electronics.has_document',
            target=dict(kind='external_source_entity', source_id=CONNECTOR_ID, external_id=model['url'], record_type='technical.document'),
            source_id=CONNECTOR_ID, assertion_kind='source', evidence='Model linked directly on the product page', retrieved_at=now()))
    selected = options.get('selected_ids', [])
    if not isinstance(selected, list) or len(selected)>100:
        raise ValueError('Select at most 100 records')
    budget = 7*1024*1024
    for row in bundle['entries']:
        entry = row['entry']
        for resource in entry['resources']:
            resource.update(source_id=CONNECTOR_ID, retrieved_at=now(), source_page=product['source_url'])
            if resource['role'].endswith('_illustration'):
                resource['diagnostic'] = 'Linked EDA illustration. Physical pad and terminal definitions are unavailable.'
                # An illustration does not advertise an importable footprint.
                entry.pop('content_contract',None)
                continue
            if (options.get('download_assets') and entry['entry_id'] in selected
                    or options.get('transient_asset_entry_id') == entry['entry_id'] and resource['role']=='photo'):
                try:
                    budget -= try_asset(resource, min(budget,4*1024*1024))
                    if options.get('transient_asset_entry_id') == entry['entry_id']:
                        bundle.setdefault('preview_assets', []).append(dict(resource, entry_id=entry['entry_id']))
                        resource.pop('data_base64',None)
                        resource.update(availability='external')
                except ValueError as error:
                    resource.update(download_status='unavailable', diagnostic=str(error))
    return bundle
