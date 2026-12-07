"""Canonical NMR reads and persistent Plot creation through unchanged owners."""
# SPDX-License-Identifier: GPL-3.0-or-later
from gxtxt_script_bridge_server import BridgeError

_API='NMR_SPECTRUM_VIEWER_API_v1'
_OWNER='::GX::NmrViewer::'
_FIELDS={'datasets':[],'compatibleOverlays':[('id',True)],'loadState':[],
         'peakList':[('id',True)],'integralList':[('id',True)],
         'createPlot':[('id',True),('overlayId',False),('axisDirection',False)]}
REGISTRATION={
 'api_id':_API,'api_version':1,'provider_kind':'module','provider_id':'viewer.nmr_spectrum',
 'documentation_ref':'plugins/modules/viewer.nmr_spectrum/NMR_SPECTRUM_VIEWER_API_v1.md',
 'operations':{name:{'name':name,'summary':'Existing canonical NMR owner: '+name,'host_command':_OWNER+name,
  'arguments':[{'name':key,'kind':'canonical Dataset ID or finite presentation choice','required':required}for key,required in fields],
  'argument_convention':', '.join(key for key,_ in fields)or'no arguments',
  'result_contract':'Typed canonical NMR IDs/analysis rows/state or persistent Plot identity; unchanged nucleus, overlay, ppm and producer authority. No GUI window, callback or caller output path.'}
  for name,fields in _FIELDS.items()}}

def invoke(host,operation,args):
 if operation not in _FIELDS:raise BridgeError('GXTXT:ScriptBridge:UnknownOperation',operation)
 fields=_FIELDS[operation]
 if not sum(required for _,required in fields)<=len(args)<=len(fields)or any(not isinstance(v,str)for v in args):
  raise BridgeError('GXTXT:ScriptBridge:InvalidArguments','NMR identities and choices must be strings with the declared argument count')
 host.call('::GX::modulePublicApiActivate','viewer.nmr_spectrum',_API)
 raw=host.call(_OWNER+operation,*args)
 if operation in('datasets','compatibleOverlays'):return [str(v)for v in host.as_list(raw)]
 if operation in('peakList','integralList'):
  return [{key:float(value)for key,value in host.as_dict(row).items()}for row in host.as_list(raw)]
 if operation=='createPlot':host.persist_manifest('nmr_create_plot')
 return {key:str(value)for key,value in host.as_dict(raw).items()}
