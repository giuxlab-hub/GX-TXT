import hashlib,json,pathlib,subprocess,sys
f,out,sysroot=map(lambda p:pathlib.Path(p).resolve(),sys.argv[1:]);out.mkdir(exist_ok=False)
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
native=f/'core/native3d';old=native/'lib/libgx3de.so'
inputs={str(p.relative_to(f)):sha(p) for p in native.rglob('*') if p.is_file() and p.suffix in {'.cpp','.hpp','.h','.inc','.txt','.map'}}
inputs['plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.h']=sha(f/'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.h')
deps={str(p):sha(p) for p in sysroot.parent.glob('*.deb')}
(out/'old_libgx3de.so').write_bytes(old.read_bytes());receipt={'inputs':inputs,'occt_deb_sha256':deps,'old_engine_sha256':sha(old),'commands':[]}
def run(name,args):
 p=subprocess.run(args,stdout=open(out/(name+'.stdout'),'w'),stderr=open(out/(name+'.stderr'),'w'))
 receipt['commands'].append({'name':name,'argv':list(map(str,args)),'exit_code':p.returncode})
 (out/'receipt.json').write_text(json.dumps(receipt,indent=2)+'\n');p.check_returncode()
run('configure',['cmake','-S',str(native),'-B',str(out/'build'),'-DCMAKE_BUILD_TYPE=Release','-DGX3DE_WITH_OCCT=ON','-DGX3DE_OCCT_SYSROOT='+str(sysroot),'-DGX3DE_BUILD_TESTS=OFF','-DGX3DE_BUILD_TCL_VIEWER=OFF'])
run('build',['cmake','--build',str(out/'build'),'--target','gx3de','-j2'])
new=out/'build/libgx3de.so';receipt['new_engine_sha256']=sha(new)
for name,p in [('old',old),('new',new)]:run(name+'_symbols',['nm','-D','--defined-only',str(p)])
def symbols(name):return {l.split()[-1] for l in (out/(name+'_symbols.stdout')).read_text().splitlines() if l.split() and l.split()[-1].startswith('gx3de_')}
a,b=symbols('old'),symbols('new');receipt['public_exports_old']=len(a);receipt['public_exports_new']=len(b);receipt['removed_public_exports']=sorted(a-b);receipt['added_public_exports']=sorted(b-a)
assert a==b,receipt
run('ldd',['ldd','-r',str(new)]);assert 'undefined symbol' not in (out/'ldd.stdout').read_text() and 'not found' not in (out/'ldd.stdout').read_text()
receipt['dependency_files']={}
for line in (out/'ldd.stdout').read_text().splitlines():
 parts=line.split()
 if '=>' in parts and len(parts)>2 and parts[2].startswith('/'):
  p=pathlib.Path(parts[2]).resolve();receipt['dependency_files'][str(p)]=sha(p)
receipt['result']='BUILD_ABI_LINK_PASS_NOT_GUI_ACCEPTANCE'
(out/'receipt.json').write_text(json.dumps(receipt,indent=2)+'\n')
print(new)
