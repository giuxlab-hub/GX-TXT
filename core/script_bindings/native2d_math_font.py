"""Actual immutable shaped-font MATH data; no formula or scientific admission."""
# SPDX-License-Identifier: GPL-3.0-or-later
import math
import re
from numbers import Real
from gxtxt_script_bridge_server import BridgeError

_api='NATIVE2D_MATH_FONT_API_v1'
_arguments={
    'info':[],
    'inspect':['family','pixel_size','unicode_scalar'],
    'glyph':['family','pixel_size','unicode_scalar','variant_index','direction','expected_context'],
}
REGISTRATION={
    'api_id':_api,'api_version':1,'provider_kind':'core','provider_id':'native2d_math_font',
    'documentation_ref':'docs/api/NATIVE2D_MATH_FONT_API_v1.md',
    'operations':{name:{'name':name,'summary':'Bounded actual Native2D MATH-font owner: '+name,
        'arguments':[{'name':argument,'kind':'closed font metadata or bounded scalar; see contract','required':True} for argument in arguments],
        'argument_convention':', '.join(arguments) or 'no arguments',
        'result_contract':'Actual face-blob/index/scale/variation/runtime context and typed font data or baseline-relative nominal/variant glyph bounds. Missing MATH differs from zero fields. No font path/pointer/callback/registry, formula evaluation, layout or publication.'}
        for name,arguments in _arguments.items()},
}

def _invalid(message):raise BridgeError('GXTXT:ScriptBridge:InvalidArguments',message)
def _integer(value,minimum,maximum):
    if isinstance(value,bool) or not isinstance(value,Real) or not math.isfinite(value) or value!=int(value) or not minimum<=value<=maximum:
        _invalid('Expected a bounded exact integral scalar')
    return int(value)
def _context(value):
    fields={'schema','face_sha256','face_index','hb_scale_x','hb_scale_y','hb_ppem_x','hb_ppem_y',
            'normalized_variation_coordinates','pango_version','harfbuzz_version','cairo_version'}
    if not isinstance(value,dict) or set(value)!=fields:_invalid('Expected the complete captured font context')
    if value['schema']!='gxtxt.native2d.math_font_context.v1' or not isinstance(value['face_sha256'],str) or not re.fullmatch('[a-f0-9]{64}',value['face_sha256']):
        _invalid('Invalid font context identity')
    result=dict(value)
    for field in ('face_index','hb_scale_x','hb_scale_y','hb_ppem_x','hb_ppem_y'):
        result[field]=_integer(value[field],0,4294967295)
    coordinates=value['normalized_variation_coordinates']
    if not isinstance(coordinates,(list,tuple)) or len(coordinates)>32:_invalid('Invalid normalized font variation vector')
    result['normalized_variation_coordinates']=[_integer(number,-2147483648,2147483647) for number in coordinates]
    for field in ('pango_version','harfbuzz_version','cairo_version'):
        if not isinstance(value[field],str) or len(value[field].encode())>128:_invalid('Invalid font runtime identity')
    return result

_strings={'schema','message','requested_family','actual_description','math_table_sha256','face_sha256','coordinate_unit','unit',
          'direction','bounds_unit','bounds_origin','axis_y','pango_version','harfbuzz_version','cairo_version'}
_booleans={'available','math_table_present','cairo_scaled_font_available','mathematical_layout','variant_advance_available'}
_floats={'requested_pixel_size','x_bearing','y_bearing','width','height','x_advance','y_advance'}
def _result(host,raw):
    result={}
    for key,value in host.as_dict(raw).items():
        if key in _strings:result[key]=str(value)
        elif key in _booleans:result[key]=bool(host.tcl.getboolean(value))
        elif key in _floats:result[key]=float(value)
        elif key in ('context','horizontal','vertical','bounds'):result[key]=_result(host,value)
        elif key=='constants':result[key]={str(name):_result(host,item) for name,item in host.as_dict(value).items()}
        elif key in ('variants','assembly_parts'):result[key]=[_result(host,item) for item in host.as_list(value)]
        elif key=='normalized_variation_coordinates':result[key]=[int(number) for number in host.as_list(value)]
        else:result[key]=int(value)
    return result

def invoke(host,operation,args):
    if operation not in _arguments:raise BridgeError('GXTXT:ScriptBridge:UnknownOperation','Unknown MATH-font operation')
    if len(args)!=len(_arguments[operation]):_invalid('Invalid MATH-font argument count; no defaults')
    if operation!='info':
        family,size,scalar=args[:3]
        if not isinstance(family,str) or not family or len(family)>128 or len(family.encode())>128 or any(ord(ch)<32 or ord(ch)==127 or ch in '\u0085\u2028\u2029/\\' for ch in family):
            _invalid('Expected a bounded plain font family, not a path')
        if isinstance(size,bool) or not isinstance(size,Real) or not math.isfinite(size) or not 1<=size<=256:_invalid('Pixel size must be finite within1..256')
        scalar=_integer(scalar,32,0x10ffff)
        if scalar==127 or scalar in (0x85,0x2028,0x2029) or 0xd800<=scalar<=0xdfff:_invalid('Expected a non-control Unicode scalar')
        values=[family,size,scalar]
        if operation=='glyph':
            index=_integer(args[3],-1,127)
            if args[4] not in ('horizontal','vertical'):_invalid('MATH direction must be horizontal or vertical')
            values.extend([index,args[4],_context(args[5])])
    else:values=[]
    host.call('::GX::native2DEnsure')
    command={'info':'math_font_info_v1','inspect':'math_font_inspect_v1','glyph':'math_glyph_metrics_v1'}[operation]
    return _result(host,host.call('::gx::native2d::'+command,*values))
