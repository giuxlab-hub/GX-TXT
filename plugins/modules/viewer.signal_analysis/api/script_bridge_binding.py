"""Provider-owned typed client of the existing Signal Viewer headless owner."""
# SPDX-License-Identifier: GPL-3.0-or-later
from gxtxt_script_bridge_server import BridgeError

_SCHEMA = {
    'apiInfo': ([], 'API identity/version, headless scope and execution owner'),
    'design': ([], 'Validated inert installed Viewer design; no widget creation'),
    'handlers': ([], 'Inert action-to-command metadata; strings grant no invocation authority'),
    'methods': ([], 'Existing Signal Dataset method IDs'),
    'submit': ([('parameters', 'struct')], 'Existing durable Scientific Execution submission receipt'),
    'status': ([('job', 'string')], 'Current Session-owned scientific Job status'),
    'cancel': ([('job', 'string')], 'Existing owner-scoped scientific Job cancellation receipt'),
}
REGISTRATION = {
    'api_id': 'SIGNAL_ANALYSIS_VIEWER_API_v1', 'api_version': 1,
    'provider_kind': 'module', 'provider_id': 'viewer.signal_analysis',
    'documentation_ref': 'plugins/modules/viewer.signal_analysis/MANUAL.md',
    'operations': {name: {'name': name, 'summary': result,
        'arguments': [{'name': key, 'kind': kind, 'required': True} for key, kind in arguments],
        'argument_convention': ', '.join(key for key, _ in arguments),
        'result_contract': result, 'result_convention': result}
        for name, (arguments, result) in _SCHEMA.items()},
}


def invoke(host, operation, args):
    if operation not in _SCHEMA:
        raise BridgeError('GXTXT:ScriptBridge:UnknownOperation', operation)
    schema, _ = _SCHEMA[operation]
    if len(args) != len(schema):
        raise BridgeError('GXTXT:ScriptBridge:InvalidArguments', operation+' has invalid argument count')
    for value, (name, kind) in zip(args, schema):
        if kind == 'string' and not isinstance(value, str) or kind == 'struct' and not isinstance(value, dict):
            raise BridgeError('GXTXT:ScriptBridge:InvalidArguments', name+' must be '+kind)
    # The normal module/entrypoint owner admits the installed public service.
    # Graphical presentation enablement does not disable headless science.
    host.call('::GX::modulePublicApiActivate', 'viewer.signal_analysis', 'SIGNAL_ANALYSIS_VIEWER_API_v1')
    raw = host.call('::GX::SignalAnalysisViewer::'+operation, *args)
    if operation == 'design':
        # The existing declared Viewer/Workspace codec owns every field shape.
        # Decode that typed graph before transport; do not infer Tcl string/list types.
        typed = host.call('::GX::viewerGuiWorkspaceEncode', {'design': raw})
        decoded = host.call('::GX::nativeWorkspaceDecode', typed)
        return host.normalize(decoded)['design']
    if operation == 'apiInfo':
        result = {str(k): str(v) for k, v in host.as_dict(raw).items()}
        result['api_version'] = int(result['api_version'])
        return result
    if operation == 'methods':
        return [str(value) for value in host.as_list(raw)]
    return host.normalize(raw)
