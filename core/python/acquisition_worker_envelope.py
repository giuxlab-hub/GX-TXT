#!/usr/bin/env python3
"""Bounded control envelope for the existing Acquisition managed-request owner.
No Dataset, Job or persistence authority is implemented here.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import argparse
import os
import re
import sys

def atomic(path,value):
    from pathlib import Path
    from uuid import uuid4
    from gxtxt_job_supervisor import tcl_result

    path=Path(path);temporary=path.with_name(path.name+'.'+uuid4().hex+'.tmp')
    try:
        with temporary.open('x',encoding='utf-8') as stream:stream.write(tcl_result(value))
        os.replace(temporary,path)
    finally:
        if temporary.exists():temporary.unlink()

def digest_many():
    """Hash independent large files with bounded per-thread buffers."""
    import hashlib
    from concurrent.futures import ThreadPoolExecutor

    parser = argparse.ArgumentParser()
    parser.add_argument("--workers", type=int, required=True)
    parser.add_argument("paths", nargs="+")
    args = parser.parse_args(sys.argv[2:])
    if args.workers < 1:
        raise ValueError("Invalid acquisition digest worker count")

    def digest(path):
        value = hashlib.sha256()
        with open(path, "rb") as source:
            for chunk in iter(lambda: source.read(1024 * 1024), b""):
                value.update(chunk)
        return value.hexdigest().encode("ascii") + b"  " + os.fsencode(path) + b"\0"

    with ThreadPoolExecutor(max_workers=min(args.workers, len(args.paths))) as pool:
        for record in pool.map(digest, args.paths):
            sys.stdout.buffer.write(record)
    return 0

def snapshot_identity(info):
    return (info.st_dev, info.st_ino, info.st_mode, info.st_nlink, info.st_uid,
            info.st_gid, info.st_size, info.st_mtime_ns, info.st_ctime_ns)


def compare_digest_groups(records, workers):
    """Hash one file per digest group and compare every other byte stream."""
    from base64 import b64decode
    import hashlib
    import stat
    from concurrent.futures import ThreadPoolExecutor
    from contextlib import ExitStack

    if workers < 1:
        raise ValueError("Invalid acquisition verification worker count")

    jobs = []
    for line in records:
        digest, *members = line.strip().split()
        if not re.fullmatch(rb"[a-f0-9]{64}", digest) or not members:
            raise ValueError("Invalid acquisition verification group")
        paths = [b64decode(member, validate=True).decode("utf-8") for member in members]
        jobs.append((digest.decode("ascii"), paths))
    if not jobs:
        raise ValueError("Acquisition verification requires at least one group")

    before = {}
    for _, paths in jobs:
        for path in paths:
            if path in before:
                continue
            info = os.stat(path)
            if not stat.S_ISREG(info.st_mode):
                raise ValueError("Acquisition verification requires regular files")
            before[path] = snapshot_identity(info)

    def verify(job):
        expected, paths = job
        with ExitStack() as stack:
            files = []
            for path in paths:
                stream = stack.enter_context(open(
                    path, "rb", opener=lambda name, flags: os.open(name, flags | os.O_NONBLOCK)))
                if snapshot_identity(os.fstat(stream.fileno())) != before[path]:
                    raise ValueError("Acquisition file changed before verification")
                files.append(stream)
            reference, *replicas = files
            if not replicas:
                return -1 if hashlib.file_digest(reference, "sha256").hexdigest() == expected else 0
            value = hashlib.sha256()
            while True:
                block = reference.read(512 * 1024)
                for number, replica in enumerate(replicas, 1):
                    if block != replica.read(512 * 1024):
                        return number
                if not block:
                    break
                value.update(block)
            return -1 if value.hexdigest() == expected else 0

    with ThreadPoolExecutor(max_workers=min(workers, len(jobs))) as pool:
        results = list(pool.map(verify, jobs))
    for path, stamp in before.items():
        if snapshot_identity(os.stat(path)) != stamp:
            raise ValueError("Acquisition file changed during verification")
    return " ".join(map(str, results))


def verify_equivalent_groups():
    parser = argparse.ArgumentParser()
    parser.add_argument("--workers", type=int, required=True)
    args = parser.parse_args(sys.argv[2:])
    print(compare_digest_groups(sys.stdin.buffer, args.workers))
    return 0


def main():
    operation=sys.argv[1]
    if operation == 'digest-many':
        return digest_many()
    if operation == 'verify-equivalent-groups':
        return verify_equivalent_groups()
    from pathlib import Path
    import shutil
    import subprocess
    from gxtxt_job_supervisor import request_process_group, tcl_result

    parser=argparse.ArgumentParser();parser.add_argument('--framework');parser.add_argument('--request');parser.add_argument('--progress')
    if operation=='parser':
        parser.add_argument('--own-process-group', action='store_true')
        parser.add_argument('command',nargs=argparse.REMAINDER)
    args=parser.parse_args(sys.argv[2:])
    if operation=='bootstrap':
        request_process_group()
        tcl=shutil.which('tclsh')
        if not tcl:raise ValueError('The existing local Tcl runtime is unavailable')
        worker=Path(args.framework).resolve()/'core/tcl/acquisition_managed_request.tcl'
        os.execv(tcl,[tcl,str(worker),str(Path(args.framework).resolve()),args.request])
    if args.own_process_group:
        request_process_group()
    command=args.command
    if command and command[0]=='--':command=command[1:]
    if not command:raise ValueError('Missing Acquisition parser command')
    child=None;tail='';total=0;last=0
    try:
        child=subprocess.Popen(command,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
        while True:
            raw=child.stdout.readline(65537)
            if not raw:break
            total+=len(raw)
            if len(raw)>65536 or total>1048576:raise ValueError('Acquisition parser exceeded its bounded diagnostic protocol')
            line=raw.decode('utf-8',errors='replace');tail=(tail+line)[-8192:]
            found=re.search(r'\[IMPORT\].*?rows=(\d+).*?progress=([0-9.]+)%',line)
            if found and args.progress:
                rows=int(found.group(1));percent=max(0,min(100,float(found.group(2))))
                atomic(args.progress,dict(rows=rows,current=percent,total=100,phase='parser',message=f'Parsing source: {rows} rows ({percent:.1f}%)'))
        rc=child.wait()
        if rc:raise ValueError(f'Acquisition parser exited with status {rc}: {tail}')
        print(tcl_result(dict(ok=True,result=dict(exit_code=rc,diagnostic_tail=tail))))
        return 0
    except BaseException as exc:
        if child is not None and child.poll() is None:
            child.terminate()
            try:child.wait(timeout=2)
            except subprocess.TimeoutExpired:child.kill();child.wait()
        print(tcl_result(dict(ok=False,error=str(exc)[-8192:])))
        return 0
if __name__=='__main__':raise SystemExit(main())
