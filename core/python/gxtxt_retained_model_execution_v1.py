"""Original-host fences and registered execution for installed retained models."""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import json
import math
import os
from pathlib import Path
import sys
import time

from gxtxt_script_bridge_server import ROOT, BridgeError, NumericArray
from gxtxt_mathematical_worker_v1 import read_regular, framework_file, identity
from gxtxt_python_source_observation_v1 import observations
from gxtxt_installed_provider_context_v1 import InstalledProviderContext


DENSE_KERNEL = 'plugins/modules/math.numeric/api/octave/gxtxt_numeric_dense_polynomial_v1.m'
PREFIX_KERNEL = 'plugins/modules/math.numeric/api/octave/gxtxt_numeric_geometric_prefix_v1.m'
NUMERIC_TABLE = 'plugins/modules/math.numeric/api/operations_v1.tsv'
C108_NUMERIC_TABLE_SHA256 = '99d534b2143d4fa6183cda74dddc727bf4b88d11246c7bd2be4dc52f046ccd95'
NUMERIC_DISPATCHER = 'plugins/modules/math.numeric/api/octave/gxtxt_numeric_v1.m'

# Exact JOB05 retained-polynomial transition to the reviewed installed Numeric route.
# Each changed member is bound as a complete byte pair, including unrelated branches.
_JOB05_NUMERIC_TRANSITIONS = {
    'core/octave/graphics/gxtxt_plot_config.m':
        ((8140, 'dced48d78676dab55ca3ea0f195005b7d86608281c2b75c1d47be999fd5f5136'), (8213, '848b4c6ffb0a165eb0c241cb03599910ee4b6086e3ee15b94bab6e559056a788')),
    'core/octave/io/gxtxt_plot_dataset_v2.m':
        ((3889, '71d380d816855b186d98a8db45117fb66418bbdf97875a35ac1b07f56ae27dfd'), (4459, 'a0d236fb4c9a20016c0b1ab406e69e1541f0b0ff9501e8219ead9fd7dd7d3edb')),
    'core/octave/io/gxtxt_publication_v2_finalize.m':
        ((413, 'ecb7cc15732271dc1301c7dd9fc5dc607f54775ebbb0cfe2e6f1ea60cf5c131b'), (512, '94d8e1c0bd8796142571f20dc8b6b9f962fb0740d06689fd4f68eda5d5d28e7c')),
    'core/octave/units/gxtxt_unit_expression_dimensions_v1.m':
        ((9437, '98655f97d1370cb41c58b07a2ede5675d2fe437b113c4626482dab8c1c5bdc9d'), (9446, '790ce26ac031ee9b23cb1a4833967cd5431c8425bbf2c5450a819cae82b357ae')),
    'core/octave/units/gxtxt_unit_parse.m':
        ((4015, '1cdb999326a192600ec99a3c17759556a9633f5441b2bccc0c49fa543572a83a'), (4773, 'bdb2cc62ed3785eede8a8ce52a3c8df6db8256fce956a694b0d86226f9f7aba3')),
    'core/octave/util/gxtxt_debug_capture.m':
        ((4423, '521cf79c206ad83dfa6b00e4283032311978a86f6b4b3d745db5126256054836'), (5464, '4256493728c20386560acbe2635aa716fc8d2131ec7afb9795d7f07c39bb1a3f')),
    'core/tcl/unit_registry_api_v1.tcl':
        ((33053, '1a388520c911ad336bfe777dbd77256fadb1b50586ebf77ddcadc42d0afb26ef'), (33704, 'b818c4a9eb4e02cd21493947394394a7fdd7911c1a4d5ffa3d95d5527a005d62')),
    'plugins/modules/math.numeric/api/numeric_api_v1.tcl':
        ((98680, 'bd0c9c55e4de22a37f0281d270aee245c59315f06321ff9fdabf637f4aaa09d7'), (99432, '233f9fa01f51499042c36888f933908b73af57cd1e51eb49930ab11efd25d4ce')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_curve_models_v1.m':
        ((14150, '8badd5c52d63a560f6b1146cee32a3cceae5ddba73eb07fc72da8bdd53cf2bde'), (14208, '5f2d0f3d5477bdcadf159c64c7b4316a8b527164f1962c92a063c52d5df1b9af')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_dense_polynomial_v1.m':
        (None, (10544, '90f647ffb67d6a4d093d0c99bd808b5b260733448383f95957b8b3488862f414')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_expression_v1.m':
        ((13861, '2381d439fc434277bca02fcb3aa1b76ff02dd49aaa66c7d1d959f44cbe8703c5'), (15324, 'cb9e2c2270d862cd2b5f032d5f5f18ecdc0aaf8d79904b7ece45c46c7f3cfcd1')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_finite_polynomial_v1.m':
        (None, (8458, '75eedc261ed6779d8c9a971cdd79f4b5a448d15a5cf304b14fa99283115e9179')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_model_call_v1.m':
        ((5733, 'c4af9db299700f14d484364097e9e58b3e9cf6dd62a7ebfcdcc32d01cbf2997c'), (9537, 'a0ea314135f87d276fce065db3891cc2ab01710ea565a55cd6dff6fcbcb04ae9')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_sum_empty_policy_v1.m':
        (None, (1522, '03e2bc3133997e789baf787c04306a3d67b421081c64e99afd37c4bf300d996a')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_v1.m':
        ((151073, 'b3acf2aca1675d88a328ffea93bac79104a9a3b05e74e2690ac7630ca86bd05c'), (158740, 'dba9ce38937e36c116f19f8519bcad7b8abc5cfaa2d1070f13856ac158b638d5')),
    'plugins/modules/math.numeric/api/operations_v1.tsv':
        ((59999, '455db4cf2303031cd1f6cbb530a6fed04565cc4b96dbe4704b3075dde3beb706'), (61760, 'e6423415ed46a8f99c655be01edc6cf928ab04bbd76a6cf9d8783669653b16aa')),
    'plugins/modules/math.numeric/api/script_bridge_binding.py':
        ((102534, '4b6cf170a53ae8eeef6f70540f033b4e0746e030c6b4d59fcdc6dde9a299d3bc'), (105758, '9bd950ed8de4364b8fec62a25c489f389165944126aeb13c4c515b9e8e951aa1')),
    'plugins/modules/math.numeric/api/script_bridge_operative.py':
        ((9602, 'c25c6611da9035758724ab56ca0ac1f397927696fe73eff899569796b1289254'), (11425, 'cce590d72a671eedf0f03ef2aad6b1e0fb16fef099e11220f367d51e5055dbc4')),
    'plugins/modules/math.numeric/runtime/finite_polynomial_worker.m':
        (None, (1213, '0da4a30c6aba5882773931882d84385ce24feadc83e567a4753dc8b520abd23b')),
    'plugins/modules/math.numeric/runtime/gxtxt_numeric_finite_profile_source_v1.m':
        (None, (1369, '09392011e36bbe3a841ac8b1ffbcc827b3f5589e91a37401272e26cd54243ed7')),
    'plugins/modules/math.numeric/runtime/gxtxt_numeric_retained_guard_v1.m':
        ((5573, 'd388173e517749f762b8b2e2c1bf3cad9e42fa521d1aea23b1656f871dcc1db0'), (5839, '1c5da17c297ce1a5d1d8a7d2c564571ad4a62a2c11f142bde2ef4e156c623838')),
}

_DENSE_DISPATCH = (
    b"      plan = varargin{4};\n"
    b"      if (isstruct(plan) && isscalar(plan) && isfield(plan,'schema') && ...\n"
    b"          isequal(plan.schema,'gxtxt.finite-polynomial.binary64-program.v2'))\n"
    b"        out = gxtxt_numeric_dense_polynomial_v1(varargin{:});\n"
    b"      else\n"
    b"        out = gxtxt_numeric_finite_polynomial_v1(varargin{:});\n"
    b"      endif\n"
)

_PREFIX_DISPATCH = (
    b"    case 'geometric_prefix_evaluate'\n"
    b"      require_nargs(op,varargin,4,4);\n"
    b"      out = gxtxt_numeric_geometric_prefix_v1(varargin{:});\n"
)
_PREFIX_TABLE_ROW = (
    b"geometric_prefix_evaluate|none|reduction|tcl,octave,bridge|4|coordinates,column_indices,visit_indices,plan|"
    b"vector,vector,vector,structured|coordinate_by_term|none|none|structured|one_column_per_result_field|"
    b"error|dimensionless|Evaluate a bounded geometric series prefix in its declared order|bounded_indexed_sum|none\n"
)


def without_prefix_dispatch(raw):
    """Remove exactly the prefix switch arm for comparison to a saved digest."""
    if raw.count(_PREFIX_DISPATCH) == 1:
        return raw.replace(_PREFIX_DISPATCH, b'', 1)
    return raw


def without_prefix_table_row(raw):
    """Remove exactly the prefix registration for comparison to a saved digest."""
    if raw.count(_PREFIX_TABLE_ROW) == 1:
        return raw.replace(_PREFIX_TABLE_ROW, b'', 1)
    return raw


def without_dense_dispatch(raw):
    """Reverse the exact isolated v2 branch; callers check the original preimage."""
    anchor = b"    case 'finite_polynomial_evaluate'\n      require_nargs(op,varargin,4,4);\n"
    inserted = anchor + _DENSE_DISPATCH
    if raw.count(inserted) == 1:
        return raw.replace(inserted, anchor + b"      out = gxtxt_numeric_finite_polynomial_v1(varargin{:});\n", 1)
    return raw


def fail(code, message):
    raise BridgeError('GXTXT:MathematicalProvider:'+code, message)


def _mathematical_modules():
    """Import fixed trusted owner modules, never source-selected names/paths."""
    directory = ROOT / 'core/mathematics'
    names = ('schema_dispatch_v1', 'retained_state_transport_v1',
             'original_numeric_value_v1', 'unit_type_semantics_v1')
    for name in names:
        current = sys.modules.get(name)
        if current is not None and Path(current.__file__).resolve() != directory / (name+'.py'):
            fail('Unavailable', 'A mathematical owner has a foreign loaded implementation')
    sys.path.insert(0, str(directory))
    try:
        from schema_dispatch_v1 import NativeJsonCodec, SchemaCatalog, SchemaDocument, OperatorBinding
        from retained_state_transport_v1 import RetainedState
        from original_numeric_value_v1 import prepare_original_numeric_value
        from unit_type_semantics_v1 import OriginalUnitAuthority
    finally:
        sys.path.remove(str(directory))
    return NativeJsonCodec, SchemaCatalog, SchemaDocument, OperatorBinding, RetainedState, prepare_original_numeric_value, OriginalUnitAuthority


class EvaluatedModelResult(dict):
    """Original typed result with a trusted post-encoding schema owner."""
    def __init__(self, context, catalog, schema_sha256, receipt, result):
        super().__init__(receipt=receipt, result=result)
        self.context, self.catalog, self.schema_sha256 = context, catalog, schema_sha256

    def validate_wire(self, encoded):
        self.context.assert_current(full_digest=True)
        raw = json.dumps(encoded,ensure_ascii=False,separators=(',',':')).encode('utf-8')
        self.catalog.validate_document(raw,'urn:gxtxt:mathematics:retained-evaluation-wire:v1',self.schema_sha256)
        self.context.remaining_ms()


class ConstructedFunctionResult(dict):
    """A complete native carrier, fenced again on its actual original wire."""
    def __init__(self, context, owner, source, carrier, receipt):
        import numpy as np
        super().__init__(receipt=receipt, function_uint8=NumericArray(
            np.frombuffer(carrier,dtype=np.uint8).copy(),[len(carrier),1]))
        self.context,self.owner,self.source=context,owner,source
        self.count,self.digest=len(carrier),hashlib.sha256(carrier).hexdigest()

    def validate_wire(self, encoded):
        from gxtxt_script_bridge_server import encode_value
        from gxtxt_scientific_binary_v1 import DTYPES,open_buffer
        self.context.assert_current()
        self.owner.validate(self.source)
        if (type(encoded) is not dict or set(encoded)!={'kind','fields'} or
                encoded['kind']!='struct' or set(encoded['fields'])!={'receipt','function_uint8'} or
                encoded['fields']['receipt']!=encode_value(self['receipt'])):
            fail('Protocol','Constructed function lost its exact receipt/wire owner')
        wire=encoded['fields']['function_uint8']
        if (set(wire)!={'kind','shape','array_id','binary'} or wire['kind']!='numeric_array' or
                wire['shape']!=[self.count,1] or wire['binary'].get('version')!=2 or
                wire['binary'].get('shape')!=wire['shape']):
            fail('Protocol','Constructed function requires an original owned uint8 carrier')
        scope=os.environ.get('GXTXT_BRIDGE_WORKSPACE')
        if not scope:
            fail('Protocol','Constructed function has no original execution Resource owner')
        fd,dtype,count=open_buffer(scope,wire['binary'])
        try:
            before=identity(os.fstat(fd))
            if dtype!=DTYPES['uint8'] or count!=self.count:
                fail('Protocol','Constructed function Resource type/count changed')
            raw=os.pread(fd,count,0)
            if (len(raw)!=count or hashlib.sha256(raw).hexdigest()!=self.digest or
                    identity(os.fstat(fd))!=before):
                fail('SourceChanged','Constructed function carrier changed during encoding')
        finally:
            os.close(fd)
        self.context.assert_current()


class ModelExecutionContext(InstalledProviderContext):
    """One held invocation; no cached permission or refresh-to-accept drift."""
    def __init__(self, host, provider, started_at, *, stored_evaluation=False):
        self.stored_evaluation = stored_evaluation
        super().__init__(host, provider, started_at,
            profile_collection='retained_profiles', operation_id='evaluate',
            backend_schema='gxtxt.numeric.original-backend-closure.v1')
        # The original runner keeps its startup policy. An unprofiled user or
        # working-directory startup script is unavailable, never suppressed.
        self.startup_absences = tuple({Path.home()/'.octaverc', Path.cwd()/'.octaverc'})
        if any(path.exists() or path.is_symlink() for path in self.startup_absences):
            fail('BackendUnavailable', 'This installed profile does not admit a user or working-directory Octave startup script')
        self._capture_backend_files()
        # The original installed-package verifier owns complete module member
        # and checksum-alias coverage. Activation alone does not perform it.
        self.inventory = str(host.call('::GX::pluginVerifyInstalledInventory', str(ROOT/'plugins/modules/math.numeric')))
        host.call('::GX::modulePublicApiActivate', 'math.numeric', 'NUMERIC_API_v1')
        self.registration = host.registered_operation_snapshot('NUMERIC_API_v1', 'polynomial_evaluate')
        loaded = getattr(host.modules['NUMERIC_API_v1'],'_surface_source_snapshots',{})
        if set(loaded) != {'metadata','operative','raw'}:
            fail('RegistrationChanged','Original Numeric adapters lack held loaded-source observations')
        self.loaded_surfaces = {name:dict(record) for name,record in loaded.items()}
        for record in self.loaded_surfaces.values():
            expected = self.files.get(record['path'])
            if expected is None or expected[:2] != (record['physical_version'],record['sha256']):
                fail('RegistrationChanged','Loaded Numeric adapter differs from the admitted installed source')
        delegate = self.profile['delegate']
        if (self.registration['api_version'] != delegate['api_version'] or
                self.registration['provider_id'] != 'math.numeric' or
                self.registration['provider_kind'] != 'module' or
                self.registration['entry_source']['raw_sha256'] != delegate['entry_source_sha256']):
            fail('RegistrationChanged', 'The original registered Numeric delegate differs from this profile')
        host.call('::GX::NumericAPIv1::requireCapability', 'polynomial_fit')
        self.command = self._text(host.call('::GX::NumericAPIv1::_octaveCommand'))
        self.command_path = self._resolved_command()
        if not self.portable_runtime and self.command_path != self.backend['numeric_selected_command']:
            fail('BackendUnavailable', 'Actual Numeric-selected Octave differs from the installed scientific runtime')
        self.path_environment = os.environ.get('PATH')
        self.configured_command = self._configured_octave()
        self._owners = _mathematical_modules()
        self.unit_authority = self._owners[-1](host.tcl)
        self.unit_context = self.unit_authority.export_source_context()
        self.unit_authority.unit({'unit_id':'1', 'quantity_semantics':'linear',
                                  'registry_context_sha256':self.unit_context['fingerprint_sha256']})
        self.python_sources=self._scientific_python_sources()
        self.assert_current()


    def _scientific_python_sources(self):
        loaded=observations()
        required={'schema_dispatch_v1','retained_state_transport_v1','original_numeric_value_v1',
                  'scalar_semantics_v1','unit_type_semantics_v1','definition_graph_v1','numpy',
                  'gxtxt_retained_model_execution_v1','gxtxt_installed_provider_context_v1',
                  'gxtxt_function_read_contract_v1','gxtxt_mathematical_worker_v1',
                  'gxtxt_cell_v1','gxtxt_scientific_binary_v1'}
        if not required<=set(loaded):
            fail('PythonSourceUnavailable','Scientific Python owners lack original held-source observations')
        expected = self._python_source_digests(loaded, required)
        selected={}
        for name,record in loaded.items():
            if name in ('declared_physical_surface_v1', 'laplace_pulse_function_v1',
                        'laplace_pulse_notation_v1', 'variational_quadratic_function_v1',
                        'accepted_polynomial_function_v1', 'accepted_polynomial_state_v1', 'accepted_curve_function_v1', 'accepted_fitted_models_v1'):
                continue
            filename=record['path']
            if (name in required or name.startswith('numpy.') or
                    filename.startswith(str(ROOT/'core/mathematics')+'/') or
                    name in ('fractions','numbers','decimal','_decimal','dataclasses',
                             'gxtxt_function_object_host_v1','gxtxt_function_execution_v1','gxtxt_script_inspection')):
                if not record['cached_owner_current']:
                    fail('PythonSourceChanged','Loaded scientific Python module or loader owner changed')
                if expected.get(filename)!=record['sha256']:
                    fail('PythonSourceChanged','Loaded scientific Python bytes differ from the expected backend')
                if identity(Path(filename).stat(follow_symlinks=False))!=record['physical_version']:
                    fail('PythonSourceChanged','Loaded scientific Python source incarnation changed')
                selected[name]=record
        return selected




    def _configured_octave(self):
        present = bool(int(self.host.tcl.call('info','exists','::GX::cfg(octave_cmd)')))
        return (present, self._text(self.host.tcl.call('set','::GX::cfg(octave_cmd)')) if present else '')


    def _resolved_command(self):
        if Path(self.command).is_absolute():
            return str(Path(self.command).resolve())
        resolved = self.host.as_list(self.host.tcl.call('auto_execok',self.command))
        if len(resolved) != 1:
            fail('BackendUnavailable','The original Numeric command has no single executable identity')
        return str(Path(self._text(resolved[0])).resolve())

    def assert_current(self, *, full_digest=False):
        self.remaining_ms()
        self._check_python_state()
        if (getattr(self.host.modules['NUMERIC_API_v1'],'_surface_source_snapshots',{}) != self.loaded_surfaces or
                int(self.host.call('::GX::NumericAPIv1::_retainedSourceCheck')) != 1):
            fail('SourceChanged','Original loaded Numeric implementation changed')
        if (any(path.exists() or path.is_symlink() for path in self.startup_absences) or
                any(os.environ.get(key) != expected for key,expected in self.backend['environment'].items())):
            fail('SourceChanged', 'Original Numeric runtime startup or environment changed')
        if (self._text(self.host.call('::GX::NumericAPIv1::_octaveCommand')) != self.command or
                self._resolved_command() != self.command_path or os.environ.get('PATH') != self.path_environment or
                self._configured_octave() != self.configured_command or
                self.host.registered_operation_snapshot('NUMERIC_API_v1', 'polynomial_evaluate') != self.registration):
            fail('SourceChanged', 'Original Numeric registration or runtime selection changed during evaluation')
        # A stored read and its numerical child share one held invocation.
        # Fresh hashes bracket execution, including encoded delivery. Between
        # those points every path retains its original nine-field identity.
        self._check_provider_files(digests=full_digest or not self.stored_evaluation)

    def _retained_schema_catalog(self, codec=None):
        """Reuse this invocation's catalog only after holding the same documents again."""
        Codec, Catalog, Document, Operator, _, _, _ = self._owners
        documents = tuple(Document(row['schema_id'], row['sha256'],
            self._framework(row['path'], 1048576, row['sha256'])) for row in self.catalog_value['schemas'])
        operators = tuple(Operator(row['operator_id'], row['schema_id'], row['schema_sha256'])
                          for row in self.catalog_value['operators'])
        snapshot = getattr(self, '_retained_schema_snapshot', None)
        if snapshot is None:
            if codec is None:
                codec = Codec(ROOT/'core/workspace/libgxtxt_workspace.so')
            catalog = Catalog(codec, documents, operators)
            self._retained_schema_snapshot = (documents, operators, codec, catalog)
        else:
            prior_documents, prior_operators, codec, catalog = snapshot
            if documents != prior_documents or operators != prior_operators:
                fail('SourceChanged', 'The retained Function schema snapshot changed during this invocation')
        self.remaining_ms()
        return codec, catalog

    def _checked_state(self, raw_arguments, worker, *, historical_read=True):
        """Adopt the exact original state proved by the drained managed owner."""
        if historical_read and hasattr(self, 'read_contract'):
            current, model = self._checked_function_read_proof(raw_arguments, worker, 'evaluate')
            declaration = current['declaration']
            profile_sha = self.read_contract['reference']['profile_sha256']
        else:
            model, declaration = worker['model'], worker['declaration']
            profile_sha = hashlib.sha256(self.profile_bytes).hexdigest()
        if (model['profile_sha256'] != profile_sha or
                declaration['catalog_sha256'] != self.files[str(ROOT/'core/mathematics/runtime/catalog.json')][1] or
                declaration['runtime_sha256'] != self.files[str(ROOT/'core/mathematics/runtime/runtime.json')][1] or
                declaration['bundle_sha256'] != self.files[str(ROOT/'core/mathematics/runtime/implementation.json')][1]):
            fail('SourceChanged', 'Managed semantic proof differs from the held installed context')
        State = self._owners[4]
        codec, catalog = self._retained_schema_catalog()
        records = self.catalog_value['schemas']
        value = codec.decode(raw_arguments)
        if set(value) != {'state'}:
            fail('ProfileArguments', 'Only the installed state argument is admitted')
        rows = {r['schema_id']:r for r in records}
        state_bytes = json.dumps(value['state'],ensure_ascii=False,separators=(',',':')).encode('utf-8')
        state = State(codec,catalog,state_bytes,rows['urn:gxtxt:p012:proposal:complete-retained-state:v1']['sha256'],
                      rows['urn:gxtxt:p012:proposal:retained-target:v1']['sha256'])
        if state.projection_sha256 != model['state_projection_sha256']:
            fail('SourceChanged', 'Original Numeric input differs from the managed semantic proof')
        canonical_sha = hashlib.sha256(codec.canonical(state_bytes).encode('utf-8')).hexdigest()
        if canonical_sha != model['state_canonical_sha256']:
            fail('SourceChanged', 'Complete retained state context differs from the semantic proof')
        return codec,catalog,rows,state,value['state']

    def prove_arguments(self, control):
        """Keep the original drained retained-state proof for this profile."""
        run = self.host.modules['MATHEMATICAL_MODEL_PROVIDER_API_v1']._run
        if hasattr(self, 'read_contract'):
            return run(self.host, '::GX::MathematicalWorker::_startInstalledReadContractResource',
                self.provider, self.read_contract['reference']['manifest_sha256'],
                control, timeout_ms=self.remaining_ms())
        return run(self.host, '::GX::MathematicalWorker::_startInstalledModelResource',
                   self.provider, control, timeout_ms=self.remaining_ms())

    def _function_owner(self, codec, catalog):
        """The same fixed installed source/Unit owner for construct and read."""
        if hasattr(self, 'read_owner'):
            self.assert_current()
            return self.read_owner
        directory=ROOT/'core/mathematics'
        names=('provider_manifest_v1','retained_polynomial_function_v1','retained_polynomial_notation_v1')
        for name in names:
            current=sys.modules.get(name)
            if current is not None and Path(current.__file__).resolve()!=directory/(name+'.py'):
                fail('Unavailable','Function construction has a foreign loaded implementation')
        sys.path.insert(0,str(directory))
        try:
            from provider_manifest_v1 import ProviderManifest
            from retained_polynomial_function_v1 import PolynomialFunction,encoded
            import retained_polynomial_notation_v1
        finally:
            sys.path.remove(str(directory))
        self.assert_current()
        registration=self.catalog_value['provider_schema']
        definition=self.host.as_dict(self.discovery['declaration'])
        manifest=self._framework(Path(str(definition['manifest'])).relative_to(ROOT).as_posix(),1048576)
        declaration=ProviderManifest(codec,catalog,manifest,registration['schema_id'],registration['sha256'],
                                     self.provider,codec.decode(manifest)['provider_version'])
        return PolynomialFunction(codec,catalog,self.catalog_value['schemas'],declaration,
                                  self.profile_bytes,self.unit_authority,ROOT)

    def _select_function_read_owner(self, source, codec):
        """Resolve only read data, preserving the actual current Numeric owner."""
        codec, catalog = self._retained_schema_catalog(codec)
        records = self.catalog_value['schemas']
        current = self._function_owner(codec, catalog)
        if source.get('provider') == current.binding:
            return
        self.read_contract = self._capture_function_read_contract(source, current.declaration)
        self.read_current_declaration = current.declaration
        from provider_manifest_v1 import ProviderManifest
        from retained_polynomial_function_v1 import PolynomialFunction
        registration = self.catalog_value['provider_schema']
        raw = self.read_contract['provider_bytes']
        self.read_declaration = ProviderManifest(codec, catalog, raw,
            registration['schema_id'], registration['sha256'], self.provider,
            codec.decode(raw)['provider_version'])
        self.read_owner = PolynomialFunction(codec, catalog, records, self.read_declaration,
            self.read_contract['profile_bytes'], self.read_unit_authority, ROOT)
        if source.get('provider') != self.read_owner.binding:
            fail('FunctionSource', 'The carrier does not preserve its exact authenticated historical binding')

    def construct(self, raw_arguments, domain, title, worker):
        """CORE construction of C02/C03; no numerical evaluation or commit."""
        codec,catalog,rows,state,state_value=self._checked_state(raw_arguments,worker)
        owner=self._function_owner(codec,catalog)
        from retained_polynomial_function_v1 import encoded
        source=owner.construct(state_value,domain['lower'],domain['upper'],title=title)
        receipt=owner.validate(source)
        receipt.update(schema='gxtxt.retained-polynomial.function-construction.v1',
            provider_id=self.provider,profile_sha256=hashlib.sha256(self.profile_bytes).hexdigest(),
            request_raw_sha256=hashlib.sha256(raw_arguments).hexdigest(),
            unit_context_sha256=self.unit_context['fingerprint_sha256'],
            registered_execution_performed=False,mathematical_dataset_admission=False,
            wall_budget_ms=self.wall_limit_ms)
        carrier=codec._tcl.call('::GX::workspaceNative','mathematical_carrier_encode',encoded(source))
        if type(carrier) is not bytes:
            fail('Protocol','Original mathematical carrier did not retain byte-array identity')
        self.assert_current()
        receipt.update(carrier_byte_count=len(carrier),carrier_sha256=hashlib.sha256(carrier).hexdigest())
        return ConstructedFunctionResult(self,owner,source,carrier,receipt)

    def decode_function(self, carrier):
        """Decode exact inert native bytes; admission follows the real proof."""
        Codec=self._owners[0]
        codec=Codec(ROOT/'core/workspace/libgxtxt_workspace.so')
        if type(carrier) is not bytes or not 1<=len(carrier)<=16777280:
            fail('Carrier','A bounded native mathematical carrier is required')
        try:
            text=codec._tcl.call('::GX::workspaceNative','mathematical_carrier_decode',carrier)
            source=codec.decode(str(text).encode('utf-8'))
        except MemoryError:
            raise
        except Exception as error:
            fail('Carrier','Original native mathematical header/hash/body is invalid')
        if (type(source) is not dict or source.get('schema')!='gxtxt.mathematical.function.proposal.v4' or
                type(source.get('definition')) is not dict or
                source['definition'].get('kind')!='retained_numeric_model' or
                'retained_model' not in source['definition']):
            fail('FunctionSource','Choose a complete retained-polynomial C02 function')
        self._select_function_read_owner(source, codec)
        raw=json.dumps({'state':source['definition']['retained_model']},ensure_ascii=False,
                       separators=(',',':'),allow_nan=False).encode('utf-8')
        self.assert_current()
        return source,raw

    def admit_function(self, carrier, source, raw_arguments, worker, *, verify_with=None):
        """Check complete current C02/C03 in this actual off-Tk Host."""
        codec,catalog,_,_,state_value=self._checked_state(raw_arguments,worker)
        if state_value!=source['definition']['retained_model']:
            fail('SourceChanged','The managed proof differs from the complete function state')
        owner=self._function_owner(codec,catalog)
        if verify_with is not None:
            owner = verify_with(owner, source)
        receipt=owner.validate(source)
        identities=owner.projections(source)
        self.assert_current()
        receipt.update(schema='gxtxt.function-object.host-admission.v1',provider_id=self.provider,
            profile_sha256=hashlib.sha256(self.profile_bytes).hexdigest(),
            carrier_sha256=hashlib.sha256(carrier).hexdigest(),carrier_byte_count=len(carrier),
            unit_context_sha256=self.unit_context['fingerprint_sha256'],
            registered_execution_performed=False,mathematical_dataset_admission=False)
        metadata=dict(object_schema_id='urn:gxtxt:p012:proposal:c02-object:v4',
            **{name:identities[name] for name in ('source_definition_sha256','source_metadata_sha256',
                                               'source_view_sha256','source_projection_id')})
        if hasattr(self, 'read_contract'):
            receipt.update(read_contract=self.read_contract['reference'],
                historical_definition_contract_checked=True, current_runtime_separately_checked=True)
        return owner,receipt,metadata

    def _check_job05_polynomial_actor(self, old, renderer_runtime):
        """Require every Numeric dependency of the witnessed, guarded JOB05 path."""
        if (set(old) != set(self.backend) or
                any(old[k] != self.backend[k] for k in old if k not in ('framework_files', 'runtime_files')) or
                self.backend['runtime_files'] != [*old['runtime_files'], *renderer_runtime]):
            fail('ExecutionContract', 'The JOB05 Numeric runtime or fixed Host renderer extension changed')
        prior, current = ({r['path']: (r['size'], r['sha256']) for r in actor['framework_files']}
                          for actor in (old, self.backend))
        if (len(prior) != len(old['framework_files']) or
                len(current) != len(self.backend['framework_files'])):
            fail('ExecutionContract', 'The JOB05 Numeric dependency inventory has duplicate paths')
        required = {p for p in old['resolved_functions'].values() if not p.startswith('/')}
        required.update((
            NUMERIC_TABLE, 'plugins/modules/math.numeric/api/numeric_api_v1.tcl',
            'plugins/modules/math.numeric/runtime/numeric_worker.m',
            'core/python/gxtxt_numeric_runtime_observer_v1.py', 'core/python/parallel_process_exec_v1.py',
            'core/script_bindings/unit_registry.py', 'core/tcl/unit_registry_api_v1.tcl',
            'core/tcl/unit_registry_context_v1.tcl'))
        required.update(Path(v['path']).relative_to(ROOT).as_posix() for v in self.loaded_surfaces.values())
        required.update(p for p in prior.keys() | current.keys()
                        if p.startswith(('core/octave/', 'plugins/modules/math.numeric/'))
                        and Path(p).suffix in {'.m', '.py', '.tcl', '.so', '.oct', '.cc', '.cpp', '.h'})
        for path in sorted(required):
            previous, installed = prior.get(path), current.get(path)
            reviewed = _JOB05_NUMERIC_TRANSITIONS.get(path)
            if installed is None or (reviewed is not None and (previous, installed) != reviewed) or (
                    reviewed is None and previous != installed):
                fail('ExecutionContract', 'The JOB05 Numeric dependency differs from its qualified source: ' + path)
            self._framework(path, *installed)
        if not _JOB05_NUMERIC_TRANSITIONS.keys() <= required:
            fail('ExecutionContract', 'The JOB05 Numeric closure lacks a reviewed dependency')
        self.assert_current()


    def _check_stored_polynomial_actor(self):
        """Qualify the current registered polynomial actor for the exact archived source."""
        if self.bridge_operation != 'evaluate_dataset_function' or self.provider != 'polynomial.scaled_binary64_v1':
            fail('ExecutionContract', 'Historical state execution requires a canonical stored polynomial')
        from gxtxt_function_read_contract_v1 import HOST_RENDERER_RUNTIME, JOB05_RETAINED_DECLARATION
        ref = self.read_contract['reference']
        identity = tuple(ref[name] for name in (
            'provider_id', 'manifest_sha256', 'profile_sha256', 'backend_sha256', 'catalog_sha256'))
        old = self.read_contract['backend']
        if self.read_contract.get('mp019_deployment_transition') is True:
            from gxtxt_function_read_contract_v1 import _mp019_closure, _mp019_deployment
            _mp019_closure(old, self.backend, ref['backend_sha256'], self.backend_sha256,
                           _mp019_deployment(self.catalog_value), self._framework)
            self.assert_current()
            return
        if self.read_contract.get('portable_legacy_qualified') is True:
            from gxtxt_function_read_contract_v1 import check_release_closure
            check_release_closure(old, self.backend, ref['catalog_sha256'],
                                  self._framework, host=True)
            self.assert_current()
            return
        if identity == JOB05_RETAINED_DECLARATION:
            self._check_job05_polynomial_actor(old, HOST_RENDERER_RUNTIME)
            return
        if set(old) != set(self.backend) or any(old[k] != self.backend[k] for k in old if k != 'framework_files'):
            fail('ExecutionContract', 'The original numerical runtime, commands or resolved functions differ')
        old_rows, new_rows = ({r['path']: r for r in backend['framework_files']}
                              for backend in (old, self.backend))
        dispatcher = NUMERIC_DISPATCHER
        required = {p for p in old['resolved_functions'].values() if not p.startswith('/')}
        required.update(('plugins/modules/math.numeric/api/numeric_api_v1.tcl',
                         'plugins/modules/math.numeric/runtime/numeric_worker.m',
                         'core/python/gxtxt_numeric_runtime_observer_v1.py',
                         'core/python/parallel_process_exec_v1.py',
                         'core/script_bindings/unit_registry.py',
                         'core/tcl/unit_registry_api_v1.tcl', 'core/tcl/unit_registry_context_v1.tcl'))
        required.update(Path(v['path']).relative_to(ROOT).as_posix() for v in self.loaded_surfaces.values())
        # Compare the complete prior Numeric and Octave executable trees. The
        # additional named sum kernels are unreachable from polynomial_evaluate.
        def executable_members(rows):
            return {p for p in rows if p.startswith(('core/octave/', 'plugins/modules/math.numeric/'))
                    and Path(p).suffix in {'.m', '.py', '.tcl', '.so', '.oct', '.cc', '.cpp', '.h'}}
        prior = executable_members(old_rows)
        current = executable_members(new_rows)
        added = {'plugins/modules/math.numeric/api/octave/' + name for name in
                 ('gxtxt_numeric_bounded_indexed_sum_v1.m', 'gxtxt_numeric_finite_polynomial_v1.m',
                  'gxtxt_numeric_sum_empty_policy_v1.m')}
        added.update('plugins/modules/math.numeric/runtime/' + name for name in
                     ('finite_polynomial_worker.m', 'gxtxt_numeric_finite_profile_source_v1.m'))
        added.update((DENSE_KERNEL, PREFIX_KERNEL))
        if current - prior - added:
            fail('ExecutionContract', 'An additional unqualified numerical implementation is installed')
        launcher = 'plugins/modules/math.numeric/api/numeric_api_v1.tcl'
        observer = 'plugins/modules/math.numeric/runtime/gxtxt_numeric_retained_guard_v1.m'
        numeric_binding = 'plugins/modules/math.numeric/api/script_bridge_binding.py'
        for path in (required | prior) - {dispatcher, launcher, observer}:
            archived = old_rows.get(path)
            installed = new_rows.get(path)
            if archived is not None and archived == installed:
                continue
            if path == numeric_binding:
                from gxtxt_function_read_contract_v1 import KOREN_PARAMETER_SENSITIVITY_TRANSITIONS
                before, after = KOREN_PARAMETER_SENSITIVITY_TRANSITIONS[path]
                if (archived == dict(path=path, size=before[0], sha256=before[1])
                        and installed == dict(path=path, size=after[0], sha256=after[1])):
                    # This complete entry source changed solely for the separate
                    # Koren Study. Authenticate the exact installed bytes.
                    self._framework(path, *after)
                    continue
            fail('ExecutionContract', 'A numerical implementation differs from the saved polynomial contract')
        option = b'            set cmd [linsert $cmd 3 --no-window-system]\n'
        launcher_additions = (option,
            (b'        if {[dict exists $::GX::NumericAPIv1::retainedGuard finite_polynomial]} {close $f; _error {Finite runtime scope requires its original typed operation}}\n'),
            (b'        if {[dict exists $retainedGuard finite_polynomial] && [dict exists $response error_type] && [dict get $response error_type] in {cancelled closed}} {\n'
             b'            return -code error -errorcode {GXTXT MathematicalProvider Cancelled} {Installed finite Numeric evaluation was cancelled}\n'
             b'        }\n'),
            (b'            if {$status!=0 && [dict exists $retainedGuard finite_polynomial]} {\n'
             b'                return -code error -errorcode {GXTXT MathematicalProvider FiniteChildFailed} {Original managed finite Numeric command failed}\n'
             b'            }\n'),
        )
        observer_additions = (
            (b"        if (strcmp(gxtxt_ini_get(cfg, 'retained_profile_guard.finite_typed', ''), '1'))\n"
             b'          actual = gxtxt_numeric_finite_profile_source_v1(information.FunctionTable, k);\n'
             b'          if (!isempty(actual)), executed{end+1} = actual; continue; endif\n'
             b'        endif\n'),
        )
        for path, additions in ((launcher, launcher_additions), (observer, observer_additions)):
            if path not in old_rows or path not in new_rows:
                fail('ExecutionContract', 'The saved numerical launcher or observer is unavailable')
            if old_rows[path] == new_rows[path]:
                continue
            row = new_rows[path]
            raw = self._framework(path, row['size'], row['sha256'])
            # The finite-only branches and windowless invocation are exact
            # byte additions; all other source must match the archived owner.
            variants = {raw}
            for addition in additions:
                variants.update(v.replace(addition, b'', 1) for v in tuple(variants) if v.count(addition) == 1)
            if not any(len(v) == old_rows[path]['size'] and hashlib.sha256(v).hexdigest() == old_rows[path]['sha256']
                       for v in variants):
                fail('ExecutionContract', 'The saved polynomial launcher or observer is incompatible')
        table = new_rows.get(NUMERIC_TABLE)
        if table is None:
            fail('ExecutionContract', 'The installed polynomial actor lacks a Numeric operation catalog')
        raw_table = self._framework(NUMERIC_TABLE, table['size'], table['sha256'])
        if len(raw_table) != table['size'] or hashlib.sha256(raw_table).hexdigest() != table['sha256']:
            fail('ExecutionContract', 'The captured Numeric operation catalog changed')
        # An identical, authenticated archived catalog needs no transition.
        # Differing catalogs must still satisfy the original C108 proof.
        if (old_rows.get(NUMERIC_TABLE) != table
                and hashlib.sha256(without_prefix_table_row(raw_table)).hexdigest() != C108_NUMERIC_TABLE_SHA256):
            fail('ExecutionContract', 'The prefix registration changes the original C108 Numeric catalog')
        if dispatcher not in old_rows or dispatcher not in new_rows:
            fail('ExecutionContract', 'The saved polynomial evaluator lacks its Numeric dispatcher')
        if old_rows[dispatcher] != new_rows[dispatcher]:
            row = new_rows[dispatcher]
            raw = self._framework(dispatcher, row['size'], row['sha256'])
            # Each permitted deletion removes one entire unrelated switch arm.
            # The resulting byte count and SHA must identify the full original.
            without_prefix = without_prefix_dispatch(raw)
            versions = {raw, without_prefix, without_dense_dispatch(raw), without_dense_dispatch(without_prefix)}
            for name, function in [('bounded_indexed_sum', 'gxtxt_numeric_bounded_indexed_sum_v1'),
                                   ('finite_polynomial_evaluate', 'gxtxt_numeric_finite_polynomial_v1')]:
                arm = ("    case '" + name + "'\n      require_nargs(op,varargin,4,4);\n"
                       "      out = " + function + "(varargin{:});\n").encode()
                versions.update(v.replace(arm, b'', 1) for v in tuple(versions) if v.count(arm) == 1)
            archived = old_rows[dispatcher]
            if not any(len(v) == archived['size'] and hashlib.sha256(v).hexdigest() == archived['sha256']
                       for v in versions):
                fail('ExecutionContract', 'The installed polynomial dispatcher differs from its original operation')
        self.assert_current()

    def evaluate(self, raw_arguments, queries, worker, *, stored=False):
        """Adopt one checked state and invoke only the original registered owner."""
        if (not isinstance(queries, NumericArray) or queries.dtype != 'float64' or
                not 1 <= len(queries.shape) <= 2 or
                len(queries.shape) == 2 and min(queries.shape) > 1 or
                not 1 <= math.prod(queries.shape) <= self.profile['maximum_query_values'] or
                any(not math.isfinite(float(x)) for x in queries.values)):
            fail('QueryValues', 'Queries require a finite binary64 vector of one to4096 values')
        historical = stored and hasattr(self, 'read_contract')
        if historical:
            self._check_stored_polynomial_actor()
        codec,catalog,rows,state,_=self._checked_state(raw_arguments,worker,historical_read=historical)
        model_proof = worker['historical_model'] if historical else worker['model']
        prepare=self._owners[5]
        model = prepare(state).value
        self.assert_current(full_digest=True)
        token = self._text(self.host.call('::GX::NumericAPIv1::_retainedGuardBegin',self.provider,self.backend_sha256,self.remaining_ms()))
        try:
            self.assert_current()
            self.host.call('::GX::NumericAPIv1::_retainedGuardBudget',token,self.remaining_ms())
            try:
                result = self.host.invoke_registered('NUMERIC_API_v1','polynomial_evaluate',[model,queries])
            except BridgeError:
                if bool(self.host.tcl.getboolean(self.host.call('::GX::NumericAPIv1::_retainedGuardBudget',token))):
                    fail('BudgetExceeded','Original managed Numeric evaluation exceeded the declared wall-time budget')
                self.remaining_ms()
                raise
            child = self.host.as_dict(self.host.call('::GX::NumericAPIv1::_retainedGuardReceipt',token))
            if (str(child.get('schema')) != 'gxtxt.numeric.retained-runtime-receipt.v1' or
                    str(child.get('backend_sha256')) != self.backend_sha256 or
                    not bool(self.host.tcl.getboolean(child.get('actual_child_runtime_checked',0)))):
                fail('RuntimeUnavailable','Missing original Numeric child/runtime authority')
        finally:
            self.host.call('::GX::NumericAPIv1::_retainedGuardEnd',token)
        self.assert_current()
        # Original Numeric owns computation and its result codec. Never clamp
        # nonfinites or replace a refused original result with another method.
        query_count=math.prod(queries.shape)
        result_values={}
        for name in ('xq','yq'):
            values = result.get(name)
            # The original real-result codec emits a Python float for a
            # one-element Octave value. Preserve that representation exactly.
            if query_count==1 and type(values) is float:
                components=(values,)
            elif (isinstance(values,NumericArray) and values.dtype=='float64' and
                    1<=len(values.shape)<=2 and
                    (len(values.shape)!=2 or min(values.shape)<=1) and
                    math.prod(values.shape)==query_count):
                components=values.values
            else:
                fail('EvaluationUnavailable', 'Original Numeric did not return finite qualified polynomial values')
            if any(not math.isfinite(float(x)) for x in components):
                fail('EvaluationUnavailable', 'Original Numeric did not return finite qualified polynomial values')
            result_values[name]=components
        if (set(result) != {'xq','yq','degree','derivative_order'} or
                result['degree'] != model_proof['degree'] or result['derivative_order'] != 0 or
                any(float(left) != float(right) for left,right in zip(result_values['xq'],queries.values))):
            fail('EvaluationCorrespondence','Original result does not match the held query order, degree and default derivative')
        receipt = dict(model_proof, schema='gxtxt.installed.retained-evaluation-receipt.v1',
                       source_backend_and_unit_authority_checked=True,
                       registered_execution_performed=True,
                       runtime_context_scope='ORIGINAL_NUMERIC_CHILD_AND_HOST_CHECKED',
                       child_runtime_before_sha256=str(child['before_sha256']),
                       child_runtime_after_sha256=str(child['after_sha256']),
                       child_runtime_pid=int(float(child['child_pid'])),
                       host_runtime_sha256=self.host_runtime_sha256,
                       unit_context_sha256=self.unit_context['fingerprint_sha256'],
                       backend_closure_sha256=self.backend_sha256,
                       query_count=math.prod(queries.shape),
                       query_values_sha256=hashlib.sha256(queries.values.tobytes()).hexdigest(),
                       request_raw_sha256=hashlib.sha256(raw_arguments).hexdigest(),
                       wall_budget_ms=self.wall_limit_ms,
                       mathematical_dataset_admission=False)
        return EvaluatedModelResult(self,catalog,rows['urn:gxtxt:mathematics:retained-evaluation-wire:v1']['sha256'],receipt,result)
