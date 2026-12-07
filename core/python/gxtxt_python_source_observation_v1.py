"""Observe original Python imports from held bytes without another API registry.

Install at the original Bridge import boundary before scientific packages load.
Source modules compile the exact bytes read by the existing safe CORE owner;
native modules keep their original loader and record its source incarnation.
The observations grant no execution, Dataset or mathematical permission.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import importlib.machinery
import os
from pathlib import Path
import stat
import sys


def _bootstrap_identity(status):
    return (status.st_dev, status.st_ino, status.st_mode, status.st_nlink,
            status.st_uid, status.st_gid, status.st_size,
            status.st_mtime_ns, status.st_ctime_ns)


def _bootstrap_read(path, maximum):
    """Hold initial loader bytes before its normal guard owner is imported.

    This is the import boundary only. After installation all captures use the
    original observed guard module. No cached module gets a post-hoc record.
    """
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    try:
        before = os.fstat(fd)
        if not stat.S_ISREG(before.st_mode) or before.st_size > maximum:
            raise ImportError('Bootstrap import source is not a bounded regular file')
        with os.fdopen(fd, 'rb', closefd=False) as stream:
            raw = stream.read(maximum+1)
        if (len(raw) > maximum or _bootstrap_identity(os.fstat(fd)) != _bootstrap_identity(before) or
                _bootstrap_identity(os.stat(path,follow_symlinks=False)) != _bootstrap_identity(before)):
            raise ImportError('Bootstrap import source changed during capture')
        return raw
    finally:
        os.close(fd)


read_regular, identity = _bootstrap_read, _bootstrap_identity

_observations = {}
_owners = {}


def _commit(module, loader, record):
    # Retain the actual successful execution owner, not merely a historical
    # import name. A failed import never issues a loaded-source observation.
    _owners[record['name']] = (module, loader)
    _observations[record['name']] = record


def _capture(name, path, kind):
    path = Path(path).resolve()
    before = path.stat(follow_symlinks=False)
    raw = read_regular(path,67108864)
    if identity(path.stat(follow_symlinks=False)) != identity(before):
        raise ImportError('Original Python source changed while loading')
    if len(_observations)>=4096 and name not in _observations:
        raise ImportError('Original Python loaded-source observation budget exceeded')
    record={'name':name,'path':str(path),'sha256':hashlib.sha256(raw).hexdigest(),
            'physical_version':identity(before),'kind':kind}
    return raw,record


class _HeldSource(importlib.machinery.SourceFileLoader):
    def get_code(self, fullname):
        raw,record=_capture(fullname,self.path,'compiled_held_python_source')
        code=self.source_to_code(raw,self.path)
        self._held_record=record
        return code

    def exec_module(self, module):
        self._held_record=None
        super().exec_module(module)
        if self._held_record is None:
            raise ImportError('Original Python source execution lacks its held bytes')
        _commit(module,self,self._held_record)


class _OriginalExtension(importlib.machinery.ExtensionFileLoader):
    def create_module(self, spec):
        _,record=_capture(spec.name,self.path,'original_native_extension')
        module=super().create_module(spec)
        _,after=_capture(spec.name,self.path,'original_native_extension')
        if record!=after:
            raise ImportError('Original native Python extension changed while loading')
        self._held_record=record
        return module

    def exec_module(self, module):
        super().exec_module(module)
        _,after=_capture(module.__spec__.name,self.path,'original_native_extension')
        if self._held_record!=after:
            raise ImportError('Original native Python extension changed while executing')
        _commit(module,self,self._held_record)


class _OriginalPathFinder(importlib.machinery.PathFinder):
    @staticmethod
    def find_spec(fullname,path=None,target=None):
        spec=importlib.machinery.PathFinder.find_spec(fullname,path,target)
        if spec is None:
            return None
        if type(spec.loader) is importlib.machinery.SourceFileLoader:
            spec.loader=_HeldSource(fullname,spec.loader.path)
        elif type(spec.loader) is importlib.machinery.ExtensionFileLoader:
            spec.loader=_OriginalExtension(fullname,spec.loader.path)
        return spec


def install():
    """Preserve original finder order, namespaces and all earlier owners."""
    global read_regular, identity
    for index,finder in enumerate(sys.meta_path):
        if finder is _OriginalPathFinder:
            break
        if finder is importlib.machinery.PathFinder:
            sys.meta_path[index]=_OriginalPathFinder
            break
    else:
        raise ImportError('Original Python path owner is unavailable')
    # The guard must execute through the held loader, rather than be imported
    # before observation starts. Repeated installation validates the committed
    # owner too: a prior failed installation cannot become a false success.
    import gxtxt_mathematical_worker_v1 as guard
    expected = Path(__file__).with_name('gxtxt_mathematical_worker_v1.py').resolve()
    held = _owners.get('gxtxt_mathematical_worker_v1')
    record = observations().get('gxtxt_mathematical_worker_v1')
    if (held is None or held[0] is not guard or record is None or not record['cached_owner_current'] or
            Path(guard.__file__).resolve() != expected):
        raise ImportError('Original import guard lacks its actual held execution owner')
    read_regular, identity = guard.read_regular, guard.identity


def observations():
    result={}
    for name,record in _observations.items():
        module,loader=_owners[name]
        spec=getattr(module,'__spec__',None)
        result[name]=dict(record,module_identity=id(module),loader_identity=id(loader),
            cached_owner_current=(sys.modules.get(name) is module and
                getattr(module,'__loader__',None) is loader and
                spec is not None and spec.name==name and spec.loader is loader))
    return result
