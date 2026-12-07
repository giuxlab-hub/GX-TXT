"""Refresh 3cd-based Native3D Plot source references and both package inventories."""
import ast
import ctypes as C
import difflib
from hashlib import sha256
import json
from pathlib import Path
import subprocess
import sys

main = Path('/srv/gxtxt/agents/scratch/DEV112-P012-MAIN')
base = main/'development/plot_paging_092_093/framework'
stage = main/'development/plot_paging_compat01/framework'
output = stage.parent/'SOURCE_RECONCILIATION_COMPAT01.json'
assert not output.exists()
assert subprocess.check_output(['git','-C',stage,'rev-parse','HEAD'],text=True).strip()=='8c2563077316b8098d6e4b50c230940f0c7266cd'
sys.path.insert(0,str(stage/'tools'))
from architecture_tcl_parser import library, Parse

reader = ast.parse((main/'validation/dev112_p012/compose_registry_bulk01.py').read_text())
owner_reader = next(node for node in reader.body if isinstance(node,ast.FunctionDef) and node.name=='procedures')
exec(compile(ast.Module(body=[owner_reader],type_ignores=[]),'<reviewed Tcl body reader>','exec'))

def digest(data):
    return sha256(data).hexdigest()


changes = ['plugins/modules/plot.dataset/api/plot_dataset_v4_native3d.tcl']

sources = {}
for path in changes:
    assert (base/path).read_bytes()==subprocess.check_output(['git','-C',stage,'show','8c25630:'+path])
    before,after=(base/path).read_bytes(),(stage/path).read_bytes()
    old_lines,new_lines=before.splitlines(),after.splitlines()
    line_map={}
    for block in difflib.SequenceMatcher(None,old_lines,new_lines,autojunk=False).get_matching_blocks():
        line_map.update((block.a+offset+1,block.b+offset+1) for offset in range(block.size))
    sources[path]=(digest(before),digest(after),line_map,procedures(base/path),procedures(stage/path))


def update(value, found, symbol=None):
    if isinstance(value,dict):
        symbol=value.get('symbol',value.get('owner_symbol',symbol))
        path=value.get('path')
        if path in sources:
            old_hash,new_hash,line_map,old,new=sources[path]
            if value.get('sha256')==old_hash:
                value['sha256']=new_hash
                found.append((path,symbol))
                for key in ('line','end_line'):
                    if key in value:
                        value[key]=line_map[value[key]]
                if symbol in old and old[symbol]['body']!=new[symbol]['body']:
                    old_body,new_body=old[symbol]['body'],new[symbol]['body']
                    previous=value['body_sha256']
                    if previous==digest(old_body):
                        value['body_sha256']=digest(new_body)
                    else:
                        assert previous==digest(b'{'+old_body+b'}'),(symbol,value)
                        value['body_sha256']=digest(b'{'+new_body+b'}')
        for child in value.values():
            update(child,found,symbol)
    elif isinstance(value,list):
        for child in value:
            update(child,found,symbol)


pending={}
receipt={}
policy_paths=subprocess.check_output(['git','-C',stage,'ls-files','*script_bridge_policy.json'],text=True).splitlines()
for path in policy_paths:
    absolute=stage/path
    source=(base/path).read_bytes()
    found=[]
    if not any(old.encode() in source for old,_,_,_,_ in sources.values()):
        continue
    policy=json.loads(source)
    update(policy,found)
    if found:
        postimage=(json.dumps(policy,indent=2,ensure_ascii=False)+'\n').encode()
        assert source in {(json.dumps(json.loads(source),indent=2,ensure_ascii=ascii)+'\n').encode()
                          for ascii in (True,False)},path
        pending[path]=postimage
        receipt[path]=found

assert receipt,receipt
for module in ('plot.dataset',):
    module_path=f'plugins/modules/{module}'
    path=module_path+'/SHA256SUMS.txt'
    assert (base/path).read_bytes()==subprocess.check_output(['git','-C',stage,'show','8c25630:'+path])
    original=(base/path).read_text()
    result=[]
    revised=[]
    for line in original.splitlines(keepends=True):
        old_hash,relative=line.rstrip('\n').split('  ',1)
        full=module_path+'/'+relative
        prior=(base/full).read_bytes()
        actual=pending[full] if full in pending else (stage/full).read_bytes()
        if digest(actual)!=digest(prior):
            assert old_hash==digest(prior),(path,relative)
            result.append(f'{digest(actual)}  {relative}\n')
            revised.append(relative)
        else:
            assert old_hash==digest(actual),(path,relative)
            result.append(line)
    pending[path]=''.join(result).encode()
    pending[module_path+'/SHA256SUMS']=''.join(result).encode()
    receipt[path]=revised
    receipt[module_path+'/SHA256SUMS']=['synchronized with complete .txt inventory']

for path,postimage in pending.items():
    (stage/path).write_bytes(postimage)
with output.open('x') as stream:
    json.dump(receipt,stream,indent=2)
    stream.write('\n')
print(f'Reconciled {len(pending)} Native3D Plot policy and inventory files')
