"""Verify byte-exact scientific identity hashing and measure process overhead."""
import hashlib,json,os,statistics,sys,time,tkinter
from pathlib import Path
root=Path(sys.argv[1]).resolve();out=Path(sys.argv[2]).absolute();out.mkdir(mode=0o700)
for name in ['XDG_CONFIG_HOME','XDG_CACHE_HOME','XDG_DATA_HOME','XDG_STATE_HOME','GXTXT_INSTALLATION_ROOT','GXTXT_JOB_ROOT','GXTXT_RESOURCE_ROOT','GXTXT_RESOURCE_STORAGE','TMPDIR']:
    path=out/name;path.mkdir(mode=0o700);os.environ[name]=str(path)
t=tkinter.Tcl();t.call('set','argv0','__p007_identity__');t.call('source',str(root/'gxtxt_pipeline.tcl'))
t.call('::GX::configurationRegister','runtime.python',('group','P007 test','label','Python','type','command','default',sys.executable,'scope','user'))
session=out/'Session';session.mkdir()
values=['','ASCII scientific identity\n','Calibration α:µ ☃\n','NUL\x00byte','Non-BMP 🧪 😀','curve_quality='+'0.123456789;'*30000]
rows=[]
def check(mode):
    for text in values:
        encoded=t.call('encoding','convertto','utf-8',text)
        actual=str(t.call('::GX::datasetStorageSha256Text',str(session),text))
        expected=hashlib.sha256(encoded).hexdigest()
        assert actual==expected,(mode,len(encoded),actual,expected)
        rows.append(dict(mode=mode,bytes=len(encoded),sha256=actual))
def profile():
    times=[]
    for _ in range(20):
        started=time.perf_counter();t.call('::GX::datasetStorageSha256Text',str(session),values[-1]);times.append((time.perf_counter()-started)*1000)
    return dict(total_ms=sum(times),median_ms=statistics.median(times),maximum_ms=max(times),repetitions=20)
assert not t.call('info','commands','::GX::apiCatalogNative')
check('fallback');before=profile()
t.call('load',str(root/'core/api_catalog/libgxtxt_api_catalog.so'),'Gxtxt_api_catalog')
check('native');after=profile()
t.call('rename','::GX::apiCatalogNative','::GX::P007_actualCatalogNative')
t.eval('proc ::GX::apiCatalogNative {args} {error {Synthetic optional native digest failure}}')
check('native_error_fallback')
for text in values:
    encoded=t.call('encoding','convertto','utf-8',text)
    fixture=out/'registry-source.bin';fixture.write_bytes(encoded)
    assert str(t.call('::GX::scriptRegistryHash',str(fixture)))==hashlib.sha256(encoded).hexdigest()
    assert str(t.call('::GX::scriptRegistryHashBytes',encoded))==hashlib.sha256(encoded).hexdigest()

path_cases=[]
for name in ['line\nbreak.py',r'back\slash.py','space name.py','Unicode_α.py']:
    path=out/name;blob=b'Original Registry binary-file fallback\n';path.write_bytes(blob)
    actual=str(t.call('::GX::scriptRegistryHash',str(path)))
    assert actual==hashlib.sha256(blob).hexdigest(),(name,actual)
    path_cases.append(dict(name=name,sha256=actual))
assert not list((session/'cache/dataset_materializations').iterdir())
record=dict(result='PASS',cases=rows,path_cases=path_cases,before=before,after=after,temporary_files_removed=True)
(out/'RESULT.json').write_text(json.dumps(record,indent=2)+'\n');print(json.dumps(record))
