"""Fixed Function C03 presentation worker; grants no mathematical admission."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
from copy import deepcopy
import hashlib
import json
import os
from pathlib import Path
import sys
import tkinter


def unique(pairs):
    result={}
    for key,value in pairs:
        if key in result:raise ValueError('Duplicate presentation request field')
        result[key]=value
    return result


class NativeHost:
    def __init__(self,framework):
        self.tcl=tkinter.Tcl()
        self.tcl.call('load',str(framework/'core/native2d/bin/gx2dtcl.so'),'Gx2dtcl')

    def arg(self,value):
        if isinstance(value,dict):return tuple(x for k,v in value.items() for x in (k,self.arg(v)))
        if isinstance(value,(list,tuple)):return tuple(self.arg(v) for v in value)
        if type(value) is bool:return '1' if value else '0'
        return value

    def call(self,name,*args):return self.tcl.call(name,*(self.arg(v) for v in args))
    def as_list(self,value):return list(self.tcl.splitlist(value))
    def as_dict(self,value):
        return {str(k):self.tcl.call('dict','get',value,k) for k in self.tcl.splitlist(self.tcl.call('dict','keys',value))}


def layout_at_supported_size(render, requested, floor):
    from formula_layout_v1 import LayoutError
    try:
        return render(requested)
    except LayoutError as error:
        if floor is None or error.code != 'WorkLimit':
            raise
    # Fit may enlarge a tiny occurrence in a long formula. Reflow the complete
    # source within the original renderer limits; retain the last proven size.
    best = render(floor)
    lower, upper = floor, requested
    while upper - lower > 1.0:
        trial = (lower + upper) / 2
        try:
            result = render(trial)
        except LayoutError as error:
            if error.code != 'WorkLimit':
                raise
            upper = trial
        else:
            lower, best = trial, result
    return best


def retained_ast_presentation(source, identities, codec, framework, kind):
    """Adapt a registered retained expression graph to the original AST renderer."""
    from ast_c03_layout_v1 import prepare
    if kind == 'physical':
        from ast_function_inspection_v1 import inspection
        from declared_physical_surface_v1 import PROVIDER, SERIALIZER, expression_view
        owner = 'declared_physical_surface_v1.py'
    elif kind == 'koren':
        from koren_ast_function_inspection_v1 import inspection
        from koren_static_function_v1 import PROVIDER, SERIALIZER, expression_view
        owner = 'koren_static_function_v1.py'
    elif kind == 'fourier':
        from ast_indexed_c03_layout_v1 import prepare
        from retained_fourier_function_v1 import PROVIDER, SERIALIZER, expression_view
        owner = 'retained_fourier_function_v1.py'
    elif kind == 'accepted_fit':
        from accepted_polynomial_function_v1 import PROVIDER, SERIALIZER
        from accepted_fit_inspection_v1 import inspection, expression_view
        owner = 'accepted_polynomial_function_v1.py'
    elif kind == 'accepted_pchip':
        from accepted_curve_function_v1 import PROVIDER, SERIALIZER
        from accepted_fit_inspection_v1 import inspection, expression_view
        owner = 'accepted_curve_function_v1.py'
    elif kind in ('accepted_exponential','accepted_callback'):
        from accepted_fitted_models_v1 import EXPONENTIAL, CALLBACK, EXPONENTIAL_NOTATION, CALLBACK_NOTATION
        from accepted_fit_inspection_v1 import inspection, expression_view
        PROVIDER, SERIALIZER = ((EXPONENTIAL,EXPONENTIAL_NOTATION) if kind=='accepted_exponential'
                                else (CALLBACK,CALLBACK_NOTATION))
        owner = 'accepted_fitted_models_v1.py'
    else:
        raise ValueError('Unsupported retained Function presentation kind')
    expected = dict(id=SERIALIZER,version='1.0.0',implementation_sha256=hashlib.sha256(
        (framework/'core/mathematics'/owner).read_bytes()).hexdigest())
    if (source['provider']['provider_id']!=PROVIDER or source['definition']['kind']!='retained_numeric_model'
            or source['notation']['serializer']!=expected):
        raise ValueError('Retained AST presentation requires its admitted serializer.')
    if kind == 'accepted_fit' and (source['provider'].get('family_id') != 'gxtxt.family.accepted-polynomial' or
            source['provider'].get('provider_version') != '1.0.0' or
            source['provider'].get('implementation_sha256') != expected['implementation_sha256']):
        raise ValueError('Accepted fit presentation requires its original provider identity.')
    notation = source['notation']
    keys = ('source_definition_sha256','source_view_sha256','source_projection_id')
    if any(notation[key]!=identities[key] for key in keys):
        raise ValueError('Retained AST notation does not bind the held source.')
    tcl = codec._tcl
    def projection(value, authority):
        raw = tcl.call('::GX::MathematicalSource::project',json.dumps(value,ensure_ascii=False).encode(),
                       authority['object_schema_id'])
        return {key:str(tcl.call('dict','get',raw,key)) for key in (*keys,'source_metadata_sha256')}
    if any(identities[key]!=value for key,value in projection(source,identities).items()):
        raise ValueError('Retained AST presentation differs from the complete admitted source.')
    view = expression_view(source)
    visual = dict(identities,**projection(view,identities))
    if kind == 'fourier':
        filename, display_id = 'ast_indexed_notation_v1.py', 'gxtxt.ast-indexed-function.notation.v1'
    else:
        filename, display_id = 'ast_function_notation_v1.py', 'gxtxt.ast-function.notation.v1'
    serializer = hashlib.sha256((framework/'core/mathematics'/filename).read_bytes()).hexdigest()
    view['notation'] = dict(deepcopy(notation),**{key:visual[key] for key in keys})
    view['notation']['serializer'] = dict(id=display_id,version='1.0.0',implementation_sha256=serializer)
    plan = prepare(view,visual,codec,framework)
    plan['source_identities'] = deepcopy(identities)
    plan['notation_source']['serializer'] = expected
    if kind == 'fourier':
        from fourier_inspection_v1 import inspection
        return plan, inspection(source, identities)
    if kind in ('accepted_fit', 'accepted_pchip', 'accepted_exponential', 'accepted_callback'):
        details = inspection(source, identities, codec, framework)
        if kind == 'accepted_pchip':
            details['sections'].pop(1)  # PCHIP interpolates retained observations and has no fitted coefficients.
            model = source['definition']['retained_model']
            blocks = {block['block_id']: block for block in model['blocks']}
            details['sections'].insert(1, dict(title='Retained Numeric knots and ordinates', rows=[
                dict(label='Knots', value=str(blocks['source_x']['shape'][1])),
                dict(label='Knot binary64 SHA-256', value=blocks['source_x']['decoded_sha256']),
                dict(label='Ordinate binary64 SHA-256', value=blocks['source_y']['decoded_sha256'])]))
        if kind == 'accepted_callback':
            script, declaration = source['provenance']['sources'][-2:]
            details['sections'].insert(0,dict(title='Unavailable pinned registered callback',rows=[
                dict(label='Registered provider and callable',value=script['id']),
                dict(label='Pinned revision',value=script['revision']),
                dict(label='Source SHA-256',value=script['content_sha256']),
                dict(label='Declaration SHA-256',value=declaration['content_sha256'])]))
        return plan, details
    if kind == 'koren':
        return plan, inspection(view, identities, codec, framework, hull_domain=True)
    return plan, inspection(view, identities, codec, framework)


def main():
    if len(sys.argv)!=1:raise ValueError('The fixed presentation worker takes no pathname arguments')
    raw=sys.stdin.buffer.read(33554433)
    if not 1<=len(raw)<=33554432:raise ValueError('Presentation input exceeds32MiB')
    request=json.loads(raw,object_pairs_hook=unique)
    floor = None
    if isinstance(request, dict) and 'fit_floor' in request:
        floor = request.pop('fit_floor')
        target = request.get('pixel_size')
        if type(floor) not in (int, float) or type(target) not in (int, float) or not 8 <= floor < target <= 96:
            raise ValueError('Invalid native formula fit size range')
    job_layout = isinstance(request, dict) and request.get('schema') == 'gxtxt.mathematics.algebra-job-layout.v1'
    notebook_layout = isinstance(request, dict) and request.get('schema') == 'gxtxt.mathematics.notebook-layout.v1'
    if job_layout:
        if set(request) != {'schema','session','run_id','request_id','carrier_sha256','source_identities','pixel_size','reading_width'}:
            raise ValueError('Unexpected Algebra Job layout fields')
        sys.path.insert(0,str(Path(__file__).resolve().parent))
        from gxtxt_script_inspection import read_algebra_carrier
        receipt, carrier = read_algebra_carrier(request['session'], request['run_id'],
                                               request['request_id'], request['carrier_sha256'])
        expected = {key: receipt[key] for key in ('source_definition_sha256','source_metadata_sha256',
                    'source_view_sha256','source_projection_id','object_schema_id')}
        expected['mathematical_admission'] = False
        identities = request['source_identities']
        if identities != expected or identities['mathematical_admission'] is not False:
            raise ValueError('The requested formula differs from the original Algebra Job projection')
    elif notebook_layout:
        if set(request) != {'schema', 'deflate_base64', 'carrier_byte_count', 'carrier_sha256',
                            'source_identities', 'pixel_size', 'reading_width', 'entry'}:
            raise ValueError('Unexpected saved Algebra layout fields')
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        if request['source_identities'].get('mathematical_admission') is not False:
            raise ValueError('Saved Algebra presentation requires a non-admitting source identity')
        from gxtxt_algebra_notebook_v1 import check_entry_source, unpack_carrier
        carrier = unpack_carrier(request['deflate_base64'], request['carrier_byte_count'], request['carrier_sha256'])
    else:
        if (type(request) is not dict or set(request)!={'schema','carrier_base64','source_identities','pixel_size','reading_width'} or
                request['schema']!='gxtxt.function_canvas_request.v1' or type(request['carrier_base64']) is not str):
            raise ValueError('Invalid fixed presentation request')
        carrier=base64.b64decode(request['carrier_base64'],validate=True)
    if not 1<=len(carrier)<=16777280:raise ValueError('Presentation carrier exceeds its original profile')
    framework=Path(__file__).resolve().parents[2]
    sys.path.insert(0,str(framework/'core/mathematics'))
    from schema_dispatch_v1 import NativeJsonCodec
    from formula_layout_v1 import Layout
    from function_inspection_v2 import inspection
    os.environ.pop('DISPLAY',None)
    codec=NativeJsonCodec(framework/'core/workspace/libgxtxt_workspace.so')
    codec._tcl.call('source',str(framework/'core/mathematics/source_projection_v1.tcl'))
    source=codec.decode(str(codec._tcl.call('::GX::workspaceNative','mathematical_carrier_decode',carrier)).encode('utf-8'))
    if source.get('notation',{}).get('serializer',{}).get('id') == 'gxtxt.ast-indexed-function.notation.v1':
        from indexed_formula_layout_v1 import IndexedLayout as Layout
        from ast_indexed_inspection_v1 import inspection
    if source.get('notation',{}).get('serializer',{}).get('id') == 'gxtxt.retained-fourier.notation.v1':
        from retained_fourier_layout_v1 import FourierLayout as Layout
    if source.get('notation',{}).get('serializer',{}).get('id') == 'gxtxt.laplace-pulse.notation.v1':
        from laplace_pulse_layout_v1 import PulseLayout as Layout
        from laplace_pulse_inspection_v1 import inspection
    if notebook_layout:
        codec._tcl.call('source', str(framework/'core/tcl/dataset_authority_v1.tcl'))
        check_entry_source(request['entry'], source, request['carrier_sha256'], len(carrier),
                           request['source_identities'], codec._tcl)
    host=NativeHost(framework)
    retained = {'gxtxt.declared-physical-surface.notation.v1': 'physical',
                'gxtxt.retained-fourier.notation.v1': 'fourier',
                'gxtxt.koren-static-6bx7.notation.v1': 'koren',
                'gxtxt.accepted-polynomial.notation.v1': 'accepted_fit',
                'gxtxt.accepted-pchip.notation.v1': 'accepted_pchip',
                'gxtxt.accepted-exponential.notation.v1': 'accepted_exponential',
                'gxtxt.accepted-callback-descriptor.notation.v1': 'accepted_callback'}.get(source['notation']['serializer']['id'])
    if retained:
        plan,details = retained_ast_presentation(source,request['source_identities'],codec,framework,retained)
    mixed = source['notation']['serializer']['id'] == 'gxtxt.pointwise-reference.notation.v1'
    if mixed:
        # The fixed mixed layout may consult the original registered historical
        # selector. Isolated Python deliberately omits the script directory.
        sys.path.insert(0, str(framework/'core/python'))
        from pointwise_c03_layout_v1 import prepare
        plan,details = prepare(source,request['source_identities'],codec,framework)
    nested = source['notation']['serializer']['id'] == 'gxtxt.nested-source-reference.notation.v1'
    if nested:
        sys.path.insert(0, str(framework/'core/python'))
        from nested_c03_layout_v1 import prepare
        plan,details = prepare(source,request['source_identities'],codec,framework)
    chart = source['notation']['serializer']['id'] == 'gxtxt.formal-chart-family.notation.v1'
    if chart:
        sys.path.insert(0, str(framework/'core/python'))
        from formal_chart_c03_layout_v1 import prepare
        plan, details = prepare(source, request['source_identities'], codec, framework)
    def render(size):
        renderer = Layout(host,pixel_size=size,line_width=request['reading_width'])
        if retained or mixed or nested or chart:
            renderer.ast_c03 = True
            renderer.notation_source = plan['notation_source']
            return renderer._compile_nodes(plan)
        return renderer.compile_c03(
            source,request['source_identities'],codec,framework)
    layout = layout_at_supported_size(render, request['pixel_size'], floor)
    encoded=json.dumps(layout,ensure_ascii=False,separators=(',',':'))
    if len(encoded.encode('utf-8'))>16777216:raise ValueError('Native presentation result exceeds16MiB')
    if not retained and not mixed and not nested and not chart:
        details = inspection(source,request['source_identities'],codec,framework)
    details=json.dumps(details,ensure_ascii=False,separators=(',',':'))
    result=host.call('dict','create','layout_json',encoded,'inspection_json',details,'carrier_sha256',hashlib.sha256(carrier).hexdigest())
    if job_layout or notebook_layout:
        result=host.call('dict','replace',result,'latex',source['notation']['latex']['display'],
                         'title',source['metadata']['title'])
    response=str(host.call('format','%s',host.call('dict','create','ok',1,'result',result)))
    if len(response.encode('utf-8'))>20971520:raise ValueError('Encoded presentation transport exceeds20MiB')
    print(response,flush=True)


if __name__=='__main__':
    try:main()
    except Exception as exc:
        tcl=tkinter.Tcl()
        print(str(tcl.call('format','%s',tcl.call('dict','create','ok',0,'error',str(exc)[:2048]))),flush=True)
        sys.exit(1)
