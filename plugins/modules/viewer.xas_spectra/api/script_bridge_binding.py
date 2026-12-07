"""Persistent XAS Plot creation from canonical sources through its owner."""
# SPDX-License-Identifier: GPL-3.0-or-later
from gxtxt_script_bridge_server import BridgeError

_API='XAS_SPECTRA_VIEWER_API_v1'
REGISTRATION={'api_id':_API,'api_version':1,'provider_kind':'module','provider_id':'viewer.xas_spectra',
 'documentation_ref':'plugins/modules/viewer.xas_spectra/XAS_SPECTRA_VIEWER_API_v1.md',
 'operations':{'createPlot':{'name':'createPlot','summary':'Create the existing XAS canonical spectrum/family Plot',
 'host_command':'::GX::XASViewer::createPlot','arguments':[{'name':'datasetId','kind':'canonical spectrum Dataset ID','required':True}],
 'argument_convention':'datasetId','result_contract':'Persistent Plot identity with original canonical spectral variables, units and family grouping. No GUI, renderer/path or caller scientific arrays.'}}}

def invoke(host,operation,args):
 if operation!='createPlot':raise BridgeError('GXTXT:ScriptBridge:UnknownOperation',operation)
 if len(args)!=1 or not isinstance(args[0],str):raise BridgeError('GXTXT:ScriptBridge:InvalidArguments','XAS createPlot requires one canonical Dataset ID string')
 host.call('::GX::modulePublicApiActivate','viewer.xas_spectra',_API)
 result={key:str(value)for key,value in host.as_dict(host.call('::GX::XASViewer::createPlot',args[0])).items()}
 host.persist_manifest('xas_create_plot')
 return result
