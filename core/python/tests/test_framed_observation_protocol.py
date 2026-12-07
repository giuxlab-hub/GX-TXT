"""Bounded supervisor protocol regressions; run with an explicit scratch root.

Usage: python3 -B test_framed_observation_protocol.py NEW_SCRATCH_DIRECTORY
No Jobs, Sessions or live installation are opened. Fault injection below tests
only the private error envelope, not genuine managed scientific execution.
"""
import base64
import contextlib
import importlib.util
import io
import json
from pathlib import Path
import select
import subprocess
import sys
import tkinter
from types import SimpleNamespace
from unittest.mock import patch


source = Path(__file__).resolve().parents[1] / 'gxtxt_job_supervisor.py'
output = Path(sys.argv[1]).absolute()
assert output.is_relative_to(Path('/srv/gxtxt/agents/scratch'))
output.mkdir(mode=0o700, parents=False, exist_ok=False)
spec = importlib.util.spec_from_file_location('framed_observation_supervisor', source)
supervisor = importlib.util.module_from_spec(spec)
spec.loader.exec_module(supervisor)
interpreter = tkinter.Tcl()
checks = []


def dictionary(value):
    parts = interpreter.splitlist(value)
    assert len(parts) % 2 == 0
    return dict(zip(parts[::2], parts[1::2]))


def frame(value):
    return base64.b64encode(value.encode()).decode() + '\n'


def child_case(operation, request, expected, *, complete=True, plain=False):
    root = output / ('missing-' + str(len(checks)))
    child = subprocess.Popen([sys.executable, '-B', str(source), '--root', str(root), operation],
                             stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                             text=True)
    try:
        child.stdin.write(request)
        child.stdin.flush()
        if not complete or plain:
            child.stdin.close()
        ready, _, _ = select.select([child.stdout], [], [], 5)
        assert ready, 'No bounded original error response'
        line = child.stdout.readline()
        response = dictionary(line if plain else base64.b64decode(line.removesuffix('\n'), validate=True).decode())
        assert response['ok'] == '0' and expected in response['error'], response
        if not plain:
            expected_format = ('gxtxt.tracked_retention_observation.v1' if operation == 'admission_pending_many'
                               else 'gxtxt.registered_fit_completed.v1')
            assert response['format'] == expected_format
        if complete and not plain:
            assert child.poll() is None, 'Response leader exited before owner consumed frame'
            child.stdin.close()
        assert child.wait(timeout=5) == 1
        assert child.stdout.read() == '' and child.stderr.read() == ''
        assert not root.exists(), 'Observation initialized a missing root'
        checks.append({'operation': operation, 'expected_error': expected, 'pass': True,
                       'leader_wait_verified': complete and not plain})
    finally:
        if child.poll() is None:
            child.kill()
            child.wait(timeout=5)
        for stream in (child.stdin, child.stdout, child.stderr):
            stream.close()


for operation in ('admission_registered_result', 'admission_registered_result_many'):
    child_case(operation, frame(''), 'No such file or directory')
    child_case(operation, '!invalid-base64!\n', 'base64')
child_case('admission_pending_many', frame(''), 'Invalid original retention observation batch')
child_case('admission_registered_result_many', 'incomplete', 'Incomplete original observation request frame', complete=False)
child_case('admission_current_callable', '', 'No such file or directory', plain=True)


class CleanupFault:
    def close(self):
        raise RuntimeError('injected cleanup fault')


for fail_primary in (False, True):
    sink = io.StringIO()
    args = SimpleNamespace(operation='admission_registered_result_many', args=[], root=str(output))
    with patch.object(sys, 'stdin', io.StringIO(frame(''))), contextlib.redirect_stdout(sink), \
         patch.object(supervisor, '_admission_scope', return_value={}), \
         patch.object(supervisor, 'connect', return_value=CleanupFault()), \
         patch.object(supervisor, 'admission_registered_result_many',
                      side_effect=RuntimeError('injected primary fault') if fail_primary else None,
                      return_value={}):
        try:
            supervisor._admission_framed_observation(args)
        except SystemExit as exc:
            assert exc.code == 1
        else:
            raise AssertionError('Cleanup failure was not reported')
    response = dictionary(base64.b64decode(sink.getvalue().removesuffix('\n'), validate=True).decode())
    assert response['ok'] == '0' and 'injected cleanup fault' in response['error']
    if fail_primary:
        assert response['error'].startswith('injected primary fault\nAdditional observation cleanup failure:')
    else:
        assert response['error'].startswith('Original observation cleanup failed:')
    checks.append({'unit_fault_injection': 'primary_and_cleanup' if fail_primary else 'cleanup_only', 'pass': True})

# Unit isolation of the original batch's physical-identity boundary. Only the
# journal observation is injected; actual filesystem identities and original
# no-initialization SQLite connections are used. This creates no managed Jobs.
roots = [output / ('root-' + str(index)) for index in range(2)]
for root in roots:
    root.mkdir(mode=0o700)
    supervisor.connect(root).close()
scopes = [supervisor._admission_scope(root) for root in roots]
owner = dict(session=str(output), session_dev=output.stat().st_dev,
             session_ino=output.stat().st_ino, uid=output.stat().st_uid,
             document_id='unit-document', document_generation='unit-generation',
             provider_id='unit.provider')
request = dict(owner_scope=supervisor.tcl_result(owner),
               scopes=supervisor.tcl_result([supervisor.tcl_result(scope) for scope in scopes]),
               supervisor_sha256='unit-only-injected-journal-observation')
for moved in (None, 0, 1):
    observed = []
    saved = output / 'temporarily-moved-root'

    def observe(connection, root, proof):
        observed.append(str(root))
        if len(observed) == 2 and moved is not None:
            roots[moved].rename(saved)
        return {}

    try:
        with patch.object(supervisor, 'admission_pending', side_effect=observe):
            try:
                result = supervisor.admission_pending_many(roots[0], request)
            except FileNotFoundError:
                assert moved is not None and len(observed) == 2
            else:
                assert moved is None and len(result['observations']) == 2
        checks.append({'unit_physical_root_boundary': 'healthy' if moved is None else 'moved_root_' + str(moved),
                       'pass': True})
    finally:
        if saved.exists():
            saved.rename(roots[moved])
        assert [supervisor._admission_scope(root) for root in roots] == scopes

# Execute the complete original Tcl observer procedures in a unit-only owner/
# transport fixture. This checks their actual catch return value, rather than a
# copy of their status checks. No native owner, managed request or Job is forged.
tcl = tkinter.Tcl()
tcl.eval('namespace eval ::GX {variable scriptJobRequests {}}')
tcl_source = source.parents[1] / 'tcl/script_job_api_v1.tcl'
commands = {}
lines = tcl_source.read_text().splitlines(keepends=True)
for index, line in enumerate(lines):
    if not line.startswith('proc ::GX::'):
        continue
    command = ''
    for following in lines[index:]:
        command += following
        if tcl.call('info', 'complete', command):
            break
    words = tcl.splitlist(command)
    commands[words[1]] = command
for name in ('_scriptJobTrackedCanonicalOwner', '_scriptJobTrackedScope',
             '_scriptJobTrackedScopeMatch', '_scriptJobTrackedRetentionState',
             '_scriptJobTrackedRegisteredResult'):
    tcl.eval(commands['::GX::' + name])
tcl.call('set', '::unit_root', str(roots[0]))
tcl.call('set', '::unit_source', str(source))
tcl.call('set', '::unit_owner', supervisor.tcl_result(owner))
tcl.call('set', '::unit_scope', supervisor.tcl_result(scopes[0]))
tcl.eval('''
proc ::GX::_scriptJobTrackedOwnerCurrent {scope} {return $scope}
proc ::GX::_scriptJobTrackedLocatorReceipt {scope receipt {positive 0}} {return $receipt}
proc ::GX::_nativeWorkspaceAdmissionOwnersGet {scope} {return {revision 1 value unit-placeholder}}
proc ::GX::nativeWorkspaceDecode {value} {
    return [dict create locators [list [dict create supervisor_scope $::unit_scope]]]
}
proc ::GX::scriptJobCommand {operation} {
    return [list unit-python -B $::unit_source --root $::unit_root $operation]
}
proc ::GX::sha256File {path} {return unit-source-hash}
proc ::GX::scientificRecipeEncode {value} {return unit-frame}
proc ::GX::_scriptJobAsyncTracked {args} {return unit-unregistered-request}
proc ::GX::scriptJobRequestExchange {args} {return unit-reply-frame}
proc ::GX::scientificRecipeDataDecode {frame schema} {return $::unit_response}
proc ::GX::datasetPublicationV2DictDefault {value key fallback} {
    if {[dict exists $value $key]} {return [dict get $value $key]}
    return $fallback
}
''')
observation = dict(owner_scope=owner, scope=scopes[0], blocking_count=0,
                   unscoped_count=0, retention_required=False)
batch = dict(owner_scope=owner, observations=[observation])
for name, result in (('_scriptJobTrackedRetentionState', batch),
                     ('_scriptJobTrackedRegisteredResult', {'unit_sentinel': 'preserved'})):
    arguments = (supervisor.tcl_result(owner),) + (() if name.endswith('RetentionState') else ('unit-submission', 'unit-job'))
    tcl.call('set', '::unit_response', supervisor.tcl_result(dict(ok=True, result=result)))
    value = tcl.call('::GX::' + name, *arguments)
    if name.endswith('RetentionState'):
        assert int(tcl.call('dict', 'get', value, 'roots_checked')) == 1
    else:
        assert tcl.call('dict', 'get', value, 'unit_sentinel') == 'preserved'
    checks.append({'unit_original_Tcl_observer': name, 'success_envelope_preserved': True})
    tcl.call('set', '::unit_response', supervisor.tcl_result(dict(ok=False, error='unit original cause')))
    try:
        tcl.call('::GX::' + name, *arguments)
    except tkinter.TclError as exc:
        assert 'unit original cause' in str(exc)
    else:
        raise AssertionError('Original observer accepted a failed envelope')
    checks.append({'unit_original_Tcl_observer': name, 'primary_error_preserved': True})

report = {'scope': 'Actual CLI framing/lifecycle and private cleanup/root/Tcl-wrapper units; not managed Job acceptance',
          'checks': checks, 'passed': len(checks)}
(output / 'REPORT.json').write_text(json.dumps(report, indent=2) + '\n')
print(json.dumps(report))
