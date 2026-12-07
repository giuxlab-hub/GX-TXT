# SPDX-License-Identifier: GPL-3.0-only
"""Heatsink v1 validation and projection through the component package owner."""
import base64
import math
import re

CONTRACT = 'electronics.heatsink'
LIBRARY_TYPE = 'electronics.heatsinks'
SCHEMA = 'gxtxt.electronics.heatsink.v1'
CATEGORY = 'Heatsinks'


def mapping(value, label):
    if not isinstance(value, dict):
        raise ValueError(f'{label} must be an object')
    return value


def sequence(value, label, required=False):
    if not isinstance(value, list) or (required and not value):
        raise ValueError(f'{label} requires a list of entries')
    return value


def string(value, label):
    if not isinstance(value, str) or not value.strip():
        raise ValueError(f'{label} requires text')


def number(value, label, *, positive=False):
    if type(value) not in (int, float) or not math.isfinite(value) or (positive and value <= 0):
        raise ValueError(f'{label} requires a {"positive " if positive else ""}finite number')


def vector(value, label, size=3):
    if not isinstance(value, list) or len(value) != size:
        raise ValueError(f'{label} requires {size} numerical coordinates')
    for item in value:
        number(item, label)


def positive_properties(row, keys):
    for key in keys:
        if key in row:
            number(row[key], key, positive=True)


def fraction(row, key):
    if key in row:
        number(row[key], key)
        if not 0 <= row[key] <= 1:
            raise ValueError(f'{key} must be between zero and one')


def color(value):
    if not isinstance(value, str) or not re.fullmatch(r'#[0-9a-fA-F]{6}', value):
        raise ValueError('Finish color must be a #RRGGBB value')


def construction(parts):
    if len(sequence(parts, 'Construction parts', required=True)) > 96:
        raise ValueError('Use at most 96 construction parts')
    seen = set()
    for part in parts:
        mapping(part, 'Construction part')
        identity = part.get('id')
        string(identity, 'Part identifier')
        if identity in seen:
            raise ValueError('Part identifiers must be unique')
        seen.add(identity)
        string(part.get('region'), 'Part material region')
        color(part.get('color'))
        vector(part.get('origin_mm', [0,0,0]), 'Part origin')
        kind = part.get('shape')
        if kind == 'extrusion':
            number(part.get('length_mm'), 'Extrusion length', positive=True)
            points = sequence(part.get('profile_yz_mm'), 'Cross-section', True)
            if not 3 <= len(points) <= 1024:
                raise ValueError('Cross-section requires 3–1024 points')
            for xy in points:
                if not isinstance(xy,list) or len(xy) != 2:
                    raise ValueError('Cross-section points need Y and Z')
                for value in xy:
                    number(value, 'Cross-section coordinate')
        elif kind in ('box','pin_array','axial_fan','plate'):
            vector(part.get('size_mm'), 'Part size')
            if min(part['size_mm']) <= 0:
                raise ValueError('Part size must be positive')
            if kind=='plate':
                for hole in sequence(part.get('holes',[]), 'Plate bores'):
                    vector(hole, 'Bore X, Y, diameter')
                    number(hole[2], 'Bore diameter', positive=True)
                for slot in sequence(part.get('slots',[]), 'Plate slots'):
                    vector(slot, 'Slot X, Y, width and length',4)
                    number(slot[2], 'Slot width', positive=True)
                    if slot[3]<slot[2]:
                        raise ValueError('Slot length is smaller than its width')
            elif kind=='axial_fan':
                positive_properties(part, ('hub_diameter_mm','air_bore_mm','mounting_pitch_mm',
                                           'mounting_hole_mm','corner_diameter_mm'))
                blades=part.get('blade_count',9)
                if type(blades) is not int or not 3<=blades<=16:
                    raise ValueError('A fan requires 3 to 16 blades')
                for key in ('frame_color','blade_color','hub_color','cap_color','motor_color'):
                    if key in part:
                        color(part[key])
            elif kind=='pin_array':
                for key in ('rows','columns'):
                    if type(part.get(key)) is not int or not 1<=part[key]<=36:
                        raise ValueError('Pin rows and columns require 1 to 36 positions')
                if part.get('section') not in ('round','square'):
                    raise ValueError('Pin type must be round or square')
                positive_properties(part, ('pitch_x_mm','pitch_y_mm','pin_width_mm','pin_depth_mm'))
        elif kind=='heat_pipe':
            for key in ('width_mm','thickness_mm'):
                number(part.get(key),key,positive=True)
            if part['thickness_mm']>part['width_mm']:
                raise ValueError('Heat pipe thickness exceeds its width')
            path=sequence(part.get('path_mm'),'Heat pipe centreline', True)
            if not 2 <= len(path) <= 512:
                raise ValueError('Heat pipe centreline requires two to 512 stations')
            for point in path:
                vector(point,'Heat pipe station')
        else:
            raise ValueError('Unsupported heatsink construction part')


def geometry_reference(spec):
    string(spec.get('dataset_id'),'Geometry Dataset identifier')
    if not re.fullmatch(r'[A-Za-z0-9_.-]+',spec['dataset_id']) or spec['dataset_id'] in ('.','..'):
        raise ValueError('Invalid Geometry Dataset identifier')
    if not isinstance(spec.get('sha256'),str) or not re.fullmatch(r'[0-9a-f]{64}',spec['sha256']):
        raise ValueError('Geometry reference requires its canonical SHA-256 revision')
    if spec.get('format') not in ('step','stp','stl','vtp'):
        raise ValueError('Choose STEP, STL or a polygonal VTP mesh')

def validate_entry(entry, framework=None):
    fields = entry['fields']
    if fields.get('component_kind') != 'heatsink':
        if 'heatsink' in fields:
            raise ValueError('Select the Heatsink component type to use heatsink specifications')
        return
    if entry.get('content_contract') != CONTRACT:
        raise ValueError('A heatsink record requires the electronics.heatsink contract')
    string(entry.get('entry_id'), 'Heatsink identifier')
    string(entry.get('label'), 'Heatsink name')
    if fields.get('category') != CATEGORY:
        raise ValueError('The Heatsink component type uses the Heatsinks category')
    sink = mapping(fields.get('heatsink'), 'Heatsink specification')
    if sink.get('schema') != SCHEMA:
        raise ValueError('Unsupported heatsink specification version')
    dimensions = mapping(sink.get('dimensions_mm'), 'Overall dimensions in mm')
    for axis in ('length', 'width', 'height'):
        if axis in dimensions or sink.get('geometry',{}).get('kind') == 'parametric':
            number(dimensions.get(axis), f'Overall {axis} in mm', positive=True)
    physical = mapping(sink.get('physical', {}), 'Physical properties')
    positive_properties(physical, ('mass_g','volume_mm3','surface_area_mm2'))
    if physical:
        string(physical.get('source'), 'Physical property provenance')
    if sink.get('cooling', 'unspecified') not in ('passive','forced_air','liquid','two_phase_transport','unspecified'):
        raise ValueError('Unknown heatsink cooling method')
    for pipe in sequence(sink.get('heat_pipes', []), 'Heat pipes'):
        mapping(pipe, 'Heat pipe')
        string(pipe.get('id'), 'Heat pipe identifier')
        string(pipe.get('source'), 'Heat pipe source')
        positive_properties(pipe, ('width_mm','diameter_mm','length_mm','thickness_mm',
                                   'minimum_bend_radius_mm','heat_transport_w'))
        for point in sequence(pipe.get('path_mm',[]), 'Heat pipe centreline'):
            vector(point,'Heat pipe station')
    for region in sequence(sink.get('materials'), 'Materials', required=True):
        mapping(region, 'Material region')
        for key in ('region', 'material', 'source'):
            string(region.get(key), f'Material {key}')
        positive_properties(region, ('density_kg_m3','conductivity_w_m_k','specific_heat_j_kg_k'))
        fraction(region, 'emissivity')
        if 'color' in region:
            color(region['color'])
        if 'finish' in region:
            string(region['finish'], 'Material finish')
    finish = mapping(sink.get('finish', {}), 'Finish')
    if 'description' in finish:
        string(finish['description'], 'Finish description')
    if 'color' in finish:
        color(finish['color'])
    fraction(finish,'emissivity')

    fan = mapping(sink.get('fan'), 'Fan')
    if fan.get('status') not in ('none', 'integrated', 'associated', 'unknown'):
        raise ValueError('Set fan status to none, integrated, associated or unknown')
    if fan['status'] in ('integrated', 'associated'):
        if type(fan.get('included')) is not bool:
            raise ValueError('Specify whether the fan is included')
        if fan['status']=='integrated' and not fan['included']:
            raise ValueError('An integrated fan is included in the unit')
        positive_properties(fan, ('mass_g','rated_voltage_v','nominal_speed_rpm',
                                  'maximum_speed_rpm','free_air_flow_m3_h','power_w'))
        for key in ('id','model','airflow_direction','rotation_direction','connector','source'):
            if key in fan:
                string(fan[key], f'Fan {key}')
        for name in ('rotating_assembly','stationary_assembly'):
            if name not in fan:
                continue
            assembly=mapping(fan[name],f'Fan {name}')
            string(assembly.get('id'),f'Fan {name} ID')
            vector(assembly.get('origin_mm'),f'Fan {name} origin')
            if name=='rotating_assembly':
                vector(assembly.get('axis'), 'Impeller axis')
                if not math.isclose(math.hypot(*assembly['axis']),1,abs_tol=1e-6):
                    raise ValueError('The impeller axis must be a unit vector')
        if all(name in fan for name in ('rotating_assembly','stationary_assembly')) and (
                fan['rotating_assembly']['id']==fan['stationary_assembly']['id']):
            raise ValueError('The rotating and stationary assemblies require distinct identifiers')
        if 'rotation_axis' in fan:
            direction=fan['rotation_axis']
            vector(direction, 'Fan rotation axis')
            if not math.isclose(math.hypot(*direction),1,abs_tol=1e-6):
                raise ValueError('The fan rotation axis must be a unit vector')
        for terminal in sequence(fan.get('wiring',[]), 'Fan wiring'):
            mapping(terminal, 'Fan terminal')
            for key in ('id','function'):
                string(terminal.get(key),f'Fan terminal {key}')
        if 'properties' in fan:
            sequence(fan['properties'], 'Fan properties')
        if 'placement_mm' in fan:
            vector(fan['placement_mm'], 'Fan mounting position')
        if 'dimensions_mm' in fan:
            for axis in ('length', 'width', 'height'):
                number(mapping(fan['dimensions_mm'], 'Fan dimensions').get(axis), f'Fan {axis}', positive=True)
    elif 'included' in fan and fan['included'] is not False:
        raise ValueError('Only a confirmed fan can be marked as included')

    mounting = mapping(sink.get('mounting'), 'Mounting')
    string(mounting.get('style'), 'Mounting style')
    for part in sequence(mounting.get('compatibility'), 'Mechanical compatibility'):
        string(part, 'Compatible package or mounting system')
    ids = set()
    for element, label in (('surfaces', 'Mounting surface'), ('fixing_points', 'Fixing point')):
        for item in sequence(mounting.get(element), label):
            mapping(item, label)
            string(item.get('id'), f'{label} identifier')
            if item['id'] in ids:
                raise ValueError(f"Mounting identifier is used twice: {item['id']}")
            ids.add(item['id'])
            string(item.get('kind'), f'{label} kind')
            vector(item.get('position_mm'), f'{label} position in mm')
            direction = item.get('normal' if element=='surfaces' else 'axis')
            vector(direction, f'{label} direction')
            if not math.isclose(math.hypot(*direction),1,abs_tol=1e-6):
                raise ValueError(f'{label} direction must be a unit vector')
            if element=='surfaces':
                size=item.get('size_mm')
                if not isinstance(size,list) or len(size)!=2:
                    raise ValueError('Mounting surface requires two in-plane dimensions')
                for extent in size:
                    number(extent,'Mounting surface dimension',positive=True)
            elif item['kind'] in ('through_hole','threaded_hole','stud','pcb_pin'):
                number(item.get('diameter_mm'), f'{label} diameter', positive=True)
    thermal = mapping(sink.get('thermal'), 'Thermal properties')
    for rating in sequence(thermal.get('resistance'), 'Thermal resistance ratings'):
        mapping(rating, 'Thermal resistance rating')
        for key in ('orientation','airflow_direction','origin'):
            if key in rating:
                string(rating[key], key)
        if 'ambient_c' in rating:
            number(rating['ambient_c'], 'Ambient temperature')
        for key in ('path', 'convection', 'conditions', 'source'):
            string(rating.get(key), f'Thermal resistance {key}')
        if rating['convection'] not in ('natural', 'forced', 'unknown') or rating.get('unit')!='K/W':
            raise ValueError('Thermal resistance uses K/W and an explicit convection regime')
        number(rating.get('value'), 'Thermal resistance', positive=True)
        for key in ('air_velocity_m_s','power_w'):
            if key in rating:
                number(rating[key], key, positive=True)
    for rows, label in ((thermal.get('properties', []),'Thermal property'),
                         (fan.get('properties', []),'Fan property')):
        for item in sequence(rows, label):
            mapping(item,label)
            for key in ('name','source'):
                string(item.get(key), f'{label} {key}')
            if isinstance(item.get('value'),str):
                string(item['value'],f'{label} value')
            else:
                number(item.get('value'),f'{label} value')
            if 'unit' in item:
                string(item['unit'],f'{label} unit')

    geometry = mapping(sink.get('geometry'), '3D representation')
    string(geometry.get('source'), 'Geometry provenance')
    if geometry.get('kind') == 'step':
        # The original bytes can be retained as a pinned Library attachment
        # in a session snapshot when the inline attachment budget is exhausted.
        if not any(r.get('role')=='step_model' and r.get('media_type')=='model/step'
                   and ('data_base64' in r or r.get('snapshot_status')=='Library original')
                   for r in entry.get('resources',[])):
            raise ValueError('Select a locally stored STEP model for this heatsink')
        for resource in entry.get('resources',[]):
            if resource.get('role')!='step_model' or 'data_base64' not in resource:
                continue
            raw=base64.b64decode(resource['data_base64'],validate=True).strip()
            if not (raw.startswith(b'ISO-10303-21;') and raw.endswith(b'END-ISO-10303-21;')):
                raise ValueError('Heat sink STEP attachment is not a STEP Part 21 document')
    elif geometry.get('kind') == 'dataset':
        geometry_reference(mapping(geometry.get('reference'), 'Geometry Dataset reference'))
    elif geometry.get('kind') == 'parametric':
        expected = recipe(fields)
        saved = mapping(fields.get('package_model'), 'Resolved nominal model')
        if any(saved.get(key)!=value for key,value in expected.items()):
            raise ValueError('Nominal heatsink model differs from its dimensions, finish or mounting points')
    else:
        raise ValueError('Select construction, STEP attachment or referenced Dataset geometry')


def recipe(fields):
    sink = fields['heatsink']
    geometry = sink['geometry']
    dimensions = sink['dimensions_mm']
    fan = sink['fan']
    if geometry['style'] == 'construction':
        parts = geometry['parts']
        construction(parts)
        regions = {item['region'] for item in sink['materials']}
        if any(part['region'] not in regions for part in parts):
            raise ValueError('Construction part names an unknown material region')
        return dict(version=1,definition='heatsink-construction-v1',
                    name=fields.get('subcategory','Heatsink'),family='Heatsink',
                    layout='heatsink',heatsink_style='construction',
                    parameters_mm={f'body_{key}':dimensions[key] for key in ('length','width','height')},
                    parts=parts,source_url=geometry['source'],pin_count=0)
    params = dict(geometry['parameters_mm'])
    modeled_fan = fan['status']=='integrated' or (fan['status']=='associated' and fan.get('included'))
    if modeled_fan:
        sizes=fan['dimensions_mm']
        if sizes['length']!=sizes['width'] or fan.get('placement_mm')!=[0,0,dimensions['height']-sizes['height']]:
            raise ValueError('A nominal fan requires a square frame centered directly above the fins')
        params.update(fan_width=sizes['width'],fan_thickness=sizes['height'])
    else:
        params.update(fan_width=0,fan_thickness=0)
    params.update(body_length=dimensions['length'],body_width=dimensions['width'],
                  body_height=dimensions['height']-params['fan_thickness'])
    fill=sink.get('finish',{}).get('color','#a6adb7')
    if not re.fullmatch(r'#[0-9a-fA-F]{6}',fill):
        raise ValueError('Finish color must be a #RRGGBB value')
    rgb=[int(fill[i:i+2],16)/255 for i in (1,3,5)]
    # The native writer interprets a bore normal to the XY contact plane.
    bores = sink['mounting']['fixing_points']
    if any(item['kind']=='through_hole' and item['axis'] not in ([0,0,1],[0,0,-1]) for item in bores):
        raise ValueError('Use STEP for through holes angled relative to the contact plane')
    return dict(version=1,definition='heatsink-parametric-v1',name=fields.get('subcategory','Heatsink'),
                family='Heatsink',layout='heatsink',heatsink_style=geometry['style'],
                body_rgb=rgb,copper_base=geometry.get('copper_base',False),
                fixing_points=bores,parameters_mm=params,pin_count=0,source_url=geometry['source'])
