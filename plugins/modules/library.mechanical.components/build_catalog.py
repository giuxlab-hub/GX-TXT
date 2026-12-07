# SPDX-License-Identifier: GPL-3.0-only
"""Build the offline Cable Supports catalog with deterministic entry and archive hashes."""
import hashlib
from pathlib import Path
import sys
import zipfile

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT.parents[2] / 'core/python'))
sys.path.insert(0, str(ROOT.parent / 'contract.mechanical_component/api'))
from scientific_library_records import canonical, entry_hash
from schema import SCHEMA, validate

MATERIALS = {
    'epdm': ('EPDM rubber', '#262b32', 'Matte molded'), 'silicone': ('Silicone rubber', '#8e483d', 'Matte molded'),
    'steel': ('Spring steel', '#949eaa', 'Satin zinc plated'), 'stainless': ('Stainless steel', '#b4bdc6', 'Brushed'),
    'brass': ('Brass', '#c4ae7a', 'Nickel-plated satin'),
    'black': ('Polyamide', '#30343e', 'Molded black'), 'natural': ('Polyamide', '#e7dcc1', 'Molded natural'),
    'blue': ('Polyamide', '#396d9c', 'Molded blue'), 'red': ('Polyamide', '#aa4140', 'Molded red'),
    'adhesive': ('Pressure-sensitive adhesive pad', '#bbb096', 'Matte'),
    'pvc': ('Flexible PVC', '#414957', 'Low gloss'),
}


def box(identity, material, origin, size, rotation=None):
    row = dict(id=identity, shape='box', material=material, origin_mm=origin, size_mm=size)
    if rotation is not None:
        row['rotation_deg'] = rotation
    return row


def ring(identity, material, origin, outside, bore, height, shape='round', rotation=None, **extra):
    row = dict(id=identity, shape=shape, material=material, origin_mm=origin,
               outer_mm=outside, inner_mm=bore, height_mm=height, **extra)
    if rotation is not None:
        row['rotation_deg'] = rotation
    return row


def outer_finishes(parts):
    return {key: dict(zip(('name', 'color', 'finish'), MATERIALS[key]))
            for key in dict.fromkeys(part['material'] for part in parts)}


def model(identity, name, category, dims, parts, mode, guide, bore=None,
          holes=(), panel=None, axis=(0, 0, 1), properties=()):
    surface = dict(id='base', position_mm=[0, 0, 0], normal=[0, 0, 1], size_mm=dims[:2])
    if panel:
        surface['size_mm'] = panel
    fixings = [dict(id=f'fixing.{i}', position_mm=point, axis=[0,0,1], diameter_mm=diameter)
               for i, (point, diameter) in enumerate(holes, 1)]
    passages = [dict(id='passage', position_mm=guide, axis=list(axis), diameter_mm=bore)] if bore else []
    attachments = [dict(id='guide', position_mm=guide, kind='cable-guide')]
    if passages:
        span = sum(abs(a)*d for a,d in zip(axis,dims))
        for name_id, sign in [('entry', -1), ('exit', 1)]:
            p = [round(x + sign*y*span/2, 4) for x,y in zip(guide, axis)]
            attachments.append(dict(id=name_id, position_mm=p, kind='cable-guide'))
    return validate(dict(schema=SCHEMA, id=identity, name=name, category=category,
        coordinates='right-handed-mm-z-outward', dimensions_mm=dims, materials=outer_finishes(parts),
        properties=list(properties), mounting=dict(mode=mode, surfaces=[surface], fixings=fixings),
        passages=passages, attachments=attachments, geometry=dict(parts=parts),
        source=dict(kind='nominal_design', attribution='GX-TXT Cable Supports',
                    limitations='Nominal catalog geometry. Clearance and physical ratings require product verification.')))


def panel_parts():
    for diameter in (4, 6, 8, 10, 12, 16):
        bore = diameter/2
        for material, title in [('epdm', 'Black EPDM'), ('silicone', 'Red silicone')]:
            outer = bore+2.7
            parts = [
                ring('inside-lip', material, [0,0,-1.7], outer,bore,1.7,bevel_mm=.45),
                ring('panel-groove',material,[0,0,0],outer-.9,bore,1.4),
                ring('outside-lip',material,[0,0,1.4],outer,bore,1.9,bevel_mm=.5),
            ]
            yield model(f'grommet.{material}.{diameter}',f'{title} grommet · {diameter} mm','Grommets',
                        [2*outer,2*outer,5],parts,'panel snap-in',[0,0,.7],diameter,
                        panel=[2*(outer-.9)]*2)
    for size, bore in [(12,5),(16,8),(20,11),(25,15)]:
        r = size*.53
        neck = size/2
        for body, title in [('black','Black polyamide'),('brass','Nickel-plated brass')]:
            parts = [
                ring('locknut',body,[0,0,-2.8],r+1,bore/2,2.8,'hex',bevel_mm=.4),
                ring('threaded-neck',body,[0,0,0],neck,bore/2,3),
                ring('panel-seal','epdm',[0,0,3],neck+.8,bore/2,.7),
                ring('body',body,[0,0,3.7],r+1,bore/2,9,'hex',bevel_mm=.55),
                ring('grip-collar',body,[0,0,12.7],r+.6,bore/2,4.2,'hex',bevel_mm=.6),
                ring('compression-seal','epdm',[0,0,16.9],r-.4,bore/2,1.4,bevel_mm=.3),
            ]
            yield model(f'gland.{body}.m{size}',f'{title} cable gland · M{size}','Cable glands',
                        [2*(r+1),2*(r+1),21.1],parts,'threaded panel with locknut',[0,0,8],bore)
    for size in (6, 9, 12, 16):
        parts = [
            ring('barrel','natural',[0,0,-2.3],size/2+1.1,size/2,4.2),
            ring('flange','natural',[0,0,1.9],size/2+2,size/2,1.9,bevel_mm=.35),
        ]
        # Retention detents occupy the outer rim and leave the bore open.
        parts.extend(
            ring(f'snap.{i}','natural',[0,0,-3.3],size/2+1.55,size/2+.8,1.15,'arc',[0,0,i*90],sweep_deg=21)
            for i in range(4))
        yield model(f'bushing.snap.{size}',f'Snap-in insulating bushing · {size} mm','Bushings',
                    [size+4,size+4,7.1],parts,'panel snap-in',[0,0,.25],size)
    for size in (8, 12, 20):
        r = size/2
        parts = [ring('sleeve','stainless',[0,0,-3],r+1.3,r,9,bevel_mm=.45),
                 ring('isolator','epdm',[0,0,0],r+2,r+1.15,1.2),
                 ring('flange','stainless',[0,0,1.2],r+4,r+1.25,2.5,bevel_mm=.4)]
        yield model(f'pass-through.steel.{size}',f'Steel panel feed-through · {size} mm','Pass-through fittings',
                    [size+8,size+8,9],parts,'collared panel fitting',[0,0,1.5],size)


def routed_supports():
    for diameter in (4, 6, 9, 12, 16, 22):
        radius=diameter/2
        z=radius+1.3
        x=radius+5
        for style in ('clip','clamp','saddle'):
            double=style!='clip'
            base_material='black' if style=='saddle' else 'steel'
            span=7 if style=='saddle' else 6
            sweep = 218 if double else 286
            start = -(sweep-180)/2
            # The opening is under the strap, next to the fixing feet.
            parts=[ring('strap',base_material,[0,-span/2,z],radius+1.35,radius+.6,span,'arc',
                        [-90,start-180,0],sweep_deg=sweep)]
            if style=='clamp':
                parts.append(ring('cushion','epdm',[0,-span/2+.3,z],radius+.64,radius-.05,span-.6,'arc',[-90,start-180,0],sweep_deg=sweep))
            holes=[]
            for side in (-1,1) if double else (1,):
                p=[side*x,0,0]
                parts.extend([ring(f'eye.{side}',base_material,p,3.7,1.7,1.5,bevel_mm=.22),
                              box(f'foot.{side}',base_material,[side*(radius+1.8),0,0],[4.4,5.4,1.4])])
                holes.append((p,3.4))
            family={'clip':'Clips','clamp':'Clamps','saddle':'Saddles'}[style]
            adjectives={'clip':'Spring-steel P clip','clamp':'Rubber-cushioned steel clamp','saddle':'Polyamide bundle saddle'}
            yield model(f'{style}.{diameter}',f'{adjectives[style]} · {diameter} mm',family,
                        [2*x+7.4,span,max(z+radius+1.4,3)],parts,'screw mounting',[0,0,z],
                        diameter,holes,axis=(0,1,0))
    for width in (10, 18, 30):
        parts = [box('web','steel',[0,0,0],[width,2,17]),
                 box('retaining-lip','steel',[0,3,14],[width,5,3]),
                 ring('mount-left','steel',[-width/2+1,-4,0],3.2,1.65,2),
                 ring('mount-right','steel',[width/2-1,-4,0],3.2,1.65,2)]
        yield model(f'bracket.{width}',f'Folded cable retaining bracket · {width} mm','Retaining brackets',
                    [width+4.4,13,17],parts,'screw mounting',[0,5,10],
                    holes=[([-width/2+1,-4,0],3.3),([width/2-1,-4,0],3.3)])


def ties_and_anchors():
    for length, width, diameter in [(80,2.5,12),(140,3.6,22),(200,4.8,36),(300,7.6,56)]:
        radius=diameter/2
        for material in ('black','natural','blue','red','stainless'):
            style=MATERIALS[material][2].split()[-1].capitalize()
            parts=[ring('strap',material,[0,0,0],radius+1.05,radius,width,'arc',[0,0,8],sweep_deg=344),
                   box('locking-head',material,[radius,1,0],[4.6,5.4,width+1]),
                   box('strap-tail',material,[radius+1,9,0],[1.0,12,width])]
            yield model(f'tie.{material}.{length}',f'{style} {MATERIALS[material][0].lower()} tie · {length} × {width:g} mm',
                        'Cable ties',[diameter+5,diameter+3,width+1],parts,'self-locking strap',
                        [0,0,width/2],diameter,
                        properties=[dict(name='Nominal unlooped strap length',domain='Mechanical',
                                         value=length,unit='mm',source='GX-TXT nominal design')])
    for width in (16, 22, 30):
        for style in ('adhesive','screw'):
            parts=[box('base','natural',[0,0,.9 if style=='adhesive' else 0],
                       [width,width if style=='adhesive' else width-8,2])]
            for side in (-1,1):
                parts.append(box(f'web.{side}','natural',[side*3.4,0,2],[2.5,width-5,3.2]))
            parts.append(box('slot-roof','natural',[0,0,5.2],[9,width-5,1.6]))
            holes=[]
            if style=='adhesive':
                parts.append(box('adhesive-pad','adhesive',[0,0,0],[width-.6,width-.6,.9]))
            else:
                for side in (-1,1):
                    p=[0,side*(width/2-1),0]
                    parts.append(ring(f'mount.{side}','natural',p,3.6,1.65,2,bevel_mm=.32))
                    holes.append((p,3.3))
            yield model(f'anchor.{style}.{width}',f'{style.capitalize()}-mounted tie anchor · {width} mm','Cable tie anchors',
                        [width,width if style=='adhesive' else width+5.2,6.8],parts,
                        f'{style} mounting',[0,0,3.8],holes=holes)


def protection():
    for diameter in (4, 8, 12, 20):
        r=diameter/2
        for style in ('sleeve','split-sleeve'):
            parts=[ring('jacket','pvc',[0,0,0],r+1,r,30,'round' if style=='sleeve' else 'arc',
                        **({'sweep_deg':330} if style!='sleeve' else {'bevel_mm':.2}))]
            yield model(f'{style}.{diameter}',f"{style.replace('-', ' ').capitalize()} · {diameter} mm bore",
                        'Protective sleeves',[diameter+2,diameter+2,30],parts,'cable mounted',[0,0,15],diameter)
    for width in (2, 4, 6):
        parts=[box('bridge','epdm',[0,0,0],[width+2.4,30,1.3])]
        for side in (-1,1):
            parts.append(box(f'lip.{side}','epdm',[side*(width/2+.6),0,1.3],[1.2,30,7]))
            for height in (3,5,7):
                parts.append(box(f'grip.{side}.{height}','epdm',[side*(width/2+.05),0,height],[.8,30,.6]))
        yield model(f'edge-strip.{width}',f'EPDM edge protector · {width} mm panel','Edge protectors',
                    [width+2.4,30,8.3],parts,'press-fit edge trim',[0,0,9.5])


def build(models, target, version='1.0.0', identity='gxtxt-cable-supports', name='Cable Supports'):
    entries={}
    for model_row in models:
        key=model_row['id']
        if key in entries:
            raise ValueError(f'Duplicate catalog identity {key}')
        entry=dict(entry_id=key, revision=version, record_type='mechanical.component',
                   content_contract='mechanical.component', label=model_row['name'],
                   fields=dict(category=model_row['category'], definition=validate(model_row)),
                   resources=[],relations=[],provenance=dict(source_id=identity,retrieved_at='not_recorded'))
        entry['content_sha256']=entry_hash(entry)
        entries[key]=entry
    manifest=(f'[library]\nlibrary_id = {identity}\nlibrary_type = mechanical.components\n'
              f'provider_id = library.mechanical.components\nformat_version = 1\nversion = {version}\n'
              f'display_name = {name}\ndescription = Parametric mechanical components\n'
              'license = GPL-3.0-only\norigin = GX-TXT\n')
    payload=canonical(dict(schema='gxtxt.library_records.v1',library_type='mechanical.components',entries=entries))
    with zipfile.ZipFile(target,'w') as archive:
        for path, data in [('library.ini',manifest),('payload/library.gxsrl',payload),
                           ('SHA256SUMS.txt',f'{hashlib.sha256(payload).hexdigest()}  payload/library.gxsrl\n')]:
            archive.writestr(zipfile.ZipInfo(path,(2026,1,1,0,0,0)),data,compress_type=zipfile.ZIP_DEFLATED)
    return len(entries)


if __name__ == '__main__':
    all_models=(*panel_parts(),*routed_supports(),*ties_and_anchors(),*protection())
    print(build(all_models,ROOT/'gxtxt-cable-supports-1.0.0.zip'), 'mechanical definitions')
