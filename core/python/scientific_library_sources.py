"""Finite Library source discovery/transport using existing credential scopes.

No source data, credentials or connections are stored here. Registered remote
Libraries bind connectors through non-secret config.connector; the sole Manager
and its protected content request lifetime remain authoritative.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from __future__ import annotations
import contextlib
import contextvars
import base64
import hashlib
import importlib.util
import ipaddress
import json
import os
from pathlib import Path
import re
import socket
import stat
import time
import urllib.error
import urllib.parse
import urllib.request
from scientific_library_graph import declarations

_ACCESS=contextvars.ContextVar('library_source_credential_access',default=None)
_LAST={}
INVENTORY_CONNECTOR = 'source.giux_inventory'


def uses_inventory_token(record):
    return (record.get('mode') == 'remote'
            and record.get('provider_id') == 'library.electronics.components'
            and record.get('library_type') == 'electronics.components'
            and record.get('provider_config', {}).get('connector') == INVENTORY_CONNECTOR)


def inventory_token():
    config = os.environ.get('GXTXT_LIBRARY_CREDENTIAL_HOME')
    if not config:
        config = Path(os.environ.get('XDG_CONFIG_HOME') or Path.home() / '.config') / 'gxtxt_pipeline'
    path = Path(config).expanduser() / 'giux-inventory' / 'token'
    try:
        # Open the actual file once, without following symbolic links or waiting
        # on a pipe substituted for the token. Never return the value as status.
        fd = os.open(path, os.O_RDONLY | getattr(os, 'O_NOFOLLOW', 0) | getattr(os, 'O_NONBLOCK', 0))
        with os.fdopen(fd, 'rb') as stream:
            info = os.fstat(stream.fileno())
            if not stat.S_ISREG(info.st_mode):
                return ''
            if os.name == 'posix' and (info.st_uid != os.getuid() or info.st_mode & 0o077):
                return ''
            token = stream.read(129).strip()
    except OSError:
        return ''
    return token.decode('ascii') if re.fullmatch(rb'[A-Fa-f0-9]{64}', token) else ''


class InventoryAuthenticationError(ValueError):
    pass

def connectors():
    out={}
    for identity,declaration in declarations('library_source_connector').items():
        fields=declaration['fields']
        out[identity]=dict(connector_id=identity,version=declaration['version'],
            library_types=fields.get('library_types','').split(';'),
            record_types=fields.get('record_types','').split(';') if fields.get('record_types') else [],
            authentication=fields.get('authentication','none'),
            persistent_import_available=fields.get('persistence','persistent')=='persistent',
            operations=['search','read_entry'] + (['catalog'] if fields.get('catalog')=='1' else []),
            network_on_discovery=False)
    return out

def resolve(identity):
    declaration=declarations('library_source_connector').get(identity)
    if not declaration:raise ValueError('Source connector is missing or disabled')
    spec=importlib.util.spec_from_file_location('gxtxt_source_'+identity.replace('.','_'),declaration['path'])
    module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
    if getattr(module,'CONNECTOR_ID',None)!=identity:raise ValueError('Source connector identity mismatch')
    return module

@contextlib.contextmanager
def authentication_scope(record,access,framework):
    token=_ACCESS.set(access)
    try:yield
    finally:_ACCESS.reset(token)

def credential_call(callback):
    access=_ACCESS.get()
    if access is None:raise ValueError('Source credentials are locked or not configured')
    return access.with_secret(callback)

def status(record,framework):
    if record.get('mode','managed')=='managed':
        return dict(availability='available',authentication_required=False,authentication_status='not_required',read_only=True)
    identity=record.get('provider_config',{}).get('connector','')
    declaration=connectors().get(identity)
    if declaration is None:return dict(availability='unavailable',reason='Source connector is missing or disabled',authentication_required=False,authentication_status='not_required',read_only=True)
    if uses_inventory_token(record):
        return dict(availability='available', read_only=True, authentication_required=True,
                    authentication_status='unlocked' if inventory_token() else 'unconfigured',
                    reason='Local warehouse token configuration; the server checks its validity on use')
    required=declaration['authentication']!='none'
    return dict(availability='available',read_only=True,authentication_required=required,
        authentication_status=('unlocked' if _ACCESS.get() else 'locked') if required else 'not_required',
        reason='Declared source interface; no live connection check performed')

class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,req,fp,code,msg,headers,newurl):
        raise ValueError('Source redirected; endpoint requires adapter review')

def _check_endpoint(url, allowed_hosts):
    parsed=urllib.parse.urlsplit(url)
    if parsed.scheme!='https' or parsed.username or parsed.password or parsed.fragment or parsed.port not in (None,443) or parsed.hostname not in allowed_hosts:
        raise ValueError('Source URL is outside declared HTTPS endpoints')
    for item in socket.getaddrinfo(parsed.hostname,443,type=socket.SOCK_STREAM):
        if not ipaddress.ip_address(item[4][0]).is_global:raise ValueError('Source resolved to a non-public address')


class _PublicRedirect(urllib.request.HTTPRedirectHandler):
    max_redirections=4
    max_repeats=1

    def __init__(self, hosts, path_allowed):
        self.hosts=hosts
        self.path_allowed=path_allowed

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        _check_endpoint(newurl, self.hosts)
        if not self.path_allowed(urllib.parse.urlsplit(newurl)):
            raise ValueError('Public source redirected outside its catalog or asset paths')
        return super().redirect_request(req,fp,code,msg,headers,newurl)


def request(url, *, allowed_hosts, data=None, headers=None, maximum=8*1024*1024, interval=.25, public_redirect=None, return_url=False):
    """Bounded HTTPS. Exceptions never retain URL, response body or credentials."""
    try:
        _check_endpoint(url, allowed_hosts)
        parsed=urllib.parse.urlsplit(url)
        remaining=interval-(time.monotonic()-_LAST.get(parsed.hostname,0))
        if remaining>0:time.sleep(remaining)
        _LAST[parsed.hostname]=time.monotonic()
        req=urllib.request.Request(url,data=data,headers=dict({'User-Agent':'GX-TXT/DEV111-P028 ScientificLibrary','Accept':'application/json'},**(headers or {})))
        handler=_PublicRedirect(allowed_hosts, public_redirect) if public_redirect else _NoRedirect()
        with urllib.request.build_opener(handler).open(req,timeout=8) as response:
            raw=response.read(maximum+1)
            if len(raw)>maximum:raise ValueError('Source response exceeds declared byte limit')
            if public_redirect and response.headers.get('Content-Length','').isdigit() and len(raw)!=int(response.headers['Content-Length']):
                raise ValueError('Source response was incomplete')
            return (raw,response.geturl()) if return_url else raw
    except urllib.error.HTTPError as error:
        raise ValueError('Source HTTP '+str(error.code)+'; request not persisted (rate/auth/source availability)') from None
    except (urllib.error.URLError,TimeoutError,OSError):
        raise ValueError('Source transport unavailable or timed out; request not persisted') from None

def search_entries(record,parameters,framework):
    identity=record['provider_config']['connector']
    connector=resolve(identity)
    query=parameters.get('query','')
    try:
        if isinstance(query,dict) and 'catalog' in query and 'catalog' in connectors()[identity]['operations']:
            return connector.catalog_page(query, parameters.get('limit',50), parameters.get('continuation',''))
        if parameters.get('continuation'):raise ValueError('Exact source lookup has no continuation')
        if not isinstance(query,str) or not 1<=len(query)<=500:raise ValueError('Enter a bounded exact identity or supported source query')
        entries=connector.search(query,parameters.get('limit',50))
    except InventoryAuthenticationError as error:
        return dict(error=dict(code='authentication_failed', message=str(error)))
    return dict(records=entries[:parameters.get('limit',50)],total=len(entries))

def read_entry(record,parameters,framework):
    connector=resolve(record['provider_config']['connector'])
    try:
        bundle=connector.read(parameters['entry_id'],parameters.get('options',{}))
    except InventoryAuthenticationError as error:
        return dict(error=dict(code='authentication_failed', message=str(error)))
    version=connectors()[connector.CONNECTOR_ID]['version']
    bundle['connector_version']=version
    for row in bundle.get('entries',[]):
        row['entry']['provenance'].update(connector_id=connector.CONNECTOR_ID,connector_version=version)
    return dict(entry_id=parameters['entry_id'],metadata=dict(connector_id=connector.CONNECTOR_ID),
        provenance=dict(source_id=connector.CONNECTOR_ID),payload=bundle)

def entry_info(record,parameters,framework):
    result=read_entry(record,parameters,framework)
    if 'error' in result:
        return result
    return dict(entry_id=result['entry_id'],metadata=result['payload'],provenance=result['provenance'],content_contract='')

def materialize_assets(bundle, options, allowed_hosts):
    """Explicit selected source assets only; unavailable files stay external."""
    if not options.get('download_assets',False):return bundle
    if bundle.get('persistent_import_available') is False:
        raise ValueError(bundle.get('persistence_reason','This source channel supports read-through consultation only'))
    selected=options.get('selected_ids',[])
    if not isinstance(selected,list) or len(selected)>100:raise ValueError('Invalid bounded asset selection')
    budget=8*1024*1024
    for row in bundle['entries']:
        entry=row['entry']
        if entry['entry_id'] not in selected:continue
        for resource in entry.get('resources',[]):
            if resource.get('availability')!='external':continue
            try:
                raw=request(resource['url'],allowed_hosts=allowed_hosts,maximum=min(budget,4*1024*1024),interval=2)
                if raw.startswith(b'%PDF-'):mime='application/pdf';extension='.pdf'
                elif raw.startswith(b'\x89PNG\r\n\x1a\n'):mime='image/png';extension='.png'
                elif raw.startswith(b'\xff\xd8\xff'):mime='image/jpeg';extension='.jpg'
                else:raise ValueError('Source asset is not a supported PDF/PNG/JPEG original')
                budget-=len(raw)
                resource.update(availability='local',media_type=mime,sha256=hashlib.sha256(raw).hexdigest(),size_bytes=len(raw),
                    original_filename=entry['entry_id']+extension,data_base64=base64.b64encode(raw).decode())
            except ValueError as error:
                resource['download_status']='unavailable';resource['diagnostic']=str(error)
    return bundle

def transient_asset(bundle, options, allowed_hosts):
    """Read-through image bytes: RAM-only result, no local/library staging."""
    identity=options.get('transient_asset_entry_id')
    if not identity:return bundle
    selected=[row['entry'] for row in bundle['entries'] if row['entry']['entry_id']==identity]
    if len(selected)!=1:raise ValueError('Select an actual resource from this source response')
    assets=[]
    for resource in selected[0].get('resources',[])[:4]:
        if resource.get('availability')!='external':continue
        raw=request(resource['url'],allowed_hosts=allowed_hosts,maximum=2*1024*1024,interval=2)
        if raw.startswith(b'\x89PNG\r\n\x1a\n'):mime='image/png'
        elif raw.startswith(b'\xff\xd8\xff'):mime='image/jpeg'
        else:raise ValueError('Use the original document link; this transient preview supports actual PNG/JPEG images')
        assets.append(dict(entry_id=identity,role=resource['role'],media_type=mime,sha256=hashlib.sha256(raw).hexdigest(),
            data_base64=base64.b64encode(raw).decode(),availability='transient_memory'))
    bundle['preview_assets']=assets
    return bundle
