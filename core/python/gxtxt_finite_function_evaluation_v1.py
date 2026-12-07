"""Evaluate one admitted finite Function through its original registered Numeric actor."""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import json
import math
import os
from pathlib import Path
import stat
import struct

from gxtxt_script_bridge_server import ROOT, BridgeError, NumericArray, encode_value
from gxtxt_scientific_binary_v1 import DTYPES, open_buffer
from gxtxt_mathematical_worker_v1 import framework_file, identity
from gxtxt_function_read_contract_v1 import (
    C105_FINITE_ACTOR, C105_FINITE_ACTOR_ARCHIVE, C108_FINITE_ACTOR, C108_FINITE_ACTOR_ARCHIVE,
    C114_FINITE_ACTOR, C114_FINITE_ACTOR_ARCHIVE, C116_CATALOG, C116_MANIFESTS, c116_actor, check_release_closure,
    qualified_finite_actor,
)
from gxtxt_retained_model_execution_v1 import (
    DENSE_KERNEL, PREFIX_KERNEL, NUMERIC_DISPATCHER, NUMERIC_TABLE, without_dense_dispatch,
    without_prefix_dispatch, without_prefix_table_row,
)


PROVIDER = 'function.finite_sum_v1'
SELECTOR = 'finite_polynomial_evaluate'
WIRE = 'urn:gxtxt:mathematics:finite-polynomial-evaluation-wire:v1'
SCOPE = 'ordered_additions_of_delivered_terms_before_output_conversion'
VECTORS = ('xq','values','summed_terms','absolute_addition_roundoff_bound','column_indices','visit_indices')


def fail(code, message):
    raise BridgeError('GXTXT:MathematicalProvider:'+code, message)


def packed(values):
    return struct.pack(f'<{len(values)}d', *values)


def encoded(value):
    return json.dumps(value,ensure_ascii=False,allow_nan=False,separators=(',',':')).encode('utf-8')


def typed(value):
    """Use the original Numeric catalog's ScientificTransport operand nodes."""
    if isinstance(value, str):
        return dict(kind='text', value=value)
    if isinstance(value, dict):
        return dict(kind='struct', fields={key:typed(member) for key,member in value.items()})
    if not isinstance(value, list):
        return dict(kind='array', shape=[1,1], real=[value])
    if not value:
        return dict(kind='empty')
    if isinstance(value[0], list):
        columns = list(zip(*value,strict=True))
        return dict(kind='array',shape=[len(value),len(columns)],real=[x for column in columns for x in column])
    return dict(kind='array',shape=[len(value),1],real=value)


def vector(result, name, count):
    value = result[name]
    if type(value) is float and count == 1:
        values = (value,)
    elif (isinstance(value,NumericArray) and value.dtype == 'float64' and math.prod(value.shape) == count
          and len(value.shape) in (1,2) and (len(value.shape) == 1 or min(value.shape) <= 1)):
        values = value.values
    else:
        fail('EvaluationCorrespondence', 'The original finite result has an unexpected numeric shape for '+name)
    if not all(math.isfinite(v) for v in values):
        fail('EvaluationCorrespondence', 'The original finite evaluation returned a nonfinite value in '+name)
    return values


# These owners embed the current manifest and compatibility logic. Every
# runtime, launcher and scientific owner is separately qualified below.
_RESEALED = frozenset({
    'core/python/gxtxt_function_read_contract_v1.py',
    'core/python/gxtxt_function_object_host_v1.py',
    'core/python/gxtxt_finite_function_evaluation_v1.py',
    'core/python/gxtxt_retained_model_execution_v1.py',
    'plugins/modules/math.numeric/SHA256SUMS',
    'plugins/modules/math.numeric/SHA256SUMS.txt',
})
_PREFIX_HOST_PINS = {
    'core/tcl/mathematical_worker_v1.tcl': '76dc0ce80bd6b0583f53e74809d98b4a1e6567fc44143221555603dca6a27a67',
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': '39ee261cdeaf45efc2565b33f8ccc470c7f63fa13311f61c4c2b24ceb09b2473',
    'core/python/gxtxt_mathematical_worker_v1.py': 'c638538f1f0aecc8069690faf0217a1c7cba9685578979072265ed36abb9fb89',
    'core/development/sdk/gxtxt_native_job_v1.script_bridge_policy.json': '2f835daaceeaf65777ffada321ad5b6da203e622aa98a55fd2305711b8ca247b',
    'core/python/gxtxt_job_supervisor.py': 'b4c48bafb60c11da576456398aaa9fc1448f4e7d8bb88563b70115deaf630cfa',
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json': '41401ef907b11c939fc5a206a287db5633b5ce3eb112d28c7f558a341f229ce3',
    'core/python/gxtxt_resource_manager.py': '1e1d8d3bee70372ac4e1101ab168dd9222e19563f0fea86aa3cce2e97af30fed',
    'core/python/gxtxt_resource_manager.script_bridge_policy.json': 'f2b187b734a5c9497d249ff11bdd4f74d63f40114ff7de1c7fd95fa3912dabaf',
    'core/tcl/script_job_api_v1.script_bridge_policy.json': '338b3af678bafd7a0bbc48be121ab25c137b9f117e6749da4c8264e2d8c79b78',
    'core/python/gxtxt_algebra_samples_v1.py': '17be904558c75e3b986f7a6f981d5729955102a97108b982d2285d5e733e4fac',
    'core/python/gxtxt_core_mathematical_algebra_service.py': 'e19d106d96c019c8c480df5a426031561976383bd0cc980fa6bf7df14f6c61fb',
    'core/python/gxtxt_function_execution_v1.py': '98e5e32aa20081e13a71e53061ce071872ac5780fca77c43f635273bdc418349',
    'core/python/gxtxt_script_bridge_server.py': 'c684cdb608517afb82ddd2850e17ece1d1fca547a90ddf1acf2407989540c464',
    'core/tcl/finite_polynomial_numeric_guard_v1.tcl': '02eb701f1f85a61489a0f39b3df2367cf4d823e2dcc4d5065d2719255a1a6bd7',
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': '6ce5e7e8894a5712b70a65c2751df0dbf8a0897c153a795201840ab79280388c',
    'plugins/modules/math.numeric/NUMERIC_API_v1.md': '13aee319dcc90dbbe962a2521348626d9632fdd7261c71b0230d52274b5dc475',
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': '9ec084bc7ddc27d10fc912f01456c91f3453bd3b7c572c28b80f22e9c1eb15d0',
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': 'e24230e69b806ab873c6eedbe39bda5e71bdadde950f437b5291e7752af7fb26',
}
_C105_TO_C108_PINS = {
    'core/python/gxtxt_function_layout_worker_v1.py': '1059509c9a892b5cf0b16ad6cef8aaadf94699b88e63ac8001810b929e3dfa46',
    'core/tcl/mathematical_canvas_v1.tcl': 'bbfb77b68cc32976c6ec884e1d9628048b4900c14c370e85d07d99eab42f2c33',
}


# These predecessor routing bytes are the exact C116 postimages for the first
# transition. The installed release chain authenticates later changes separately.
_C116_ROUTING = {
    'core/python/gxtxt_core_mathematical_algebra_service.py': '8cdaa5b8a7dc1e86ebcbf63ed620ccb7f9774183891140b4abac14ff46f5f153',
    'core/python/gxtxt_function_execution_v1.py': '0c44a14e1bfcdfd7de3b6e023f2d444f8a6bbfd2aad237029065b67ffa84d961',
    'core/python/gxtxt_function_object_host_v1.py': 'e5c65add5f7032eaffb95119a4d2fed54fc3bf8d8f44635acfe9d3f336b37ee6',
    'core/python/gxtxt_mathematical_worker_v1.py': 'c638538f1f0aecc8069690faf0217a1c7cba9685578979072265ed36abb9fb89',
    'core/python/gxtxt_script_bridge_server.py': '2e2bcffd37cae563f7a4241ac297600cc529d84dd742020c18cb62935d4ee538',
    'core/tcl/finite_polynomial_numeric_guard_v1.tcl': '483e69390bc0c01bc1347f498367d05b62eb147662d4ffeb2728cb004aca78df',
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': '39ee261cdeaf45efc2565b33f8ccc470c7f63fa13311f61c4c2b24ceb09b2473',
    'core/tcl/mathematical_worker_v1.tcl': '76dc0ce80bd6b0583f53e74809d98b4a1e6567fc44143221555603dca6a27a67',
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': 'df2feebbb85d3f05be82c746ec937823f34ac798883136bc5d4fae358ca33e59',
    'plugins/modules/math.numeric/SHA256SUMS': 'd67167ecd27aba6b120fea387bccb4d02d8025060d7611d9986bd4100395a900',
    'plugins/modules/math.numeric/SHA256SUMS.txt': 'd67167ecd27aba6b120fea387bccb4d02d8025060d7611d9986bd4100395a900',
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': 'a12628d0a22d3c8ce34b1bdce39a44a4e558a736af422a244a6f66880318ddcd',
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': 'a04028824379051f0a5aa9ccbf755721a080f2a4431d75aaef08af8157115a02',
}


def _check_finite_actor(context, current, archived_path, archived_sha, *, indexed):
    old = json.loads(context._framework(archived_path, 1048576, archived_sha))
    if set(old) != set(current) or any(old[key] != current[key] for key in old if key != 'framework_files'):
        fail('ExecutionContract', 'The saved finite runtime and resolved roles differ from the installed actor')
    prior = {row['path']: row for row in old['framework_files']}
    active = {row['path']: row for row in current['framework_files']}
    if (len(prior) != len(old['framework_files']) or len(active) != len(current['framework_files'])
            or set(prior) != set(active) or (DENSE_KERNEL in active) != indexed or PREFIX_KERNEL in active):
        fail('ExecutionContract', 'The saved finite executed-source closure differs from the installed actor')
    changed = {path for path in prior if prior[path] != active[path]}
    qualified = {**_PREFIX_HOST_PINS, **_C116_ROUTING}
    if not indexed:
        qualified.update(_C105_TO_C108_PINS)
    if any(active[path]['sha256'] != qualified[path] for path in changed & qualified.keys()):
        fail('ExecutionContract', 'The finite successor has an unqualified routing or display source')
    if changed - _RESEALED - qualified.keys() - {NUMERIC_DISPATCHER, NUMERIC_TABLE}:
        fail('ExecutionContract', 'A saved finite numerical source changed without qualification')
    for path, reverse in ((NUMERIC_DISPATCHER, without_prefix_dispatch), (NUMERIC_TABLE, without_prefix_table_row)):
        if path not in changed:
            continue
        row = active[path]
        # Only inspect the historical dispatcher and table as bytes. All execution
        # below uses the separately admitted installed actor.
        archive = f"plugins/models/{PROVIDER}/read_contracts/{C116_MANIFESTS[PROVIDER]}/"
        archive += 'dispatcher.source' if path == NUMERIC_DISPATCHER else 'operations.source'
        original = reverse(context._framework(archive, row['size'], row['sha256']))
        if path == NUMERIC_DISPATCHER and not indexed:
            original = without_dense_dispatch(original)
        saved = prior[path]
        if len(original) != saved['size'] or hashlib.sha256(original).hexdigest() != saved['sha256']:
            fail('ExecutionContract', 'The shared Numeric dispatcher or operation table changed its saved bytes')


class NumericActor:
    selector = SELECTOR
    capability = 'bounded_indexed_sum'
    individual_terms = False
    provider = PROVIDER
    arguments = ('coordinates','column_indices','visit_indices','program')

    def __init__(self, context, budget, saved_actor):
        self.context, self.budget = context, budget
        host = context.host
        reference = context.evaluation_actor
        self.backend_sha = reference['sha256']
        self.manifest = json.loads(context._framework(reference['path'],1048576,self.backend_sha))
        if self.manifest['schema'] != 'gxtxt.numeric.original-backend-closure.v1':
            fail('BackendUnavailable','Unsupported finite Numeric execution profile')
        transition = getattr(context, 'read_contract', {}).get('release_actor')
        if transition is not None:
            if reference != transition['current'] or saved_actor != self.backend_sha:
                fail('ExecutionContract', 'The historical actor must use its qualified current registration')
            archive = transition['archived']
            old = json.loads(context._framework(archive['path'], 1048576, archive['sha256']))
            check_release_closure(old, self.manifest, transition['original_catalog'], context._framework)
        predecessors = {C105_FINITE_ACTOR: C105_FINITE_ACTOR_ARCHIVE,
                        C108_FINITE_ACTOR: C108_FINITE_ACTOR_ARCHIVE,
                        C114_FINITE_ACTOR: C114_FINITE_ACTOR_ARCHIVE}
        if saved_actor in predecessors and saved_actor != self.backend_sha:
            indexed = saved_actor != C105_FINITE_ACTOR
            intermediate = c116_actor(context, 'finite_dense_execution_profiles' if indexed else 'finite_execution_profiles')
            _check_finite_actor(context, intermediate, predecessors[saved_actor], saved_actor, indexed=indexed)
            check_release_closure(intermediate, self.manifest, C116_CATALOG, context._framework)
        elif saved_actor != self.backend_sha:
            self._check_other_actor(saved_actor)
        for row in self.manifest['framework_files']:
            self._capture_source(framework_file(row['path']), row)
        for row in self.manifest['runtime_files']:
            path = Path(row['path'])
            if not path.is_absolute() or path.resolve() != path:
                fail('BackendUnavailable','Finite evaluation needs the exact installed runtime sources')
            self._capture_source(path, row)
        host.call('::GX::pluginVerifyInstalledInventory', str(ROOT/'plugins/modules/math.numeric'))
        host.call('::GX::modulePublicApiActivate','math.numeric','NUMERIC_API_v1')
        self.registration = host.registered_operation_snapshot('NUMERIC_API_v1','callOperation')
        entry = self.registration['entry_source']
        if (self.registration['provider_id'] != 'math.numeric' or self.registration['provider_kind'] != 'module'
                or self.registration['api_version'] != 1 or not self.registration['provider_enabled']
                or context.files[str(ROOT/entry['relative_path'])][1] != entry['raw_sha256']):
            fail('RegistrationChanged','The registered Numeric operation differs from the held entry source')
        self.surfaces = dict(host.modules['NUMERIC_API_v1']._surface_source_snapshots)
        if set(self.surfaces) != {'metadata','operative','raw'}:
            fail('RegistrationChanged','Finite evaluation requires all original Numeric adapters')
        for observation in self.surfaces.values():
            expected = context.files.get(observation['path'])
            if expected is None or expected[:2] != (observation['physical_version'],observation['sha256']):
                fail('RegistrationChanged','A loaded Numeric adapter differs from the installed finite profile')
        operation, = [r for r in context.declaration.declaration()['operations'] if r['operation_id'] == 'evaluate']
        actual = context.files[str(ROOT/'plugins/modules/math.numeric/api/numeric_api_v1.tcl')][1]
        if operation['authority']['implementation_sha256'] != actual:
            fail('RegistrationChanged','The C01 finite operation differs from the Numeric implementation')
        host.call('::GX::NumericAPIv1::requireCapability',self.capability)
        self.selection = context._text(host.call('::GX::NumericAPIv1::operationMetadata',self.selector))
        metadata = host.as_dict(host.call('::GX::NumericAPIv1::operationMetadata',self.selector))
        if (str(metadata['id']) != self.selector or str(metadata['capability']) != self.capability
                or host.as_list(metadata['arguments']) != list(self.arguments)):
            fail('RegistrationChanged','The original finite operation does not admit the compiled operands')
        self.startup = {Path.home()/'.octaverc', Path.cwd()/'.octaverc'}
        self.check()

    def _capture_source(self, path, row):
        if path.is_relative_to(ROOT):
            self.context._observe_framework_member(path.relative_to(ROOT).as_posix())
        else:
            self.context._file(path, row['size'], row['sha256'])

    def _check_other_actor(self, saved_actor):
        fail('ExecutionContract', 'The saved finite numerical actor has no qualified current route')

    def check(self):
        context = self.context
        host = context.host
        if (any(p.exists() or p.is_symlink() for p in self.startup)
                or any(os.environ.get(k) != v for k,v in self.manifest['environment'].items())
                or host.modules['NUMERIC_API_v1']._surface_source_snapshots != self.surfaces
                or host.registered_operation_snapshot('NUMERIC_API_v1','callOperation') != self.registration
                or context._text(host.call('::GX::NumericAPIv1::operationMetadata',self.selector)) != self.selection
                or int(host.call('::GX::NumericAPIv1::_retainedSourceCheck')) != 1):
            fail('RegistrationChanged','The registered finite operation, source or environment changed')
        context.assert_current()

    def run(self, operands, *, options=None, quantity_units=None):
        context = self.context
        host = context.host
        guard_args = [self.provider, self.backend_sha, context.remaining_ms()]
        if self.individual_terms:
            guard_args.extend([{},1])
        elif quantity_units is not None:
            guard_args.append(quantity_units)
        token = context._text(host.call('::GX::NumericAPIv1::_finitePolynomialGuardBegin', *guard_args))
        try:
            host.call('::GX::NumericAPIv1::_retainedGuardBudget',token,context.remaining_ms())
            request = [self.selector,operands]
            if options is not None:
                request.append(options)
            result = host.invoke_registered('NUMERIC_API_v1','callOperation',request)
            child = host.as_dict(host.call('::GX::NumericAPIv1::_retainedGuardReceipt',token))
            if (str(child.get('schema')) != 'gxtxt.numeric.retained-runtime-receipt.v1'
                    or str(child.get('backend_sha256')) != self.backend_sha
                    or not host.tcl.getboolean(child.get('actual_child_runtime_checked',0))):
                fail('RuntimeUnavailable','Missing the runtime receipt from the original finite Octave child')
        finally:
            host.call('::GX::NumericAPIv1::_retainedGuardEnd',token)
        self.check()
        return result, child


def compare_result(result, compiled, coordinates, indexed_cost=None):
    plan = compiled['program']
    n, terms = len(coordinates), len(compiled['column_indices'])
    rows = plan['instructions']
    size = 8*(6*len(rows)+4*terms+5*n)
    per_row = 8*(len(rows)+terms+20)
    work = n*(terms*(len(rows)+2*sum(row[0]>=6 for row in rows)+1)+1)
    if indexed_cost is not None:
        work,size,per_row = indexed_cost(plan,n,terms)
    blocks = min(n,(plan['max_retained_bytes']-size)//per_row)
    facts = dict(schema='gxtxt.finite-polynomial.binary64-result.v1',coordinate_unit=plan['input_unit'],
        unit=plan['output_unit'],term_unit=plan['term_unit'],bound_unit=plan['term_unit'],error_scope=SCOPE,
        term_count=terms,coordinate_count=n,reserved_numeric_bytes=size+per_row*blocks,
        primitive_work=work)
    if set(result) != set(facts).union(VECTORS) or any(result[k] != val for k,val in facts.items()):
        fail('EvaluationCorrespondence','Finite result fields, Units, order policy or work accounting differ from the source')
    values = {key:vector(result,key,terms if key in ('column_indices','visit_indices') else n) for key in VECTORS}
    if (packed(values['xq']) != packed(coordinates)
            or any(list(values[k]) != compiled[k] for k in ('column_indices','visit_indices'))
            or any(v < 0 for v in values['absolute_addition_roundoff_bound'])
            or packed(values['values']) != packed([float(v)*plan['output_scale'] for v in values['summed_terms']])):
        fail('EvaluationCorrespondence','The query, index order, Unit conversion or addition bound differs from its source')
    return {k:packed(v) for k,v in values.items()}


class FiniteEvaluation(dict):
    """Hold the original authority and check the actual encoded result before delivery."""
    wire_schema = WIRE
    vector_fields = VECTORS

    def __init__(self, actor, receipt, result, vectors):
        super().__init__(receipt=receipt,result=result)
        self.actor,self.vectors = actor,vectors

    def validate_wire(self, wire):
        context = self.actor.context
        context.assert_current(full_digest=True)
        self.actor.check()
        data = encoded(wire)
        budget = self.actor.budget
        external_bytes = sum(len(self.vectors[key]) for key in self.vector_fields
            if 'binary' in wire['fields']['result']['fields'][key] or 'binary_path' in wire['fields']['result']['fields'][key])
        if len(data) + external_bytes > budget['max_output_bytes']:
            fail('EvaluationBudget','The finite evaluation exceeds its installed output allowance')
        context.catalog.validate_document(data,self.wire_schema,context.owner.rows[self.wire_schema]['sha256'])
        fields = wire['fields']
        if fields['receipt'] != encode_value(self['receipt']):
            fail('Protocol','The emitted finite evaluation receipt differs from the original actor')
        for key, value in self['result'].items():
            node = fields['result']['fields'][key]
            if not isinstance(value,NumericArray):
                if node != encode_value(value):
                    fail('Protocol','The emitted finite result differs in '+key)
                continue
            if node['shape'] != value.shape:
                fail('Protocol','The finite result vector shape changed during delivery')
            if 'values' in node:
                raw = packed([float(v) for v in node['values']])
            else:
                scope = Path(os.environ['GXTXT_BRIDGE_WORKSPACE']).resolve()
                if 'binary' in node:
                    descriptor = node['binary']
                    fd,dtype,count = open_buffer(scope,descriptor)
                else:
                    path = Path(node['binary_path'])
                    if path.parent != scope or not path.name.startswith('gxtxt-script-result-'):
                        fail('Protocol','Finite results require an original Job-owned array resource')
                    fd = os.open(path,os.O_RDONLY | os.O_NOFOLLOW)
                    dtype,count = DTYPES['float64'], math.prod(value.shape)
                try:
                    before = os.fstat(fd)
                    if (dtype != DTYPES['float64'] or count != math.prod(value.shape)
                            or before.st_size != 8*count or not stat.S_ISREG(before.st_mode) or before.st_uid != os.getuid()):
                        fail('Protocol','Finite result resource size or type changed')
                    raw = os.pread(fd,8*count,0)
                    if identity(before) != identity(os.fstat(fd)):
                        fail('Protocol','Finite result resource changed during delivery')
                finally:
                    os.close(fd)
            if raw != self.vectors[key]:
                fail('Protocol','Actual finite result bytes differ from the original numerical value')
        context.remaining_ms()


def evaluate(admitted, queries):
    context, source = admitted.context, admitted.source
    coordinates = [float(v) for v in queries.values]
    if context.bridge_operation != 'evaluate_dataset_function' or context.provider != PROVIDER:
        fail('ExecutionContract','The finite evaluator requires a canonical Dataset read')
    saved_actor = qualified_finite_actor(context, source)
    if saved_actor is None:
        fail('ExecutionContract', 'The stored source requires a different finite numerical actor')
    arguments = encoded(dict(recipe=admitted.owner.recipe(source),
                             queries=[dict(kind='binary64',bits=struct.pack('>d',v).hex()) for v in coordinates]))
    context.declaration.prepare_arguments('evaluate',arguments)
    try:
        cost = None
        if context.indexed_evaluation:
            compiler = context.owners['finite_dense_program_v1']
            compiled = compiler.compile_dense_polynomial(source,admitted.owner.authority,coordinates)
            cost = compiler.dense_program_cost
        else:
            compiled = context.owners['finite_polynomial_program_v1'].compile_finite_polynomial(source,admitted.owner.authority,coordinates)
    except ValueError as error:
        fail(getattr(error,'code','FiniteProgram'),str(error))
    declaration = context.declaration.declaration()
    operation, = [o for o in declaration['operations'] if o['operation_id'] == 'evaluate']
    budget = {k:min(declaration['budget'][k], operation['budget'][k])
              for k in ('max_work_units','max_wall_time_ms','max_output_bytes')}
    plan = compiled['program']
    expected_version = 'v2' if context.indexed_evaluation else 'v1'
    if plan['schema'] != 'gxtxt.finite-polynomial.binary64-program.'+expected_version:
        fail('ExecutionContract', 'Legacy finite sampling requires its original v1 program')
    count = len(compiled['visit_indices'])
    work = len(coordinates)*(count*(len(plan['instructions'])+2*sum(row[0]>=6 for row in plan['instructions'])+1)+1)
    if cost is not None:
        work = cost(plan,len(coordinates),count)[0]
    if work > budget['max_work_units']:
        fail('EvaluationBudget','The finite program exceeds the registered provider work allowance')
    plan['max_primitive_work'] = min(plan['max_primitive_work'],budget['max_work_units'])
    context.deadline = min(context.deadline, context.started_at+budget['max_wall_time_ms']/1000.)
    context.remaining_ms()
    actor = NumericActor(context, budget, saved_actor)
    context.host.call('::GX::FunctionObject::_check',admitted.token)
    data = [coordinates,compiled['column_indices'],compiled['visit_indices'],compiled['program']]
    result,child = actor.run([typed(v) for v in data])
    verified = compare_result(result,compiled,coordinates,cost)
    receipt = dict(schema='gxtxt.installed.finite-evaluation-receipt.v1',provider_id=PROVIDER,
        semantic_rule_id=admitted.owner.semantics.rule.identity,source_backend_and_unit_authority_checked=True,
        profile_sha256=(context.read_contract['reference']['profile_sha256'] if hasattr(context,'read_contract')
                        else hashlib.sha256(context.profile_bytes).hexdigest()),
        registered_execution_performed=True,query_values_sha256=hashlib.sha256(packed(coordinates)).hexdigest(),
        argument_sha256=hashlib.sha256(arguments).hexdigest(),program_sha256=hashlib.sha256(encoded(compiled)).hexdigest(),
        unit_context_sha256=context.unit_context['fingerprint_sha256'],backend_closure_sha256=actor.backend_sha,
        child_runtime_before_sha256=str(child['before_sha256']),child_runtime_after_sha256=str(child['after_sha256']),
        child_runtime_pid=int(str(child['child_pid'])),query_count=len(coordinates))
    return FiniteEvaluation(actor,receipt,result,verified)
