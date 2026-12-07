"""Verify reused Registry SHA-256 engines against independent hashlib."""
from pathlib import Path
import hashlib, json, os, sys, tkinter
root=Path(__file__).resolve().parents[2];out=Path(sys.argv[1]).resolve();out.mkdir(mode=0o700)
os.environ['XDG_CONFIG_HOME']=str(out/'config');os.environ['XDG_CACHE_HOME']=str(out/'cache')
t=tkinter.Tcl();t.call('set','argv0','__p007_hash_check__');t.call('source',str(root/'gxtxt_pipeline.tcl'))
t.call('::GX::configurationRegister','runtime.python',('group','P007 test','label','Python','type','command','default',sys.executable,'scope','user'))
t.call('load',str(root/'core/api_catalog/libgxtxt_api_catalog.so'),'Gxtxt_api_catalog')
rows=[]
for index,blob in enumerate([b'',b'ASCII source\n',b'\0ASCII\xff',bytes(range(256)), 'Unicode: café 💡'.encode('utf-8'),b'x'*1048576]):
 path=out/f'case{index}.bin';path.write_bytes(blob);expected=hashlib.sha256(blob).hexdigest()
 actual=str(t.call('::GX::scriptRegistryHashBytes',blob));assert actual==expected,(index,actual,expected)
 file_digest=str(t.call('::GX::scriptRegistryHash',str(path)));assert file_digest==expected
 rows.append({'index':index,'bytes':len(blob),'sha256':expected,'byte_engine_equal':True,'file_engine_equal':True})
# Exercise the maintained fallback when the optional native command is absent.
t.call('rename','::GX::apiCatalogNative','::GX::__p007_native_digest')
assert str(t.call('::GX::scriptRegistryHash',str(path)))==expected
assert str(t.call('::GX::scriptRegistryHashBytes',blob))==expected
(out/'result.json').write_text(json.dumps({'cases':rows,'native_absent_fallback_equal':True},indent=2)+'\n')
