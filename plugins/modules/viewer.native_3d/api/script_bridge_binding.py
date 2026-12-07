"""Read-only Native 3D public identity binding for researcher scripts."""
# SPDX-License-Identifier: GPL-3.0-or-later
from gxtxt_script_bridge_server import BridgeError

REGISTRATION = {
    "api_id": "NATIVE_3D_VIEWER_API_v1", "api_version": 1,
    "provider_kind": "module", "provider_id": "viewer.native_3d",
    "documentation_ref": "plugins/modules/viewer.native_3d/NATIVE_3D_VIEWER_API_v1.md",
    "operations": {
        "source_identity": {
            "name": "source_identity",
            "summary": "Verify current public Viewer scene source identities without exposing paths",
            "arguments": [], "result_contract": "verified scene and layer identity struct",
            "argument_convention": "no arguments", "result_convention": "verified scene and layer identity struct",
        },
    },
}


# These inert native-library methods preserve the existing source_identity route.
for _operation, _label, _result in (
        ('gx3d_abi_version', 'ABI version', 'native ABI integer'),
        ('gx3d_version_utf8', 'library version', 'library UTF-8 version; distinct from module version')):
    REGISTRATION['operations'][_operation] = {
        'name': _operation, 'summary': 'Read the actual legacy native library '+_label,
        'arguments': [], 'argument_convention': 'no arguments', 'result_contract': _result,
    }



# Original current-worker retained value readers; no desktop/event capture.
for _operation in ('workingPlane', 'latestPick'):
    REGISTRATION['operations'][_operation] = {
        'name': _operation,
        'summary': 'Read original current-worker interpreter retained '+_operation,
        'arguments': [], 'argument_convention': 'no arguments',
        'result_contract': ('Complete original retained value dictionary; empty default; vector cells and scalars keep original text. Current worker interpreter only, with no desktop/Document/Dataset/source epoch or automatic-clearing guarantee.'),
        'witness_scope': ('workingPlane: original idle-setter same-Host private fixture proves nonempty values; no public setter. latestPick: default empty actual proof and six-field source contract only; actual nonempty VTK event witness OPEN.'),
    }

def invoke(host, operation, args):
    if operation == 'workingPlane':
        if args:
            raise BridgeError('GXTXT:ScriptBridge:InvalidArguments', 'workingPlane takes no arguments')
        host.call('::GX::modulePublicApiActivate', 'viewer.native_3d', 'NATIVE_3D_VIEWER_API_v1')
        raw = host.as_dict(host.call('::GX::Native3D::workingPlane'))
        return {key: [str(host.tcl.call('format', '%s', cell)) for cell in host.as_list(value)]
                if key in ('origin', 'normal', 'u_axis') else str(host.tcl.call('format', '%s', value))
                for key, value in raw.items()}
    if operation == 'latestPick':
        if args:
            raise BridgeError('GXTXT:ScriptBridge:InvalidArguments', 'latestPick takes no arguments')
        host.call('::GX::modulePublicApiActivate', 'viewer.native_3d', 'NATIVE_3D_VIEWER_API_v1')
        raw = host.as_dict(host.call('::GX::Native3D::latestPick'))
        return {key: [str(host.tcl.call('format', '%s', cell)) for cell in host.as_list(value)]
                if key in ('position', 'normal') else str(host.tcl.call('format', '%s', value))
                for key, value in raw.items()}
    if operation in ('gx3d_abi_version', 'gx3d_version_utf8'):
        return host.modules['NATIVE_3D_ENGINE_API_v1'].legacy_metadata(operation, args)
    if operation != "source_identity" or args:
        raise BridgeError("GXTXT:ScriptBridge:InvalidArguments", "source_identity takes no arguments")
    host.call("::GX::modulePublicApiActivate", "viewer.native_3d", "NATIVE_3D_VIEWER_API_v1")
    scene = host.as_dict(host.call("::GX::Native3D::verifySourceIdentity"))
    layers = host.as_dict(scene["layers"])
    safe_layers = {}
    for layer_id, value in layers.items():
        layer = host.as_dict(value)
        safe_layers[layer_id] = {key: layer.get(key, "") for key in
                                 ("kind", "source_mode", "dataset_id", "sha256",
                                  "source_dataset_id", "source_dataset_sha256")}
    return {"provider_id": "viewer.native_3d", "viewer_id": "native_3d",
            "source_verified": True, "layers": safe_layers}
