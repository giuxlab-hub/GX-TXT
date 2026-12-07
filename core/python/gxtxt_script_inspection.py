# SPDX-License-Identifier: GPL-3.0-or-later
"""Read-only Script Execution provenance and bounded job-log projection.

Called by the existing host-only Job API. Never reads the current Script Registry
or follows a recorded arbitrary path; all files belong to one exact Session run.
"""
from pathlib import Path
import configparser, contextlib, hashlib, json, os, re, stat

LIMIT = 262144

def submission_identity(record):
    """Project absent legacy list columns from the immutable execution runtime."""
    try:
        with run_directory(record['session'], record['id']) as (fd, path):
            cfg = ini(fd, 'runtime.ini', []).get('config', {})
        for key, name in (('script_version', 'script_version'), ('script_id', 'script_id'),
                          ('script_name', 'script_name'), ('script_revision', 'script_revision')):
            if not record.get(key) and cfg.get(name): record[key] = cfg[name]
    except (OSError, ValueError):
        pass
    return record

def run_summaries(session, records):
    """Bounded captions for Session File Explorer; never a new run registry."""
    root = Path(session).resolve(strict=True)
    directory = root / 'analysis' / 'scripts'
    if (not directory.is_dir() or directory.is_symlink() or
            (root / 'analysis').is_symlink()): return []
    by_id = {r['id']: r for r in records if Path(r['session']).resolve() == root}
    result = []
    for p in sorted(directory.iterdir()):
        if len(result) >= 4096: break
        if not re.fullmatch(r'script-[A-Za-z0-9-]+', p.name): continue
        try:
            r = inspect_run(str(root), p.name, by_id.get(p.name), verify=False)
            if r.get('origin') == 'core_service': continue
            result.append({k: r.get(k, '') for k in ('id', 'script_name', 'reference', 'state', 'started', 'finished', 'diagnostics', 'archived', 'origin')})
        except (OSError, ValueError) as exc:
            result.append(dict(id=p.name, script_name='', diagnostics=[str(exc)]))
    return result

@contextlib.contextmanager
def run_directory(session, run_id):
    if not re.fullmatch(r'script-[A-Za-z0-9-]+', run_id):
        raise ValueError('Invalid Script Execution run ID')
    root = Path(session).resolve(strict=True)
    fd = os.open(root, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        for component in ('analysis', 'scripts', run_id):
            child = os.open(component, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd)
            os.close(fd)
            fd = child
        if os.fstat(fd).st_uid != os.getuid():
            raise ValueError('Execution directory belongs to another account')
        yield fd, root / 'analysis' / 'scripts' / run_id
    finally:
        os.close(fd)

@contextlib.contextmanager
def run_file(fd, name):
    f = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=fd)
    try:
        s = os.fstat(f)
        if not stat.S_ISREG(s.st_mode) or s.st_uid != os.getuid() or s.st_nlink != 1:
            raise ValueError('Execution file must be an owned regular file without links')
        with os.fdopen(f, 'rb', closefd=False) as stream:
            yield stream, s
    finally:
        os.close(f)

def ini(fd, name, diagnostics, limit=LIMIT):
    try:
        with run_file(fd, name) as (f, s):
            if s.st_size > limit:
                raise ValueError('Metadata exceeds bounded inspection limit')
            c = configparser.ConfigParser(interpolation=None, strict=False)
            c.read_string(f.read(limit + 1).decode('utf-8'))
        return {section: dict(c[section]) for section in c.sections()}
    except (OSError, ValueError, UnicodeError, configparser.Error) as exc:
        diagnostics.append(f'{name}: unavailable or corrupt ({exc})')
        return {}


def _unique_algebra_fields(pairs):
    value = dict(pairs)
    if len(value) != len(pairs):
        raise ValueError('Duplicate Algebra artifact field')
    return value



def _algebra_request(runtime):
    text = runtime['script_parameter.request']['value']
    unescaped = re.sub(r'\\([\\nr])', lambda m: {'\\':'\\','n':'\n','r':'\r'}[m[1]], text)
    request = json.loads(unescaped, object_pairs_hook=_unique_algebra_fields)
    if type(request) is not dict or not all(type(value) is str for value in request.values()):
        raise ValueError('Invalid Algebra request fields')
    return request


def algebra_apply_operands(request):
    """Return the admitted dataset roles and original typed scalar arguments."""
    operation = request.get('operation_id', '')
    finite = request.get('provider_id') == 'function.finite_sum_v1'
    piecewise_scale = (request.get('provider_id') == 'function.piecewise_real_v1'
                       and operation == 'gxtxt.piecewise.scale.v1')
    inputs = {}
    lexical = operation in ('gxtxt.ast.rename-symbol.v1', 'gxtxt.ast.substitute-coordinate.v1')
    if lexical:
        if request.get('provider_id') not in ('function.scalar_real_ast_v1', 'function.finite_sum_v1'):
            raise ValueError('Lexical Algebra requires a scalar AST or finite Function source')
        slots = ('source',) if operation == 'gxtxt.ast.rename-symbol.v1' else ('source', 'replacement')
        names = ('symbol_id', 'new_symbol_id', 'label') if len(slots) == 1 else ('symbol_id',)
        for name in names:
            value = request.get(name, '')
            if type(value) is not str or (name == 'label' and (not value.strip() or len(value) > 256)):
                raise ValueError('Supply the declared Symbol ID and a bounded mathematical label')
            if name != 'label' and re.fullmatch(r'[A-Za-z][A-Za-z0-9_.:-]{0,127}', value) is None:
                raise ValueError('Choose an exact declared mathematical Symbol ID')
            inputs[name] = value
    elif piecewise_scale or finite and operation in ('gxtxt.finite-family.scale.v1', 'gxtxt.finite-family.reindex.v1'):
        slots = ('source',)
        integer = r'(?:0|-?[1-9][0-9]{0,15})'
        factor = request.get('factor', '')
        if re.fullmatch(integer, factor):
            inputs['factor'] = dict(kind='integer', decimal=factor)
        elif operation != 'gxtxt.finite-family.reindex.v1' and re.fullmatch(r'-?(?:0|[1-9][0-9]{0,15})\.[0-9]{1,16}', factor):
            whole, fraction = factor.split('.')
            coefficient = int(whole + fraction)
            if not coefficient and factor.startswith('-'):
                inputs['factor'] = dict(kind='binary64', bits='8000000000000000')
            else:
                digits = str(coefficient)
                normalized = digits.rstrip('0') if coefficient else '0'
                exponent = len(digits) - len(normalized) - len(fraction) if coefficient else 0
                inputs['factor'] = dict(kind='decimal', coefficient=normalized, exponent=exponent, qualification='exact')
        else:
            raise ValueError('Enter a bounded finite scale or an integer reindex factor')
        if operation == 'gxtxt.finite-family.reindex.v1':
            offset = request.get('offset', '')
            if re.fullmatch(integer, offset) is None:
                raise ValueError('Enter a bounded integer reindex offset')
            inputs['offset'] = dict(kind='integer', decimal=offset)
    else:
        slots = ('left', 'right')
    revisions = tuple(slot+'_revision_sha256' for slot in slots)
    fields = {'schema','action','request_id','provider_id','operation_id','unit_context_sha256','title'}
    if (set(request) != fields.union(slots, revisions, inputs)
            or request['schema'] != 'gxtxt.mathematics.algebra-request.v1'
            or request['action'] != 'apply' or not re.fullmatch('[A-Za-z0-9_-]{1,128}',request['request_id'])
            or not all(re.fullmatch('[0-9a-f]{64}',request[k]) for k in (*revisions,'unit_context_sha256'))):
        raise ValueError('Algebra requires the exact selected operands, arguments and Unit revision')
    return slots, revisions, {**{slot:request[slot] for slot in slots}, **inputs}


def _algebra_refusal(fd, runtime):
    """Project a known public provider refusal from the verified failed core Job."""
    request = _algebra_request(runtime)
    samples = request['action'] == 'samples'
    if samples:
        from gxtxt_algebra_samples_v1 import check_request
        check_request(request)
    else:
        try:
            algebra_apply_operands(request)
        except ValueError:
            return None
    with run_file(fd, 'program.stderr') as (stream, original):
        stream.seek(max(0, original.st_size - 4096))
        lines = stream.read(4096).rstrip().splitlines()
        final = os.fstat(stream.fileno())
        if not lines or (original.st_size, original.st_mtime_ns, original.st_ctime_ns) != (
                final.st_size, final.st_mtime_ns, final.st_ctime_ns):
            return None
    match = re.fullmatch(rb'gxtxt\.GXTXTBridgeError: GXTXT:MathematicalProvider:([A-Za-z0-9]+): (.{1,512})', lines[-1])
    if match is None:
        return None
    code, detail = match.groups()
    if samples and code == b'EvaluationDomain':
        message = {
            b'A query lies outside the declared evaluation sets': 'A sample coordinate lies outside the declared Function domain.',
            b'The source must explicitly admit a query domain': 'The Function has no declared domain for sampling.',
        }.get(detail)
    elif samples:
        message = {b'QueryDomain': 'A sample coordinate lies outside the declared Function domain.',
                   b'EvaluationBudget': 'The sample request exceeds the budget declared by this Function.',
                   b'EvaluationPolicy': 'The selected Function does not permit numerical sampling.',
                   b'OperationUnavailable': 'The selected Function has no available numerical evaluator.'}.get(code)
    elif (code == b'CompositionImage' and request.get('provider_id') == 'function.scalar_real_ast_v1'
            and request.get('operation_id') == 'gxtxt.ast.compose.v1'):
        message = ('The inner Function image must lie in the outer Function domain. '
                   'Choose operands with compatible domains for this composition.')
    elif (request.get('provider_id') in ('function.scalar_real_ast_v1', 'function.finite_sum_v1')
            and request.get('operation_id') in ('gxtxt.ast.rename-symbol.v1', 'gxtxt.ast.substitute-coordinate.v1')
            and code in (b'SymbolCollision', b'UnknownSymbol', b'SymbolIdentity', b'SymbolLabel', b'SubstitutionImage')):
        message = {
            b'SymbolCollision': 'The requested Symbol ID is already declared; choose an unused ID.',
            b'UnknownSymbol': 'Choose a Symbol declared by the source Function.',
            b'SymbolIdentity': 'Choose an exact declared mathematical Symbol ID.',
            b'SymbolLabel': 'Supply a mathematical Symbol label of one to 256 characters.',
            b'SubstitutionImage': 'The replacement expression must stay within the selected source domain.',
        }.get(code)
    elif code == b'OperandDeclaration':
        fields = {b'domains':'domains', b'parameters':'parameters', b'constants':'constants',
                  b'evaluation_policy':'evaluation policies', b'convergence':'convergence declarations',
                  b'scientific_assumptions':'scientific assumptions', b'source_precision':'precision declarations'}
        prefix = b'Pointwise addition requires matching declarations for '
        field = fields.get(detail[len(prefix):]) if detail.startswith(prefix) else None
        message = ('The selected operation requires matching Function '+field+'.' if field else
                   'The operand declarations are incompatible for this operation.')
    else:
        message = {b'OperandUnit':'The operand Units or quantity types are incompatible.',
                   b'OperandFamily':'The selected operands do not support this operation.',
                   b'OperationUnavailable':'The selected provider does not offer this operation.',
                   b'EmptyDomainIntersection':'The operands have no common interval for this operation.',
                   b'CoefficientNotRepresentable':'The exact result cannot be represented by this provider.',
                   b'OperandQualification':'The provider cannot combine these qualified expressions.',
                   b'TextUnavailable':'The notation formatter cannot display a character in this result.'}.get(code)
    if message is None:
        return None
    return dict(request_id=request['request_id'], unit_context_sha256=request['unit_context_sha256'], message=message)


# These earlier registered service snapshots returned Fourier values without observation intervals.
LEGACY_ALGEBRA_DRIVERS = frozenset({
    'e1e57e74b15d0855f4e7414130eda40c5c7eea4ab8fc5bc66fbbc7e70ea94ae9',
    '8ed3de4f88162c7591e6e361a18d7b0786d98ca40db856327be6eeea592047e1',
    '919b1ae2b40dcde5ca4bdff11ffc09d3d55c936cac26ae002b5b15a14e86e8d8',
    'a1c7f4a98c12fab5e0e839a4150264e5f5099d0f1f4e2b550bfede2534b5c0c9',
})


# This predecessor used complete Fourier receipts; only its historical origin is carried.
_PRE_NESTED_ALGEBRA_DRIVER = '4c91b10434947be2143ddf6d78434dc02bc7015869ca8baab7762f854c33e7b0'


def _algebra_result(fd, runtime, run_id, service_sha256):
    """Read the two fixed artifacts in the admitted Algebra Job output."""
    request = _algebra_request(runtime)
    def read_artifact(name, maximum):
        with run_file(fd, name) as (stream, st):
            if not 1 <= st.st_size <= maximum:
                raise ValueError('Invalid Algebra artifact size')
            data = stream.read(maximum + 1)
            end = os.fstat(stream.fileno())
            if len(data) != st.st_size or (end.st_mtime_ns, end.st_ctime_ns, end.st_nlink) != (st.st_mtime_ns, st.st_ctime_ns, st.st_nlink):
                raise ValueError('Algebra artifact changed during inspection')
            return data

    action = request['action']
    if action == 'samples':
        from gxtxt_algebra_samples_v1 import MAX_RESULT_BYTES, NESTED_PROVIDER, checked_result
        raw = read_artifact('algebra-result.json', MAX_RESULT_BYTES)
        if request.get('sample_operation') == 'ordinary_first_derivative':
            from gxtxt_algebra_samples_v1 import derivative_artifact_receipt
            expected = derivative_artifact_receipt(run_id, raw)
            if read_artifact('program.stdout', 512) != expected:
                raise ValueError('The derivative result differs from the completed Job receipt.')
        if request['provider_id'] == NESTED_PROVIDER:
            from gxtxt_algebra_samples_v1 import nested_artifact_receipt
            if read_artifact('program.stdout', 512) != nested_artifact_receipt(run_id, raw):
                raise ValueError('The nested samples differ from their completed Job receipt.')
        legacy_fourier = service_sha256 in LEGACY_ALGEBRA_DRIVERS
        if request['provider_id'] == 'function.fourier_partial_sum_v1' and not legacy_fourier:
            from gxtxt_algebra_samples_v1 import fourier_artifact_receipt
            if read_artifact('program.stdout', 512) != fourier_artifact_receipt(run_id, raw):
                raise ValueError('The Fourier observation result differs from its completed Job receipt.')
        result = json.loads(raw, object_pairs_hook=_unique_algebra_fields)
        return checked_result(request, result, run_id, legacy_fourier=legacy_fourier)
    result = json.loads(read_artifact('algebra-result.json', 65536), object_pairs_hook=_unique_algebra_fields)
    common = {'schema','request_id','action','run_id','carrier_sha256','carrier_byte_count',
              'source_view_sha256','source_definition_sha256','source_metadata_sha256','source_projection_id','object_schema_id'}
    fields = {'dataset_id','provider_id','revision_sha256','unit_context_sha256','operations'} if action == 'operand' else {'operation'}
    if action == 'operand' and 'sample_evaluation_available' in result:
        if type(result['sample_evaluation_available']) is not bool:
            raise ValueError('Invalid operand evaluation capability')
        fields.add('sample_evaluation_available')
    if action == 'operand' and 'ordinary_first_derivative_available' in result:
        if (result['ordinary_first_derivative_available'] is not True or
                result.get('sample_evaluation_available') is not True or
                result.get('provider_id') != 'function.piecewise_real_v1'):
            raise ValueError('Invalid piecewise derivative capability')
        fields.add('ordinary_first_derivative_available')
    if (set(result) != common | fields or result['schema'] != 'gxtxt.mathematics.algebra-result.v1'
            or request['schema'] != 'gxtxt.mathematics.algebra-request.v1'
            or result['action'] != action or result['request_id'] != request['request_id'] or result['run_id'] != run_id):
        raise ValueError('Algebra result differs from its admitted Job')
    if (result['source_projection_id'] != 'urn:gxtxt:mathematics:source-projection:complete:v1' or
            result['object_schema_id'] != 'urn:gxtxt:p012:proposal:c02-object:v4'):
        raise ValueError('Unknown Algebra source projection')
    for key in ('carrier_sha256','source_view_sha256','source_definition_sha256','source_metadata_sha256'):
        if not re.fullmatch('[0-9a-f]{64}', result[key]):
            raise ValueError('Invalid Algebra result digest')
    if action == 'operand':
        if (result['dataset_id'] != request['dataset_id'] or not isinstance(result['operations'], list)
                or not re.fullmatch('[0-9a-f]{64}',result['revision_sha256'])
                or not re.fullmatch('[0-9a-f]{64}',result['unit_context_sha256'])):
            raise ValueError('Algebra operand differs from its requested Dataset')
    elif action == 'apply':
        op = result['operation']
        slots, revisions, _ = algebra_apply_operands(request)
        if (op['schema'] != 'gxtxt.algebra.result.v1' or op['dataset_published'] is not False or
                op['operation_id'] != request['operation_id'] or op['provider_id'] != request['provider_id'] or
                op['operand_datasets'] != [request[key] for key in slots] or
                op['operand_revision_sha256'] != [request[key] for key in revisions] or
                op['unit_context_sha256'] != request['unit_context_sha256'] or
                any(op[key] != result[key] for key in ('carrier_sha256','carrier_byte_count','source_view_sha256','source_definition_sha256','source_metadata_sha256','source_projection_id','object_schema_id'))):
            raise ValueError('Applied Algebra operation differs from its selected operands or result')
    else:
        raise ValueError('Unknown Algebra result')
    carrier = read_artifact('function.gxmf', 16777280)
    if len(carrier) != result['carrier_byte_count'] or hashlib.sha256(carrier).hexdigest() != result['carrier_sha256']:
        raise ValueError('Algebra carrier differs from its result')
    return result


def _function_read_result(fd, runtime, run_id):
    """One fixed service artifact facet; no public filename or buffer grant."""
    # Same deterministic escapes as original iniUnescape, restricted to this
    # service's UTF-8 JSON string (JSON contains no literal control characters).
    identity=lambda s:(s.st_dev,s.st_ino,s.st_mode,s.st_nlink,s.st_uid,s.st_gid,s.st_size,s.st_mtime_ns,s.st_ctime_ns)
    text=runtime.get('script_parameter.request',{}).get('value','')
    text=re.sub(r'\\([\\nr])',lambda m:{'\\':'\\','n':'\n','r':'\r'}[m[1]],text)
    def unique(pairs):
        value={}
        for key,item in pairs:
            if key in value:raise ValueError('Duplicate function-read artifact field')
            value[key]=item
        return value
    request=json.loads(text,object_pairs_hook=unique)
    with run_file(fd,'function-read-result.json') as (stream,status):
        if not 1<=status.st_size<=65536:raise ValueError('Invalid function-read result size')
        raw=stream.read(65537)
        if identity(os.fstat(stream.fileno()))!=identity(status):raise ValueError('Function-read receipt changed during capture')
    result=json.loads(raw,object_pairs_hook=unique)
    keys={'schema','request_id','run_id','dataset_id','dataset_revision','carrier_file','carrier_byte_count',
          'carrier_sha256','unit_context_sha256','provider_id','profile_sha256','source_definition_sha256',
          'source_metadata_sha256','source_view_sha256','object_schema_id','source_projection_id',
          'mathematical_dataset_admission','registered_execution_performed','parent_gui_context_checked'}
    if type(result) is not dict or set(result)!=keys:raise ValueError('Unexpected function-read artifact shape')
    pulse = result['provider_id'] == 'function.laplace_rectangular_pulse_v1'
    object_schema = ('urn:gxtxt:mathematics:laplace-pulse-function:v1' if pulse
                     else 'urn:gxtxt:p012:proposal:c02-object:v4')
    source_schema = ('gxtxt.mathematical.function.laplace-pulse.v1' if pulse
                     else 'gxtxt.mathematical.function.proposal.v4')
    if (result['schema']!='gxtxt.mathematical-function-read.result.v1' or result['run_id']!=run_id or
            result['request_id']!=request['request_id'] or result['dataset_id']!=request['dataset_id'] or
            result['dataset_revision']!=request['expected_revision'] or
            result['unit_context_sha256']!=request['expected_unit_context_sha256'] or
            result['mathematical_dataset_admission'] is not True or
            result['registered_execution_performed'] is not False or
            result['parent_gui_context_checked'] is not False or result['carrier_file']!='function.gxmf' or
            type(result['provider_id']) is not str or re.fullmatch('[A-Za-z][A-Za-z0-9_.-]{0,127}',result['provider_id']) is None or
            result['object_schema_id']!=object_schema or
            result['source_projection_id']!='urn:gxtxt:mathematics:source-projection:complete:v1' or
            type(result['carrier_byte_count']) is not int or not 1<=result['carrier_byte_count']<=16777280):
        raise ValueError('Function-read artifact differs from its original request or fixed scope')
    for key in ('carrier_sha256','unit_context_sha256','profile_sha256','source_definition_sha256',
                'source_metadata_sha256','source_view_sha256'):
        if type(result[key]) is not str or re.fullmatch('[a-f0-9]{64}',result[key]) is None:
            raise ValueError('Invalid function-read artifact digest')
    with run_file(fd,'function.gxmf') as (stream,status):
        if status.st_size!=result['carrier_byte_count']:raise ValueError('Function-read artifact size changed')
        raw=stream.read(16777281)
        if (len(raw)!=status.st_size or hashlib.sha256(raw).hexdigest()!=result['carrier_sha256'] or
                identity(os.fstat(stream.fileno()))!=identity(status) or
                identity(os.stat('function.gxmf',dir_fd=fd,follow_symlinks=False))!=identity(status)):
            raise ValueError('Actual owned function-read artifact differs from its admitted identity')
    # The fixed read service already performs complete installed C01/source/
    # Unit/Dataset admission. This inspector checks its actual carrier bytes;
    # a provider name alone must neither grant authority nor restrict the
    # original registered read operation to the first retained-model pilot.
    import tkinter
    native=tkinter.Tcl()
    try:
        native.call('load',str(Path(__file__).resolve().parents[1]/'workspace/libgxtxt_workspace.so'),'Gxtxt_workspace')
        body=json.loads(str(native.call('::GX::workspaceNative','mathematical_carrier_decode',raw)),object_pairs_hook=unique)
    except (tkinter.TclError,UnicodeError,ValueError) as error:
        raise ValueError('Owned function-read carrier fails original native decoding') from error
    if (type(body) is not dict or body.get('schema')!=source_schema or
            type(body.get('provider')) is not dict or body['provider'].get('provider_id')!=result['provider_id']):
        raise ValueError('Actual native Function provider differs from its original read receipt')
    return result

def _function_inspect_result(fd, runtime, run_id):
    """Authenticate the separate logical service, without granting evaluation."""
    identity=lambda s:(s.st_dev,s.st_ino,s.st_mode,s.st_nlink,s.st_uid,s.st_gid,s.st_size,s.st_mtime_ns,s.st_ctime_ns)
    text=runtime.get('script_parameter.request',{}).get('value','')
    text=re.sub(r'\\([\\nr])',lambda m:{'\\':'\\','n':'\n','r':'\r'}[m[1]],text)
    def unique(pairs):
        value={}
        for key,item in pairs:
            if key in value:raise ValueError('Duplicate logical inspection field')
            value[key]=item
        return value
    request=json.loads(text,object_pairs_hook=unique)
    fields={'schema','request_id','dataset_id','expected_revision','expected_unit_context_sha256'}
    if (type(request) is not dict or set(request)!=fields or any(type(v) is not str for v in request.values()) or
            request['schema']!='gxtxt.mathematical-function-inspect.request.v1'):
        raise ValueError('Function inspection requires its original request schema')
    with run_file(fd,'function-inspect-result.json') as (stream,status):
        if not 1<=status.st_size<=65536:raise ValueError('Logical inspection receipt exceeds its fixed profile')
        raw=stream.read(65537)
        if (len(raw)!=status.st_size or identity(os.fstat(stream.fileno()))!=identity(status) or
                identity(os.stat('function-inspect-result.json',dir_fd=fd,follow_symlinks=False))!=identity(status)):
            raise ValueError('Logical receipt changed during capture')
    result=json.loads(raw,object_pairs_hook=unique)
    binding_fields={'dataset_id','dataset_revision','carrier_sha256','carrier_byte_count','provider_id',
        'profile_sha256','unit_context_sha256','object_schema_id','source_projection_id',
        'source_definition_sha256','source_metadata_sha256','source_view_sha256'}
    if type(result) is not dict:
        raise ValueError('Unexpected logical inspection receipt shape')
    if 'read_contract' in result:
        binding_fields.update(('read_contract','historical_definition_contract_checked','current_runtime_separately_checked'))
        if 'source_unit_context_sha256' in result:
            binding_fields.add('source_unit_context_sha256')
    keys=binding_fields|{'schema','request_id','run_id','logical_file','logical_schema','logical_byte_count',
        'logical_sha256','mathematical_dataset_admission','registered_execution_performed',
        'parent_gui_context_checked','projection_only','evaluation_performed'}
    if set(result)!=keys:
        raise ValueError('Unexpected logical inspection receipt shape')
    pulse = result['provider_id'] == 'function.laplace_rectangular_pulse_v1'
    object_schema = ('urn:gxtxt:mathematics:laplace-pulse-function:v1' if pulse
                     else 'urn:gxtxt:p012:proposal:c02-object:v4')
    source_schema = ('gxtxt.mathematical.function.laplace-pulse.v1' if pulse
                     else 'gxtxt.mathematical.function.proposal.v4')
    if (result['schema']!='gxtxt.mathematical-function-inspect.result.v1' or result['run_id']!=run_id or
            result['request_id']!=request['request_id'] or result['dataset_id']!=request['dataset_id'] or
            result['dataset_revision']!=request['expected_revision'] or
            result['unit_context_sha256']!=request['expected_unit_context_sha256'] or
            result['logical_schema']!='gxtxt.function.logical_inspection.v1' or
            result['logical_file']!='function-logical.json' or
            result['mathematical_dataset_admission'] is not True or result['projection_only'] is not True or
            result['registered_execution_performed'] is not False or result['evaluation_performed'] is not False or
            result['parent_gui_context_checked'] is not False or
            type(result['logical_byte_count']) is not int or not 1<=result['logical_byte_count']<=67108864 or
            type(result['carrier_byte_count']) is not int or not 1<=result['carrier_byte_count']<=16777280 or
            type(result['provider_id']) is not str or re.fullmatch('[A-Za-z][A-Za-z0-9_.-]{0,127}',result['provider_id']) is None or
            result['object_schema_id']!=object_schema or
            result['source_projection_id']!='urn:gxtxt:mathematics:source-projection:complete:v1'):
        raise ValueError('Logical artifact differs from its original admitted request')
    for key in ('logical_sha256','carrier_sha256','unit_context_sha256','profile_sha256',
                'source_definition_sha256','source_metadata_sha256','source_view_sha256'):
        if type(result[key]) is not str or re.fullmatch('[a-f0-9]{64}',result[key]) is None:
            raise ValueError('Invalid logical inspection digest')
    source_unit = result['unit_context_sha256']
    if 'source_unit_context_sha256' in result:
        source_unit = result['source_unit_context_sha256']
        if (type(source_unit) is not str or re.fullmatch('[a-f0-9]{64}',source_unit) is None or
                source_unit==result['unit_context_sha256']):
            raise ValueError('Historical source and live Unit fingerprints must be distinct')
    with run_file(fd,'function-logical.json') as (stream,status):
        if status.st_size!=result['logical_byte_count']:raise ValueError('Logical artifact size changed')
        raw=stream.read(67108865)
        if (len(raw)!=status.st_size or hashlib.sha256(raw).hexdigest()!=result['logical_sha256'] or
                identity(os.fstat(stream.fileno()))!=identity(status) or
                identity(os.stat('function-logical.json',dir_fd=fd,follow_symlinks=False))!=identity(status)):
            raise ValueError('Actual logical artifact differs from its owned admitted identity')
    value=json.loads(raw,object_pairs_hook=unique)
    if (type(value) is not dict or value.get('schema')!=result['logical_schema'] or
            value.get('authority')!=dict(basis='original_admitted_dataset_read',mathematical_dataset_admission=True,
                registered_execution_performed=False,projection_grants_authority=False,evaluation_performed=False) or
            any(type(value['authority'][key]) is not bool for key in ('mathematical_dataset_admission',
                'registered_execution_performed','projection_grants_authority','evaluation_performed')) or
            type(value.get('source_binding')) is not dict or
            set(value['source_binding'])!=binding_fields or
            any(type(v) is not type(result[key]) or v!=result[key] for key,v in value['source_binding'].items()) or
            type(value.get('logical_source')) is not dict or
            value['logical_source'].get('schema')!=source_schema or
            type(value['logical_source'].get('unit_context')) is not dict or
            value['logical_source']['unit_context'].get('fingerprint_sha256')!=source_unit or
            type(value['logical_source'].get('provider')) is not dict or
            value['logical_source']['provider'].get('provider_id')!=result['provider_id']):
        raise ValueError('Logical content lost its exact original source or read authority binding')
    notation=value['logical_source'].get('notation')
    if type(notation) is not dict or any(notation.get(k)!=result[k] for k in
            ('source_definition_sha256','source_projection_id','source_view_sha256')):
        raise ValueError('Logical notation differs from its admitted source projection')
    if 'read_contract' in result:
        ref=result['read_contract']
        if (result['historical_definition_contract_checked'] is not True or
                result['current_runtime_separately_checked'] is not True or type(ref) is not dict or
                set(ref)!={'provider_id','manifest_sha256','profile_sha256','backend_sha256','catalog_sha256','compatibility'} or
                ref['manifest_sha256']!=value['logical_source']['provider'].get('manifest_sha256') or
                ref['provider_id']!=result['provider_id'] or ref['compatibility']!='same-scientific-sources.v1' or
                any(type(ref[key]) is not str or re.fullmatch('[a-f0-9]{64}',ref[key]) is None
                    for key in ('manifest_sha256','profile_sha256','backend_sha256','catalog_sha256'))):
            raise ValueError('Logical historical contract binding is invalid')
    return result


def project_snapshot(fd, path, project, expected_sha, language, origin):
    """Read only one of the two existing Job-owned snapshot layouts."""
    from script_project import verify as verify_project
    if not re.fullmatch(r'[a-f0-9]{64}', expected_sha):
        raise ValueError('Invalid execution project SHA')
    recorded_run = path
    if origin.get('output_dir'):
        # Portable Session import retains frozen runtime provenance. Validate
        # its old logical run identity without resolving or reading that path;
        # only the corresponding layout under the current opened run is read.
        session_text = origin.get('session', '')
        session = Path(session_text)
        if (not session.is_absolute() or str(session) != session_text or
                '..' in session.parts or origin.get('run_id') != path.name or
                origin['output_dir'] != str(session / 'analysis' / 'scripts' / path.name)):
            raise ValueError('Invalid recorded portable execution origin')
        recorded_run = session / 'analysis' / 'scripts' / path.name
    legacy = recorded_run / 'project'
    revision = recorded_run / 'project-revisions' / expected_sha
    recorded = project.get('project_manifest', '')
    if recorded == str(legacy / 'manifest.json'):
        parts = ('project',)
    elif recorded == str(revision / 'manifest.json'):
        parts = ('project-revisions', expected_sha)
    else:
        raise ValueError('Project snapshot is outside the exact execution layout')
    root = path.joinpath(*parts)
    if (project.get('project_root') != str(recorded_run.joinpath(*parts) / 'files') or
            project.get('project_sha256') != expected_sha):
        raise ValueError('Execution project location or SHA differs')
    # Admit directories relative to the already opened exact run, never a
    # recorded arbitrary path or a linked project-revisions parent.
    with contextlib.ExitStack() as stack:
        current, location = fd, path
        identities = [(fd, path)]
        for part in parts:
            current = os.open(part, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=current)
            stack.callback(os.close, current)
            if os.fstat(current).st_uid != os.getuid():
                raise ValueError('Execution project belongs to another account')
            location = location / part
            identities.append((current, location))
        def check_locations():
            for opened, location in identities:
                held, named = os.fstat(opened), os.stat(location, follow_symlinks=False)
                if not stat.S_ISDIR(named.st_mode) or (held.st_dev, held.st_ino) != (named.st_dev, named.st_ino):
                    raise ValueError('Execution project directory changed during inspection')
        check_locations()
        with run_file(current, 'manifest.json'):
            pass
        manifest, _, _ = verify_project(root)
        check_locations()
        entry = next(item for item in manifest['files'] if item['path'] == manifest['entrypoint'])
        if (manifest['language'] != language or
                manifest['sha256'] != expected_sha or
                manifest['entrypoint'] != project.get('entrypoint') or
                entry['sha256'] != project.get('entrypoint_sha256')):
            raise ValueError('Execution project identity differs')
    return root, manifest

def read_algebra_carrier(session, run_id, request_id, carrier_sha256, *, record=None, action=None):
    """Hold the exact Function bytes from the successful, selected Algebra Job."""
    inspection = inspect_run(session, run_id, record, verify=True)
    if inspection.get('algebra_validation') != 'verified':
        raise ValueError('The original Algebra Job has no verified result')
    receipt = inspection['algebra_result']
    if (receipt['run_id'] != run_id or receipt['request_id'] != request_id or
            receipt['carrier_sha256'] != carrier_sha256 or (action is not None and receipt['action'] != action)):
        raise ValueError('The selected Algebra result differs from its original receipt')
    with run_directory(session, run_id) as (directory, _), run_file(directory, 'function.gxmf') as (stream, before):
        if not 1 <= before.st_size == receipt['carrier_byte_count'] <= 16777280:
            raise ValueError('The Algebra Function carrier has an invalid size')
        carrier = stream.read(before.st_size + 1)
        after = os.fstat(stream.fileno())
        if ((before.st_size, before.st_ctime_ns, before.st_mtime_ns, before.st_nlink) !=
                (after.st_size, after.st_ctime_ns, after.st_mtime_ns, after.st_nlink)):
            raise ValueError('The Algebra Function carrier changed during the read')
    if len(carrier) != before.st_size or hashlib.sha256(carrier).hexdigest() != carrier_sha256:
        raise ValueError('The held Algebra Function differs from the selected carrier')
    return receipt, carrier


def inspect_run(session, run_id, record=None, verify=True):
    r = dict(record or {})
    r.update(id=run_id, session=str(Path(session).resolve()), archived=record is None)
    diagnostics = []
    with run_directory(session, run_id) as (fd, path):
        runtime = ini(fd, 'runtime.ini', diagnostics, 2097152)
        report = ini(fd, 'execution.ini', diagnostics)
        cfg, execution = runtime.get('config', {}), report.get('execution', {})
        fields = {'reference': ('registered_script', 'script_reference'),
                  'script_id': ('script_id', 'script_id'),
                  'script_name': ('script_name', 'script_name'),
                  'script_version': ('script_version', 'script_version'),
                  'script_revision': ('script_revision', 'script_revision'),
                  'source_sha256': ('script_sha256', 'script_sha256'),
                  'language': ('script_language', 'language')}
        for key, (a, b) in fields.items():
            if not r.get(key):
                r[key] = cfg.get(a) or execution.get(b) or execution.get(key) or ''
        if record is None:
            r['state'] = execution.get('status', 'not recorded')
            if r['state'] == 'PASS': r['state'] = 'COMPLETED'
            for key, old in (('created', 'created'), ('started', 'started_at'),
                             ('finished', 'finished_at'), ('exit_code', 'exit_code')):
                r[key] = execution.get(key, execution.get(old, ''))
            for key in ('launched_at', 'session_name', 'session_id', 'peak_rss_bytes', 'peak_processes', 'peak_threads'):
                if execution.get(key): r[key] = execution[key]
            r['error'] = execution.get('reason', '')
            if r['state'] not in ('QUEUED','PREPARING','RUNNING','FINALIZING','COMPLETED','FAILED','CANCELLED','INTERRUPTED','not recorded'):
                diagnostics.append('execution.ini: execution state is corrupt or unsupported')
                r['state'] = 'not recorded'
        r.setdefault('session_name', '')
        r.setdefault('session_id', '')
        r.setdefault('parameters', report.get('parameters') or {k[len('script_parameter.'):]: v.get('value', '') for k, v in runtime.items() if k.startswith('script_parameter.')})
        parameter_schema_valid = True
        if not r.get('parameter_schema'):
            import tkinter
            literal=tkinter.Tcl()
            schema={}
            for key,value in runtime.items():
                if not key.startswith('script_parameter.'):continue
                try:
                    parts=literal.splitlist(value.get('declaration',''))
                    if len(parts)%2:
                        raise ValueError('Incomplete parameter declaration')
                except (tkinter.TclError, ValueError):
                    parameter_schema_valid = False
                    diagnostics.append('An archived parameter declaration could not be read')
                    continue
                spec=dict(zip(parts[::2],parts[1::2]))
                spec.setdefault('type',value.get('type','string'));spec.setdefault('origin',value.get('origin','registry'))
                spec.setdefault('default','');spec.setdefault('description','');spec.setdefault('required','0')
                schema[key[len('script_parameter.'):]]=spec
            r['parameter_schema']=schema
        r.setdefault('inputs', {k[len('job_input.'):]: v for k, v in runtime.items() if k.startswith('job_input.')})
        r.setdefault('output', runtime.get('job_output', {}))
        r['analysis_sources'] = {k: v for k, v in runtime.items() if k.startswith('analysis_source.') or k == 'bindings'}
        r['runtime_metadata'] = ini(fd, 'python_runtime.ini', []) if r['language'] == 'Python' else {}
        r['execution_report'] = execution
        r['output_dir'] = str(path)
        language = r['language']
        r['origin'] = result_origin(fd, cfg, runtime, inspecting=True)
        r['log_streams'] = 'Separate program stdout, program stderr and lifecycle diagnostics' if (path/'streams.json').is_file() else 'Legacy combined execution stream (stdout and stderr merged)'
        r['log_path'] = str(path / ('python.log' if language == 'Python' else 'octave.log')) if language in ('Python', 'Octave') else ''
        r['snapshot_validation'] = 'not verified'
        if verify and language in ('Python', 'Octave') and 'script_project' in runtime:
            try:
                if r.get('project_sha256') and r['project_sha256'] != r['source_sha256']:
                    raise ValueError('Job project SHA differs from its execution source')
                if r.get('project_manifest') and r['project_manifest'] != runtime['script_project'].get('project_manifest'):
                    raise ValueError('Job project manifest differs from its execution snapshot')
                root,manifest=project_snapshot(fd,path,runtime['script_project'],r['source_sha256'],language,runtime.get('runtime',{}))
                actual=manifest['sha256']
                r['snapshot_actual_sha256']=actual
                r['snapshot_validation']='verified' if actual==r['source_sha256'] else 'SHA mismatch'
                r['snapshot']=str(root/'files'/manifest['entrypoint'])
                r['project_files']=manifest['files']
                r['project_manifest']=str(root/'manifest.json')
            except (OSError,ValueError) as exc:
                r['snapshot_validation']=f'unavailable ({exc})'
        elif verify and language in ('Python', 'Octave'):
            snapshot = 'registered_script.py' if language == 'Python' else 'registered_script.m'
            r['snapshot'] = str(path / snapshot)
            try:
                with run_file(fd, snapshot) as (f, s):
                    actual = hashlib.file_digest(f, 'sha256').hexdigest()
                r['snapshot_actual_sha256'] = actual
                r['snapshot_validation'] = ('verified' if actual == r['source_sha256'] else
                                            'SHA mismatch' if r['source_sha256'] else 'expected SHA not recorded')
            except (OSError, ValueError) as exc:
                r['snapshot_validation'] = f'unavailable ({exc})'
        # Receipt file is written only by the existing Publication authority.
        publication_receipt_valid = True
        try:
            with run_file(fd, 'published_datasets.json') as (f, s):
                if s.st_size > LIMIT: raise ValueError('Publication receipt exceeds inspection limit')
                published = json.loads(f.read(LIMIT + 1))
            if not isinstance(published, list): raise ValueError('Invalid Publication receipt')
            r['published_datasets'] = published
        except FileNotFoundError:
            r['published_datasets'] = r.get('published_datasets', [])
        except (OSError, ValueError) as exc:
            publication_receipt_valid = False
            diagnostics.append(f'Publication receipt unavailable or corrupt ({exc})')
            r['published_datasets'] = []
        if verify and cfg.get('registered_script')=='core-service:mathematical-algebra':
            r['algebra_validation']='not completed'
            if (r['state']=='FAILED' and parameter_schema_valid and publication_receipt_valid and r.get('origin')=='core_service'
                    and r.get('snapshot_validation')=='verified' and not r['published_datasets']):
                try:
                    refusal = _algebra_refusal(fd, runtime)
                    if refusal is not None:
                        r['algebra_refusal'] = refusal
                except (OSError,ValueError,KeyError,TypeError,RecursionError):
                    pass
            if r['state']=='COMPLETED':
                try:
                    if (r.get('origin')!='core_service' or r.get('snapshot_validation')!='verified' or
                            str(r.get('exit_code'))!='0' or r['published_datasets']):
                        raise ValueError('Algebra Job lacks its original successful read-only identity')
                    r['algebra_result']=_algebra_result(fd,runtime,run_id,cfg['script_sha256'])
                    r['algebra_validation']='verified'
                except (OSError,ValueError,KeyError,TypeError,RecursionError) as exc:
                    r['algebra_validation']='invalid'
                    diagnostics.append(f'Algebra artifact unavailable or corrupt ({exc})')
        if verify and cfg.get('registered_script') in ('core-service:mathematical-function-read','core-service:mathematical-function-inspect'):
            r['function_read_validation']='not completed'
            if r['state']=='COMPLETED':
                try:
                    if (r.get('origin')!='core_service' or r.get('snapshot_validation')!='verified' or
                            str(r.get('exit_code'))!='0' or r['published_datasets']):
                        raise ValueError('Function-read Job lacks its original successful read-only identity')
                    if cfg['registered_script']=='core-service:mathematical-function-inspect':
                        if not publication_receipt_valid or not parameter_schema_valid:
                            raise ValueError('Function inspection lacks its original request or publication record')
                        r['function_read_result']=_function_inspect_result(fd,runtime,run_id)
                    else:
                        r['function_read_result']=_function_read_result(fd,runtime,run_id)
                    r['function_read_validation']='verified'
                except (OSError,ValueError,KeyError,TypeError,RecursionError) as exc:
                    r['function_read_validation']='invalid'
                    diagnostics.append(f'Function-read artifact unavailable or corrupt ({exc})')
        if verify and 'registered_callable' in runtime:
            invocation = runtime['registered_callable']
            r['registered_callable'] = {k: v for k, v in invocation.items() if k != 'payload_json'}
            r['callable_result'] = {}
            r['callable_validation'] = 'not completed'
            if r['state'] == 'COMPLETED':
                try:
                    if r['snapshot_validation'] != 'verified':
                        raise ValueError('Callable execution source is not verified')
                    with run_file(fd, 'registered_callable_result.json') as (f, s):
                        if s.st_size > 1048576:
                            raise ValueError('Callable receipt exceeds 1 MiB')
                        receipt = json.loads(f.read(1048577))
                    if not isinstance(receipt, dict) or receipt.get('format') != 'gxtxt.registered_callable_result.v1' or 'result' not in receipt:
                        raise ValueError('Invalid callable receipt schema')
                    for key in ('callable_id','contract','source_sha256','revision','declaration_sha256','consumer_api','consumer_operation'):
                        if receipt.get(key) != invocation.get(key):
                            raise ValueError(f'Callable receipt differs from its invocation: {key}')
                    if receipt['source_sha256'] != r['source_sha256']:
                        raise ValueError('Callable receipt source differs from its execution')
                    r['callable_result'] = receipt
                    r['callable_validation'] = 'verified'
                except (OSError, ValueError, RecursionError) as exc:
                    r['callable_validation'] = 'invalid'
                    diagnostics.append(f'Callable receipt unavailable or corrupt ({exc})')
        r['diagnostics'] = diagnostics
    return r

def log_read(session, run_id, record, offset=0, count=65536, tail=False, stream_role="legacy"):
    offset, count = int(offset), int(count)
    tail = bool(int(tail))
    if offset < 0 or not 4 <= count <= LIMIT:
        raise ValueError('Log range requires offset >= 0 and count 4..262144 bytes')
    language = record.get('language', '')
    if language not in ('Python', 'Octave'):
        return dict(available=False, diagnostic='Log unavailable: execution language not recorded', content='', offset=offset, next_offset=offset, size=0, eof=True)
    if stream_role not in {'stdout','stderr','diagnostics','legacy'}:raise ValueError('Unknown execution stream role')
    name = {'stdout':'program.stdout','stderr':'program.stderr','diagnostics':'diagnostic.log'}.get(stream_role, 'python.log' if language=='Python' else 'octave.log')
    try:
        with run_directory(session, run_id) as (fd, path), run_file(fd, name) as (f, s):
            size = s.st_size
            if tail: offset = max(0, size - count)
            if offset > size: raise ValueError('Log shrank or requested offset is outside retained data')
            f.seek(offset)
            raw = f.read(min(count, size - offset))
            # Page boundaries never split a valid UTF-8 codepoint. A tail starts
            # on the next complete codepoint; invalid source bytes stay diagnosed.
            if offset:
                while raw and raw[0] & 0xc0 == 0x80:
                    raw = raw[1:]; offset += 1
            if offset + len(raw) < size:
                for n in range(1, min(3, len(raw)) + 1):
                    try: raw.decode('utf-8'); break
                    except UnicodeDecodeError as exc:
                        if exc.reason == 'unexpected end of data': raw = raw[:exc.start]
                        else: break
            next_offset = offset + len(raw)
            diagnostic = ''
            try: content = raw.decode('utf-8')
            except UnicodeDecodeError:
                content = raw.decode('utf-8', errors='replace')
                diagnostic = 'Invalid UTF-8 bytes shown as replacement characters'
            return dict(available=True, diagnostic=diagnostic, content=content, offset=offset,
                        next_offset=next_offset, size=size, eof=next_offset >= size,
                        stream_role=stream_role, job_id=run_id, source_sha256=record.get('source_sha256',''), complete=record.get('state') in ('COMPLETED','FAILED','CANCELLED','INTERRUPTED'), content_base64=__import__('base64').b64encode(raw).decode('ascii'),
                        receipt=f'{s.st_dev}:{s.st_ino}:{s.st_mtime_ns}:{size}', path=str(path / name))
    except (OSError, ValueError) as exc:
        return dict(available=False, diagnostic=f'Log unavailable, expired or unsafe: {exc}',
                    content='', offset=offset, next_offset=offset, size=0, eof=True)


def result_origin(fd, cfg, runtime, *, inspecting=False):
    """Classify authenticated installed service snapshots, including exact legacy copies."""
    if cfg.get('script_language') != 'Python': return 'user_script'
    reference = cfg.get('registered_script', '')
    function_drivers = {'core-service:mathematical-function-read':'gxtxt_core_mathematical_function_read_service.py',
                        'core-service:mathematical-function-inspect':'gxtxt_core_mathematical_function_inspect_service.py',
                        'core-service:mathematical-algebra':'gxtxt_core_mathematical_algebra_service.py',
                        'core-service:algebra-publication':'gxtxt_core_algebra_publication_service.py'}
    if reference in function_drivers:
        service = reference.split(':',1)[1]
        origin=runtime.get('job_origin',{})
        classification = 'dataset_publication' if service == 'algebra-publication' else 'core_service'
        identity=(origin.get('classification')==classification and
            origin.get('service_id')==service and
            runtime.get('runtime',{}).get('core_service')==service and
            cfg.get('source_mode')=='core_service' and cfg.get('script_id')==service and
            cfg.get('script_revision')=='1' and cfg.get('script_version')=='1.0.0')
        expected=hashlib.sha256(Path(__file__).with_name(function_drivers[reference]).read_bytes()).hexdigest()
        try:
            with run_file(fd,'registered_script.py') as (stream,st):digest=hashlib.file_digest(stream,'sha256').hexdigest()
            legacy_algebra = (inspecting and service == 'mathematical-algebra' and
                              (digest in LEGACY_ALGEBRA_DRIVERS or digest == _PRE_NESTED_ALGEBRA_DRIVER))
            if identity and cfg.get('script_sha256')==digest:
                if digest==expected or legacy_algebra:
                    return classification
                if (inspecting and service=='mathematical-function-inspect' and
                        digest=='7f8b2c42684f6eeab3387031e9f8d662dc22f78c3dd6f5f691251ebcecca610b'):
                    # The original projection-only driver predates the separate source Unit field.
                    with run_file(fd,'executed_script.py') as (stream,st):
                        if hashlib.file_digest(stream,'sha256').hexdigest()==digest:
                            return classification
        except (OSError,ValueError):pass
        return 'unverified_service_conflict'
    if reference == 'core-service:scientific-provider' and runtime.get('job_origin',{}).get('classification') == 'scientific_provider':
        expected=hashlib.sha256(Path(__file__).with_name('gxtxt_core_scientific_service.py').read_bytes()).hexdigest()
        try:
            with run_file(fd,'registered_script.py') as (stream,st): digest=hashlib.file_digest(stream,'sha256').hexdigest()
            if digest==expected and cfg.get('script_sha256')==expected:return 'scientific_provider'
        except (OSError,ValueError):pass
        return 'unverified_service_conflict'
    legacy = reference == 'session:gx-core-dataset-preview' and cfg.get('script_name') == 'CORE Dataset Preview preparation' and cfg.get('script_revision') == '1' and cfg.get('script_version') == '1.0.0'
    current = reference == 'core-service:dataset-preview' and runtime.get('job_origin',{}).get('classification') == 'core_service'
    if not (legacy or current): return 'user_script'
    source = Path(__file__).with_name('gxtxt_core_preview_service.py').read_bytes()
    expected = hashlib.sha256(source).hexdigest()
    try:
        with run_file(fd, 'registered_script.py') as (stream, st):
            digest = hashlib.file_digest(stream,'sha256').hexdigest()
        if digest == expected and cfg.get('script_sha256') == expected: return 'core_service'
    except (OSError,ValueError): pass
    return 'unverified_service_conflict'
