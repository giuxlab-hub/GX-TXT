"""Observe the actual original Numeric child, using original safe file reads.

This fixed internal program reads its waiting Octave parent, never its own
maps as a substitute. No Dataset supplies an executable, PID or source list.
The original Numeric owner alone writes the bounded private control files.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import argparse
import hashlib
import json
import os
from pathlib import Path
import sys

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'core/python'))
from gxtxt_mathematical_worker_v1 import read_regular, framework_file, PORTABLE_RUNTIME, external_file_stamp


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def observe(target, backend_path, expected, control_path):
    if target != os.getppid():
        raise ValueError('Runtime observation requires the actual waiting Numeric parent')
    backend_bytes = read_regular(backend_path, 1048576, expected)
    backend = json.loads(backend_bytes)
    if backend['schema'] != 'gxtxt.numeric.original-backend-closure.v1':
        raise ValueError('Unsupported original Numeric runtime profile')
    portable = backend.get('runtime_policy') == PORTABLE_RUNTIME
    allowed = {}
    for row in backend['framework_files']:
        allowed[str(framework_file(row['path']))] = row
    for row in backend['runtime_files']:
        path = Path(row['path'])
        if not path.is_absolute() or path.resolve() != path:
            raise ValueError('Runtime profile requires exact canonical files')
        allowed[str(path)] = row
    control = json.loads(read_regular(control_path, 1048576))
    if set(control) != {'schema','phase','resolved_files','expected_functions','working_directory','search_path','target_pid'}:
        raise ValueError('Incomplete original Numeric observation control')
    if (control['schema'] != 'gxtxt.numeric.runtime-observation.v1' or
            control['phase'] not in ('before','after') or control['target_pid'] != target or
            type(control['resolved_files']) is not list or len(control['resolved_files']) > 4096):
        raise ValueError('Invalid bounded original Numeric observation')
    before = read_regular(Path(f'/proc/{target}/stat'), 65536)
    executable = str(Path(os.readlink(f'/proc/{target}/exe')).resolve())
    if not portable and executable not in backend['runtime_executables']:
        raise ValueError('Actual Numeric child executable differs from the installed profile')
    verified = {}

    def verify(name):
        path = Path(name)
        if not path.is_absolute() or path.resolve() != path:
            raise ValueError('Actual loaded source must have a canonical identity')
        if str(path) in allowed:
            row = allowed[str(path)]
            if path.is_relative_to(ROOT):
                stamp = external_file_stamp(path)
                size = stamp[6]
                if not 0 <= size <= 64 * 1024 * 1024:
                    raise ValueError('Installed Numeric member exceeds its bound')
                raw = read_regular(path,size)
                if external_file_stamp(path) != stamp or len(raw) != size:
                    raise ValueError('Installed Numeric source changed during capture')
                verified[str(path)] = [list(stamp), digest(raw)]
            else:
                read_regular(path,row['size'],row['sha256'])
                verified[str(path)] = row['sha256']
        elif portable and not path.is_relative_to(ROOT):
            verified[str(path)] = list(external_file_stamp(path))
        else:
            raise ValueError('Unpinned framework source: '+str(path))

    verify(executable)
    observer_executable=str(Path(sys.executable).resolve())
    if not portable and observer_executable != backend['observer_python']:
        raise ValueError('Original runtime observer interpreter changed')
    verify(observer_executable)
    maps = read_regular(Path(f'/proc/{target}/maps'),1048576).decode('utf-8',errors='strict')
    loaded = set()
    for line in maps.splitlines():
        fields = line.split(None,5)
        if len(fields) != 6 or 'x' not in fields[1] or not fields[5].startswith('/'):
            continue
        if fields[5].endswith(' (deleted)'):
            raise ValueError('Actual Numeric child maps a retired executable source')
        name = str(Path(fields[5]).resolve())
        verify(name)
        if portable:
            stamp = verified[name]
            if Path(name).is_relative_to(ROOT):
                stamp = stamp[0]
            dev = tuple(int(x,16) for x in fields[3].split(':'))
            if dev != (os.major(stamp[0]),os.minor(stamp[0])) or int(fields[4]) != stamp[1]:
                raise ValueError('Numeric child mapped runtime changed')
        loaded.add(name)
    if not loaded:
        raise ValueError('Actual Numeric child has no observable executable maps')
    functions = control['expected_functions']
    expected_functions={name:(path if path.startswith('external:octave:') else
                         str(framework_file(path)) if not Path(path).is_absolute() else path)
                        for name,path in backend['resolved_functions'].items()}
    if set(functions) != set(expected_functions):
        raise ValueError('Original numerical function resolution is incomplete')
    for key, expected_path in expected_functions.items():
        actual = functions[key]
        if portable and backend['resolved_functions'][key] == 'external:octave:' + key:
            if Path(actual).is_relative_to(ROOT) or Path(actual).stem != key:
                raise ValueError('External Octave function identity differs: '+key)
        elif actual != expected_path:
            raise ValueError('Original numerical function resolution differs: '+key)
    for name in functions.values():
        verify(name)
    if Path(os.readlink(f'/proc/{target}/cwd')).resolve() != Path(control['working_directory']).resolve():
        raise ValueError('Actual Numeric child working directory differs from its observation')
    executed = set()
    for name in control['resolved_files']:
        if type(name) is not str:
            raise ValueError('Executed sources require exact canonical filenames')
        verify(name); executed.add(name)
    if portable:
        observed_current = {k:v for k,v in verified.items() if isinstance(v,list)}
        observation_path = control_path.with_name(control_path.name+'.external-runtime')
        if control['phase']=='before':
            fd = os.open(observation_path, os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW, 0o600)
            with os.fdopen(fd,'w') as stream:
                json.dump(observed_current,stream,sort_keys=True)
        else:
            prior = json.loads(read_regular(observation_path,1048576))
            observation_path.unlink()
            for name,record in prior.items():
                path = Path(name)
                if path.is_relative_to(ROOT):
                    stamp, old_digest = record
                    if external_file_stamp(path) != tuple(stamp) or digest(read_regular(path,stamp[6])) != old_digest:
                        raise ValueError('An installed Numeric source changed during the job')
                elif external_file_stamp(path) != tuple(record):
                    raise ValueError('An external Numeric dependency changed during the job')
    after = read_regular(Path(f'/proc/{target}/stat'),65536)
    # Parent waits for this observer; bind the same process incarnation, not a
    # recycled PID. Fields after the final ')' start with state,ppid,pgrp...
    start = lambda raw: raw[raw.rfind(b')')+2:].split()[19]
    if start(before) != start(after) or os.getppid() != target:
        raise ValueError('Original Numeric child incarnation changed')
    read_regular(backend_path,1048576,expected)
    proof = {'schema':'gxtxt.numeric.runtime-observation-receipt.v1',
             'phase':control['phase'],'target_pid':target,'backend_sha256':expected,
             'executable':executable,'loaded_files':sorted(loaded),'executed_files':sorted(executed),
             'verified_files':verified,'working_directory':control['working_directory'],
             'search_path':control['search_path'],'target_start_ticks':start(after).decode('ascii')}
    raw = json.dumps(proof,sort_keys=True,separators=(',',':')).encode('utf-8')
    return {'ok':True,'schema':'gxtxt.numeric.runtime-observation-summary.v1',
            'target_pid':target,'backend_sha256':expected,'observation_sha256':digest(raw),
            'loaded_library_count':len(loaded),'executed_source_count':len(executed),
            'actual_child_runtime_checked':True}


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--pid',type=int,required=True)
    parser.add_argument('--backend',type=Path,required=True)
    parser.add_argument('--sha256',required=True)
    parser.add_argument('--control',type=Path,required=True)
    args=parser.parse_args()
    try:
        result=observe(args.pid,args.backend,args.sha256,args.control)
    except Exception as error:
        result={'ok':False,'error':str(error)[:2048]}
    print(json.dumps(result,separators=(',',':')),flush=True)
    return 0 if result['ok'] else 2


if __name__=='__main__':
    sys.exit(main())
