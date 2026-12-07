"""Trusted Scientific Execution worker for reviewed SurfaceCheck installations."""
# SPDX-License-Identifier: GPL-3.0-only
import hashlib
import json
import math
import os
from pathlib import Path
import re
import stat
import struct

ALLOWED_ENV = {'WM_PROJECT_DIR', 'WM_PROJECT_VERSION', 'LD_LIBRARY_PATH', 'FOAM_ETC', 'FOAM_LIBBIN', 'FOAM_CONFIGDICT', 'WM_PROJECT_USER_DIR', 'LANG', 'LC_ALL'}
ROOTS = (Path('/opt/OpenFOAM/OpenFOAM-14'), Path('/usr/lib/x86_64-linux-gnu'), Path('/lib/x86_64-linux-gnu'), Path('/usr/lib64'))


def sha(data):
    return hashlib.sha256(data).hexdigest()


def pinned_file(item):
    original = Path(item['path'])
    path = original.resolve(strict=True)
    if not original.is_absolute() or not any(path.is_relative_to(root.resolve()) for root in ROOTS):
        raise ValueError('Pinned runtime dependency escapes reviewed installed roots')
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    try:
        before = os.fstat(fd)
        if not stat.S_ISREG(before.st_mode) or before.st_size > 268435456:
            raise ValueError('Runtime dependency is not an admitted bounded regular file')
        digest = hashlib.sha256()
        while block := os.read(fd, 1048576):
            digest.update(block)
        after = os.fstat(fd)
        identity = lambda s: (s.st_dev, s.st_ino, s.st_size, s.st_mtime_ns, s.st_ctime_ns)
        if identity(before) != identity(after) or digest.hexdigest() != item['sha256']:
            raise ValueError('Reviewed runtime dependency changed')
    finally:
        os.close(fd)
    return {'path': str(original), 'resolved_path': str(path), 'sha256': digest.hexdigest(), 'size': before.st_size}


def write_json(path, value):
    with path.open('x', encoding='utf-8') as stream:
        json.dump(value, stream, indent=2, sort_keys=True, allow_nan=False)
        stream.write('\n')




def closure_environment(pins, context):
    env = dict(pins['environment'])
    required = {'LD_LIBRARY_PATH', 'WM_PROJECT_DIR', 'WM_PROJECT_VERSION', 'WM_PROJECT_USER_DIR', 'FOAM_CONFIGDICT', 'LANG', 'LC_ALL'}
    if not required <= set(env) or not set(env) <= ALLOWED_ENV:
        raise ValueError('Exact reviewed process-local environment fields required')
    directories = env['LD_LIBRARY_PATH'].split(':')
    if directories != pins['declared_library_search'] or not directories:
        raise ValueError('Reviewed loader search order mismatch')
    for raw in directories:
        directory = Path(raw)
        if not directory.is_absolute() or not directory.is_dir() or not any(directory.resolve().is_relative_to(root.resolve()) for root in ROOTS):
            raise ValueError('Reviewed absolute installed library directory required')
    resolutions = pins['needed_resolution']
    if not resolutions or len(resolutions) > 256:
        raise ValueError('Bounded reviewed DT_NEEDED mapping required')
    pinned_paths = {pins['executable']} | {item['path'] for item in pins['dependencies']}
    for edge in resolutions:
        if edge['requester'] not in pinned_paths or edge['selected'] not in pinned_paths or not re.fullmatch(r'[A-Za-z0-9_.+\-]+', edge['soname']):
            raise ValueError('Invalid reviewed dependency edge')
        first = next((str(Path(directory) / edge['soname']) for directory in directories if os.path.lexists(Path(directory) / edge['soname'])), None)
        if first != edge['selected']:
            raise ValueError('First-existing SONAME candidate changed: ' + edge['soname'])
    reviewed_home = Path(pins['runtime_account_home'])
    if not reviewed_home.is_absolute():
        raise ValueError('Invalid reviewed account HOME')
    overrides = ('configDict', '14/configDict', 'controlDict', '14/controlDict', 'cellModels', '14/cellModels')
    loader_guards = {'/etc/ld.so.preload', *(str(Path(p) / 'glibc-hwcaps') for p in directories)}
    if set(pins['absent_paths']) != loader_guards | {str(reviewed_home / '.OpenFOAM' / name) for name in overrides}:
        raise ValueError('Explicit fixed user-override/preload/hwcap guards required')
    # Apply the same override checks to the account that actually runs the job.
    for path in loader_guards | {str(Path.home() / '.OpenFOAM' / name) for name in overrides}:
        if os.path.lexists(path):
            raise ValueError('Previously absent runtime lookup/loader override now exists: ' + path)
    config = '/opt/OpenFOAM/OpenFOAM-14/etc/configDict'
    if pins['inline_config_source'] != config or config not in {v['path'] for v in pins['runtime_config_files']}:
        raise ValueError('Pinned official configDict source required')
    if env['FOAM_CONFIGDICT'].encode('utf-8') != Path(config).read_bytes():
        raise ValueError('Inline config differs from exact pinned official source')
    if env['WM_PROJECT_DIR'] != '/opt/OpenFOAM/OpenFOAM-14' or env['WM_PROJECT_VERSION'] != '14':
        raise ValueError('Pinned OpenFOAM project/version environment required')
    if env['WM_PROJECT_USER_DIR'] != '@MANAGED_SCRATCH@/openfoam_user':
        raise ValueError('Only fixed managed-scratch user directory template admitted')
    env['WM_PROJECT_USER_DIR'] = str(context.scratch / 'openfoam_user')
    if env['LANG'] != 'C' or env['LC_ALL'] != 'C':
        raise ValueError('Fixed C locale required')
    return env


def retain_scratch_artifacts(context):
    """Retain bounded tool side-products without repair or interpretation."""
    pending = [context.scratch]
    retained = []
    nodes = 0
    total = 0
    while pending:
        directory = pending.pop()
        with os.scandir(directory) as entries:
            for entry in entries:
                nodes += 1
                if nodes > 2000:
                    raise ValueError('Tool side-product traversal exceeds2000entries')
                if entry.is_symlink():
                    raise ValueError('Tool side-product symlink rejected')
                if entry.is_dir(follow_symlinks=False):
                    pending.append(Path(entry.path))
                    continue
                source = Path(entry.path)
                if source.name == 'source_original.stl' and source.parent == context.scratch:
                    continue
                if not entry.is_file(follow_symlinks=False):
                    raise ValueError('Nonregular tool side-product rejected')
                relative = source.relative_to(context.scratch)
                size = entry.stat(follow_symlinks=False).st_size
                total += size
                if len(retained) >= 1000 or total > 16777216:
                    raise ValueError('Tool side-product retention budget exceeded')
                data = source.read_bytes()
                if len(data) != size:
                    raise ValueError('Tool side-product changed during retention')
                target = context.output / 'surfacecheck_artifacts' / relative
                target.parent.mkdir(parents=True, exist_ok=True)
                with target.open('xb') as stream:
                    stream.write(data)
                retained.append({'owned_relative_path': str(target.relative_to(context.output)),
                                 'size': size, 'sha256': sha(data), 'interpretation': 'raw tool diagnostic, not repaired geometry'})
    return retained


def unit_report(parameters):
    unit = parameters.get('source_unit')
    basis = parameters.get('unit_basis', 'metadata')
    declaration = parameters.get('unit_declaration', '')
    if unit not in ('m', 'mm') or basis not in ('metadata', 'explicit_declaration'):
        raise ValueError('Explicit m/mm coordinate unit and known evidence basis required')
    if not isinstance(declaration, str) or len(declaration)>2048 or (basis=='explicit_declaration' and not declaration.strip()):
        raise ValueError('Bounded retained evidence required for explicit unit declaration')
    return dict(source_unit=unit, length_unit=unit, area_unit=unit+'^2', volume_unit=unit+'^3',
                coordinate_factor=1, coordinate_conversion=False, unit_basis=basis, unit_declaration=declaration,
                stl_unit_convention='STL contains no units; raw diagnostics use retained source coordinate unit',
                volume_mesh=False, cfd_readiness='NOT_ASSESSED')


def original_stl(inputs, expected):
    if set(inputs) != {'stl'}:
        raise ValueError('Only the original STL resource with retained explicit units is admitted')
    raw = inputs['stl']
    if not isinstance(raw, bytes) or not 84 <= len(raw) <= 4194304:
        raise ValueError('Bounded binary STL bytes required')
    if not re.fullmatch('[0-9a-f]{64}', expected) or sha(raw) != expected:
        raise ValueError('Actual immutable input SHA differs from canonical/resource/export identity')
    triangles = struct.unpack_from('<I', raw, 80)[0]
    if not triangles or len(raw) != 84 + 50 * triangles:
        raise ValueError('Exact binary STL length and count required')
    for triangle in struct.iter_unpack('<12fH', memoryview(raw)[84:]):
        if not all(math.isfinite(value) for value in triangle[:12]):
            raise ValueError('Nonfinite original STL coordinates or normals')
    return raw, triangles


def run(context):
    report = {'schema': 'elec.openfoam.surfacecheck.report.v1', 'provider_version': '0.1.8',
              'classification': 'NOT_ASSESSED', 'scientific_validation': False,
              'topology_count_unit': '1', 'geometry_meaning': 'boundary surface only; reactor/fluid interpretation not established',
              'tool_started': False, 'source_identities': context.request['source_identities']}
    try:
        report.update(unit_report(context.parameters))
        expected = context.parameters['expected_stl_sha256']
        raw, triangles = original_stl(context.inputs, expected)
        pins = json.loads(Path(__file__).with_name('tool_pins.json').read_text(encoding='utf-8'))
        if pins.get('status') != 'READY_REVIEWED':
            raise ValueError('Runtime/dependency/environment closure UNRESOLVED; source candidate is not executable')
        if not re.fullmatch('[0-9a-f]{64}', pins.get('closure_review_receipt_sha256', '')):
            raise ValueError('Reviewed external runtime closure receipt required')
        if context.tools.get('elec_openfoam_surfacecheck') != pins['executable']:
            raise ValueError('Configured tool differs from reviewed exact executable')
        if not pins.get('dependencies') or not pins.get('runtime_config_files'):
            raise ValueError('Nonempty explicitly reviewed dependency/configuration closure required')
        verified = [pinned_file({'path': pins['executable'], 'sha256': pins['executable_sha256']})]
        for item in pins['dependencies'] + pins['runtime_config_files']:
            verified.append(pinned_file(item))
        env = closure_environment(pins, context)
        if not isinstance(env, dict) or not {'LD_LIBRARY_PATH', 'WM_PROJECT_DIR', 'WM_PROJECT_VERSION', 'LANG', 'LC_ALL'} <= set(env) or not set(env) <= ALLOWED_ENV or any(not isinstance(v, str) or '\x00' in v for v in env.values()):
            raise ValueError('Invalid reviewed process-local OpenFOAM environment')
        if env['LANG'] != 'C' or env['LC_ALL'] != 'C':
            raise ValueError('Fixed reviewed C locale required for diagnostic interpretation')
        source = context.scratch / 'source_original.stl'
        with source.open('xb') as stream:
            stream.write(raw)
        with (context.output / 'input_original.stl').open('xb') as stream:
            stream.write(raw)
        # Worker process only; no shell/global configuration mutation.
        for key in list(os.environ):
            if key.startswith(('WM_', 'FOAM_', 'LD_')) or key in {'GLIBC_TUNABLES', 'GCONV_PATH', 'LOCPATH'}:
                del os.environ[key]
        os.environ.update(env)
        report.update(loader_environment_policy='clear all inherited LD_* and GLIBC_TUNABLES/GCONV_PATH/LOCPATH; restore only reviewed explicit LD_LIBRARY_PATH; fixed C locale', input_sha256=expected, input_size=len(raw), input_triangles=triangles,
                      verified_runtime_files=verified, process_local_environment=env,
                      approved_argv=['-checkSelfIntersection', 'source_original.stl'], tool_started=True)
        try:
            result = context.run('elec_openfoam_surfacecheck', ['-checkSelfIntersection', 'source_original.stl'], cwd=context.scratch)
        except Exception as error:
            report.update(classification='TOOL_FAILED', tool_returncode=getattr(error, 'returncode', None),
                          stdout_complete=False, native_full_job_log_required=True)
            tail = getattr(error, 'output', '')
            if isinstance(tail, bytes):
                tail = tail.decode('utf-8', 'replace')
            (context.output / 'tool_failed_tail.txt').write_text(str(tail), encoding='utf-8')
            raise
        report['managed_scratch_artifacts'] = retain_scratch_artifacts(context)
        post_verified = [pinned_file({'path': pins['executable'], 'sha256': pins['executable_sha256']})]
        post_verified.extend(pinned_file(item) for item in pins['dependencies'] + pins['runtime_config_files'])
        closure_environment(pins, context)
        report['post_tool_runtime_files'] = post_verified
        report['tool_returncode'] = result['returncode']
        report['stdout_complete'] = not result['truncated']
        report['native_full_job_log_required'] = True
        filename = 'tool_stdout_tail.txt' if result['truncated'] else 'tool_stdout_complete.txt'
        (context.output / filename).write_text(result['stdout'], encoding='utf-8')
        report['tool_stdout_artifact'] = filename
        if sha(source.read_bytes()) != expected:
            raise ValueError('Tool changed original managed input bytes')
        patterns = {
            'statistics': r'(?m)^Statistics:\s*$',
            'no_illegal_triangles': r'Surface has no illegal triangles\.',
            'edge_closure': r'Surface is closed\. All edges connected to two faces\.',
            'one_component': r'Number of unconnected parts\s*:\s*1\s*(?:\n|$)',
            'one_orientation_zone': r'Number of zones \(connected area with consistent normal\)\s*:\s*1\s*(?:\n|$)',
            'self_intersection_checked': r'Checking self-intersection\.',
            'no_tool_self_intersection': r'Surface is not self-intersecting',
            'end': r'(?m)^End\s*$',
            'actual_version14_banner': r'(?m)\|\s*Version:\s*14(?:\s|$)',
        }
        coverage = {name: bool(re.search(pattern, result['stdout'])) for name, pattern in patterns.items()}
        adverse_patterns = {
            'illegal_triangles': r'Surface has [1-9][0-9]* illegal triangles\.',
            'not_closed': r'Surface is not closed',
            'self_intersections': r'Surface is self-intersecting at',
            'multiple_orientation_zones': r'More than one normal orientation',
            'foam_fatal_or_warning': r'FOAM (?:FATAL|Warning|WARNING)',
        }
        adverse = {name: bool(re.search(pattern, result['stdout'])) for name, pattern in adverse_patterns.items()}
        report['diagnostic_section_coverage'] = coverage
        report['known_adverse_patterns'] = adverse
        report['parser_scope'] = 'Fixed required sections and named adverse patterns only; not exhaustive diagnostic/scientific interpretation'
        report['actual_version_banner'] = next((line.strip() for line in result['stdout'].splitlines() if re.search(r'\|\s*Version:', line)), None)
        if result['truncated'] or not all(coverage.values()) or any(adverse.values()):
            report['classification'] = 'INCOMPLETE_OR_UNEXPECTED_DIAGNOSTICS_NOT_ASSESSED'
            raise ValueError('Required complete tool diagnostic sections unavailable or topology expectations not met')
        report['classification'] = 'REQUIRED_SECTIONS_COVERED_NO_KNOWN_ADVERSE_PATTERNS_INDEPENDENT_REVIEW_REQUIRED'
        report['independent_topology_vertex_manifold_orientation_area_volume'] = 'NOT_VERIFIED_BY_THIS_PARSER'
        write_json(context.output / 'surfacecheck_report.json', report)
        context.publish_output('input_original.stl', 'original_stl', 'stl')
        context.publish_output(filename, 'tool_diagnostics', 'txt')
        context.publish_output('surfacecheck_report.json', 'diagnostic_report', 'json')
        context.summary({'classification': report['classification'], 'scientific_validation': False,
                         'source_unit': report['source_unit'], 'input_sha256': expected, 'native_full_job_log_required': True})
    except Exception as error:
        if report['tool_started'] and 'managed_scratch_artifacts' not in report:
            try:
                report['managed_scratch_artifacts'] = retain_scratch_artifacts(context)
            except Exception as retention_error:
                report['side_product_retention_error'] = str(retention_error)
        report['error_type'] = type(error).__name__
        report['error'] = str(error)
        write_json(context.output / 'surfacecheck_failure.json', report)
        context.publish_output('surfacecheck_failure.json', 'failure_report', 'json')
        context.summary({'classification': report['classification'], 'scientific_validation': False,
                         'failure_report': 'surfacecheck_failure.json'})
        raise
