"""Exact Worksheet owner value profiles; no scientific state or executor here.

Opaque values are original Tcl UTF-8, not inferred JSON dictionaries. The
original model owns all field validation, scientific types, resources and CAS.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
import hashlib
import re
from pathlib import Path
from gxtxt_script_bridge_server import BridgeError, NumericArray

PREFIX = '::GX::ScientificWorksheet::'
# (ordered argument names, required count, result contract). Omitted defaults
# are passed through by omission, so the original procedure remains the owner.
PROFILES = {
    'clipboardCapture': (('book','first','last'),3,'Original scientific_worksheet.clipboard.v2 Tcl value: styles, merges, source_identity, first, last, cells'),
    'clipboardPaste': (('book','clip','destination'),3,'Original live Book; typed cells, relative formulas, styles and complete merge spans retained'),
    'convertUnit': (('book','first','last','targetUnit'),4,'Original live Book with CORE Unit Registry conversion and source lineage'),
    'historySnapshot': (('book',),1,'Original small snapshot or managed History resource receipt; exact original pre-validation small branch'),
    'listDocuments': ((),0,'Original nativeWorkspaceQuery ordered records, all fields retained as Tcl UTF-8'),
    'operationJobCancel': (('ticket',),1,'Original CORE Script Job cancellation receipt after frozen request provenance admission'),
    'operationJobCollect': (('book','ticket','destination','field','outputWindow'),4,'Original ordered pair [updated Book UTF-8, complete captured result UTF-8], preserving typed output/window and collision guards'),
    'operationJobRecover': (('book','ticket'),2,'Original recovered ticket with current Book identity after exact retained scientific state check'),
    'operationJobResult': (('book','ticket'),2,'Original captured values/types/units/metadata Tcl dict from genuine retained Job stdout'),
    'operationJobStatus': (('ticket',),1,'Original CORE Script Job describe record after frozen request provenance admission'),
    'operationJobSubmit': (('book','operation','inputs','options','model'),4,'Original scientific_worksheet.operation_ticket.v1 from real Registry and Script Job admission'),
    'operationStatus': (('book','destination'),2,'Original captured operation definition with full options, input identities, field/window and stale state'),
    'prepareSave': (('book',),1,'Original live Book after authority refresh, validation, formula resource references and flush; does not save'),
    'recalculate': (('book','all'),1,'Original address-to-typed-item/error Tcl dictionary; not a replacement Book'),
    'refreshBookAuthority': (('book',),1,'Original live Book with metadata-only Document revision refresh; scientific changes rejected'),
    'refreshOperation': (('book','destination','inputs'),2,'Original ordered pair [updated Book UTF-8, complete captured result UTF-8]; omitted/empty inputs reuse stored definition'),
    'restoreBookIdentity': (('snapshot','currentBook'),2,'Original restored Book with current runtime/document identity; original opaque resource expansion only'),
    'scientificComparison': (('book',),1,'Original snapshot minus exactly history/workspace_metadata/managed_operation_tickets/active_sheet/presentation'),
    'snapshot': (('book',),1,'Original persisted snapshot, canonical sheets, active cache omitted and runtime removed; original flush/upgrade order'),
    'sortRows': (('book','first','last','columns','directions'),5,'Original live Book with row permutation, formula rewrite and source row identities'),
    'validateBook': (('book','documentCheck'),1,'Original full Book identity after SessionToken and optional Document generation/revision validation'),
    'viewportCells': (('book','firstRow','firstColumn','rowCount','columnCount'),5,'Original bounded viewport identity/limits/cells Tcl receipt, including errors/styles/merges'),
    'viewportRows': (('book','rowIds','firstColumn','columnCount'),4,'Original ordered sparse-row viewport, duplicate coordinates follow owner dictionary semantics'),
    'workspaceValidate': (('payload',),1,'Original persisted structural validator returns integer 1; no live authority granted'),
}
DEFAULTS = {'operationJobCollect': {'outputWindow':''},
            'operationJobSubmit': {'model':''}, 'recalculate': {'all':0},
            'refreshOperation': {'inputs':''}, 'validateBook': {'documentCheck':1}}
OPAQUE = {'book','clip','ticket','snapshot','currentBook','payload','inputs','options','model','outputWindow'}
LISTS = {'columns','directions','rowIds'}
INTEGERS = {'all','documentCheck','firstRow','firstColumn','rowCount','columnCount'}

def registration():
    result = {}
    for name,(arguments,required,contract) in PROFILES.items():
        result[name] = {
            'name':name, 'summary':'Exact original Worksheet '+name,
            'host_command':PREFIX+name,
            'arguments':[dict({'name':arg, 'kind':('opaque original Tcl UTF-8 value' if arg in OPAQUE else 'ordered Tcl list or list of exact scalar values' if arg in LISTS else 'original integer/Boolean scalar' if arg in INTEGERS else 'exact text or original scalar'), 'required':index<required},
                              **({'default':DEFAULTS[name][arg]} if arg in DEFAULTS.get(name,{}) else {}))
                         for index,arg in enumerate(arguments)],
            'argument_convention':', '.join(arguments), 'result_contract':contract,
            'result_convention':'integer' if name=='workspaceValidate' else 'ordered pair of lossless original Tcl UTF-8 values' if name in ('operationJobCollect','refreshOperation') else 'lossless original Tcl UTF-8; no JSON field/type inference',
            'unit_behavior':'Original Worksheet and CORE providers; no adapter numeric/unit conversion',
            'context_contract':('Inert persisted structural value' if name=='workspaceValidate' else 'Original owner Session/Document/resource checks and original branch ordering'),
            'transport_profile':'Ordinary Python/Octave text transport; generic C++ full-domain limits separately qualified, no unrestricted transport equivalence',
        }
    return result

def text(host,value):
    return value.decode('utf-8') if isinstance(value,bytes) else str(host.tcl.call('format','%s%s',value,''))

def _get(host,value,*keys):
    return host.call('dict','get',value,*keys)

def _equal(host,left,right):
    return text(host,left)==text(host,right)

def _owned_ticket(host,ticket):
    """Admit only a real original submission, using existing retained readers.

    Raw status/cancel accept any host Job reference (including remote Jobs).
    This safe facet is the exact operationJobSubmit flow: its unchanged body
    calls scriptJobSubmit with empty options, whose fixed request preparer
    admits into the local Script Supervisor. No remote destination is accepted
    by that source route. Remote host references retain their original owner
    API; a matching tuple is not evidence of an original Worksheet submission.
    """
    def reject():
        raise BridgeError('GXTXT:ScriptBridge:Ownership',
                          'Worksheet ticket does not match its retained original Script Job request')
    try:
        if text(host,_get(host,ticket,'format'))!='scientific_worksheet.operation_ticket.v1':
            reject()
        job_id=text(host,_get(host,ticket,'job_id'))
        # Describe is read-only. No global Job operation or returned path is
        # exposed before the fixed retained source and request checks succeed.
        record=host.as_dict(host.call('::GX::scriptJobDescribe',job_id))
        if (Path(text(host,record['session'])).resolve()!=Path(host.session).resolve()
                or text(host,record['language'])!='Python'
                or not re.fullmatch(r'session:worksheet_operation_[0-9]+',text(host,record['reference']))):
            reject()
        from gxtxt_script_inspection import run_directory, run_file, ini
        with run_directory(host.session,job_id) as (directory,_):
            runtime=ini(directory,'runtime.ini',[],2097152)
            config=runtime.get('config',{})
            if (config.get('registered_script')!=text(host,record['reference'])
                    or config.get('script_sha256')!=text(host,record['source_sha256'])
                    or config.get('script_language')!='Python'
                    or runtime.get('runtime',{}).get('module_id')!='analysis.python_script'):
                reject()
            with run_file(directory,'registered_script.py') as (stream,stat):
                if stat.st_size>12582912:
                    reject()
                source=stream.read(12582913)
        if hashlib.sha256(source).hexdigest()!=text(host,record['source_sha256']):
            reject()
        envelope=re.fullmatch(
            rb"# Managed Worksheet adapter; CORE Script Jobs owns worker/progress/cancel/recovery\.\nfrom gxtxt import gxtxt_api_call\nprint\('GXTXT_WORKSHEET_RESULT:' \+ gxtxt_api_call\('SCIENTIFIC_WORKSHEET_API_v1', 'capture_operation', \['([A-Za-z0-9+/=]+)'\]\), flush=True\)\n",source)
        if not envelope:
            reject()
        request=base64.b64decode(envelope[1],validate=True).decode('utf-8')
        if set(map(str,host.as_list(host.call('dict','keys',request))))!={'book','operation','inputs','options','model'}:
            reject()
        for field in ('operation','inputs','options','model'):
            if not _equal(host,_get(host,ticket,field),_get(host,request,field)):
                reject()
        original=_get(host,request,'book')
        retained=_get(host,ticket,'source_snapshot')
        original=host.call('dict','remove',original,'history','workspace_metadata','managed_operation_tickets')
        if host.tcl.getboolean(host.call('dict','exists',retained,'history_resource')):
            # A Job's lifetime is independent of its Document/History blob.
            # Verify the original History receipt against the exact original
            # frozen bytes rather than reopen/remap a potentially retired
            # resource. This is transport provenance, not a Workbook parser.
            reference=_get(host,retained,'history_resource')
            encoded=host.call('encoding','convertto','utf-8',original)
            if (not isinstance(encoded,bytes)
                    or text(host,_get(host,reference,'api_id'))!='INTERACTIVE_DOCUMENT_RESOURCE_API_v1'
                    or text(host,_get(host,reference,'metadata','format'))!='scientific_worksheet.snapshot.v2'
                    or not _equal(host,_get(host,reference,'document_id'),_get(host,original,'document_id'))
                    or text(host,_get(host,reference,'sha256'))!=hashlib.sha256(encoded).hexdigest()
                    or int(_get(host,reference,'size_bytes'))!=len(encoded)):
                reject()
            for field in ('format','name','workbook_uuid','document_id','revision','active_sheet'):
                if not _equal(host,_get(host,retained,field),_get(host,original,field)):
                    reject()
        elif not _equal(host,original,retained):
            reject()
        identity=_get(host,ticket,'identity')
        for field in ('document_id','revision','active_sheet'):
            if not _equal(host,_get(host,identity,field),_get(host,original,field)):
                reject()
        if not _equal(host,_get(host,ticket,'workbook_uuid'),_get(host,original,'workbook_uuid')):
            reject()
        # Status/cancel keep the original Job lifetime after its Document is
        # retired. The frozen request already binds the original Book UUID and
        # Document ID. Methods receiving a live Book perform their own original
        # generation/revision/current identity checks; those checks are not
        # manufactured from caller ticket fields here.
    except BridgeError:
        raise
    except Exception:
        reject()

def invoke(host,operation,args):
    arguments,required,_=PROFILES[operation]
    if not required<=len(args)<=len(arguments):
        raise BridgeError('GXTXT:ScriptBridge:InvalidArguments','Invalid original Worksheet '+operation+' argument count')
    for arg,value in zip(arguments,args):
        valid=isinstance(value,str)
        if arg in LISTS:
            valid=valid or (isinstance(value,(list,tuple)) and all(isinstance(v,(str,int,float)) and not isinstance(v,bool) for v in value))
            # Row IDs are index values, not a new scientific-array result.
            # CORE's existing argument adapter preserves integer dtypes and
            # managed buffer lifetime; the original viewport owns all bounds.
            if arg=='rowIds' and isinstance(value,(NumericArray,int,float)):
                valid=True
        elif arg in INTEGERS or arg in {'first','last'}:
            valid=valid or isinstance(value,(int,float))
        if not valid:
            raise BridgeError('GXTXT:ScriptBridge:InvalidArguments',arg+' requires its declared original Tcl value; no inferred authority or resource coercion')
    host.call('::GX::modulePublicApiActivate','viewer.scientific_worksheet','SCIENTIFIC_WORKSHEET_API_v1')
    if operation.startswith('operationJob') and operation!='operationJobSubmit':
        _owned_ticket(host,args[arguments.index('ticket')])
    raw=host.call(PREFIX+operation,*args)
    if operation in ('operationJobCollect','refreshOperation'):
        return [text(host,value) for value in host.as_list(raw)]
    return int(raw) if operation=='workspaceValidate' else text(host,raw)
