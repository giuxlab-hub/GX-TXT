"""Pure metadata and inert table transport for the existing Statistical Viewer."""
# SPDX-License-Identifier: GPL-3.0-or-later
from gxtxt_script_bridge_server import BridgeError

_SCHEMA = {
    'apiInfo': ([], 'API identity/version, headless scope and existing execution owner'),
    'design': ([], 'Validated inert installed Viewer design; no widget creation'),
    'handlers': ([], 'Inert action-to-command metadata; strings grant no invocation authority'),
    'providers': ([], 'Current installed targeted Analysis capabilities and Configuration fields'),
    'table': ([('variables', 'list of strings')], 'Inert Repeatable Config rows; no Dataset read or Variable validation'),
}
REGISTRATION = {
    'api_id': 'STATISTICAL_ANALYSIS_VIEWER_API_v1', 'api_version': 1,
    'provider_kind': 'module', 'provider_id': 'viewer.statistical_analysis',
    'documentation_ref': 'plugins/modules/viewer.statistical_analysis/MANUAL.md',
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
    if operation == 'table' and (not isinstance(args[0], (list, tuple)) or
                                not all(isinstance(value, str) for value in args[0])):
        raise BridgeError('GXTXT:ScriptBridge:InvalidArguments', 'variables must be a list/cell of strings')
    host.call('::GX::modulePublicApiActivate', 'viewer.statistical_analysis', 'STATISTICAL_ANALYSIS_VIEWER_API_v1')
    raw = host.call('::GX::StatisticalAnalysisViewer::'+operation, *args)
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
    if operation == 'table':
        result = host.as_dict(raw)
        rows = []
        for value in host.as_list(result['rows']):
            row = host.as_dict(value)
            rows.append({'id': str(row['id']),
                         'values': {str(k): str(v) for k, v in host.as_dict(row['values']).items()}})
        return {'api_id': str(result['api_id']), 'rows': rows}
    if operation == 'providers':
        providers = []
        for value in host.as_list(raw):
            provider = host.as_dict(value)
            result = host.normalize(provider)
            for key in ('available', 'host_only', 'analysis_visible'):
                result[key] = bool(int(provider[key]))
            result['request_fields'] = [str(v) for v in host.as_list(provider['request_fields'])]
            result['fields'] = {str(k): host.normalize(host.as_dict(v))
                                for k, v in host.as_dict(provider['fields']).items()}
            providers.append(result)
        return providers
    return host.normalize(raw)
