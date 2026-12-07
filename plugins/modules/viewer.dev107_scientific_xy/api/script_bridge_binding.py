"""Original generated-owner handler prefixes as inert UTF8 metadata."""
# SPDX-License-Identifier: GPL-3.0-or-later
from gxtxt_script_bridge_server import BridgeError

_MODULE = 'viewer.dev107_scientific_xy'
_API = 'GENERATED_VIEWER_API_v1'
_OWNER = '::GX::Generated_viewer_dev107_scientific_xy::handlers'

REGISTRATION = {
    'api_id': _API, 'api_version': 1,
    'provider_kind': 'module', 'provider_id': _MODULE,
    'documentation_ref': 'plugins/modules/viewer.dev107_scientific_xy/MANUAL.md',
    'operations': {
        'handler_values': {
            'name': 'handler_values',
            'summary': 'Read exact original generated handler-prefix metadata',
            'arguments': [],
            'host_command': _OWNER,
            'result_contract': 'Original handler ID to complete field dictionary; command and enabled Tcl-prefix lists remain exact UTF8 strings, never callable values or invocation/Viewer grants',
        },
    },
}


def invoke(host, operation, args):
    if operation != 'handler_values':
        raise BridgeError('GXTXT:ScriptBridge:UnknownOperation',
                          'Only generated handler_values metadata is registered')
    if args:
        raise BridgeError('GXTXT:ScriptBridge:InvalidArguments',
                          'handler_values takes no owner, command, callback, root or context arguments')
    # Normal Module declaration/entrypoint/source admission remains authoritative.
    # Activate the exact GENERATED owner, never a restricted C++ Viewer owner.
    host.call('::GX::modulePublicApiActivate', _MODULE, _API)
    raw = host.call(_OWNER)
    text = lambda value: str(host.tcl.call('format', '%s', value))
    return {text(action): {text(field): text(value)
                           for field, value in host.as_dict(fields).items()}
            for action, fields in host.as_dict(raw).items()}
