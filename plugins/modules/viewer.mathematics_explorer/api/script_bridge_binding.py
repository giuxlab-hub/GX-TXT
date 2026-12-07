"""Existing Mathematics/Numeric/Workspace owners with immutable result publication."""
# SPDX-License-Identifier: GPL-3.0-or-later
from gxtxt_script_bridge_server import BridgeError, NumericArray
import math
import json
import uuid
from numbers import Real

# New inert owner facets are appended below; existing operation descriptors and
# executable paths retain their original definitions.

_OPERATIONS = ('initialState', 'initialState2', 'presets')
REGISTRATION = {
    'api_id': 'MATHEMATICS_EXPLORER_API_v1', 'api_version': 1,
    'provider_kind': 'module', 'provider_id': 'viewer.mathematics_explorer',
    'documentation_ref': 'plugins/modules/viewer.mathematics_explorer/docs/USER_GUIDE.md',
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
    host.call('::GX::modulePublicApiActivate', 'viewer.mathematics_explorer', 'MATHEMATICS_EXPLORER_API_v1')
    raw = host.call('::GX::MathematicsExplorer::'+operation)
    if operation == 'presets':
        return {str(key): str(value) for key, value in host.as_dict(raw).items()}
    if operation == 'initialState2':
        return _visible_state(host, raw)
    source = host.as_dict(raw)
    result = {key: str(source[key]) for key in ('title', 'output_unit')}
    result.update(schema=int(source['schema']), xmin=float(source['xmin']), xmax=float(source['xmax']),
                  samples=int(source['samples']), derivative=bool(int(source['derivative'])))
    result['symbol_units'] = {str(key): str(value) for key, value in host.as_dict(source['symbol_units']).items()}
    result['parameters'] = {str(key): float(value) for key, value in host.as_dict(source['parameters']).items()}
    result['view_axes'] = {str(key): host.normalize(value) for key, value in host.as_dict(source['view_axes']).items()}
    result['functions'] = []
    for item in host.as_list(source['functions']):
        fields = host.as_dict(item)
        result['functions'].append({**{key: str(fields[key]) for key in ('id', 'label', 'preset', 'expression')},
                                    'enabled': bool(int(fields['enabled']))})
    return result


_OWNER='::GX::MathematicsExplorer::'
_FIELDS={
 'validateState':[('state',True)],
 'evaluateExpression':[('expression',True),('x',True),('parameters',True),('units',True),('outputUnit',True)],
 'analyzeFirst':[('state',True),('mode',True)],'calculate':[('state',True)],
 'integralOfFirst':[('computed_id',True)],'integralOfSelected':[('computed_id',True)],'sessionToken':[],
 'analyzeSelected':[('state',True),('mode',True),('otherFunction',False),('minimum',False),('maximum',False)],
 'saveDocument':[('state',True),('currentId',True),('sessionToken',True),('expected_receipt_id',False)],
 'readDocument':[('id',True),('sessionToken',True)],'listDocuments':[],
 'saveWorkspace':[('state',True),('expected_receipt_id',True),('sessionToken',True),('name',False)],
 'publishComputed':[('state',True),('computed_id',True),('document_receipt_id',True),('sessionToken',True),('outputId',True)],
 'publishGraph':[('state',True),('computed_id',True),('document_receipt_id',True),('sessionToken',True),('datasetId',True)],
}
REGISTRATION['operations'].update({name:{'name':name,'summary':'Shared Mathematics Explorer owner: '+name,
 'host_command':_OWNER+name,'arguments':[{'name':field,'kind':'closed mathematical state, execution-owned result/receipt, or explicit scalar','required':required}for field,required in fields],
 'argument_convention':', '.join(field for field,_ in fields)or'no arguments',
 'result_contract':'Actual shared Numeric values/units or canonical Workspace/Plot identities. calculate returns immutable execution-owned computed_id; read/saveWorkspace returns opaque receipt_id. Updates/publication require that held receipt, exact Session and unchanged canonical model/revision. No caller-computed publication arrays, Tcl variable/callback or host path.'}
 for name,fields in _FIELDS.items()})


def _invalid(message):raise BridgeError('GXTXT:ScriptBridge:InvalidArguments',message)
def _text(host,value):return str(host.tcl.call('format','%s',value))
def _session(host):return _text(host,host.call(_OWNER+'sessionToken'))

def _handles(host):
 session=_session(host);state=host.handles.setdefault('mathematics_explorer',{'session':session,'computed':{},'documents':{}})
 if state['session']!=session:
  state={'session':session,'computed':{},'documents':{}};host.handles['mathematics_explorer']=state
 return state

def _put(host,kind,record):
 records=_handles(host)[kind]
 if len(records)>=128:records.pop(next(iter(records)))
 token='mathematics-'+kind+'-'+uuid.uuid4().hex;records[token]=record
 return token

def _require(host,kind,token):
 if not isinstance(token,str)or token not in _handles(host)[kind]:_invalid('Unknown/foreign execution-owned Mathematics '+kind+' token')
 return _handles(host)[kind][token]

def _graph(host,state):
 return host.call(_OWNER+'workspaceEncode',state)

def _calculation_graph(host,state):
 if int(host.as_dict(state)['schema'])==2:
  state=host.tcl.call('dict','replace',state,'view_axes','')
 return _graph(host,state)

def _equivalent(host,left,right):
 return bool(host.tcl.getboolean(host.call('::GX::workspaceNative','typed_equivalent',left,right)))

def _state(host,state):
 if not isinstance(state,dict):_invalid('Mathematics state must be a closed struct')
 raw=host.call(_OWNER+'validateState',state)
 # The actual provider shape, rather than an adapter schema or parser, owns
 # all nested state fields and their scalar/array annotations.
 _graph(host,raw)
 return raw

def _node(node):
 kind,value=node['kind'],node['value']
 if kind=='object':return {key:_node(v)for key,v in value.items()}
 if kind=='array':return [_node(v)for v in value]
 if kind=='int':return int(value)
 if kind=='real':return float(value)
 if kind=='bool':return bool(int(value))
 if kind=='null':return None
 return value

def _typed_json(host, node):
 text=_text(host,host.call('::GX::nativeWorkspaceJsonEncode',node))
 if len(text.encode('utf-8'))>33554432:_invalid('Mathematical typed result exceeds 32 MiB')
 return json.loads(text)

def _visible_state(host,raw):
 return _typed_json(host,_graph(host,raw))

def _stamp(host,record):
 row=host.as_dict(record)
 return {key:_text(host,row[key])for key in('id','generation','revision','sha256','module_id','provider_id','format','format_version')}

def _read(host,document,session):
 variable='__gxtxt_mathematics_receipt_'+uuid.uuid4().hex
 try:
  state=host.call(_OWNER+'readDocument',document,session,variable)
  record=host.tcl.getvar(variable)
  return state,record
 finally:host.tcl.call('unset','-nocomplain',variable)

def _guard_document(host,record):
 current=host.call('::GX::interactiveDocumentRead',record['stamp']['id'])
 if record['session']!=_session(host)or _stamp(host,current)!=record['stamp']:
  raise BridgeError('GXTXT:ScriptBridge:Ownership','Mathematical Document changed; read current source and calculate again')
 return current

def _document(host,state,raw):
 record={'raw':raw,'state':state,'stamp':_stamp(host,raw),'session':_session(host)}
 token=_put(host,'documents',record);row=host.as_dict(raw)
 result={key:_text(host,row[key])for key in('id','generation','sha256','module_id','provider_id','format','format_version')}
 result.update(revision=int(row['revision']),receipt_id=token,session_token=record['session'])
 return result

def _vector(host,value):
 values=[float(v)for v in host.as_list(value)];return NumericArray(values,[len(values),1])

def _typed_owner(host, command, raw):
 return _typed_json(host,host.call(_OWNER+command,raw))

def _computed(host,raw,token):
 row=host.as_dict(raw)
 if str(row.get('schema',''))=='2':
  result=_typed_owner(host,'computedEncode2',raw)
  result['computed_id']=token
  for segment in result['segments']:
   for field in ('x','values'):
    values=segment[field];segment[field]=NumericArray(values,[len(values),1])
  return result
 return {'computed_id':token,'x':_vector(host,row['x']),
 'outputs':{key:_vector(host,value)for key,value in host.as_dict(row['outputs']).items()},
 'output_units':{key:_text(host,value)for key,value in host.as_dict(row['output_units']).items()},
 'series':[{'id':_text(host,host.as_dict(value)['id']),'label':_text(host,host.as_dict(value)['label']),
            'unit':_text(host,host.as_dict(value)['unit']),'values':_vector(host,host.as_dict(value)['values'])}for value in host.as_list(row['series'])]}

class _TypedHost:
 # Numeric's existing typed adapter builds temporary Python dictionaries for
 # cell nodes. Accept those transport containers without Tcl string inference.
 def __init__(self,host):self.host=host
 def __getattr__(self,name):return getattr(self.host,name)
 def as_dict(self,value):return value if isinstance(value,dict)else self.host.as_dict(value)

def _numeric(host,raw):
 return host.modules['NUMERIC_API_v1']._adapt(_TypedHost(host),raw,host.as_dict(host.call('::GX::NumericAPIv1::resultTypes')))

def _schema1_graph(host,payload,computed,document,session,dataset):
 # Record the original writer's committed receipt even if the Graph phase
 # fails. A requested ID or a pre-existing Dataset is never a receipt.
 variable='__gxtxt_mathematics_graph_receipt_'+uuid.uuid4().hex
 try:
  return host.call(_OWNER+'_publishGraphSchema1WithReceipt',payload,computed,document,session,dataset,variable)
 finally:
  try:
   if host.tcl.call('info','exists',variable):
    row=host.as_dict(host.tcl.getvar(variable))
    if row:
     host.record_publications({key:_text(host,row[key])for key in('dataset_id','sha256','storage_provider')})
  finally:host.tcl.call('unset','-nocomplain',variable)

def invoke(host,operation,args):
 if operation in _OPERATIONS:return _metadata(host,operation,args)
 if operation not in _FIELDS:raise BridgeError('GXTXT:ScriptBridge:UnknownOperation',operation)
 fields=_FIELDS[operation]
 if not sum(required for _,required in fields)<=len(args)<=len(fields):_invalid('Invalid Mathematics argument count')
 host.call('::GX::modulePublicApiActivate','viewer.mathematics_explorer','MATHEMATICS_EXPLORER_API_v1')
 if operation=='sessionToken':return _session(host)
 if operation=='listDocuments':
  result=[]
  for raw in host.as_list(host.call(_OWNER+operation)):
   row=host.as_dict(raw);item={key:_text(host,row[key])for key in('id','name','generation','module_id','provider_id','format','format_version','sha256')if key in row}
   for key in('revision','durable_revision','size_bytes'):
    if key in row:item[key]=int(row[key])
   result.append(item)
  return result
 if operation=='evaluateExpression':
  if not isinstance(args[0],str)or not all(isinstance(v,dict)for v in args[2:4])or not isinstance(args[4],str):_invalid('Expression requires text, numeric x and explicit parameter/unit maps')
  values=args[1].values if isinstance(args[1],NumericArray)else args[1]
  if not isinstance(values,(list,tuple))and not isinstance(args[1],NumericArray):_invalid('Expression x must be a numerical vector')
  if any(isinstance(v,bool)or not isinstance(v,Real)or not math.isfinite(v)for v in values):_invalid('Expression x values must be finite real numbers')
  host.call(_OWNER+'activateNumerics');raw=host.call(_OWNER+operation,args[0],args[1],*args[2:])
  return _numeric(host,raw)
 if operation in('validateState','calculate','analyzeFirst','analyzeSelected'):
  state=_state(host,args[0])
  if operation=='validateState':return _visible_state(host,state)
  if operation in('analyzeFirst','analyzeSelected'):
   if not isinstance(args[1],str):_invalid('Mathematical analysis mode must be text')
   raw=host.call(_OWNER+operation,state,*args[1:])
   if int(host.as_dict(state)['schema'])==2:
    result=[]
    for value in host.as_list(raw):
     item=host.as_dict(value)
     result.append({'function_id':_text(host,item['function_id']),'branch_id':_text(host,item['branch_id']),
      'partner_function':_text(host,item['partner_function']),'interval':[float(v)for v in host.as_list(item['interval'])],
      'domain_policy':_text(host,item['domain_policy']),'result':host.modules['NUMERIC_API_v1']._adapt(
       _TypedHost(host),item['result'],host.as_dict(item['result_types']),
       cell_shapes=host.as_dict(item['result_cell_shapes']),array_shapes=host.as_dict(item['result_array_shapes']))})
    return result
   return _numeric(host,raw)
  session=_session(host);raw=host.call(_OWNER+operation,state)
  if _session(host)!=session:raise BridgeError('GXTXT:ScriptBridge:Ownership','Session changed during mathematical calculation')
  token=_put(host,'computed',{'raw':raw,'state_graph':_calculation_graph(host,state),'session':session})
  return _computed(host,raw,token)
 if operation in('integralOfFirst','integralOfSelected'):
  record=_require(host,'computed',args[0])
  if str(host.as_dict(record['raw']).get('schema',''))=='2':
   value=_typed_owner(host,'integralEncode2',record['raw'])
  else:
   value=float(host.call(_OWNER+'integralOfFirst',record['raw']))
  if record['session']!=_session(host):raise BridgeError('GXTXT:ScriptBridge:Ownership','Session changed during mathematical integration')
  return value
 if operation=='readDocument':
  if any(not isinstance(v,str)for v in args):_invalid('Canonical Document ID and Session token must be text')
  state,raw=_read(host,*args);result=_document(host,state,raw);result['state']=_visible_state(host,state);return result
 if operation in('saveDocument','saveWorkspace'):
  state=_state(host,args[0])
  if any(not isinstance(v,str)for v in args[1:]):_invalid('Save uses text identities and an execution-owned expected receipt')
  if operation=='saveDocument':
   expected=args[3]if len(args)>3 else''
   held=_require(host,'documents',expected)if expected else None
   if held:_guard_document(host,held)
   document=_text(host,host.call(_OWNER+operation,state,args[1],args[2],held['raw']if held else''))
   # Re-read through the same owner to establish actual durable/source identity.
   _read(host,document,args[2]);return document
  held=_require(host,'documents',args[1])if args[1]else None
  if held:_guard_document(host,held)
  saved=host.as_dict(host.call(_OWNER+operation,state,held['raw']if held else'',args[2],*args[3:]))
  actual_state,raw=_read(host,_text(host,saved['id']),args[2]);return _document(host,actual_state,raw)
 # Publication accepts retained shared-owner calculation and a held canonical
 # Document receipt. Caller arrays/derived outputs never become authority.
 state=_state(host,args[0]);computed=_require(host,'computed',args[1]);held=_require(host,'documents',args[2])
 if any(not isinstance(v,str)for v in args[3:]):_invalid('Publication Session and output identity must be text')
 actual=_guard_document(host,held);payload=host.as_dict(actual)['payload']
 if args[3]!=computed['session']or args[3]!=held['session']or not _equivalent(host,_calculation_graph(host,state),computed['state_graph'])or not _equivalent(host,_calculation_graph(host,payload),computed['state_graph']):
  raise BridgeError('GXTXT:ScriptBridge:Ownership','Calculated model, saved canonical Document and Session must agree exactly')
 # Native Workspace reads add owner metadata. Pass that actual source payload
 # to its unchanged equality guard; no caller metadata can supply authority.
 if operation=='publishGraph' and int(host.as_dict(payload)['schema'])==1:
  raw=_schema1_graph(host,payload,computed['raw'],held['stamp']['id'],args[3],args[4])
 else:
  raw=host.call(_OWNER+operation,payload,computed['raw'],held['stamp']['id'],args[3],args[4])
 _guard_document(host,held)
 if str(host.as_dict(raw).get('schema',''))=='2':
  result=_typed_owner(host,'publicationEncode2',raw)
  for dataset in result['datasets']:
   host.record_publications({key:dataset[key]for key in('dataset_id','sha256','storage_provider')})
  if operation=='publishGraph':host.persist_manifest('mathematics_publish_graph')
  return result
 if operation=='publishGraph':
  host.persist_manifest('mathematics_publish_graph')
  return {'dataset_id':args[4],'graph_ref':{key:_text(host,value)for key,value in host.as_dict(raw).items()}}
 row=host.as_dict(raw)
 result={key:_text(host,row[key])for key in('dataset_id','sha256','storage_provider')}
 return host.record_publications(result)

def cleanup(host):host.handles.pop('mathematics_explorer',None)


# Value-only facets of the same descriptor-admitted module. The original Tcl
# lexer/parser/finite validator remain the sole owners of accepted input and
# errors. These operations neither evaluate a formula nor acquire a GUI owner.
_INERT_FIELDS = {'finiteNumber': ('value', 'label'),
                 'tokenize': ('expression',), 'parseExpression': ('source',)}
REGISTRATION['operations'].update({name: {
    'name': name, 'summary': 'Call the original inert Mathematics owner: ' + name,
    'host_command': _OWNER + name,
    'arguments': [{'name': field, 'kind': 'string', 'required': True} for field in fields],
    'argument_convention': ', '.join(fields),
    'result_contract': ('finite double or original labelled owner error' if name == 'finiteNumber' else
                        'ordered two-text token cells, including the original end/empty token' if name == 'tokenize' else
                        'inert tagged AST cells; constant payloads are doubles, other scalar payloads text'),
} for name, fields in _INERT_FIELDS.items()})


def _inert_ast(host, raw, depth=0):
    """Transport the owner's tagged list; no parsing or mathematical evaluation."""
    if depth > 64:
        raise BridgeError('GXTXT:ScriptBridge:RemoteError', 'Original AST exceeds transport depth')
    parts = host.as_list(raw)
    if not parts:
        raise BridgeError('GXTXT:ScriptBridge:RemoteError', 'Original AST node is empty')
    tag = _text(host, parts[0])
    arities = {'constant': 2, 'symbol': 2, 'function': 3, 'unary': 3, 'binary': 4}
    if tag not in arities or len(parts) != arities[tag]:
        raise BridgeError('GXTXT:ScriptBridge:RemoteError', 'Original AST tag/arity changed')
    if tag == 'constant':
        return [tag, float(parts[1])]
    if tag == 'symbol':
        return [tag, _text(host, parts[1])]
    return [tag, _text(host, parts[1]), *[_inert_ast(host, part, depth + 1) for part in parts[2:]]]


_established_invoke = invoke


def invoke(host, operation, args):
    if operation not in _INERT_FIELDS:
        return _established_invoke(host, operation, args)
    if len(args) != len(_INERT_FIELDS[operation]) or any(not isinstance(value, str) for value in args):
        _invalid('Inert Mathematics operation requires its exact text arguments')
    if any(len(value.encode('utf-8')) > 1048576 for value in args):
        _invalid('Inert Mathematics text exceeds the 1 MiB transport bound')
    host.call('::GX::modulePublicApiActivate', 'viewer.mathematics_explorer', 'MATHEMATICS_EXPLORER_API_v1')
    raw = host.call(_OWNER + operation, *args)
    if operation == 'finiteNumber':
        return float(raw)
    if operation == 'parseExpression':
        return _inert_ast(host, raw)
    result = []
    for token in host.as_list(raw):
        parts = host.as_list(token)
        if len(parts) != 2:
            raise BridgeError('GXTXT:ScriptBridge:RemoteError', 'Original token pair shape changed')
        result.append([_text(host, value) for value in parts])
    return result


from gxtxt_script_values_v1 import descriptor as _value_descriptor, invoke as _whole_value
REGISTRATION['operations']['nativeModel'] = _value_descriptor(
    'nativeModel', ['state', 'computed'], 'Complete original model as opaque whole TclValue, including nonfinite sentinels; no rendering/publication')
REGISTRATION['operations']['nativeModel']['host_command'] = _OWNER + 'nativeModel'
_previous_model_invoke = invoke

_PLAN = 'planPiecewiseGraph'
_FUNCTION_API = 'MATHEMATICAL_MODEL_PROVIDER_API_v1'
_READ = 'read_dataset_function'
_GRID_MODULE = 'gxtxt_piecewise_graph_grid_v1'
_GRID_SHA256 = '3a317d6de3f90da1152e376e62aa0600fae98984f6206bd5971a48529ffbf248'
REGISTRATION['operations'][_PLAN] = dict(
    name=_PLAN,
    summary='Plan separate graph samples for the connected intervals of a stored piecewise Function',
    arguments=[dict(name='dataset_id',kind='canonical Function Dataset ID',required=True),
               dict(name='maximum_samples',kind='positive integer within the stored allowance',required=True),
               dict(name='window',kind='optional structure with finite lower and upper coordinate values',required=False)],
    result_contract='Original admitted Function read and JSON graph plan with ordered intervals and finite binary64 coordinates.',
    unit_behavior='Uses the original stored coordinate Unit and its complete Unit Registry context.')

_PUBLICATION_MODULE = 'gxtxt_piecewise_graph_publication_v1'
_PUBLICATION_SHA256 = '69ecb79180606293b407be3d9f2d2a184ef5da9f3b13d30e6b6319f258a52450'
_PUBLISH_PIECEWISE = 'publishPiecewiseGraph'
REGISTRATION['operations'][_PUBLISH_PIECEWISE] = dict(
    name=_PUBLISH_PIECEWISE, summary='Evaluate and publish a sampled graph of a stored piecewise Function',
    arguments=[*REGISTRATION['operations'][_PLAN]['arguments'][:2],
               dict(name='options',kind='output_id, title, expected_dataset_revision and optional window',required=True)],
    result_contract='Create-only Dataset batch, followed by a native Graph Variant. A later Graph failure identifies committed Datasets and any created Graph.',
    unit_behavior=REGISTRATION['operations'][_PLAN]['unit_behavior'])


_FINITE_TERM_GRAPH = 'publishFiniteTermsGraph'
_FINITE_TERM_GRAPH_MODULE = 'gxtxt_finite_terms_graph_v1'
_FINITE_TERM_GRAPH_SHA256 = '92b84681c656ad15bbb179f84f57bcd5b8d21055698d0c77d2da325315f16f80'
REGISTRATION['operations'][_FINITE_TERM_GRAPH] = dict(
    name=_FINITE_TERM_GRAPH, summary='Publish selected terms as a canonical Graph overlay',
    arguments=[dict(name=name,kind=kind,required=True) for name,kind in (
        ('dataset_id','stored finite Function Dataset'),('query_values','ordered binary64 coordinates'),
        ('selection','ordered indices and coordinate_unit'),
        ('options','output prefix, title and exact expected Dataset revision'))],
    result_contract='Create-only sampled Datasets in selection order and one native Graph Variant, or a bounded stage error.',
    unit_behavior='Original coordinate and response Units. Scatter displays only actual sampled points.')

_SURFACE_GRAPH = 'publishSurfaceGraph'
_SURFACE_GRAPH_MODULE = 'gxtxt_physical_surface_graph_v1'
_SURFACE_GRAPH_SHA256 = 'dadb7289b12e141e763d9d20d79765095e3620af00734557237aa98bd4e8aa93'
REGISTRATION['operations'][_SURFACE_GRAPH] = dict(
    name=_SURFACE_GRAPH, summary='Publish a physical Function grid as a canonical Dataset and native 3D Graph',
    arguments=[dict(name='dataset_id', kind='stored physical Function Dataset ID', required=True),
               dict(name='request', kind='ordered x and y coordinates for a grid_yx request', required=True),
               dict(name='options', kind='output_id, title, expected_dataset_revision, optional style and contour_levels for contour3', required=True)],
    result_contract='Committed Dataset and native Graph identities, render status and any late error.',
    unit_behavior='Preserve the physical units of both coordinates and the sampled Function response.')


_CASCADE = 'composeContinuousCascade'
REGISTRATION['operations'][_CASCADE] = dict(
    name=_CASCADE,
    summary='Compose two ordered dimensionless continuous transfer stages with ideal unilateral coupling',
    arguments=[dict(name=name, kind='structure with real numerator and denominator coefficient vectors',
                    required=True) for name in ('stage_a', 'stage_b')],
    argument_convention='Descending powers of s in inverse seconds. Each stage is proper and at most second order.',
    result_contract='Original ordered stages, unreduced binary64 coefficient products, zero status and relative degree when defined.',
    unit_behavior='Continuous SISO ratios and combined response are dimensionless. No common factors are cancelled.')

_PARALLEL = 'composeContinuousParallel'
REGISTRATION['operations'][_PARALLEL] = dict(
    name=_PARALLEL, summary='Add or subtract the outputs of two continuous transfer stages with the same input',
    arguments=[dict(name=name, kind='structure with real numerator and denominator coefficient vectors', required=True)
               for name in ('stage_a', 'stage_b')] +
              [dict(name='operation', kind='add or subtract', required=True)],
    argument_convention='Ordered A+B or A-B, descending powers of s in inverse seconds. Each stage must be proper and at most second order.',
    result_contract='Original ordered stages, unreduced denominator, combined and effective numerators, operation sign and degree.',
    unit_behavior='Ideal common input and compatible dimensionless output ratios, SI time in seconds. Both original stage domains apply.')


_QUOTIENT = 'composeContinuousQuotient'
REGISTRATION['operations'][_QUOTIENT] = dict(
    name=_QUOTIENT, summary='Divide the continuous frequency response of stage A by that of stage B',
    arguments=REGISTRATION['operations'][_CASCADE]['arguments'],
    argument_convention=REGISTRATION['operations'][_CASCADE]['argument_convention'],
    result_contract='Ordered stages and unreduced cross-products. Relative degree can be negative. Both original denominators and the divisor numerator must be nonzero at evaluation.',
    unit_behavior='Dimensionless SISO response ratio with both stages expressed in SI time.')


def _cascade_vector(value, field):
    shape = getattr(value, 'shape', None)
    if shape is not None and (len(shape) not in (1, 2) or (len(shape) == 2 and 1 not in shape)):
        _invalid(f'{field} must be a row, column or scalar.')
    if isinstance(value, NumericArray):
        if value.dtype not in ('float64', 'float32', 'int64', 'int32', 'int16', 'int8',
                                       'uint64', 'uint32', 'uint16', 'uint8'):
            _invalid(f'{field} must be a real coefficient vector.')
        value = value.values.tolist()
    elif isinstance(value, Real):
        value = [value]
    if not isinstance(value, (list, tuple)) or not 1 <= len(value) <= 3:
        _invalid(f'{field} needs one to three coefficients in descending powers of s.')
    numbers = []
    for number in value:
        if isinstance(number, bool) or not isinstance(number, Real):
            _invalid(f'{field} requires finite real coefficients.')
        try:
            stored = float(number)
        except OverflowError:
            _invalid(f'{field} exceeds the binary64 coefficient range.')
        if not math.isfinite(stored) or stored != number:
            _invalid(f'{field} requires coefficients representable as finite binary64 values.')
        numbers.append(stored)
    return numbers


def _cascade_stage(stage, name):
    if not isinstance(stage, dict) or set(stage) != {'numerator', 'denominator'}:
        _invalid(f'{name} requires numerator and denominator coefficient vectors.')
    numerator = _cascade_vector(stage['numerator'], name + ' numerator')
    denominator = _cascade_vector(stage['denominator'], name + ' denominator')
    if denominator[0] == 0:
        _invalid(f'{name} requires a nonzero leading denominator coefficient.')
    effective = next((numerator[i:] for i, x in enumerate(numerator) if x != 0), [0.0])
    if len(effective) > len(denominator):
        _invalid(f'{name} must be a proper transfer function.')
    return numerator, denominator, effective


def _cascade_product(host, first, second):
    from fractions import Fraction

    def signal_vector(items):
        shape = [len(items), 1]
        return dict(kind='array', shape=shape, real=NumericArray(items, shape))

    calculated = host.invoke_registered('SIGNAL_API_v1', 'convolution.linear',
                                        [signal_vector(first), signal_vector(second), {'kind': 'empty'}])
    def components(key):
        data = calculated[key]
        return data.values.tolist() if isinstance(data, NumericArray) else [data]

    real = components('value_real')
    imag = components('value_imaginary')
    length = len(first) + len(second) - 1
    if len(real) != length or len(imag) != length or any(imag):
        _invalid('Signal returned an unexpected real polynomial product.')
    # Compare the admitted binary64 coefficients with exact products of the input
    # doubles. Cancellation and underflow must not silently change a zero or sign.
    for power, coefficient in enumerate(real):
        exact = sum(Fraction(a) * Fraction(second[power-i]) for i, a in enumerate(first)
                    if 0 <= power-i < len(second))
        if (not math.isfinite(coefficient) or (coefficient == 0) != (exact == 0)
                or (coefficient < 0) != (exact < 0)
                or abs(Fraction(coefficient) - exact) > 4 * Fraction(math.ulp(coefficient))):
            _invalid('The cascade coefficient product loses precision or exceeds the finite binary64 range.')
    return real


def _compose_cascade(host, args):
    if len(args) != 2:
        _invalid('Supply two ordered continuous transfer stages.')
    a, da, na = _cascade_stage(args[0], 'Stage A')
    b, db, nb = _cascade_stage(args[1], 'Stage B')
    numerator = _cascade_product(host, na, nb)
    denominator = _cascade_product(host, da, db)
    if not any(numerator):
        numerator = [0.0]
    def vector(items):
        return NumericArray(items, [len(items), 1])
    result = dict(stage_a=dict(numerator=vector(a), denominator=vector(da)),
                  stage_b=dict(numerator=vector(b), denominator=vector(db)),
                  numerator=vector(numerator), denominator=vector(denominator),
                  zero_function=not any(numerator), domain='continuous', transfer_unit='1',
                  laplace_variable_unit='1/s', power_order='descending',
                  composition='ideal_unilateral_cascade', coefficient_owner='SIGNAL_API_v1/convolution.linear')
    if any(numerator):
        result['relative_degree'] = len(denominator) - len(numerator)
    return result


def _compose_quotient(host, args):
    if len(args) != 2:
        _invalid('Supply stage A (dividend) and stage B (divisor).')
    a, da, na = _cascade_stage(args[0], 'Stage A')
    b, db, nb = _cascade_stage(args[1], 'Stage B')
    if not any(nb):
        _invalid('Stage B is identically zero. Its response cannot be used as a divisor.')

    # Keep both original models. A pole of B can disappear from the cross-product
    # denominator even though the original ratio is undefined there.
    numerator = _cascade_product(host, na, db)
    denominator = _cascade_product(host, da, nb)

    def vector(values):
        return NumericArray(values, [len(values), 1])

    result = dict(stage_a=dict(numerator=vector(a), denominator=vector(da)),
                  stage_b=dict(numerator=vector(b), denominator=vector(db)),
                  numerator=vector(numerator), denominator=vector(denominator),
                  effective_numerator=vector(numerator if any(na) else [0.0]),
                  zero_function=not any(na), domain='continuous', transfer_unit='1',
                  laplace_variable_unit='1/s', power_order='descending', operation='divide',
                  composition='ordered_response_quotient',
                  domain_rule='D_A(s) != 0, D_B(s) != 0, N_B(s) != 0',
                  coefficient_owner='SIGNAL_API_v1/convolution.linear')
    if any(na):
        result['relative_degree'] = len(denominator) - len(numerator)
    return result


def _compose_parallel(host, args):
    from fractions import Fraction

    if len(args) != 3 or args[2] not in ('add', 'subtract'):
        _invalid('Supply two continuous transfer stages and choose add (A+B) or subtract (A-B).')
    operation = args[2]
    a, da, _ = _cascade_stage(args[0], 'Stage A')
    b, db, _ = _cascade_stage(args[1], 'Stage B')
    left = _cascade_product(host, a, db)
    right = _cascade_product(host, b, da)
    denominator = _cascade_product(host, da, db)
    width = max(len(left), len(right))
    left_pad, right_pad = width - len(left), width - len(right)

    def array(values):
        return NumericArray(values, [len(values), 1])

    def operand(values, count):
        return dict(kind='vector', value=array([0.0] * count + values))

    summed = host.invoke_registered('NUMERIC_API_v1', 'arrayBinary',
                                    [operation, operand(left, left_pad), operand(right, right_pad)])
    values = summed['values']
    numerator = list(values.values) if isinstance(values, NumericArray) else [values]
    if len(numerator) != width:
        _invalid('Numeric returned an unexpected combined numerator shape.')

    def exact_coefficient(first, second, position):
        return sum(Fraction(x) * Fraction(second[position-i]) for i, x in enumerate(first)
                   if 0 <= position-i < len(second))

    for i, value in enumerate(numerator):
        va = exact_coefficient(a, db, i-left_pad)
        vb = exact_coefficient(b, da, i-right_pad)
        exact = va + vb if operation == 'add' else va - vb
        if (not math.isfinite(value) or (value == 0) != (exact == 0) or (value < 0) != (exact < 0)
                or abs(Fraction(value) - exact) > 4 * Fraction(math.ulp(value))):
            _invalid('The combined numerator cannot preserve the coefficient at the required binary64 precision.')
    effective = next((numerator[i:] for i, value in enumerate(numerator) if value), [0.0])
    result = dict(stage_a=dict(numerator=array(a), denominator=array(da)),
                  stage_b=dict(numerator=array(b), denominator=array(db)),
                  numerator=array(numerator), effective_numerator=array(effective), denominator=array(denominator),
                  zero_function=not any(effective), domain='continuous', transfer_unit='1', laplace_variable_unit='1/s',
                  power_order='descending', operation=operation,
                  composition='ideal_parallel_sum' if operation == 'add' else 'ideal_parallel_difference',
                  coefficient_owner='SIGNAL_API_v1/convolution.linear and NUMERIC_API_v1/arrayBinary')
    if any(effective):
        result['relative_degree'] = len(denominator) - len(effective)
    return result


_SURFACE_EXTREMA = 'analyzeSurfaceExtrema'
_EXTREMA_MODULE = 'gxtxt_physical_surface_extrema_v1'
_EXTREMA_SHA256 = '93df1c6e4912ec89a57073bcc4ac7c41f74f294349298ba2ddddee6f7dc08ba3'
REGISTRATION['operations'][_SURFACE_EXTREMA] = dict(
    name=_SURFACE_EXTREMA, summary='Find the minimum and maximum of a declared bilinear voltage Function on a closed rectangle',
    arguments=[dict(name='dataset_id', kind='stored physical Function Dataset ID', required=True),
               dict(name='rectangle', kind='grid_yx request with two bounds on each coordinate', required=True),
               dict(name='expected_dataset_revision', kind='revision of the selected Function Dataset', required=True)],
    result_contract='Exact rational extrema, all attaining corners and edges, original Numeric corner values, Dataset identity and sampling receipt.',
    unit_behavior='Use the retained coordinate units and return both exact extrema in the stored response unit.')


_SURFACE_SLICE = 'publishSurfaceSlice'
REGISTRATION['operations'][_SURFACE_SLICE] = dict(
    name=_SURFACE_SLICE, summary='Publish a held-axis slice of a stored physical Function as a native 2D Graph',
    arguments=[dict(name='dataset_id', kind='stored physical Function Dataset ID', required=True),
               dict(name='request', kind='ordered points_xy physical coordinates', required=True),
               dict(name='options', kind='held_axis, output_id, title and expected_dataset_revision', required=True)],
    result_contract='Create-only source-linked slice Dataset and native Graph identities and render status.',
    unit_behavior='Preserve the held coordinate and Unit in provenance, and the varying coordinate and response Units on the Graph.')


def _check_graph_owner(host, read, module, registration, name, source_hash):
    from gxtxt_mathematical_worker_v1 import framework_file, identity
    from gxtxt_python_source_observation_v1 import observations
    path = framework_file('core/python/'+name+'.py')
    version, digest, _ = read.context.files[str(path)]
    record = observations().get(name)
    if (not record or not record['cached_owner_current'] or record['module_identity'] != id(module)
            or record['path'] != str(path) or record['sha256'] != digest or digest != source_hash
            or record['physical_version'] != version or identity(path.stat(follow_symlinks=False)) != version
            or not registration['provider_enabled']
            or host.registered_operation_snapshot('MATHEMATICS_EXPLORER_API_v1',registration['operation_id']) != registration):
        raise BridgeError('GXTXT:MathematicsExplorer:SourceChanged','The installed Function graph owner changed.')


def _check_grid_owner(host, read, module, registration):
    _check_graph_owner(host,read,module,registration,_GRID_MODULE,_GRID_SHA256)


def _load_graph_owner(host,read,name,source_hash,operation):
    from importlib import import_module, util
    from gxtxt_mathematical_worker_v1 import framework_file
    relative = 'core/python/'+name+'.py'
    path = framework_file(relative)
    registration = host.registered_operation_snapshot('MATHEMATICS_EXPLORER_API_v1',operation)
    read.context._framework(relative,65536,source_hash)
    spec = util.find_spec(name)
    if spec is None or spec.origin != str(path):
        raise BridgeError('GXTXT:MathematicsExplorer:SourceChanged','The installed Function graph operation is unavailable.')
    module = import_module(name)
    _check_graph_owner(host,read,module,registration,name,source_hash)
    return module,registration



_PIECEWISE_EXTREMA = 'analyzePiecewiseExtrema'
_PIECEWISE_EXTREMA_MODULE = 'gxtxt_piecewise_extrema_v1'
_PIECEWISE_EXTREMA_HASH = 'cce45a43ba56c112a0d0423e35daa1e32d624714a414ca314a4f199c9b7ab259'
REGISTRATION['operations'][_PIECEWISE_EXTREMA] = dict(
    name=_PIECEWISE_EXTREMA, summary='Classify extrema on finite components of an opted-in piecewise Function',
    arguments=[dict(name='dataset_id', kind='stored piecewise Function Dataset', required=True),
               dict(name='expected_dataset_revision', kind='revision of the selected Function Dataset', required=True),
               dict(name='window', kind='finite coordinate bounds and both endpoint inclusion flags', required=False)],
    result_contract='JSON Study report with exact bounds, attainment, source branch identities and authorized Numeric witnesses.',
    unit_behavior='Use the coordinate and response units of the stored source and its admitted Unit Registry context.')


def _piecewise_extrema(host, args):
    from time import monotonic
    from gxtxt_function_object_host_v1 import read as read_function
    from gxtxt_script_bridge_server import encode_value

    if len(args) not in (2, 3) or not all(isinstance(v, str) and v for v in args[:2]):
        _invalid('Choose a piecewise Function and its expected Dataset revision.')
    dataset, revision = args[:2]
    if len(args) == 3 and type(args[2]) is not dict:
        _invalid('Choose finite ordered bounds and specify inclusion at both ends.')
    owner = host.modules[_FUNCTION_API]
    # Bind the same canonical read and evaluation authority used for a stored Dataset query.
    # Retain the original preparation across the exact analysis and its numerical witnesses.
    read = read_function(host, None, dataset, monotonic(), bridge_operation='evaluate_dataset_function')
    try:
        if not read['receipt'].get('bounded_piecewise_extrema_available'):
            _invalid('This Function has no source-authorized bounded piecewise extrema capability.')
        module, registration = _load_graph_owner(host, read, _PIECEWISE_EXTREMA_MODULE,
                                                  _PIECEWISE_EXTREMA_HASH, _PIECEWISE_EXTREMA)
        window = args[2] if len(args) == 3 else None
        inputs = dict(recipe=read.owner.recipe(read.source))
        if window is not None:
            inputs['window'] = module.source_window(window)
        original = read.owner.declaration
        original.prepare_arguments(module.OPERATION, json.dumps(inputs, allow_nan=False).encode())
        report = module.study(host, read, dataset, revision, window)
        manifest = original.declaration()
        op, = [row for row in manifest['operations'] if row['operation_id'] == module.OPERATION]
        text = json.dumps(report, ensure_ascii=False, allow_nan=False, separators=(',', ':'))
        raw = text.encode('utf-8')
        if len(raw) > min(op['budget']['max_output_bytes'], manifest['budget']['max_output_bytes'],
                          read.source['evaluation_policy']['budgets']['max_retained_bytes']):
            _invalid('The complete extrema report exceeds the admitted source budget.')
        schema = op['result_schema_ref']
        read.context.catalog.validate_document(raw, schema, read.owner.rows[schema]['sha256'])
        _check_graph_owner(host, read, module, registration, _PIECEWISE_EXTREMA_MODULE, _PIECEWISE_EXTREMA_HASH)
        host.call('::GX::FunctionObject::_check', read.token)
        read.context.assert_current()
        read.context.remaining_ms()
        # Validating the public read retires its preparation. Keep it held through the Study.
        owner.validate_encoded_result(host, _READ, read, encode_value(read))
        return dict(study_json=text)
    finally:
        owner.finish_encoded_result(host, _READ, read)


def _piecewise_plan(host, args):
    if len(args) not in (2,3):
        _invalid('Choose a stored Function, a sample allowance and an optional graph window.')
    dataset_id, count = args[:2]
    if type(count) not in (int,float) or not 1 <= count <= 4096 or int(count) != count:
        _invalid('Choose an integer graph sample allowance between 1 and 4096.')
    window = None
    if len(args) == 3:
        bounds = args[2]
        if type(bounds) is not dict or set(bounds) != {'lower','upper'}:
            _invalid('A graph window needs lower and upper bounds.')
        window = []
        for key in ('lower','upper'):
            value = bounds[key]
            if type(value) not in (int,float) or not math.isfinite(value) or float(value) != value:
                _invalid('Graph bounds must be finite binary64 coordinates.')
            window.append(float(value))
        if window[0] > window[1]:
            _invalid('The lower graph bound must be at or below the upper bound.')
    owner = host.modules[_FUNCTION_API]
    read = host.invoke_registered(_FUNCTION_API, _READ, [dataset_id])
    try:
        receipt = read['receipt']
        if receipt['provider_id'] != 'function.piecewise_real_v1' or not receipt['sample_evaluation_available']:
            _invalid('Choose a piecewise Function with available stored numerical evaluation.')
        # The canonical read loaded the original partition and policy owners.
        # Keep its Unit and Dataset observations alive until its wire is checked.
        module,registration = _load_graph_owner(host,read,_GRID_MODULE,_GRID_SHA256,_PLAN)
        grid = module.graph_grid(read.source, read.owner.authority, int(count), window)
        read.graph_grid_owner = (module, registration)
        raw = json.dumps(grid,ensure_ascii=False,separators=(',',':'),allow_nan=False)
        if len(raw.encode('utf-8')) > 2*1024*1024:
            _invalid('This piecewise graph plan exceeds the 2 MiB display allowance.')
        return dict(function=read,plan_json=raw)
    except BaseException:
        owner.finish_encoded_result(host,_READ,read)
        raise


def _triode_graph_query(request, slice_graph):
    """Adapt the Study grid to the registered static model's ordered point contract."""
    import numpy as np

    keys = {'coordinate_ids', 'coordinate_units', 'layout'}
    if list(request.get('coordinate_units', ())) != ['V', 'V']:
        _invalid('The static triode requires both plate and grid voltages in V.')
    query = dict(coordinate_ids=['vak', 'vgk'], coordinate_units=['V', 'V'])
    if slice_graph:
        if set(request) != keys | {'points_xy'}:
            _invalid('A static triode slice requires ordered plate and grid voltage pairs.')
        points = request['points_xy']
        if not isinstance(points, NumericArray) or len(points.shape) != 2 or not 2 <= points.shape[0] <= 2048 or points.shape[1] != 2:
            _invalid('A static triode slice requires between 2 and 2,048 voltage pairs.')
        query['points_xy'] = points
        return query, None

    if set(request) != keys | {'x', 'y'}:
        _invalid('A static triode surface requires plate and grid voltage axes.')
    axes = []
    for key in ('x', 'y'):
        source = request[key]
        if (not isinstance(source, NumericArray) or source.dtype != 'float64'
                or len(source.shape) not in (1, 2) or (len(source.shape) == 2 and 1 not in source.shape)
                or not 2 <= math.prod(source.shape) <= 2048):
            _invalid('Each voltage axis must be a binary64 vector with at least two points, within the Study limit.')
        values = source.values.reshape(-1)
        if not np.isfinite(values).all() or not np.all(values[1:] > values[:-1]):
            _invalid('Plate and grid voltages must be finite and strictly increasing on each axis.')
        axes.append(values)
    plate, grid = axes
    if plate.size * grid.size > 2048:
        _invalid('The rectangular static triode grid exceeds the 2,048 point Study limit.')
    points = np.column_stack((np.tile(plate, len(grid)), np.repeat(grid, len(plate))))
    query['points_xy'] = NumericArray(points.ravel(order='F'), list(points.shape))
    return query, axes


def _surface_extrema(host, args):
    from gxtxt_script_bridge_server import encode_value

    if len(args) != 3 or type(args[0]) is not str or type(args[1]) is not dict or type(args[2]) is not str:
        _invalid('Choose a stored Function, rectangle and selected Dataset revision.')
    dataset, rectangle, revision = args
    if (not 1 <= len(revision) <= 262144 or rectangle.get('layout') != 'grid_yx' or
            any(not isinstance(rectangle.get(axis), NumericArray) or len(rectangle[axis].values) != 2
                for axis in ('x', 'y'))):
        _invalid('A rectangle requires lower and upper binary64 bounds on each coordinate and a current revision.')
    operation = 'sample_surface_dataset'
    sampled = host.invoke_registered(_FUNCTION_API, operation, [dataset, rectangle])
    try:
        if sampled['dataset']['id'] != dataset or sampled['dataset']['dataset_revision'] != revision:
            _invalid('The physical Function changed. Review the selected Dataset again.')
        owner = host.modules[_FUNCTION_API]
        owner.validate_encoded_result(host, operation, sampled, encode_value(sampled))
        read = sampled.admitted
        module, registration = _load_graph_owner(host, read, _EXTREMA_MODULE, _EXTREMA_SHA256, _SURFACE_EXTREMA)
        result = module.rectangle_extrema(sampled)
        _check_graph_owner(host, read, module, registration, _EXTREMA_MODULE, _EXTREMA_SHA256)
        host.call('::GX::FunctionObject::_check', read.token)
        read.context.assert_current()
        return result
    finally:
        host.modules[_FUNCTION_API].finish_encoded_result(host, operation, sampled)


def _publish_surface_graph(host, operation, args):
    import re

    if len(args) != 3 or type(args[1]) is not dict or type(args[2]) is not dict:
        _invalid('Choose a physical Function, a rectangular grid and publication options.')
    dataset_id, request, options = args
    required = {'output_id', 'title', 'expected_dataset_revision'}
    slice_graph = operation == _SURFACE_SLICE
    if slice_graph:
        if (set(options) != required | {'held_axis'} or options['held_axis'] not in ('x', 'y')
                or request.get('layout') != 'points_xy'):
            _invalid('Choose an X or Y coordinate to hold fixed, ordered points, and the Dataset publication options.')
    elif not required <= set(options) <= required | {'style', 'contour_levels'} or request.get('layout') != 'grid_yx':
        _invalid('Choose a rectangular grid, output Dataset ID, title and selected Function revision.')
    output_id, title, expected = (options[key] for key in ('output_id', 'title', 'expected_dataset_revision'))
    style = options.get('style', 'surface')
    if (type(dataset_id) is not str or type(output_id) is not str
            or not re.fullmatch(r'[A-Za-z][A-Za-z0-9_.-]{0,99}', output_id)
            or type(title) is not str or not title.strip() or len(title) > 256
            or type(expected) is not str or not 1 <= len(expected) <= 262144
            or style not in ('surface', 'mesh', 'contour3')):
        _invalid('Choose a valid output Dataset ID, title, source revision and surface, mesh or contour style.')
    contour_levels = None
    if 'contour_levels' in options:
        value = options['contour_levels']
        if style != 'contour3' or type(value) not in (int, float) or not 2 <= value <= 512 or int(value) != value:
            _invalid('Choose an integer from 2 to 512 contour levels for a native contour Graph.')
        contour_levels = int(value)
    sample_operation = 'sample_surface_dataset'
    coordinate_ids = request.get('coordinate_ids')
    triode = isinstance(coordinate_ids, (list, tuple)) and list(coordinate_ids) == ['vak', 'vgk']
    if triode:
        sample_operation = 'sample_static_triode_dataset'
        request, axes = _triode_graph_query(request, slice_graph)
    sampled = host.invoke_registered(_FUNCTION_API, sample_operation, [dataset_id, request])
    try:
        read = sampled.admitted
        module, registration = _load_graph_owner(host, read, _SURFACE_GRAPH_MODULE, _SURFACE_GRAPH_SHA256, operation)

        def check_sources():
            _check_graph_owner(host, read, module, registration, _SURFACE_GRAPH_MODULE, _SURFACE_GRAPH_SHA256)

        if triode:
            publication, units = module.publish_triode(
                host, sampled, request, axes, expected, output_id, options.get('held_axis'), check_sources)
        elif slice_graph:
            publication, units = module.publish_source_slice(host, sampled, expected, output_id, options['held_axis'], check_sources)
        else:
            publication, units = module.publish_source_grid(host, sampled, expected, output_id, check_sources)
    except BaseException:
        host.modules[_FUNCTION_API].finish_encoded_result(host, sample_operation, sampled)
        raise
    try:
        host.modules[_FUNCTION_API].finish_encoded_result(host, sample_operation, sampled)
    except Exception as error:
        outcome = dict(dataset_id=publication['dataset_id'], dataset_sha256=publication['sha256'],
                       status='read_release_failed', message=str(error))
        try:
            host.record_publications(publication)
        except Exception as report_error:
            outcome['dataset_receipt_error'] = str(report_error)
        return outcome
    return module.render_published_surface(host, publication, title, units, style, contour_levels)



def _saved_declaration_recipe(host, reference, *, publication=False):
    # Only the Workspace owner supplies scientific inputs. The second owner
    # supplies the installed operator schemas and Unit Registry context.
    from importlib import util
    from pathlib import Path
    from gxtxt_mathematical_worker_v1 import framework_file
    import numpy as np
    native = _text(host,host.call(_OWNER+'functionSourceHandoff',reference))
    captured = json.loads(native)
    module_path = framework_file('plugins/modules/viewer.mathematics_explorer/api/function_declaration_recipe.py')
    if module_path != Path(__file__).resolve().with_name('function_declaration_recipe.py'):
        _invalid('The installed Mathematics declaration projector is unavailable.')
    spec = util.spec_from_file_location('gxtxt_mathematics_declaration_recipe',module_path)
    module = util.module_from_spec(spec)
    spec.loader.exec_module(module)
    provider = module.declaration_provider(captured)
    context = host.invoke_registered('MATHEMATICAL_MODEL_PROVIDER_API_v1', 'construction_context', [provider])
    recipe = module.Declaration(captured,context).recipe()
    latest = host.as_dict(host.call(_OWNER+'functionSourceReference',reference['document_id'],reference['function_id']))
    if any(_text(host,latest[k])!=str(v) for k,v in captured['reference'].items()):
        _invalid('The saved Mathematics Function changed during projection.')
    data = json.dumps(dict(recipe=recipe),ensure_ascii=False,allow_nan=False,separators=(',',':')).encode('utf-8')
    recipe_bytes = NumericArray(np.frombuffer(data,dtype=np.uint8),[len(data),1],dtype='uint8')
    if publication:
        return provider, captured['reference'], recipe_bytes
    return recipe_bytes


def _publish_saved_function(host, reference, dataset_id):
    from gxtxt_function_object_host_v1 import publish_workspace_function
    provider, held_reference, recipe = _saved_declaration_recipe(host, reference, publication=True)
    result = host.invoke_registered(_FUNCTION_API, 'construct_declared_function', [provider, recipe])
    return publish_workspace_function(host, result, provider, held_reference, dataset_id)


for _operation, _inputs, _summary, _result in (
    ('functionSourceReference', ('document_id','function_id'), 'Identify one Function in a saved Mathematics Workspace',
     'Function ID and owning Workspace identity, generation, revision and SHA-256.'),
    ('functionSourceRecipe', ('reference',), 'Project one saved Function through the installed mathematical declaration',
     'UTF-8 JSON as a uint8 column for the registered declaration constructor matching the saved units.'),
    ('functionSourceHandoff', ('reference',), 'Read the original saved Function, exact Numeric program and units',
     'UTF-8 JSON text with the verified declared programs, connected regions and original native Workspace state.'),
):
    REGISTRATION['operations'][_operation] = dict(name=_operation, summary=_summary, host_command=_OWNER+_operation,
        arguments=[dict(name=name, kind='saved Function reference' if name=='reference' else 'text', required=True)
                   for name in _inputs], argument_convention=', '.join(_inputs), result_contract=_result)
REGISTRATION['operations']['functionSourceRecipe'].pop('host_command')
REGISTRATION['operations']['publishFunctionDataset'] = dict(
    name='publishFunctionDataset', summary='Publish the exact saved Mathematics Function as a canonical Dataset',
    arguments=[dict(name='reference',kind='saved Function reference',required=True),
               dict(name='dataset_id',kind='new canonical Dataset ID',required=True)],
    argument_convention='reference, dataset_id', result_contract='Committed canonical Function Dataset receipt.')

_PHYSICAL_GRAPH = 'publishPhysicalFunctionGraph'
_PHYSICAL_GRAPH_MODULE = 'gxtxt_physical_function_graph_v1'
_PHYSICAL_GRAPH_SHA256 = '10d4a05ea2caa022594b7014bdeaf04068ec760cec16284de464fc833bc5efe1'
REGISTRATION['operations'][_PHYSICAL_GRAPH] = dict(
    name=_PHYSICAL_GRAPH,
    summary='Publish a sampled Graph of a stored physical Function',
    arguments=[dict(name='dataset_id', kind='stored physical Function Dataset ID', required=True),
               dict(name='sample_count', kind='bounded integer sample allowance', required=True),
               dict(name='options', kind='output_id, title, expected_dataset_revision and optional window',
                    required=True)],
    argument_convention='dataset_id, sample_count, options',
    result_contract='Create-only connected sample Datasets and native Graph identity and render status.',
    unit_behavior='Preserve stored coordinate and response Units and skip the gaps in the admitted domain.')


def _publish_physical_graph(host, args):
    if len(args) != 3 or type(args[0]) is not str or type(args[2]) is not dict:
        _invalid('Choose a stored physical Function, sample allowance and graph publication options.')
    read = host.invoke_registered(_FUNCTION_API, _READ, [args[0]])
    try:
        if read.context.provider == 'function.accepted_callback_descriptor_v1':
            binding = read['receipt']
            if args[2].get('expected_dataset_revision') != binding['dataset_revision']:
                _invalid('Select the current revision of the stored Function.')
            raise BridgeError('GXTXT:MathematicsExplorer:DependencyUnavailable',binding['evaluation_unavailable_reason'])
        owners = {}
        for name, digest in ((_GRID_MODULE, _GRID_SHA256),
                             (_PUBLICATION_MODULE, _PUBLICATION_SHA256),
                             (_PHYSICAL_GRAPH_MODULE, _PHYSICAL_GRAPH_SHA256)):
            module, registration = _load_graph_owner(host, read, name, digest, _PHYSICAL_GRAPH)
            owners[name] = module, registration, digest

        def check_sources():
            for name, (module, registration, digest) in owners.items():
                _check_graph_owner(host, read, module, registration, name, digest)

        outcome = owners[_PHYSICAL_GRAPH_MODULE][0].publish_graph(host, args, read, check_sources)
    except BaseException as error:
        try:
            host.modules[_FUNCTION_API].finish_encoded_result(host, _READ, read)
        except Exception as retirement:
            error.add_note(f'Function source read retirement failed: {retirement}')
        raise
    try:
        host.modules[_FUNCTION_API].finish_encoded_result(host, _READ, read)
    except Exception as error:
        if not outcome.get('dataset_ids'):
            raise
        outcome['source_read_retirement_error'] = str(error)
    return outcome


def invoke(host, operation, args):
    if operation == _CASCADE:
        return _compose_cascade(host, args)
    if operation == _QUOTIENT:
        return _compose_quotient(host, args)
    if operation == _PARALLEL:
        return _compose_parallel(host, args)
    if operation == _SURFACE_EXTREMA:
        host.call('::GX::modulePublicApiActivate', 'viewer.mathematics_explorer', 'MATHEMATICS_EXPLORER_API_v1')
        return _surface_extrema(host, args)
    if operation in (_SURFACE_GRAPH, _SURFACE_SLICE):
        host.call('::GX::modulePublicApiActivate', 'viewer.mathematics_explorer', 'MATHEMATICS_EXPLORER_API_v1')
        return _publish_surface_graph(host, operation, args)
    if operation == _PHYSICAL_GRAPH:
        host.call('::GX::modulePublicApiActivate', 'viewer.mathematics_explorer', 'MATHEMATICS_EXPLORER_API_v1')
        return _publish_physical_graph(host, args)
    if operation == _FINITE_TERM_GRAPH:
        if len(args)!=4 or type(args[0]) is not str:
            _invalid('Select a source Dataset, coordinates, term selection and publication options.')
        host.call('::GX::modulePublicApiActivate','viewer.mathematics_explorer','MATHEMATICS_EXPLORER_API_v1')
        read = host.invoke_registered(_FUNCTION_API,_READ,[args[0]])
        try:
            name,digest = _FINITE_TERM_GRAPH_MODULE,_FINITE_TERM_GRAPH_SHA256
            module,registration = _load_graph_owner(host,read,name,digest,operation)
            helper,helper_registration = _load_graph_owner(host,read,_PUBLICATION_MODULE,_PUBLICATION_SHA256,operation)
            def check_sources():
                _check_graph_owner(host,read,module,registration,name,digest)
                _check_graph_owner(host,read,helper,helper_registration,_PUBLICATION_MODULE,_PUBLICATION_SHA256)
            return module.publish(host,args,read,helper._verify_internal_result,check_sources)
        finally:
            host.modules[_FUNCTION_API].finish_encoded_result(host,_READ,read)
    if operation == _PUBLISH_PIECEWISE:
        host.call('::GX::modulePublicApiActivate', 'viewer.mathematics_explorer', 'MATHEMATICS_EXPLORER_API_v1')
        if len(args)!=3 or type(args[2]) is not dict:
            _invalid('Choose a Function, a sample allowance and graph publication options.')
        plan_args = args[:2]+([args[2]['window']] if 'window' in args[2] else [])
        planned = _piecewise_plan(host,plan_args)
        read = planned['function']
        try:
            name, source_hash = _PUBLICATION_MODULE, _PUBLICATION_SHA256
            module,registration = _load_graph_owner(host,read,name,source_hash,_PUBLISH_PIECEWISE)
            def check_sources():
                _check_grid_owner(host,read,*read.graph_grid_owner)
                _check_graph_owner(host,read,module,registration,name,source_hash)
            return module.publish_graph(host,args,planned,check_sources)
        finally:
            host.modules[_FUNCTION_API].finish_encoded_result(host,_READ,read)
    if operation == 'publishFunctionDataset':
        if len(args) != 2 or type(args[0]) is not dict or type(args[1]) is not str:
            _invalid('Provide the saved Mathematics Function reference and a new Dataset ID.')
        host.call('::GX::modulePublicApiActivate', 'viewer.mathematics_explorer', 'MATHEMATICS_EXPLORER_API_v1')
        return _publish_saved_function(host, *args)
    if operation in ('functionSourceReference', 'functionSourceHandoff', 'functionSourceRecipe'):
        host.call('::GX::modulePublicApiActivate', 'viewer.mathematics_explorer', 'MATHEMATICS_EXPLORER_API_v1')
        if operation == 'functionSourceReference':
            if len(args) != 2 or any(not isinstance(value, str) for value in args):
                _invalid('Choose the saved Workspace ID and Function ID.')
            ref = host.as_dict(host.call(_OWNER + operation, *args))
            result = {key:_text(host, value) for key,value in ref.items()}
            result['revision'] = int(result['revision'])
            return result
        if len(args) != 1 or not isinstance(args[0], dict):
            _invalid('A saved Mathematics Function reference is required.')
        if operation == 'functionSourceRecipe':
            return _saved_declaration_recipe(host,args[0])
        return _text(host, host.call(_OWNER + operation, args[0]))
    if operation == _PIECEWISE_EXTREMA:
        host.call('::GX::modulePublicApiActivate', 'viewer.mathematics_explorer', 'MATHEMATICS_EXPLORER_API_v1')
        return _piecewise_extrema(host, args)
    if operation == _PLAN:
        host.call('::GX::modulePublicApiActivate', 'viewer.mathematics_explorer', 'MATHEMATICS_EXPLORER_API_v1')
        return _piecewise_plan(host,args)
    if operation == 'nativeModel':
        host.call('::GX::modulePublicApiActivate', 'viewer.mathematics_explorer', 'MATHEMATICS_EXPLORER_API_v1')
        return _whole_value(host, 'MATHEMATICS_EXPLORER_API_v1', operation, args)
    return _previous_model_invoke(host, operation, args)


def validate_encoded_result(host, operation, value, encoded):
    if operation == _PLAN:
        from gxtxt_script_bridge_server import encode_value
        if (encoded.get('kind') != 'struct' or set(encoded.get('fields',{})) != {'function','plan_json'}
                or encoded['fields']['plan_json'] != encode_value(value['plan_json'])):
            _invalid('The returned piecewise plan differs from its original projection.')
        read = value['function']
        _check_grid_owner(host,read,*read.graph_grid_owner)
        host.modules[_FUNCTION_API].validate_encoded_result(host,_READ,read,encoded['fields']['function'])
        _check_grid_owner(host,read,*read.graph_grid_owner)


def finish_encoded_result(host, operation, value):
    if operation == _PLAN:
        host.modules[_FUNCTION_API].finish_encoded_result(host,_READ,value['function'])
