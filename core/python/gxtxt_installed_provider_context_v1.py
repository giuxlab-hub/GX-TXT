"""Original installed-provider source/runtime custody shared by fixed owners.

Only trusted CORE callers select profile collections and operation contracts.
This base does not choose a scientific implementation or activate Numeric.
Subclasses retain their actual Unit, loaded-code and operation-specific guards.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from collections import deque
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import threading
from threading import Event, Thread
import time

from gxtxt_script_bridge_server import ROOT, BridgeError
from gxtxt_mathematical_worker_v1 import read_regular, framework_file, identity, verify_regular, PORTABLE_RUNTIME, external_file_stamp, external_loaded_source
from gxtxt_function_read_contract_v1 import select as select_read_contract, ReadContractError


STREAM_THRESHOLD = 1024 * 1024
MAX_BACKGROUND_CHECKS = 3
# The installed CPython 3.13 runtime supplies a joinable native handle before
# startup. Its zero identifier denotes an unstarted worker. Use serial
# streaming on any other Python runtime rather than guessing those semantics.
HAS_JOINABLE_START = sys.implementation.name == "cpython" and sys.version_info[:2] == (3, 13)


# Fixed scientific modules which an earlier invocation may have loaded. The
# installed peer supplies byte identity only; it cannot authorize this call.
_FORMAL_CHART_PROVIDER = 'thyratron.ge_2d21_formal_v1'
_PEER_FUNCTION_SOURCES = {
    _FORMAL_CHART_PROVIDER: ('gxtxt.rule.formal-chart-family.v1',
                             ('formal_chart_function_v1', 'formal_chart_family_v1')),
    'function.piecewise_real_v1': (
        'gxtxt.rule.scalar-piecewise.v1', ('piecewise_derivative_program_v1',)),
    'function.quantity_nested_polynomial_v1': (
        'gxtxt.rule.quantity-nested-polynomial.v1',
        ('nested_polynomial_function_v1','nested_source_plan_v1','nested_reference_notation_v1')),
    'function.quantity_pointwise_sum_v1': (
        'gxtxt.rule.quantity-pointwise-sum.v1',
        ('pointwise_sum_function_v1', 'pointwise_source_recipe_v1', 'pointwise_source_addition_v1',
         'pointwise_quantity_domains_v1', 'pointwise_reference_notation_v1')),
    'function.quantity_real_ast_v1': (
        'gxtxt.rule.quantity-real-ast.v1', ('quantity_real_ast_function_v1', 'quantity_expression_samples_v1')),
}


def _peer_digest(value):
    if type(value) is not str or re.fullmatch('[0-9a-f]{64}', value) is None:
        fail('PythonSourceChanged', 'Loaded scientific peer lacks an exact installed digest')
    return value


class _DependencyCheck(Thread):
    def __init__(self, verify, name, record):
        super().__init__()
        self.verify = verify
        self.name_to_check = name
        self.record = record
        self.error = None

    def run(self):
        try:
            self.verify(self.name_to_check, self.record)
        except BaseException as error:
            self.error = error

    def discard_unstarted(self):
        # Thread.start registers this task before native admission. If an
        # interrupt lands in that gap, Python's ordinary startup cleanup
        # does not run. Never remove another task or a natively started one.
        with threading._active_limbo_lock:
            if self._handle.ident:
                return False
            threading._limbo.pop(self, None)
            return True


def fail(code, message):
    raise BridgeError('GXTXT:MathematicalProvider:'+code, message)


class InstalledProviderContext:
    """One current original Host invocation, without cached permission."""
    def __init__(self, host, provider, started_at, *, profile_collection,
                 operation_id, backend_schema):
        self.host, self.provider = host, provider
        self.started_at=started_at
        # The fixed managed mathematical owner admits at most30s. The held
        # installed declaration below may narrow that cap, never enlarge it.
        self.deadline=started_at+30.
        self.remaining_ms()
        self.files = {}
        self.peer_python_sources = {}
        raw_catalog = self._framework('core/mathematics/runtime/catalog.json', 2097152)
        self._framework('core/mathematics/runtime/implementation.json',1048576)
        self._framework('core/mathematics/runtime/runtime.json',1048576)
        self.catalog_value = json.loads(raw_catalog)
        rows = [r for r in self.catalog_value.get(profile_collection, []) if r['provider_id'] == provider]
        if len(rows) != 1:
            fail('ProfileUnavailable', 'Choose a uniquely installed provider profile')
        row = rows[0]
        self.profile_bytes = self._framework(row['path'], 65536, row['sha256'])
        self.profile = json.loads(self.profile_bytes)
        if self.profile['provider_id'] != provider:
            fail('ProfileIdentity', 'Installed profile differs from the selected provider')
        discovered = host.call('::GX::MathematicalWorker::_providerObservation', provider)
        declared = host.as_dict(discovered)
        self.discovery = declared
        self.discovery_text = str(host.tcl.call('format', '%s', discovered))
        definition = host.as_dict(declared['declaration'])
        for key, limit in (('descriptor', 65536), ('manifest', 1048576)):
            path = Path(str(definition[key]))
            try:
                relative = path.relative_to(ROOT).as_posix()
            except ValueError:
                fail('SourceChanged', 'Installed provider is outside its original framework')
            captured=self._framework(relative, limit)
            if key=='manifest':
                manifest=json.loads(captured)
                operations=[r for r in manifest['operations'] if r['operation_id']==operation_id]
                if len(operations)!=1:
                    fail('OperationUnavailable','The installed operation is not unique')
                budgets=[manifest['budget']['max_wall_time_ms'],operations[0]['budget']['max_wall_time_ms']]
                if any(type(n) is not int or not 1<=n<=30000 for n in budgets):
                    fail('BudgetUnavailable','Installed evaluation exceeds the fixed managed deadline cap')
                self.wall_limit_ms=min(budgets)
                self.deadline=started_at+self.wall_limit_ms/1000.
                self.remaining_ms()
        backend_ref = self.profile['backend_manifest']
        backend_bytes = self._framework(backend_ref['path'], 1048576, backend_ref['sha256'])
        self.backend_sha256 = hashlib.sha256(backend_bytes).hexdigest()
        self.backend = json.loads(backend_bytes)
        self.portable_runtime = self.backend.get('runtime_policy') == PORTABLE_RUNTIME
        self.external_maps = {}
        if self.backend['schema'] != backend_schema:
            fail('BackendUnavailable', 'Unsupported original installed source closure')
        for key, expected in self.backend['environment'].items():
            if os.environ.get(key) != expected:
                fail('BackendUnavailable', 'The original Host runtime environment differs from its installed profile')

    def _capture_backend_files(self):
        # The release inventory declares framework paths, not the contents of
        # this installation. Observe the actual installed files for this Job.
        for record in self.backend['framework_files']:
            self._observe_framework_member(record['path'])
        for record in self.backend['runtime_files']:
            path = Path(record['path'])
            if not path.is_absolute() or path.resolve() != path:
                fail('BackendUnavailable', 'Runtime profile requires exact canonical installed files')
            self._file(path, record['size'], record['sha256'])

    def _peer_source_rows(self, provider, rule, names):
        directory = 'plugins/models/' + provider + '/'
        profiles = [row for row in self.catalog_value['function_profiles']
                    if row['provider_id'] == provider]
        if len(profiles) != 1 or profiles[0]['path'] != directory + 'profile.json':
            fail('PythonSourceChanged', 'Loaded scientific peer lacks its unique installed profile')
        row = profiles[0]
        profile = json.loads(self._framework(row['path'], 65536, _peer_digest(row['sha256'])))
        backend = profile['backend_manifest']
        if (profile['provider_id'] != provider or profile['semantic_rule_id'] != rule or
                profile['schema'] != 'gxtxt.installed.ast-function-profile.v1' or
                profile['version'] != '1.0.0' or
                profile['definition_kind'] != ('formal_relation' if provider == _FORMAL_CHART_PROVIDER else 'expression_ast') or
                profile['operation_id'] != 'construct_function' or
                backend['path'] != directory + 'backend.json'):
            fail('PythonSourceChanged', 'Loaded scientific peer differs from its fixed installed owner')
        closure = json.loads(self._framework(backend['path'], 1048576, _peer_digest(backend['sha256'])))
        if closure['schema'] != 'gxtxt.mathematics.original-host-closure.v1':
            fail('PythonSourceChanged', 'Loaded scientific peer lacks its original Host closure')
        result = {}
        for name in names:
            path = 'core/mathematics/' + name + '.py'
            rows = [row for row in closure['framework_files'] if row['path'] == path]
            if len(rows) != 1 or (name == names[0] and rows[0]['sha256'] != profile['rule_source_sha256']):
                fail('PythonSourceChanged', 'Loaded scientific peer source is not uniquely bound to its owner')
            member = rows[0]
            _peer_digest(member['sha256'])
            if type(member['size']) is not int or not 1 <= member['size'] <= 1048576:
                fail('PythonSourceChanged', 'Loaded scientific peer exceeds the fixed source bound')
            result[name] = member
        return result

    def _python_source_digests(self, loaded, required):
        expected = {str(ROOT/row['path']): self.files[str(ROOT/row['path'])][1]
                    for row in self.backend['framework_files']}
        expected.update({row['path']: row['sha256'] for row in self.backend['runtime_files']})
        if self.portable_runtime:
            for record in loaded.values():
                path = Path(record['path'])
                if not path.is_relative_to(ROOT) and record['cached_owner_current']:
                    expected[str(path)] = external_loaded_source(record)
        for provider, (rule, names) in _PEER_FUNCTION_SOURCES.items():
            for name in names:
                if name not in loaded:
                    continue
                path = str(ROOT/'core/mathematics'/(name + '.py'))
                if loaded[name]['path'] != path:
                    fail('PythonSourceChanged', 'Loaded scientific peer has a different origin')
                if name in required or path in expected:
                    continue
                # Active closures use file paths for their existing modules. A
                # peer grant is narrower: only its fixed module may use it.
                if any(other != name and observation['path'] == path
                       for other, observation in loaded.items()):
                    fail('PythonSourceChanged', 'Loaded scientific peer has more than one module identity')
                if provider not in self.peer_python_sources:
                    self.peer_python_sources[provider] = self._peer_source_rows(provider, rule, names)
                row = self.peer_python_sources[provider][name]
                if path not in self.files:
                    self._observe_framework_member(row['path'])
                expected[path] = self.files[path][1]
        return expected

    def _check_python_state(self):
        self.unit_authority.assert_current()
        current_python=self._scientific_python_sources()
        if any(current_python.get(name)!=record for name,record in self.python_sources.items()):
            fail('PythonSourceChanged','Original loaded scientific Python owner changed')

    def _check_provider_files(self, *, digests=True):
        if hasattr(self,'bridge_registration') and self.host.registered_operation_snapshot(
                'MATHEMATICAL_MODEL_PROVIDER_API_v1',self.bridge_operation) != self.bridge_registration:
            fail('RegistrationChanged', 'The original registered Function operation changed')
        current = self.host.call('::GX::MathematicalWorker::_providerObservation', self.provider)
        if str(self.host.tcl.call('format', '%s', current)) != self.discovery_text:
            fail('SourceChanged', 'Installed provider discovery changed during evaluation')
        self._check_dependencies(digests)
        self.host_runtime_sha256=self._host_runtime()
        self.remaining_ms()

    def _check_dependencies(self, digests):
        workers = None
        stopped = None

        def checkpoint():
            if stopped is not None and stopped.is_set():
                raise InterruptedError("Dependency verification stopped")
            self.remaining_ms()

        def verify(name, record):
            version, digest, maximum = record
            path = Path(name)
            if digests:
                if maximum >= STREAM_THRESHOLD:
                    verify_regular(path, maximum, digest, checkpoint)
                else:
                    read_regular(path, maximum, digest)
            if identity(path.stat(follow_symlinks=False)) != version:
                fail('SourceChanged', 'An original scientific source/runtime dependency changed')

        pending = deque()

        def finish_next():
            task = pending[0]
            task.join()
            pending.popleft()
            if task.error is not None:
                raise task.error

        def finish():
            while pending:
                finish_next()

        try:
            for name, record in self.files.items():
                checkpoint()
                while pending and not pending[0].is_alive():
                    finish_next()
                if digests and HAS_JOINABLE_START and record[2] >= STREAM_THRESHOLD and workers is None:
                    try:
                        workers = min(MAX_BACKGROUND_CHECKS, max(0, (os.process_cpu_count() or 1) - 1))
                    except (AttributeError, OSError):
                        workers = 0
                    if workers:
                        stopped = Event()
                if workers and record[2] >= STREAM_THRESHOLD:
                    if len(pending) == workers:
                        finish_next()
                    task = _DependencyCheck(verify, name, record)
                    pending.append(task)
                    try:
                        task.start()
                    except RuntimeError:
                        if not task.discard_unstarted():
                            raise
                        # Restricted services may refuse additional threads.
                        pending.pop()
                        workers = 0
                    else:
                        continue
                try:
                    verify(name, record)
                except Exception:
                    # Report the earliest failed dependency in declaration order.
                    finish()
                    raise
            finish()
        except BaseException:
            # A caller interrupt can unwind join before the worker has left its
            # read. Retain the head until joined and finish cleanup before
            # propagating the original interrupt or dependency error.
            while True:
                try:
                    if stopped is not None:
                        stopped.set()
                    while pending:
                        # Public join needs the Python startup Event. An
                        # interrupted start can have an allocated native
                        # thread before that Event is set.
                        task = pending[0]
                        if not task.discard_unstarted():
                            task._handle.join()
                        pending.popleft()
                    break
                except BaseException:
                    continue
            raise

    def _bind_bridge_operation(self, operation):
        if operation not in {'construction_context','construct_declared_function','publish_function','read_function',
                              'read_dataset_function','evaluate_dataset_function','evaluate_dataset_function_tangent', 'evaluate_dataset_function_derivative',
                              'evaluate_dataset_terms',
                              'sample_surface_dataset','sample_static_triode_dataset','study_static_triode_parameters', 'study_accepted_polynomial', 'study_accepted_polynomial_intersections',
                              'inspect_dataset_function','list_algebra_operations','apply_algebra_operation'}:
            fail('OperationUnavailable', 'The selected Function host operation has no fixed CORE adapter')
        snapshot = self.host.registered_operation_snapshot('MATHEMATICAL_MODEL_PROVIDER_API_v1',operation)
        entry = snapshot['entry_source']
        relative = 'core/script_bindings/mathematical_model_provider.py'
        expected = self.files.get(str(ROOT/relative))
        if (snapshot['provider_kind'] != 'core' or snapshot['provider_id'] != 'mathematical_model_provider' or
                snapshot['api_version'] != 1 or entry['relative_path'] != relative or
                expected is None or entry['raw_sha256'] != expected[1]):
            fail('RegistrationChanged', 'The loaded Function adapter differs from its installed Host source closure')
        self.bridge_operation,self.bridge_registration = operation,snapshot
        self.assert_current()

    def _capture_function_read_contract(self, source, declaration):
        """Read-only historical data, alongside the unchanged current context."""
        operand_read = (getattr(self, 'bridge_operation', None) == 'publish_function' and
                        getattr(self, 'canonical_operand_read', False))
        if not operand_read and getattr(self, 'bridge_operation', None) not in {
                'read_function', 'read_dataset_function', 'evaluate_dataset_function', 'evaluate_dataset_function_tangent', 'evaluate_dataset_function_derivative', 'sample_surface_dataset',
                'sample_static_triode_dataset', 'study_static_triode_parameters', 'study_accepted_polynomial', 'study_accepted_polynomial_intersections', 'inspect_dataset_function', 'apply_algebra_operation'}:
            fail('ReadContractUnavailable', 'Historical contracts are available only to fixed canonical Function readers')
        try:
            selected = select_read_contract(self.catalog_value, self.provider,
                source['provider']['manifest_sha256'], declaration.declaration(),
                self.profile, self.backend, self._framework)
        except ReadContractError as error:
            fail(error.code, str(error))
        try:
            self.read_unit_authority = self.unit_authority.historical_read(source['unit_context'])
        except ValueError as error:
            fail(error.code, str(error))
        return selected

    def _checked_function_read_proof(self, raw_arguments, worker, operation):
        """Keep current worker authority and historical argument proof separate."""
        if (type(worker) is not dict or set(worker) != {
                'schema', 'current', 'read_contract', 'historical_arguments', 'historical_model'}
                or worker['schema'] != 'gxtxt.math.function-read-contract-result.v1'
                or worker['read_contract'] != self.read_contract['reference']
                or worker['historical_arguments'] != self.read_declaration.prepare_arguments(
                    operation, raw_arguments).receipt()):
            fail('SourceChanged', 'Managed historical read proof differs from its exact held contract and arguments')
        current = worker['current']
        if (type(current) is not dict or set(current) != {'schema', 'declaration', 'arguments'}
                or current['schema'] != 'gxtxt.math.provider-arguments-result.v1'):
            fail('Protocol', 'Historical read lacks its separate original current worker proof')
        for key, value in self.read_current_declaration.receipt().items():
            if current['declaration'].get(key) != value:
                fail('SourceChanged', 'Historical read current declaration differs from the held installed owner')
        for key, path in (('catalog_sha256', 'catalog.json'), ('runtime_sha256', 'runtime.json'),
                          ('bundle_sha256', 'implementation.json')):
            if current['declaration'].get(key) != self.files[str(ROOT/'core/mathematics/runtime'/path)][1]:
                fail('SourceChanged', 'Historical read current worker closure differs from its actual held runtime')
        if current['arguments'] != self.read_current_declaration.prepare_arguments(operation, raw_arguments).receipt():
            fail('SourceChanged', 'Historical read lost its original current argument-structure proof')
        self.assert_current()
        return current, worker['historical_model']

    def remaining_ms(self):
        remaining=int((self.deadline-time.monotonic())*1000)
        if remaining<1:
            fail('BudgetExceeded','Installed evaluation exceeded its declared wall-time budget')
        return remaining

    def _host_runtime(self):
        """Bind this original Host's maps separately from Numeric-child maps."""
        files={str(ROOT/r['path']):self.files[str(ROOT/r['path'])][1]
               for r in self.backend['framework_files']}
        files.update({r['path']:r['sha256'] for r in self.backend['runtime_files']})
        observed={}
        missing=[]
        for line in read_regular(Path('/proc/self/maps'),1048576).decode('utf-8').splitlines():
            fields=line.split(None,5)
            if len(fields)!=6 or 'x' not in fields[1] or not fields[5].startswith('/'):
                continue
            if fields[5].endswith(' (deleted)'):
                fail('RuntimeUnavailable','Original Host maps a retired executable source')
            path=Path(fields[5]).resolve()
            expected=files.get(str(path))
            if expected is None:
                if not self.portable_runtime or path.is_relative_to(ROOT):
                    missing.append(str(path))
                    continue
                stamp = external_file_stamp(path)
                device = tuple(int(part,16) for part in fields[3].split(':'))
                if device != (os.major(stamp[0]),os.minor(stamp[0])) or int(fields[4]) != stamp[1]:
                    fail('RuntimeUnavailable','The mapped external runtime changed')
                previous = self.external_maps.setdefault(str(path), stamp)
                if stamp != previous:
                    fail('RuntimeUnavailable','External runtime changed during this invocation')
                observed[str(path)] = list(stamp)
                continue
            pinned = self.files.get(str(path))
            if pinned is None or pinned[1] != expected or identity(path.stat(follow_symlinks=False)) != pinned[0]:
                fail('RuntimeUnavailable', 'A mapped native source differs from the held file')
            # The closure pass above authenticated the named file. Verify
            # that the executable mapping uses that same device and inode.
            device = tuple(int(part, 16) for part in fields[3].split(':'))
            if device != (os.major(pinned[0][0]), os.minor(pinned[0][0])) or int(fields[4]) != pinned[0][1]:
                fail('RuntimeUnavailable', 'The Host mapping differs from the held executable file')
            observed[str(path)]=expected
        if missing:
            fail('RuntimeUnavailable','Original Host loaded unprofiled native sources: '+', '.join(sorted(set(missing))))
        if not observed:
            fail('RuntimeUnavailable','Original Host runtime maps are unavailable')
        return hashlib.sha256(json.dumps(observed,sort_keys=True,separators=(',',':')).encode()).hexdigest()

    def _file(self, path, maximum, digest=None):
        self.remaining_ms()
        before = path.stat(follow_symlinks=False)
        data = read_regular(path, maximum, digest)
        version = identity(path.stat(follow_symlinks=False))
        if identity(before) != version:
            fail('SourceChanged', 'An original scientific dependency changed during capture')
        captured = (version, digest if digest is not None else hashlib.sha256(data).hexdigest(), maximum)
        previous = self.files.get(str(path))
        if previous is not None:
            # A recapture is a check, never a new baseline. Different callers
            # legitimately impose different byte bounds on the same file.
            if previous[:2] != captured[:2]:
                fail('SourceChanged', 'An original scientific dependency changed since its first capture')
        else:
            self.files[str(path)] = captured
        self.remaining_ms()
        return data

    def _observe_framework_member(self, name):
        path = framework_file(name)
        size = path.stat(follow_symlinks=False).st_size
        if not 0 <= size <= 64 * 1024 * 1024:
            fail('SourceChanged', 'Installed source exceeds the current Job file bound')
        return self._file(path, size)

    def _framework(self, name, maximum, digest=None):
        return self._file(framework_file(name), maximum, digest)

    def _text(self, value):
        return str(self.host.tcl.call('format','%s',value))

