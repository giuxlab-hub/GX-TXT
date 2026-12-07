"""Canonical producer-bound source discovery/preparation; existing science owns meaning."""
# SPDX-License-Identifier: GPL-3.0-or-later
from gxtxt_script_bridge_server import BridgeError
import hashlib

_OPERATIONS = ('sourceCapabilities',)
REGISTRATION = {
    'api_id': 'REPLICATE_VIEWER_API_v1', 'api_version': 1,
    'provider_kind': 'module', 'provider_id': 'viewer.replicate_curve_analysis',
    'documentation_ref': 'plugins/modules/viewer.replicate_curve_analysis/MANUAL.md',
    'operations': {name: {'name': name, 'summary': 'Read existing provider metadata: '+name,
        'arguments': [], 'argument_convention': 'no arguments',
        'result_contract': 'Typed inert public owner metadata; no GUI/scientific operation'}
        for name in _OPERATIONS},
}


def _metadata(host, operation, args):
    if operation not in _OPERATIONS:
        raise BridgeError('GXTXT:ScriptBridge:UnknownOperation', 'Unknown provider metadata operation')
    if args:
        raise BridgeError('GXTXT:ScriptBridge:InvalidArguments', 'Provider metadata takes no arguments')
    host.call('::GX::modulePublicApiActivate', 'viewer.replicate_curve_analysis', 'REPLICATE_VIEWER_API_v1')
    raw = host.call('::GX::ReplicateViewer::'+operation)
    source = host.as_dict(raw)
    result = {str(key): str(value) for key, value in source.items()
              if key not in ('operations', 'source_kinds', 'producer', 'api_version', 'page_rows_max', 'implicit_analysis')}
    result.update(api_version=int(source['api_version']), page_rows_max=int(source['page_rows_max']),
                  implicit_analysis=bool(int(source['implicit_analysis'])))
    for key in ('operations', 'source_kinds'):
        result[key] = [str(item) for item in host.as_list(source[key])]
    producer = host.as_dict(source['producer'])
    result['producer'] = {key: str(producer[key]) for key in ('module_id', 'version', 'activation')}
    result['producer'].update(declared=bool(int(producer['declared'])), enabled=bool(int(producer['enabled'])),
                              missing_apis=[str(item) for item in host.as_list(producer['missing_apis'])])
    return result


_FIELDS={
 'describeDigitizerSource':[('datasetId','canonical actual Digitizer Dataset ID',True),('options','bounded start/count/first revision/Session expectations',False)],
 'prepareDigitizerTrace':[('datasetId','canonical actual Digitizer Dataset ID',True),('selection','actual curve/calibration joint selection struct',True),
  ('identities','explicit scientific identity declarations and additional predicates',True),('expectation','exact source_revision/source_identity/session_token struct',True)],
}
REGISTRATION['operations'].update({name:{'name':name,'summary':'Existing canonical Replicate source owner: '+name,
 'host_command':'::GX::ReplicateViewer::'+name,'arguments':[{'name':key,'kind':kind,'required':required}for key,kind,required in fields],
 'argument_convention':', '.join(key for key,_,_ in fields),
 'result_contract':'Typed actual producer/calibration/source identity, bounded page/joint groups or immutable source-bound trace preparation. Original source/revision/Session and accepted published calibration guards remain; no caller arrays, callback, path, independence/covariance inference, Job submission or publication. scientific_preflight remains required.'}for name,fields in _FIELDS.items()})

def _invalid(message):raise BridgeError('GXTXT:ScriptBridge:InvalidArguments',message)

class _TypedHost:
 # Tcl list-valued opaque source tokens must retain their exact Tcl spelling,
 # never Python tuple repr. The existing native codec still owns all shapes.
 def __init__(self,host):self.host=host
 def as_list(self,raw):
  parts=self.host.as_list(raw)
  if len(parts)==2 and str(parts[0])in('text','int','real','bool'):
   parts[1]=self.host.tcl.call('format','%s',parts[1])
  return parts
 def as_dict(self,raw):return self.host.as_dict(raw)

def _stamp(value):return 'source-stamp-sha256:'+hashlib.sha256(value.encode('utf-8')).hexdigest()

def _project_stamps(value):
 if isinstance(value,dict):return {key:_stamp(item)if key in('source_revision','session_token')else _project_stamps(item)for key,item in value.items()}
 if isinstance(value,list):return [_project_stamps(item)for item in value]
 return value

def _expectations(host,operation,dataset,args):
 index=1 if operation=='describeDigitizerSource'else 3
 if len(args)<=index:return args
 result=list(args);expected=dict(args[index])
 for key,command in ((('expected_revision'if operation=='describeDigitizerSource'else 'source_revision'),'::GX::datasetRevisionToken'),(('expected_session_token'if operation=='describeDigitizerSource'else 'session_token'),'::GX::interactiveDocumentSessionToken')):
  if key not in expected:continue
  raw=host.call(command,*([dataset]if command.endswith('datasetRevisionToken')else []))
  text=host.tcl.call('format','%s',raw)
  if expected[key]!=_stamp(text):raise BridgeError('GXTXT:ScriptBridge:SourceChanged','Current canonical source or Session stamp differs; resolve the source again')
  expected[key]=text
 result[index]=expected
 return result

def _node(node):
 kind,value=node['kind'],node['value']
 if kind=='object':return {key:_node(v)for key,v in value.items()}
 if kind=='array':return [_node(v)for v in value]
 if kind=='int':return int(value)
 if kind=='real':return float(value)
 if kind=='bool':return bool(int(value))
 if kind=='null':return None
 return value

def _response(host,operation,raw):
 # Load the actual existing provider codec, never a second source model or
 # scientific schema registry. Its nested trace/binding/descriptor shapes own
 # every calibration, unit, filter and coordinate-context field annotation.
 host.call('::GX::_workspaceProvider','replicate_consensus')
 registry=host.tcl.getvar('::GX::WorkspaceScientificCodec::shapes')
 binding=host.tcl.call('dict','get',registry,'replicate_source_binding')
 parts=host.as_list(binding);fields=host.as_dict(parts[1])
 if operation=='prepareDigitizerTrace':
  shape=['record',{'schema':'text','trace':['named','replicate_trace'],'source_descriptor':['named','curve_descriptor'],
   'source_binding':['named','replicate_source_binding'],'qualifications':['array','text'],'scientific_preflight':'text'}]
 else:
  group=['record',{'selection':['record',{'curve_key':'text','calibration_key':'text'}],'curve_key':'text','curve_name':'text',
   'calibration_key':'text','calibration_name':'text','page_row_count':'int','labels_vary_within_page':'bool','label_policy':'text'}]
  shape=['record',{'schema':'text','api_id':'text','api_version':'int','dataset_id':'text','source_revision':'text','session_token':'text',
   'source_identity':fields['source_identity'],'columns':['map','text'],'grouping_roles':['array','text'],'publication_calibration_mode':'text',
   'publication':fields['publication'],'order_scope':'text','groups':['array',group],'calibration':fields['calibration_identity'],
   'uncertainty':fields['uncertainty'],'total_rows':'int','start':'int','requested_count':'int','page_count':'int','consumed_rows':'int',
   'next_start':'text','enumeration_complete':'bool','qualifications':['array','text']}]
 typed=host.call('::GX::nativeWorkspaceEncode',shape,raw)
 result=_node(host.modules['NATIVE_WORKSPACE_API_v1'].from_tcl(_TypedHost(host),typed))
 if operation=='describeDigitizerSource':result['next_start']=int(result['next_start'])if result['next_start']else None
 return _project_stamps(result)

def invoke(host,operation,args):
 if operation in _OPERATIONS:return _metadata(host,operation,args)
 if operation not in _FIELDS:raise BridgeError('GXTXT:ScriptBridge:UnknownOperation',operation)
 fields=_FIELDS[operation]
 if not sum(required for _,_,required in fields)<=len(args)<=len(fields)or not isinstance(args[0],str)or any(not isinstance(v,dict)for v in args[1:]):
  _invalid('Replicate source operations require a canonical Dataset ID and their declared closed structs')
 host.call('::GX::modulePublicApiActivate','viewer.replicate_curve_analysis','REPLICATE_VIEWER_API_v1')
 raw=host.call('::GX::ReplicateViewer::'+operation,*_expectations(host,operation,args[0],args))
 return _response(host,operation,raw)


from gxtxt_script_values_v1 import descriptor as _value_descriptor, invoke as _whole_value
for _name, _field, _command in (
        ('historyValidate', 'record', '::GX::ReplicateViewer::historyValidate'),
        ('validate', 'payload', '::GX::ReplicateWorkspace::validate')):
    REGISTRATION['operations'][_name] = _value_descriptor(
        _name, [_field], 'Original integer 1 or exact original weak identity/format predicate error; no stronger scientific validation')
    REGISTRATION['operations'][_name]['host_command'] = _command
_previous_predicate_invoke = invoke

def invoke(host, operation, args):
    if operation in ('historyValidate', 'validate'):
        if operation == 'historyValidate':
            host.call('::GX::modulePublicApiActivate', 'viewer.replicate_curve_analysis', 'REPLICATE_VIEWER_API_v1')
        else:
            host.call('::GX::sessionWorkspaceProviderDiscover', 'viewer.replicate_curve_analysis')
            host.call('::GX::_workspaceProvider', 'replicate_consensus')
        return _whole_value(host, 'REPLICATE_VIEWER_API_v1', operation, args)
    return _previous_predicate_invoke(host, operation, args)
