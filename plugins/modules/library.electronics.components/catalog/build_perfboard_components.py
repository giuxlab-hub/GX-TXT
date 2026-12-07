#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Author nominal reusable perfboard definitions and assemble a stock Library."""
from pathlib import Path
import hashlib
import json
import subprocess
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[4]
MODULES = ROOT / 'plugins/modules'
DOMAIN = MODULES / 'domain.electronics/native'
PACKAGE_FILE = DOMAIN / 'packages.json'
LEDGER = ROOT / 'distribution/ENGINEERING_CATALOGS.json'
LIBRARY = 'gxtxt-perfboard-components'
ARCHIVE = Path(__file__).parent.parent / f'{LIBRARY}-1.0.0.zip'
TI = 'https://www.ti.com/packaging/docs/searchtipackages.tsp?packageName=DIP'
DO41 = 'https://www.vishay.com/docs/88503/1n4001.pdf'
DO201 = 'https://www.vishay.com/docs/88516/1n5400.pdf'
TO92 = 'https://www.onsemi.com/download/package-drawing/pdf/29-10.pdf'
TO220 = 'https://www.st.com/resource/en/datasheet/l78.pdf'
TO247 = 'https://www.onsemi.com/download/package-drawing/pdf/340l.pdf'
TO3 = 'https://www.st.com/resource/en/datasheet/2n3055.pdf'
TSSOP = 'https://proto-advantage.com/store/product_info.php?products_id=2200038'

def canonical(record):
    return json.dumps(record, sort_keys=True, ensure_ascii=False, separators=(',', ':'), allow_nan=False).encode()

def sha(data):
    return hashlib.sha256(data).hexdigest()

def write_json(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True) + '\n')

def model(layout, style, family, dimensions, pins, pitch=0, span=0, lead=.55, source='', **extra):
    l, w, h = dimensions
    return dict(family=family, body_style=style, layout=layout, pin_count=pins, source_url=source,
                parameters_mm=dict(body_length=l, body_width=w, body_height=h, pitch=pitch,
                                   lead_span=span, lead_width=lead, lead_thickness=lead if layout in {'axial','radial'} else min(.62,lead),
                                   lead_length=3.0, standoff=.35, **extra))

def main():
    packages = json.loads(PACKAGE_FILE.read_bytes())
    ledger = json.loads(LEDGER.read_bytes())
    stock = packages['package_variants']
    definitions = {}
    entries = {}

    def add(identity, label, category, component_type, recipe, mode='fixed', minimum=0, maximum=0,
            spread=0, prefix='U', **fields):
        definition = f'Perfboard {label}'
        if isinstance(recipe, str):
            definition, recipe = recipe, stock[recipe]
        else:
            definitions[definition] = recipe
        native_recipe = dict(recipe, version=packages['version'], definition=definition)
        native = subprocess.run([DOMAIN/'component-package'], input=canonical(native_recipe),
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True)
        generated = json.loads(native.stdout)
        ordered = sorted(generated['terminals'], key=lambda row: int(row['number']))
        terminals = [dict(number=row['number'], x_mm=row['position_mm'][0], y_mm=row['position_mm'][1],
                          footprint_pad=row['number']) for row in ordered]
        dimensions = recipe['parameters_mm']
        diameter = dimensions['lead_thickness'] if recipe['layout'] in {'axial','radial'} else (
            dimensions['lead_thickness']**2+dimensions['lead_width']**2)**.5
        drill = max(.7, round(diameter+.18, 2))
        pads = [dict(number=row['number'], x_mm=row['x_mm'], y_mm=row['y_mm'],
                     width_mm=drill+.40, height_mm=drill+.40, drill_mm=drill, shape='circle') for row in terminals]
        entry_fields = dict(category=category, designation=label, package_definition=definition,
                            package_model=generated, terminals=terminals, footprint=pads,
                            description='Generic nominal mechanical definition for hand assembly on perfboard.',
                            perfboard_mount=dict(component_type=component_type, mode=mode,
                                               minimum_span_mm=minimum, maximum_span_mm=maximum,
                                               lead_spread_mm=spread, reference_prefix=prefix), **fields)
        sources = []
        if recipe.get('source_url'):
            sources.append(recipe['source_url'])
        record = dict(content_contract='electronics.component.record', entry_id=identity, fields=entry_fields,
                      label=label, record_type='electronics.component', relations=[], resources=[], revision='1',
                      provenance=dict(source_id='manual', method='GX-TXT nominal package design', source_urls=sources,
                                      retrieved_at='2026-12-05T00:00:00+00:00'))
        record['content_sha256'] = sha(canonical(record))
        entries[identity] = record

    for id_, label, cat, kind, body, style, pin, low, high, lead, source in (
        ('r-axial-quarter','Axial resistor 6.3 × 2.5 mm','Resistors','resistor',(6.3,2.5,2.5),'resistor','R',7.4,18,.55,''),
        ('r-axial-half','Axial resistor 9 × 3.2 mm','Resistors','resistor',(9,3.2,3.2),'resistor','R',10.4,22,.68,''),
        ('c-axial-8','Axial capacitor 12 × 8 mm','Capacitors','capacitor',(12,8,8),'inductor','C',14,25,.60,''),
        ('d-axial-35','Signal diode DO-35','Diodes','diode',(3.7,1.8,1.8),'diode','D',4.8,14,.50,''),
        ('d-axial-41','Rectifier DO-41','Diodes','diode',(4.7,2.45,2.45),'diode','D',5.9,18,.76,DO41),
        ('d-axial-201','Rectifier DO-201AD','Diodes','diode',(8.35,5.2,5.2),'diode','D',10,24,1.2,DO201),
        ('l-axial-7','Axial inductor 7 × 3 mm','Inductors','inductor',(7,3,3),'inductor','L',8.4,19,.58,''),
    ):
        add(id_,label,cat,kind,model('axial',style,label,body,2,span=low,lead=lead,source=source),
            'pair',low,high,prefix=pin)
    for id_, label, cat, kind, style, body, pitch, spread, pin in (
        ('r-radial','Radial power resistor 8 mm','Resistors','resistor','radial_resistor',(8,4,10),5.08,.9,'R'),
        ('c-electrolytic-5','Radial electrolytic 5 × 11 mm','Capacitors','capacitor','electrolytic',(5,5,11),2,1.25,'C'),
        ('c-electrolytic-8','Radial electrolytic 8 × 12 mm','Capacitors','capacitor','electrolytic',(8,8,12),3.5,1.5,'C'),
        ('c-electrolytic-10','Radial electrolytic 10 × 16 mm','Capacitors','capacitor','electrolytic',(10,10,16),5,1.5,'C'),
        ('c-film','Radial film capacitor 10 mm','Capacitors','capacitor','film',(10,4,8),7.5,1.2,'C'),
        ('c-disc','Radial ceramic capacitor 5 mm','Capacitors','capacitor','ceramic',(5,2.5,5),2.54,.9,'C'),
        ('d-radial','Radial rectifier 5 mm','Diodes','diode','radial_diode',(5,5,6),2.54,.9,'D'),
        ('l-radial','Radial wire-wound inductor 8 mm','Inductors','inductor','choke',(8,8,10),5,1.2,'L'),
    ):
        shape = 'radial' if style in {'electrolytic','choke','radial_diode'} else 'single_th'
        add(id_,label,cat,kind,model(shape,style,label,body,2,pitch=pitch), 'formed',spread=spread,prefix=pin)
    for component_type, label, prefix in (
        ('transistor','BJT','Q'), ('mosfet','MOSFET','Q'), ('regulator','Regulator','U')
    ):
        for package, dimensions, pitch, source, lead in (
            ('TO-92',(4.8,4.2,4.9),1.27,TO92,.47),
            ('TO-220',(10,4.5,15),2.54,TO220,.75),
            ('TO-247',(15.7,5,20.8),5.08,TO247,1.05),
        ):
            forms = dict(tab_rise=5.1 if package=='TO-220' else 6.8, tab_bore=3.2 if package=='TO-220' else 3.6)
            recipe = model('single_th','to92' if package=='TO-92' else 'power',package,dimensions,3,
                           pitch=pitch,lead=lead,source=source,**({} if package=='TO-92' else forms))
            add(f'{component_type}-{package.lower()}',f'{label} {package}','Semiconductors',component_type,recipe,
                'formed' if package=='TO-92' else 'fixed',spread=1.35 if package=='TO-92' else 0,prefix=prefix)
    for kind, label, prefix in (('transistor','BJT','Q'),('mosfet','MOSFET','Q'),('regulator','Regulator','U')):
        # Pin 3 is the wired metal case, not a third sealed feedthrough.
        recipe = model('explicit_th','to3','TO-3',(38.9,25.5,12.05),3,lead=1.05,source=TO3,
                       fixing_pitch=30.2,tab_bore=4.0)
        recipe['terminal_positions_mm'] = [[1,-5.45,0],[2,5.45,0],[3,0,10.16]]
        add(f'{kind}-to-3',f'{label} TO-3 with case lead','Semiconductors',kind,recipe,
            'formed',spread=.95,prefix=prefix, mechanical_note='Mount the metal flange separately; terminal 3 is the wired case.')
    for count, span in ((6,7.62),(8,7.62),(14,7.62),(16,7.62),(18,7.62),(20,7.62),(24,15.24),(28,15.24),(40,15.24)):
        label = f'DIP-{count} · {span:g} mm'
        existing = f'DIP-{count} {span:g} mm'
        recipe = existing if existing in stock else model('dip','dip','DIP',
                 ((count/2-1)*2.54+2.6,6.35 if span==7.62 else 13.7,3.4),count,pitch=2.54,span=span,lead=.48,source=TI)
        add(f'dip-{count}',label,'DIP integrated circuits','integrated_circuit',recipe)
    for family, counts, pitch, sides in (
        ('SOIC',(8,14,16,20,24,28),1.27,2),
        ('SSOP',(8,16,20,24,28),.65,2),
        ('TSSOP',(8,14,16,20,24,28),.65,2),
        ('MSOP',(8,10),.5,2),
        ('DFN',(6,8,10),.5,2),
        ('QFN',(16,20,24,32,48),.5,4),
        ('QFP',(32,44,48,64),.8,4),
    ):
        for count in counts:
            span = 7.62 if count<=16 else 15.24 if count<=32 else 22.86
            smd_span = max(3.0,min(span-2,(count/sides-1)*pitch+1.6)) if sides==4 else min(span-2,5.8)
            recipe = model('dip','adapter','IC adapter',
                           ((count/2-1)*2.54+3.1,span+2.5,1.6),count,pitch=2.54,span=span,lead=.64,
                           source=TSSOP if family=='TSSOP' and count==16 else '',smd_pitch=pitch,
                           smd_span=smd_span,smd_sides=sides)
            label = f'{family}-{count} → DIP-{count}'
            add(f'adapter-{family.lower()}-{count}',label,'SMD adapters','adapter',recipe,
                adapter=dict(input_family=family,input_pitch_mm=pitch,output_pitch_mm=2.54,
                             output_row_spacing_mm=span,numbering='top-view pin-to-pin'),
                mechanical_note='Nominal adapter model. Match the SMD footprint and pin count to the actual adapter before assembly.')

    stock.update(definitions)
    inventory = {key:sha(canonical(row)) for key,row in definitions.items()}
    path = PACKAGE_FILE.relative_to(ROOT).as_posix()
    ledger['definitions'][path]['package_variants'].update(inventory)
    ledger['libraries'][LIBRARY] = dict(archive=ARCHIVE.relative_to(ROOT).as_posix(),type='electronics.components',
                                       records={key:sha(canonical(row)) for key,row in entries.items()})
    write_json(PACKAGE_FILE, packages)
    write_json(LEDGER, ledger)
    manifest = f'''[library]
library_id={LIBRARY}
library_type=electronics.components
provider_id=library.electronics.components
format_version=1
version=1.0.0
display_name=GX-TXT Perfboard Components
description=Generic mechanical component and adapter definitions for through-hole construction
license=GPL-3.0-only
origin=GX-TXT
'''
    payload = canonical(dict(schema='gxtxt.library_records.v1',library_type='electronics.components',
                             entries=entries,history=[]))
    with ZipFile(ARCHIVE,'w',ZIP_DEFLATED) as archive:
        for name, data in {
            'library.ini':manifest.encode(),
            'payload/library.gxsrl':payload,
            'SHA256SUMS.txt':f'{sha(payload)}  payload/library.gxsrl\n'.encode(),
        }.items():
            info = ZipInfo(name,date_time=(2026,12,5,0,0,0))
            archive.writestr(info,data,compress_type=ZIP_DEFLATED)
    print(f'{len(entries)} generic components, {len(definitions)} package definitions')

if __name__ == '__main__':
    main()
