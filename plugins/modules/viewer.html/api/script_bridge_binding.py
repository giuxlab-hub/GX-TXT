"""Original HTML metadata and inert native run model, without presentation handles."""
# SPDX-License-Identifier: GPL-3.0-or-later
from gxtxt_script_bridge_server import BridgeError

_API = 'HTML_VIEWER_API_v1'
_OWNER = '::GX::HTMLViewer::'
_METHODS = {'api_info': 'apiInfo', 'interactive_info': 'interactiveInfo', 'render': 'render'}
REGISTRATION = {
    'api_id': _API, 'api_version': 1,
    'provider_kind': 'module', 'provider_id': 'viewer.html',
    'documentation_ref': 'plugins/modules/viewer.html/docs/api/HTML_VIEWER_API_v1.md',
    'operations': {
        'api_info': {
            'name': 'api_info', 'summary': 'Read complete original HTML renderer and current-worker availability metadata',
            'arguments': [], 'host_command': _OWNER+'apiInfo',
            'result_contract': 'All original renderer/zoom fields and nested interactive metadata; no presentation creation or GUI/media verification'},
        'interactive_info': {
            'name': 'interactive_info', 'summary': 'Read original fixed installed HTML runtime availability in this worker context',
            'arguments': [], 'host_command': _OWNER+'interactiveInfo',
            'result_contract': 'All original identity, availability, reason, capability and conditional fields; no runtime launch or GUI/media verification'},
        'render': {
            'name': 'render', 'summary': 'Render source text through the original inert HTML native owner',
            'arguments': [{'name': 'source', 'kind': 'UTF-8 HTML text string; original native owner limit 4 MiB', 'required': True}],
            'host_command': _OWNER+'render',
            'result_contract': 'Complete ordered original [style, text] pairs; original Unicode, empty/malformed/size/depth/node behavior; no web runtime, caller paths or source publication'},
    },
}


def _interactive(host, raw):
    result = {str(key): str(value) for key, value in host.as_dict(raw).items()}
    for key in ('capabilities', 'verified_capabilities'):
        if key in result:
            result[key] = [str(value) for value in host.as_list(host.as_dict(raw)[key])]
    for key in ('available', 'rendering_verified'):
        if key in result:
            result[key] = bool(host.tcl.getboolean(result[key]))
    if 'interactive_api_version' in result:
        result['interactive_api_version'] = int(result['interactive_api_version'])
    return result


def invoke(host, operation, args):
    if operation not in _METHODS:
        raise BridgeError('GXTXT:ScriptBridge:UnknownOperation', operation)
    if len(args) != (1 if operation == 'render' else 0) or operation == 'render' and not isinstance(args[0], str):
        raise BridgeError('GXTXT:ScriptBridge:InvalidArguments', 'HTML methods accept only their declared source text or no arguments')
    host.call('::GX::modulePublicApiActivate', 'viewer.html', _API)
    raw = host.call(_OWNER+_METHODS[operation], *args)
    if operation == 'interactive_info':
        return _interactive(host, raw)
    if operation == 'api_info':
        fields = host.as_dict(raw)
        result = {str(key): str(value) for key, value in fields.items()}
        result['api_version'] = int(fields['api_version'])
        result['text_zoom'] = [int(value) for value in host.as_list(fields['text_zoom'])]
        result['interactive'] = _interactive(host, fields['interactive'])
        return result
    return [[str(value) for value in host.as_list(run)] for run in host.as_list(raw)]
