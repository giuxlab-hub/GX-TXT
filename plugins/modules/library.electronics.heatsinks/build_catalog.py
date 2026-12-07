#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Build the included offline GX-TXT Heatsinks library."""
import argparse
import configparser
import hashlib
import io
import json
from pathlib import Path
import sys
import zipfile

ROOT = Path(__file__).resolve().parent
sys.path.insert(0,str(ROOT.parents[2]/'core'/'python'))
sys.path.insert(0,str(ROOT.parent/'domain.electronics'/'api'))
from heatsink import CONTRACT, LIBRARY_TYPE, SCHEMA, validate_entry
from packages import project_package
from scientific_library_records import canonical, entry_hash
import commercial

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output',type=Path)
    args=parser.parse_args()
    with zipfile.ZipFile(ROOT/'gxtxt-heatsinks-1.0.0.zip') as original:
        indexed = json.loads(original.read('payload/library.gxsrl'))['entries']
    rows = []
    for identity,row in indexed.items():
        if identity=='heatpipe.active':
            fan=row['fields']['heatsink']['fan']
            location=fan['placement_mm']
            fan.update(id='fan',
                       rotating_assembly=dict(id='fan.impeller',origin_mm=location,axis=[0,0,1]),
                       stationary_assembly=dict(id='fan.stationary',origin_mm=location))
            row['revision'] = str(int(row['revision'])+1)
            project_package(row['fields'])
            validate_entry(row)
            row['content_sha256'] = entry_hash(row)
        rows.append(row)
    for row in commercial.entries():
        try:
            project_package(row['fields'])
            validate_entry(row)
        except ValueError as error:
            raise ValueError(f"{row['entry_id']}: {error}") from error
        row['content_sha256'] = entry_hash(row)
        rows.append(row)
    if len({row['entry_id'] for row in rows}) != len(rows):
        raise ValueError('Duplicate heatsink catalog identity')
    payload=canonical(dict(schema='gxtxt.library_records.v1',library_type=LIBRARY_TYPE,
                           entries={row['entry_id']:row for row in rows},history=[]))
    manifest=configparser.ConfigParser(interpolation=None)
    manifest['library']=dict(library_id='gxtxt-heatsinks',library_type=LIBRARY_TYPE,
        provider_id='library.electronics.heatsinks',format_version='1',version='2.0.0',
        display_name='GX-TXT Heatsinks',description='Nominal heatsinks and documented commercial reconstructions',
        license='GPL-3.0-only for native recipes; references retain source attribution',origin='GX-TXT')
    descriptor=io.StringIO()
    manifest.write(descriptor)
    with zipfile.ZipFile(args.output,'w',compression=zipfile.ZIP_DEFLATED) as archive:
        members={'library.ini':descriptor.getvalue(),'payload/library.gxsrl':payload,
                 'SHA256SUMS.txt':hashlib.sha256(payload).hexdigest()+'  payload/library.gxsrl\n'}
        for name,value in members.items():
            item=zipfile.ZipInfo(name,date_time=(2026,12,4,0,0,0))
            item.compress_type=zipfile.ZIP_DEFLATED
            archive.writestr(item,value)


if __name__=='__main__':
    main()
