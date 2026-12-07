"""Typed facets of original Fitter owners and their execution-local resources.

The raw Tcl keys and native IDs retain their original lifetime. Only keys
created by this Host are admitted here; scientific state remains in Tcl.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import _tkinter
import uuid

from gxtxt_script_bridge_server import BridgeError, NumericArray

OWNER = '::GX::DatasetCurveFit::'
HANDLE_KEY = 'viewer.dataset_curve_fit.scientific43'
SPECS = {
    'new': ([], 0, 'Execution-local opaque lease for original new/close native resources'),
    'close': (['lease'], 1, 'Release the original owner and invalidate this lease'),
    'componentCatalog': ([], 0, 'Complete original Numeric fit_model_catalog models'),
    'sampleDescriptor': (['sample_id'], 1, 'Complete original sample metadata without generating samples'),
    'publishSampleDataset': (['sample_id', 'name'], 2, 'Original deterministic sample publication receipt'),
    'registeredPreviewInfo': (['reference'], 1, 'Original admitted retained preview including all result fields'),
    'accept': (['lease', 'name'], 1, 'Original execution-scoped accepted native object ID'),
    'acceptSources': (['lease', 'ids', 'names'], 2, 'Original accepted execution-scoped native object IDs'),
    'compareFits': (['lease', 'fit_ids', 'criterion'], 2, 'Complete original model comparison'),
    'familySourcesCreate': (['lease', 'variable', 'members'], 3, 'Original independent family source mapping'),
    'loadSample': (['lease', 'sample_id'], 2, 'Original execution-scoped source native object ID'),
    'loadSource': (['lease', 'dataset', 'x', 'y', 'filters', 'transform_manifest', 'expected_identities'], 5, 'Original execution-scoped source native object ID'),
    'preview': (['lease', 'model', 'scope', 'domain', 'degree', 'initial', 'options'], 4, 'Complete original preview; native IDs belong only to this lease'),
    'publishFitDataset': (['lease', 'name', 'fit_id'], 2, 'Original canonical fit publication receipt'),
    'recipeLoadSettings': (['lease', 'encoded', 'exact'], 2, 'Original settings-loaded metadata'),
    'registeredRecipe': (['lease', 'reference', 'callable_id', 'scope', 'domain', 'options'], 5, 'Original inert registered recipe encoding'),
    'sourceSuggestions': (['lease', 'scope', 'options', 'references'], 1, 'Complete original source advice with unchanged selection/source guards'),
    'workspaceSources': (['lease'], 1, 'Original execution-local source identities and availability'),
    'activateSource': (['lease', 'source_curve_id'], 2, 'Activate an existing original source within this lease'),
}
OPERATIONS = {
    name: dict(name=name, summary='Original Fitter ' + name,
               arguments=[dict(name=arg, kind='execution-local lease' if arg == 'lease' else 'original public value', required=index < minimum) for index, arg in enumerate(arguments)],
               argument_convention=', '.join(arguments), result_contract=result,
               context_contract='Existing authorized Script Bridge Host, current Module and Session; native resources stay execution-local')
    for name, (arguments, minimum, result) in SPECS.items()
}
DEFAULTS = {
    'accept': {'name': ''}, 'acceptSources': {'names': {}},
    'compareFits': {'criterion': 'aicc'},
    'loadSource': {'transform_manifest': {}, 'expected_identities': []},
    'preview': {'degree': 2, 'initial': [], 'options': {}},
    'publishFitDataset': {'fit_id': ''}, 'recipeLoadSettings': {'exact': 0},
    'registeredRecipe': {'options': {}},
    'sourceSuggestions': {'scope': 'all', 'options': {}, 'references': []},
}
for _operation, _defaults in DEFAULTS.items():
    for _argument in OPERATIONS[_operation]['arguments']:
        if _argument['name'] in _defaults:
            _argument['default'] = _defaults[_argument['name']]
ARGUMENT_KINDS = {
    'lease': 'opaque text lease owned by this Host and Session',
    'sample_id': 'one original sampleCatalog ID string',
    'name': 'original public name text; original trimming and validation apply',
    'ids': 'ordered distinct source curve ID string list from this lease',
    'names': 'source curve ID to accepted name text dictionary',
    'fit_ids': 'two to64 accepted native integer IDs or logical fit ID strings in this lease',
    'criterion': 'original rmse, aic, aicc or bic criterion string',
    'variable': 'enabled aligned real or text rank-one grouping Variable ID string',
    'members': 'one to64 distinct grouping values preserving the declared scientific dtype',
    'dataset': 'current canonical Dataset ID string',
    'x': 'enabled real numeric rank-one X Variable ID string',
    'y': 'distinct enabled real numeric rank-one Y Variable ID string',
    'filters': 'ordered original variable/operator/value filter dictionaries',
    'transform_manifest': 'original Curve Source transform manifest dictionary or empty',
    'expected_identities': 'ordered original Dataset scientific identity dictionaries or empty',
    'model': 'original Numeric/Fitter model identity string',
    'scope': 'original source point scope all or selected',
    'domain': 'source string or original min/max/count range, with optional parameter prefix',
    'degree': 'original integer polynomial degree or model order',
    'initial': 'original ordered numeric initial parameter vector or empty',
    'options': 'complete original owner-validated option dictionary',
    'fit_id': 'accepted native integer ID or logical fit ID string, or empty for current preview',
    'encoded': 'inert base64 gxtxt.fit_recipe.v1 source value',
    'exact': 'original 0/1 exact captured Dataset selection-mask flag',
    'callable_id': 'actual registered callable ID string',
    'references': 'ordered original retained result reference dictionaries',
    'source_curve_id': 'existing logical source curve ID in this lease',
}
for _operation, _descriptor in OPERATIONS.items():
    _descriptor['host_command'] = OWNER + _operation
    _descriptor['unit_behavior'] = 'Original owner units and explicit source conversions; the transport performs no numerical unit conversion.'
    for _argument in _descriptor['arguments']:
        _argument['kind'] = ARGUMENT_KINDS.get(_argument['name'], _argument['kind'])
        if _argument['name'] == 'reference':
            _argument['kind'] = 'complete original gxtxt.fit_preview_ref.v1 dictionary' if _operation == 'registeredPreviewInfo' else 'actual Script Registry reference string'
for _operation in ('preview', 'registeredPreviewInfo', 'compareFits', 'familySourcesCreate', 'sourceSuggestions', 'recipeLoadSettings', 'workspaceSources', 'publishFitDataset', 'publishSampleDataset'):
    OPERATIONS[_operation]['result_contract'] += '; source_tcl_utf8 is the complete unchanged inert Tcl owner value. Other nested fields are convenience projections, not a full scientific schema conversion.'
KEY_OPS = set(SPECS) - {'new', 'componentCatalog', 'sampleDescriptor', 'publishSampleDataset', 'registeredPreviewInfo'}


def _error(message):
    raise BridgeError('GXTXT:ScriptBridge:InvalidArguments', message)


def _text(host, value):
    return value.decode('utf-8') if isinstance(value, bytes) else str(host.tcl.call('format', '%s', value))


def _value(host, value):
    """Read Tcl's actual nested types without textifying dictionaries first.

    No value-based dict/list or number guessing: a textual scientific value
    remains textual, including int64/uint64 identities and nonfinite tokens.
    Binary bytearrays are explicit uint8 arrays. Empty Tcl dict/list types
    remain distinct. Original resource descriptors are never reconstructed.
    """
    if isinstance(value, _tkinter.Tcl_Obj):
        if value.typename == 'dict':
            return {_text(host, key): _value(host, host.tcl.call('dict', 'get', value, key)) for key in host.as_list(host.tcl.call('dict', 'keys', value))}
        if value.typename == 'list':
            return [_value(host, item) for item in host.as_list(value)]
        return _text(host, value)
    if isinstance(value, (tuple, list)):
        return [_value(host, item) for item in value]
    if isinstance(value, bytes):
        return NumericArray(list(value), [len(value), 1], dtype='uint8')
    return value


def _handles(host):
    return host.handles.setdefault(HANDLE_KEY, {})


def _component_card(host, raw):
    result = _value(host, raw)
    list_fields = ('parameter_ids', 'parameter_units', 'parameter_meanings', 'parameter_domains')
    for key in list_fields:
        result[key] = [_text(host, item) for item in host.as_list(host.tcl.call('dict', 'get', raw, key))]
    result['initial_parameters'] = NumericArray([float(item) for item in host.as_list(host.tcl.call('dict', 'get', raw, 'initial_parameters'))])
    for key in result.keys() - set(list_fields) - {'initial_parameters'}:
        result[key] = _text(host, host.tcl.call('dict', 'get', raw, key))
    return result


def _source_result(host, raw):
    """Retain the exact inert owner value beside its convenience projection.

    Numeric workers and saved payloads can change Tcl internal representations.
    Therefore the recursive projection is explicitly not a complete scientific
    schema conversion. The exact source text keeps all original fields, empty
    structures, identities, units and numeric tokens without numeric guessing.
    It is data, never a script or callback. Native IDs grant no other API access.
    """
    result = _value(host, raw)
    if not isinstance(result, dict):
        _error('Original Fitter owner returned a non-dictionary result')
    result['source_tcl_utf8'] = _text(host, raw)
    return result


def _typed_node(host, node):
    """Convert the existing owner-declared Workspace graph, never infer a schema."""
    kind, value = host.as_list(node)
    kind = _text(host, kind)
    if kind == 'text':
        return _text(host, value)
    if kind == 'int':
        return int(_text(host, value))
    if kind == 'real':
        return float(_text(host, value))
    if kind == 'bool':
        return bool(host.tcl.getboolean(_text(host, value)))
    if kind == 'null':
        return None
    if kind in ('object', 'resource'):
        return {_text(host, key): _typed_node(host, host.tcl.call('dict', 'get', value, key)) for key in host.as_list(host.tcl.call('dict', 'keys', value))}
    if kind == 'array':
        return [_typed_node(host, item) for item in host.as_list(value)]
    _error('Unsupported original Workspace graph kind ' + kind)


def _preview(host, raw):
    # The canonical owner already declares every persisted scientific field,
    # including dynamic Numeric type trees and owned Resource references.
    # The five transient native fields excluded by original _payload remain
    # explicit execution-local integers alongside that same typed graph.
    native_fields = ('source_id', 'fitted_native', 'residual_native', 'prediction_lower_native', 'prediction_upper_native')
    persistent = host.tcl.call('dict', 'remove', raw, *native_fields)
    result = _typed_node(host, host.call(OWNER + 'nativeResultEncode', persistent))
    for key in native_fields:
        if host.tcl.getboolean(host.tcl.call('dict', 'exists', raw, key)):
            result[key] = int(host.tcl.call('dict', 'get', raw, key))
    return result


def _close(host, lease):
    key, _ = _handles(host)[lease]
    result = host.call(OWNER + 'close', key)
    del _handles(host)[lease]
    return result


def cleanup(host):
    failures = []
    for lease in list(_handles(host)):
        try:
            _close(host, lease)
        except Exception as error:
            failures.append(error)
    if failures:
        raise failures[0]


def _require(host, lease):
    if not isinstance(lease, str) or lease not in _handles(host):
        _error('Unknown, foreign or closed Fitter execution lease')
    key, token = _handles(host)[lease]
    current = _text(host, host.call('::GX::interactiveDocumentSessionToken'))
    if current != token:
        _close(host, lease)
        _error('Fitter Session changed; execution lease was closed')
    return key


def invoke(host, operation, args):
    names, minimum, _ = SPECS[operation]
    if not minimum <= len(args) <= len(names):
        _error('Invalid original Fitter ' + operation + ' argument count')
    host.call('::GX::modulePublicApiActivate', 'viewer.dataset_curve_fit', 'DATASET_CURVE_FIT_API_v1')
    if operation == 'new':
        token = _text(host, host.call('::GX::interactiveDocumentSessionToken'))
        key = host.call(OWNER + 'new')
        lease = 'fitter-' + uuid.uuid4().hex
        _handles(host)[lease] = (key, token)
        return lease
    if operation in KEY_OPS:
        key = _require(host, args[0])
        if operation == 'close':
            _close(host, args[0])
            return ''
        args = [key, *args[1:]]
    raw = host.call(OWNER + operation, *args)
    if operation == 'componentCatalog':
        return [_component_card(host, card) for card in host.as_list(raw)]
    if operation == 'sampleDescriptor':
        return _typed_node(host, host.call('::GX::nativeWorkspaceEncode', ['named', 'fitter_sample_descriptor'], raw))
    if operation in ('loadSample', 'loadSource', 'accept'):
        return int(raw)
    if operation == 'acceptSources':
        return [int(value) for value in host.as_list(raw)]
    if operation == 'registeredRecipe':
        return _text(host, raw)
    if operation == 'activateSource':
        return ''
    result = _source_result(host, raw)
    if operation == 'preview':
        result = {**_preview(host, raw), 'source_tcl_utf8': _text(host, raw)}
    if operation == 'registeredPreviewInfo':
        result['reference'] = {key: bool(host.tcl.getboolean(item)) if key == 'accepted' else _text(host, item) for key, item in host.as_dict(host.tcl.call('dict', 'get', raw, 'reference')).items()}
        result['accepted'] = bool(host.tcl.getboolean(host.tcl.call('dict', 'get', raw, 'accepted')))
        result['preview'] = _preview(host, host.tcl.call('dict', 'get', raw, 'preview'))
    if operation == 'compareFits':
        result = {**host.modules['STATISTICAL_RESULT_SEMANTICS_API_v1']._model_comparison(host, raw), 'source_tcl_utf8': _text(host, raw)}
    if operation == 'sourceSuggestions':
        result['interpretation'] = host.modules['STATISTICAL_RESULT_SEMANTICS_API_v1']._fit_suggestions(host, host.tcl.call('dict', 'get', raw, 'interpretation'))
        for key in ('schema', 'report', 'source_receipt_utf8'):
            result[key] = _text(host, host.tcl.call('dict', 'get', raw, key))
    if operation in ('publishFitDataset', 'publishSampleDataset'):
        # Canonical owner receipt is retained, including its complete metadata.
        return host.record_publications(result)
    return result
