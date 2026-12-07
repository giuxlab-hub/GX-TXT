# SPDX-License-Identifier: GPL-3.0-only
"""Product facts and native geometry reconstructed from published dimensions."""
import json
from pathlib import Path

FISCHER = 'https://www.soselectronic.com/a_info/resource/i/Fischer-heatsinks_catalogue.pdf'
WAKEFIELD = 'https://wakefieldthermal.com/content/catalogs/2019_Catalog.pdf'
NOCTUA = 'https://www.noctua.at/en/products/nh-l9i/specifications'
BARE = '#b3bcc5'
BLACK = '#34383f'
COPPER = '#b97548'


def part(identity, shape, region, color, **parameters):
    return dict(id=identity, shape=shape, region=region, color=color, **parameters)


def region(name, material, finish, color, source):
    return dict(region=name, material=material, finish=finish, color=color, source=source)


def contact(length, width):
    return dict(id='base-contact', kind='thermal_contact', position_mm=[0,0,0],
                normal=[0,0,-1], size_mm=[length,width])


def property_row(name, value, unit, source):
    return dict(name=name, value=value, unit=unit, source=source)


def product(prefix, manufacturer, mpn, category, envelope, regions, parts, source, limitations,
            *, surfaces=(), fixings=(), compatibility=(), mounting='Unspecified', physical=None,
            thermal=(), properties=(), cooling='passive', pipes=(), fan=None, references=()):
    sink = dict(schema='gxtxt.electronics.heatsink.v1',
                dimensions_mm=dict(zip(('length','width','height'),envelope)),
                materials=regions, finish=dict(description=regions[0]['finish'],color=regions[0]['color']),
                cooling=cooling, mounting=dict(style=mounting,compatibility=list(compatibility),
                    surfaces=list(surfaces),fixing_points=list(fixings)),
                thermal=dict(resistance=list(thermal),properties=list(properties)),
                fan=fan or dict(status='none',included=False),heat_pipes=list(pipes),
                geometry=dict(kind='parametric',style='construction',parts=parts,source=source,
                              limitations=limitations))
    if physical:
        sink['physical']=physical
    return dict(entry_id=prefix+'.'+mpn.lower().replace(',','p').replace(' ','-'),
                revision='1', record_type='electronics.component',label=f'{manufacturer} {mpn}',
                content_contract='electronics.heatsink',
                fields=dict(component_kind='heatsink',category='Heatsinks',subcategory=category,
                            manufacturer=manufacturer,mpn=mpn,description=limitations,heatsink=sink),
                resources=[dict(role='datasheet',title=title,media_type=media,url=url,
                                availability='external',source_id=prefix)
                           for title,media,url in references],
                relations=[],provenance=dict(source_id=prefix,retrieved_at='2026-12-05T00:00:00Z',
                    method='Manufacturer specifications and GX-TXT geometry reconstruction',source_url=source))


def extrusions():
    for row in json.loads(Path(__file__).with_name('fischer_profiles.json').read_text()):
        width,height = row['width_mm'],row['height_mm']
        profile = row['profile_yz_mm']
        source=f"{FISCHER}#page={row['page']}"
        for index,length in enumerate(row['lengths_mm']):
            code,length_label = str(row['number']),f'{length:g}'.replace('.',',')
            finish,color,suffix = ('Raw degreased aluminum',BARE,'AL') if index==2 else ('Black anodized',BLACK,'SA')
            section,perimeter=row['section_mm2'],row['perimeter_mm']
            # The native coordinate system translates only the section origin.
            options=[(abs(a[0]-b[0]),(a[0]+b[0])/2,a[1])
                     for i,a in enumerate(profile) for b in [profile[i-1]]
                     if a[1]==b[1] and a[1] in (0,height) and abs(a[0]-b[0])>width*.45]
            surfaces=[]
            if options:
                span,y,z=max(options)
                surfaces=[dict(id='profile-flat',kind='thermal_contact',position_mm=[0,y,z],
                               normal=[0,0,1 if z else -1],size_mm=[length,span])]
            yield product('fischer','Fischer Elektronik',f'SK {code} {length_label} {suffix}',
                          'Extruded heatsinks',(length,width,height),
                          [region('Extrusion','Aluminum alloy',finish,color,source)],
                          [part('extrusion','extrusion','Extrusion',color,profile_yz_mm=profile,length_mm=length)],
                          source,'Undrilled cut stock. Cross-section reconstructed from the dimensioned drawing; '
                                 'small radii are sampled. Optional hole patterns and accessories are separate order options.',
                          physical=dict(source='Calculated from reconstructed section and cut length',
                                        volume_mm3=round(section*length,3),
                                        surface_area_mm2=round(2*section+perimeter*length,3)),
                          surfaces=surfaces,compatibility=row['packages'],mounting='Undrilled profile',
                          references=[('Fischer dimensional catalog','application/pdf',source),
                                      ('Fischer ordering and surface finishes','application/pdf',FISCHER+'#page=38')])


def pipes():
    round_rows=[
        (121686,4,70),(121687,4,100),(121688,4,150),(110578,6,100),(110579,6,150),
        (110580,6,200),(110581,6,250),(110582,6,300),(121968,8,100),(110583,8,200),
        (110584,8,250),(110585,8,300),(121689,10,100),(121690,10,200),(121691,10,250),(121692,10,300)]
    flat_rows=[
        (121716,8.4,2.5,100),(121717,8.4,2.5,150),(121718,8.4,2.5,200),(121719,8.4,2.5,250)]
    for mpn,width,thickness,length in [(k,d,d,l) for k,d,l in round_rows]+flat_rows:
        flat=width!=thickness
        source=(f'https://wakefieldthermal.com/wakefield-thermal-flat-heat-pipe-8-4x2-5x{length}mm-{mpn}/'
                if flat else WAKEFIELD+'#page=67')
        path=[[-length/2,0,thickness/2],[length/2,0,thickness/2]]
        pipe=dict(id='pipe',source=source,length_mm=length,width_mm=width,thickness_mm=thickness,
                  path_mm=path,wick='Sintered',shape='flattened' if flat else 'round')
        if not flat:
            pipe['diameter_mm']=width
        yield product('wakefield','Wakefield Thermal',str(mpn),
                      'Flattened copper heat pipes' if flat else 'Round copper heat pipes',
                      (length,width,thickness),[region('Tube','Copper','Bare copper',COPPER,source)],
                      [part('pipe','heat_pipe','Tube',COPPER,path_mm=path,width_mm=width,thickness_mm=thickness)],
                      source,'Published external envelope with a swept cross-section. End seal and internal wick are '
                             'omitted from the visual geometry. Transport capacity depends on installed orientation and conditions.',
                      cooling='two_phase_transport',pipes=[pipe],
                      mounting='Requires evaporator and condenser interfaces',
                      references=[('Wakefield stock heat pipe list','application/pdf',WAKEFIELD+'#page=67')])


def pin_fins():
    source=WAKEFIELD+'#page=8'
    for family,size,pitch,pin,columns,masses in (
            ('624',21,4.2,1.27,6,[4.09,4.99,6.81,11.80]),
            ('625',25,25/6,1.27,7,[5.45,6.36,8.17,13.62])):
        for sku,height,mass in zip((25,35,45,60),(6.4,8.9,11.4,15.2),masses):
            height_inches=sku/100
            # The base section is reproduced from the side-view proportions.
            base=round(1.7 if family=='624' else 1.8,2)
            yield product('wakefield','Wakefield Thermal',f'{family}-{sku}AB','BGA pin-fin heatsinks',
                (size,size,height),[region('Body','Aluminum','Black anodized',BLACK,source)],
                [part('base','box','Body',BLACK,size_mm=[size,size,base]),
                 part('pins','pin_array','Body',BLACK,size_mm=[size,size,height-base],
                      origin_mm=[0,0,base],rows=columns,columns=columns,pitch_x_mm=pitch,pitch_y_mm=pitch,
                      pin_width_mm=pin,pin_depth_mm=pin,section='square',clip_to_size=True)],
                source,f'Nominal {height_inches:g} inch height, with the grid and edge pins from the dimensioned drawing. '
                       'Pin cross-section and base thickness are reconstructed from drawing proportions; edge radii and optional adhesive are omitted.',
                surfaces=[contact(size,size)],compatibility=[f'{size:g} mm BGA'],
                mounting='Pressure-sensitive thermal adhesive available separately',
                physical=dict(mass_g=mass,source=source),
                references=[('Wakefield 624/625 dimensional drawings','application/pdf',source)])


def stamped():
    source=WAKEFIELD+'#page=35'
    rise=58
    forced=dict(path='Sink to ambient',convection='forced',value=7.4,unit='K/W',
                air_velocity_m_s=1.016,source=source,origin='manufacturer',
                conditions='Typical manufacturer value at 200 LFM')
    natural=dict(path='Sink to ambient',convection='natural',value=rise/4,unit='K/W',power_w=4,
                 source=source,origin='derived_from_manufacturer_rating',
                 conditions='Typical effective ratio calculated from the published 58 K rise at 4 W')
    for mpn,metal,finish,color,mass in (
        ('286-AB','Aluminum','Black anodized',BLACK,3.86),
        ('286-CBTE','Copper','Black painted',BLACK,11.34),
        ('286-CTE','Copper','Matte tinned','#a7aaaf',11.34)):
        tab='#b7b9ba'
        parts=[part('center','plate','Formed body',color,size_mm=[25.4,30.0,1.3],
                    origin_mm=[0,.1,0],slots=[[0,2.7,3.8,9.5]])]
        for side in (-1,1):
            for index in range(5):
                parts.append(part(f'fin-{side}-{index+1}','box','Formed body',color,
                                  size_mm=[1.3,4.35,11.4],
                                  origin_mm=[12.05*side,-11.5+index*6,1.3]))
        parts.append(part('solder-tab','box','Solder tab',tab,
                          size_mm=[2.5,4.4,1.3],origin_mm=[0,-12.9,0]))
        yield product('wakefield','Wakefield Thermal',mpn,'TO-220 stamped PCB heatsinks',
                      (25.4,30.2,12.7),[region('Formed body',metal,finish,color,source),
                           region('Solder tab',metal,'Solderable surface',tab,source)],
                      parts,source,
                      'Reconstructed from the Wakefield mechanical drawing with the contact face laid flat. '
                      'Sheet bends, split staking tab and bend radii are simplified.',
                      surfaces=[dict(id='case-contact',kind='thermal_contact',position_mm=[0,2.7,0],
                                     normal=[0,0,-1],size_mm=[12.7,17.8])],
                      compatibility=['TO-220'],mounting='Vertical PCB mounting, solderable tab',
                      fixings=[dict(id='tab-slot',kind='slot',position_mm=[0,2.7,0],axis=[0,0,1],
                                    width_mm=3.8,length_mm=9.5)],
                      thermal=[natural,forced],physical=dict(mass_g=mass,source=source),
                      references=[('Wakefield 286 dimensional drawing and ratings','application/pdf',source)])


def noctua():
    source=NOCTUA
    nickel='#bfc2c0'
    brown='#7b4939'
    cream='#cbb29a'
    # External fit and published construction only. Routing stations follow the
    # published product views and use an estimated centreline for display.
    parts=[part('copper-base','box','Base',nickel,size_mm=[40.8,40,4])]
    for y in (-10,10):
        points=[[-44.5,y,10],[-33,y,10],[-24,y,10],[-18,y*0.85,10],[-10,y*0.8,10],[44.5,y*0.8,10]]
        parts.append(part(f'pipe-{y:+d}','heat_pipe','Heat pipes',nickel,width_mm=6,thickness_mm=6,path_mm=points))
    for index in range(54):
        parts.append(part(f'fin-{index+1:02d}','box','Fins',nickel,
                          size_mm=[.34,92,16],origin_mm=[(index-26.5)*(95-.34)/53,0,6]))
    parts.extend([
        part('fan','axial_fan','Fan',cream,size_mm=[92,92,14],origin_mm=[0,0,23],
             frame_color=cream,blade_color=brown,hub_color='#59352c',cap_color='#7b5747',
             motor_color='#4c443e',blade_count=9,mounting_pitch_mm=82.5),
        part('mounting-left','plate','Mounting bars',nickel,size_mm=[10,80,2],origin_mm=[-37.5,0,2],
             holes=[[0,37.5,3.8],[0,-37.5,3.8]]),
        part('mounting-right','plate','Mounting bars',nickel,size_mm=[10,80,2],origin_mm=[37.5,0,2],
             holes=[[0,37.5,3.8],[0,-37.5,3.8]])])
    fan_source='https://www.noctua.at/en/products/nh-l9i/specifications'
    fan=dict(id='fan',model='NF-A9x14 HS-PWM',status='integrated',included=True,
             dimensions_mm=dict(length=92,width=92,height=14),placement_mm=[0,0,23],source=fan_source,
             rated_voltage_v=12,maximum_speed_rpm=2500,free_air_flow_m3_h=50.5,power_w=1.848,
             airflow_direction='From the exposed impeller side toward the heatsink fins',
             connector='4-pin PWM',wiring=[dict(id=str(n),function=func)
                 for n,func in enumerate(('Ground','12 V supply','Tachometer','PWM control'),1)],
             rotating_assembly=dict(id='fan.impeller',origin_mm=[0,0,23],axis=[0,0,1]),
             stationary_assembly=dict(id='fan.stationary',origin_mm=[0,0,23]),
             properties=[property_row('Maximum static pressure',2.11,'mm H₂O',source),
                         property_row('Maximum acoustic noise',23.6,'dB(A)',source)])
    fixings=[dict(id=f'corner-{index+1}',kind='through_hole',position_mm=[x,y,2],axis=[0,0,1],diameter_mm=3.8)
             for index,(x,y) in enumerate([(-37.5,-37.5),(-37.5,37.5),(37.5,-37.5),(37.5,37.5)])]
    return product('noctua','Noctua','NH-L9i','Low-profile active heat-pipe coolers',(95,92,37),
        [region('Base','Copper','Nickel plated',nickel,source),
         region('Heat pipes','Copper','Nickel plated',nickel,source),
         region('Fins','Aluminum','Nickel plated',nickel,source),
         region('Fan','Polymer','Cream and brown molding',cream,source),
         region('Mounting bars','Metal','Silver finish',nickel,source)],
        parts,source,'External reconstruction from manufacturer envelope, photos and construction data. '
                     'Pipe centerlines, fin cross-section and mounting bar detail are approximate. Commercial model for '
                     'visualization and initial space reservation.',
        surfaces=[contact(40.8,40)],fixings=fixings,compatibility=['Intel LGA115x','Intel LGA1200'],
        mounting='75 mm square screw mounting pattern',cooling='forced_air',fan=fan,
        pipes=[dict(id=f'pipe-{y:+d}',source=source,diameter_mm=6,path_mm=part_row['path_mm'],
                    geometry_origin='Estimated from published product views')
               for y,part_row in zip((-10,10),parts[1:3])],
        physical=dict(mass_g=405,source=source),
        references=[('Noctua NH-L9i specifications','text/html',source)])


def entries():
    yield from extrusions()
    yield from pipes()
    yield from pin_fins()
    yield from stamped()
    yield noctua()
