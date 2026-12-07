"""Evaluate the selected finite partial sum through its authenticated Numeric actor."""
# SPDX-License-Identifier: GPL-3.0-or-later
from hashlib import sha256
import json
import struct

from gxtxt_finite_function_evaluation_v1 import (
    NumericActor, FiniteEvaluation, SCOPE, VECTORS, encoded, fail, packed, typed, vector,
)
from gxtxt_function_read_contract_v1 import (
    C114_SERIES_ACTOR, C114_SERIES_MANIFEST, C116_CATALOG, ReadContractError,
    c116_actor, check_release_closure, qualified_finite_actor, series_actor_reference,
)
from gxtxt_mathematical_worker_v1 import identity


PROVIDER = 'function.functional_series_v1'
PREFIX_HOST_CHANGES = frozenset({
    'core/python/gxtxt_finite_function_evaluation_v1.py',
    'core/python/gxtxt_function_read_contract_v1.py',
    'core/python/gxtxt_geometric_prefix_evaluation_v1.py',
    'core/python/gxtxt_job_supervisor.py',
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json',
    'core/python/gxtxt_mathematical_worker_v1.py',
    'core/python/gxtxt_resource_manager.py',
    'core/python/gxtxt_resource_manager.script_bridge_policy.json',
    'core/python/gxtxt_retained_model_execution_v1.py',
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json',
    'core/tcl/mathematical_worker_v1.tcl',
    'core/tcl/script_job_api_v1.script_bridge_policy.json',
})


# Exact C114→C116 framework changes. Numerical and runtime rows must be
# identical; each endpoint is the original authenticated Numeric manifest.
_C114_TO_C116_PREFIX_HOST_CHANGES = frozenset({
    'core/python/gxtxt_core_mathematical_algebra_service.py',
    'core/python/gxtxt_finite_function_evaluation_v1.py',
    'core/python/gxtxt_function_execution_v1.py',
    'core/python/gxtxt_function_object_host_v1.py',
    'core/python/gxtxt_function_read_contract_v1.py',
    'core/python/gxtxt_geometric_prefix_evaluation_v1.py',
    'core/python/gxtxt_script_bridge_server.py',
    'core/tcl/finite_polynomial_numeric_guard_v1.tcl',
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json',
    'plugins/modules/math.numeric/SHA256SUMS',
    'plugins/modules/math.numeric/SHA256SUMS.txt',
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json',
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json',
})


class PrefixActor(NumericActor):
    selector = 'geometric_prefix_evaluate'
    provider = PROVIDER
    arguments = ('coordinates','column_indices','visit_indices','plan')

    def _check_other_actor(self, saved_actor):
        context = self.context
        manifest = context.read_contract['reference']['manifest_sha256']
        archive = series_actor_reference(context.catalog_value, manifest, self.backend_sha)
        if archive is None or archive['sha256'] != saved_actor:
            fail('ExecutionContract', 'The saved series requires an unqualified Numeric actor')
        old = json.loads(context._framework(archive['path'], 1048576, saved_actor))
        if saved_actor == C114_SERIES_ACTOR:
            c114 = old
        else:
            reference = series_actor_reference(context.catalog_value, C114_SERIES_MANIFEST, self.backend_sha)
            if reference is None:
                fail('ExecutionContract', 'The saved prefix lacks the exact C114 compatibility anchor')
            c114 = json.loads(context._framework(reference['path'], 1048576, C114_SERIES_ACTOR))
        try:
            if context.evaluation_actor['sha256'] != self.backend_sha:
                fail('ExecutionContract', 'The installed prefix no longer binds its current numerical actor')
            c116 = c116_actor(context, 'series_execution_profiles')
            check_release_closure(c116, self.manifest, C116_CATALOG, context._framework)
        except ReadContractError as exc:
            fail('ExecutionContract', str(exc))
        for candidate in (old, c116):
            if (candidate.keys() != c114.keys() or
                    any(candidate[key] != c114[key] for key in c114 if key != 'framework_files')):
                fail('ExecutionContract', 'The prefix runtime, environment or resolved functions differ')
        previous, baseline, anchor = ({row['path']: row for row in actor['framework_files']}
                                      for actor in (old, c114, c116))
        if (len(previous) != len(old['framework_files']) or len(baseline) != len(c114['framework_files'])
                or len(anchor) != len(c116['framework_files']) or previous.keys() != baseline.keys()
                or anchor.keys() != baseline.keys()):
            fail('ExecutionContract', 'The installed prefix source inventory differs from the saved actor')
        if any(previous[path] != baseline[path] and path not in PREFIX_HOST_CHANGES for path in baseline):
            fail('ExecutionContract', 'The original prefix differs from the exact C114 compatibility anchor')
        if {path for path in baseline if baseline[path] != anchor[path]} != _C114_TO_C116_PREFIX_HOST_CHANGES:
            fail('ExecutionContract', 'The C116 prefix differs from its reviewed routing sources')

    def _capture_source(self, path, row):
        held = self.context.files.get(str(path))
        if held is None:
            return super()._capture_source(path, row)
        # The Host already hashed this member in this invocation. Both
        # manifests must identify the same bytes and the same physical file.
        # Wire validation still hashes all held files after Numeric returns.
        self.context.remaining_ms()
        status = path.stat(follow_symlinks=False)
        if (status.st_size != row['size'] or identity(status) != held[0]
                or row['sha256'] != held[1]):
            fail('SourceChanged', 'A shared prefix dependency differs from the original installed source')


class PrefixEvaluation(FiniteEvaluation):
    wire_schema = 'urn:gxtxt:mathematics:geometric-prefix-evaluation-wire:v1'


def compare_result(result, plan, coordinates):
    count = len(plan['column_indices'])
    n = len(coordinates)
    fields = dict(schema='gxtxt.geometric-prefix.binary64-result.v1',coordinate_unit=plan['input_unit'],
        unit=plan['output_unit'],term_unit=plan['output_unit'],bound_unit=plan['output_unit'],error_scope=SCOPE,
        term_count=count,coordinate_count=n,primitive_work=2*n*count+n,
        reserved_numeric_bytes=8*(4*n*count+2*count+3*n))
    if set(result) != set(fields).union(VECTORS) or any(result[key] != val for key,val in fields.items()):
        fail('EvaluationCorrespondence','The partial-sum result differs from its declared work, Units or scientific scope')
    values = {key: vector(result,key,count if key in ('column_indices','visit_indices') else n) for key in VECTORS}
    if (packed(values['xq']) != packed(coordinates) or packed(values['values']) != packed(values['summed_terms'])
            or any(list(values[key]) != plan[key] for key in ('column_indices','visit_indices'))
            or any(value < 0 for value in values['absolute_addition_roundoff_bound'])):
        fail('EvaluationCorrespondence','The partial-sum coordinates, indices, values or roundoff bounds differ')
    return {key:packed(values[key]) for key in VECTORS}


def evaluate(admitted, queries):
    context, source = admitted.context, admitted.source
    if context.bridge_operation != 'evaluate_dataset_function' or context.provider != PROVIDER:
        fail('ExecutionContract','Prefix evaluation requires its canonical stored Function Dataset')
    saved_actor = qualified_finite_actor(context,source)
    if saved_actor is None:
        fail('ExecutionContract','The Dataset requires another registered partial-sum actor')
    coordinates = [float(value) for value in queries.values]
    arguments = encoded(dict(recipe=admitted.owner.recipe(source),
        queries=[dict(kind='binary64',bits=struct.pack('>d',value).hex()) for value in coordinates]))
    context.declaration.prepare_arguments('evaluate',arguments)
    try:
        plan = context.owners['formal_series_prefix_program_v1'].compile_geometric_prefix(source,admitted.owner.authority,coordinates)
    except ValueError as exc:
        fail(getattr(exc,'code','SeriesPrefix'),str(exc))
    declaration = context.declaration.declaration()
    operation, = [row for row in declaration['operations'] if row['operation_id']=='evaluate']
    budget = {key:min(declaration['budget'][key],operation['budget'][key]) for key in
              ('max_work_units','max_wall_time_ms','max_output_bytes')}
    work = len(coordinates)*(2*len(plan['column_indices'])+1)
    if work > budget['max_work_units']:
        fail('EvaluationBudget','The partial sum exceeds its registered numerical work allowance')
    plan['limits']['max_primitive_work'] = min(plan['limits']['max_primitive_work'],budget['max_work_units'])
    context.deadline = min(context.deadline,context.started_at+budget['max_wall_time_ms']/1000.)
    context.remaining_ms()
    actor = PrefixActor(context,budget,saved_actor)
    context.host.call('::GX::FunctionObject::_check',admitted.token)
    result,child = actor.run([typed(v) for v in (coordinates,plan['column_indices'],plan['visit_indices'],plan)])
    vectors = compare_result(result,plan,coordinates)
    receipt = dict(schema='gxtxt.installed.geometric-prefix-evaluation-receipt.v1',provider_id=PROVIDER,
        semantic_rule_id=admitted.owner.semantics.rule.identity,source_backend_and_unit_authority_checked=True,
        profile_sha256=(context.read_contract['reference']['profile_sha256'] if hasattr(context,'read_contract')
                        else sha256(context.profile_bytes).hexdigest()),registered_execution_performed=True,
        query_values_sha256=sha256(packed(coordinates)).hexdigest(),argument_sha256=sha256(arguments).hexdigest(),
        program_sha256=sha256(encoded(plan)).hexdigest(),unit_context_sha256=context.unit_context['fingerprint_sha256'],
        backend_closure_sha256=actor.backend_sha,child_runtime_before_sha256=str(child['before_sha256']),
        child_runtime_after_sha256=str(child['after_sha256']),child_runtime_pid=int(str(child['child_pid'])),
        query_count=len(coordinates))
    return PrefixEvaluation(actor,receipt,result,vectors)
