"""Guarded transport for the existing canonical Curve Builder owner."""
# SPDX-License-Identifier: GPL-3.0-or-later
import math
import uuid
from gxtxt_script_bridge_server import BridgeError, NumericArray

_API = 'INTERACTIVE_CURVE_BUILDER_API_v1'
_OWNER = '::GX::InteractiveCurveBuilder::'
_FIELDS = {
    'datasetIds': [],
    'variables': [('datasetId', 'canonical Dataset ID', True)],
    'familyValues': [('datasetId', 'canonical Dataset ID', True), ('familyId', 'canonical Variable ID', True)],
    'sourceRows': [('datasetId', 'canonical Dataset ID', True), ('xId', 'canonical Variable ID', True),
                   ('yId', 'canonical Variable ID', True), ('zId', 'optional Variable ID', False),
                   ('tId', 'optional Variable ID', False), ('familyId', 'optional Variable ID', False),
                   ('familyValue', 'literal family key', False), ('selectionId', 'canonical Selection ID', False),
                   ('options', 'exact member/family filter values; no callback', False)],
    'evaluate': [('rows', 'execution-owned canonical source token or token cell', True),
                 ('mode', '2d or 3d', True), ('method', 'existing Numeric interpolation/fit method', True),
                 ('degree', 'integer polynomial degree', False), ('samples', 'integer requested sample count', False),
                 ('parameterMode', 'variable or arc_length', False),
                 ('options', 'auto_order/reviewed booleans; no caller scientific arrays', False)],
    'publish': [('preview', 'execution-owned immutable preview token', True),
                ('datasetId', 'new canonical Dataset ID', True), ('displayName', 'optional display name', False)],
}
REGISTRATION = {
    'api_id': _API, 'api_version': 1,
    'provider_kind': 'module', 'provider_id': 'viewer.interactive_curve_builder',
    'documentation_ref': 'plugins/modules/viewer.interactive_curve_builder/MANUAL.md',
    'operations': {name: {
        'name': name, 'summary': 'Canonical Curve Builder owner: '+name,
        'host_command': _OWNER+name,
        'arguments': [{'name': n, 'kind': k, 'required': required} for n,k,required in fields],
        'argument_convention': ', '.join(n for n,_,_ in fields) or 'no arguments',
        'result_contract': 'Canonical IDs/values; sourceRows returns an execution-owned source_id and typed rows; evaluate returns an immutable preview_id and typed numerical arrays; publish returns canonical ID and source provenance. No host path or Tcl callback.',
    } for name,fields in _FIELDS.items()},
}


def _invalid(message):
    raise BridgeError('GXTXT:ScriptBridge:InvalidArguments', message)


def _state(host):
    return host.handles.setdefault('interactive_curve_builder', {'sources': {}, 'previews': {}})


def _identity(host, dataset):
    value = host.as_dict(host.call('::GX::curveSourceDatasetIdentity', host.session, dataset))
    return {key: str(value[key]) for key in ('dataset_id','sha256','schema_identity')}


def _guard(host, record):
    if str(host.call('::GX::interactiveDocumentSessionToken')) != record['session_token']:
        raise BridgeError('GXTXT:ScriptBridge:Ownership', 'Curve Builder handle belongs to another Session lifetime')
    for dataset, expected in record['identities'].items():
        if _identity(host, dataset) != expected:
            raise BridgeError('GXTXT:ScriptBridge:Ownership', 'Curve Builder canonical source changed; read sourceRows again')


def _require(host, kind, token):
    if not isinstance(token, str) or token not in _state(host)[kind]:
        _invalid('Unknown or foreign execution-owned Curve Builder '+kind+' token')
    record = _state(host)[kind][token]
    _guard(host, record)
    return record


def _strings(values):
    if any(not isinstance(value, str) for value in values):
        _invalid('Curve Builder identities and choices must be strings')


def _integer(value):
    if isinstance(value, bool) or not isinstance(value, (int,float)) or not math.isfinite(value) or int(value) != value:
        _invalid('Curve Builder degree/sample count must be an integer')
    return int(value)


def _booleans(options, allowed):
    if not isinstance(options, dict) or set(options)-set(allowed):
        _invalid('Unknown Curve Builder option; callbacks, paths and scientific arrays are not accepted')
    for key,value in options.items():
        if key.endswith('_enabled') or key in ('auto_order','reviewed'):
            if not isinstance(value, bool) and not (type(value) in (int,float) and value in (0,1)):
                _invalid('Curve Builder filter/order flags must be boolean')
        elif not isinstance(value, str):
            _invalid('Curve Builder exact member identity/value must be text')
    return dict(options)


def _rows(host, raw):
    result=[]
    for item in host.as_list(raw):
        row=host.as_dict(item)
        visible={key:str(value) for key,value in row.items()
                 if key not in ('filter_binding','x','y','z','t','row')}
        visible['row']=int(row['row'])
        for axis in ('x','y','z','t'):
            if axis in row:visible[axis]=float(row[axis])
        if 'filter_binding' in row:
            visible['filter_binding']={key:str(value) for key,value in host.as_dict(row['filter_binding']).items()}
        result.append(visible)
    return result


def invoke(host, operation, args):
    if operation not in _FIELDS:
        raise BridgeError('GXTXT:ScriptBridge:UnknownOperation', operation)
    required=sum(required for _,_,required in _FIELDS[operation])
    if not required <= len(args) <= len(_FIELDS[operation]):
        _invalid('Invalid Curve Builder argument count')
    host.call('::GX::modulePublicApiActivate', 'viewer.interactive_curve_builder', _API)
    if operation=='datasetIds':
        return [str(value) for value in host.as_list(host.call(_OWNER+operation))]
    if operation in ('variables','familyValues'):
        _strings(args)
        raw=host.call(_OWNER+operation,*args)
        if operation=='familyValues':return [str(value) for value in host.as_list(raw)]
        return {key:[str(value) for value in host.as_list(values)] for key,values in host.as_dict(raw).items()}
    if operation=='sourceRows':
        values=list(args)
        values.extend(['']*(8-len(values)))
        _strings(values[:8])
        options=_booleans(values[8] if len(values)>8 else {},
                          ('member_id','member_value','member_enabled','family_enabled'))
        # Nonempty options request the owner's existing payload/schema capture.
        # These explicit defaults equal its established absent-option behavior.
        options.setdefault('member_enabled',False)
        options.setdefault('family_enabled',bool(values[5] and values[6]))
        session_token=str(host.call('::GX::interactiveDocumentSessionToken'))
        identity=_identity(host,values[0])
        raw=host.call(_OWNER+'sourceRows',*values[:8],options)
        record={'rows':raw,'session_token':session_token,'identities':{values[0]:identity}}
        _guard(host,record)
        token='builder-source-'+uuid.uuid4().hex
        _state(host)['sources'][token]=record
        visible=_rows(host,raw)
        return {'source_id':token,'row_count':len(visible),'rows':visible}
    if operation=='evaluate':
        sources=args[0] if isinstance(args[0],list) else [args[0]]
        if not sources:_invalid('At least one execution-owned canonical source is required')
        records=[_require(host,'sources',token) for token in sources]
        _strings(args[1:3])
        degree=_integer(args[3] if len(args)>3 else 2)
        samples=_integer(args[4] if len(args)>4 else 101)
        parameter=args[5] if len(args)>5 else 'variable'
        _strings([parameter])
        options=_booleans(args[6] if len(args)>6 else {},('auto_order','reviewed'))
        options.setdefault('auto_order',False)
        raw_rows=[]
        identities={}
        for record in records:
            raw_rows.extend(host.as_list(record['rows']))
            identities.update(record['identities'])
        raw=host.call(_OWNER+'evaluate',raw_rows,args[1],args[2],degree,samples,parameter,options)
        record={'preview':raw,'session_token':records[0]['session_token'],'identities':identities}
        _guard(host,record)
        preview=host.as_dict(raw)
        token='builder-preview-'+uuid.uuid4().hex
        _state(host)['previews'][token]=record
        result={'preview_id':token,'mode':str(preview['mode']),'method':str(preview['method']),
                'degree':int(preview['degree']),'samples':int(preview['samples']),
                'parameter_mode':str(preview['parameter_mode']),'source_count':int(preview['source_count']),
                'units':{key:str(value) for key,value in host.as_dict(preview['units']).items()}}
        for axis in ('target','x','y','z'):
            if axis in preview:
                values=[float(value) for value in host.as_list(preview[axis])]
                result[axis]=NumericArray(values,[len(values),1])
        return result
    record=_require(host,'previews',args[0])
    _strings(args[1:])
    raw=host.call(_OWNER+'publish',record['preview'],*args[1:])
    _guard(host,record)
    published=host.as_dict(raw)
    return {'dataset_id':str(published['dataset_id']),
            'source_dataset_ids':[str(value) for value in host.as_list(published['source_dataset_ids'])],
            'source_rows':[str(value) for value in host.as_list(published['source_rows'])]}


def cleanup(host):
    host.handles.pop('interactive_curve_builder', None)
