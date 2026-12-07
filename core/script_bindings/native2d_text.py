"""Bounded plain-text measurements through the original Native2D owner."""
# SPDX-License-Identifier: GPL-3.0-or-later
import math
from numbers import Real
from gxtxt_script_bridge_server import BridgeError

REGISTRATION = {
    'api_id':'NATIVE2D_TEXT_ENGINE_API_v1','api_version':1,
    'provider_kind':'core','provider_id':'native2d_text',
    'documentation_ref':'docs/api/NATIVE2D_TEXT_ENGINE_API_v1.md',
    'operations':{
        'info':{
            'name':'info','summary':'Read bounded detailed text-metrics capability',
            'arguments':[],'argument_convention':'no arguments',
            'result_contract':'Capability struct: actual runtime availability/version and fixed bounds; no font identity or MATH layout admission',
        },
        'measure':{
            'name':'measure','summary':'Measure one bounded plain-text line with the existing PangoCairo owner',
            'arguments':[
                {'name':'family','kind':'UTF-8 font family, 1..128 bytes, no path or control characters','required':True},
                {'name':'pixel_size','kind':'finite real pixel size, 1..256; logical bool refused','required':True},
                {'name':'text','kind':'plain Unicode single line, 0..4096 UTF-8 bytes, controls/separators refused','required':True},
            ],
            'argument_convention':'family, pixel_size, text',
            'result_contract':'Measured baseline and signed ink/logical rectangles in Pango units, scale1024 per pixel; layout top-left origin/y down. Requested family is not resolved glyph-font identity. No retained scene, math layout, publication or scientific operation',
        },
    },
}

_integers={'api_version','max_text_utf8_bytes','max_family_utf8_bytes','min_pixel_size','max_pixel_size','pango_scale',
           'text_utf8_bytes','baseline_pango','layout_width_pixels','layout_height_pixels','line_count','unknown_glyphs'}
_booleans={'available','plain_single_line','font_identity_available','math_constants_available'}

def _result(host,raw):
    result={}
    for key,value in host.as_dict(raw).items():
        if key in _integers:result[key]=int(value)
        elif key in _booleans:result[key]=bool(host.tcl.getboolean(value))
        elif key=='pixel_size':result[key]=float(value)
        elif key in ('ink_pango','logical_pango'):
            result[key]={str(name):int(number) for name,number in host.as_dict(value).items()}
        else:result[key]=str(value)
    return result

def invoke(host,operation,args):
    if operation not in ('info','measure'):
        raise BridgeError('GXTXT:ScriptBridge:UnknownOperation','Unknown Native2D text operation')
    if operation=='info':
        if args:raise BridgeError('GXTXT:ScriptBridge:InvalidArguments','Text capability takes no arguments')
    else:
        if len(args)!=3 or not isinstance(args[0],str) or not isinstance(args[2],str):
            raise BridgeError('GXTXT:ScriptBridge:InvalidArguments','Text measure requires family, pixel size and plain text')
        family,size,text=args
        if isinstance(size,bool) or not isinstance(size,Real) or not math.isfinite(size) or not 1<=size<=256:
            raise BridgeError('GXTXT:ScriptBridge:InvalidArguments','Pixel size must be finite within1..256')
        if len(family)>128 or len(text)>4096 or not family or len(family.encode('utf-8'))>128 or len(text.encode('utf-8'))>4096:
            raise BridgeError('GXTXT:ScriptBridge:InvalidArguments','Text/family exceeds its fixed UTF-8 bound')
        if any(ord(character)<32 or ord(character)==127 or character in '\u0085\u2028\u2029' for character in family+text) or '/' in family or '\\' in family:
            raise BridgeError('GXTXT:ScriptBridge:InvalidArguments','Font paths, controls and paragraph separators are refused')
    host.call('::GX::native2DEnsure')
    command='::gx::native2d::text_run_metrics_info_v1' if operation=='info' else '::gx::native2d::text_run_metrics_v1'
    return _result(host,host.call(command,*args))
