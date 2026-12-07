"""Only unit interpretation helper; no scientific/tool operation."""
import importlib.util,json
from pathlib import Path
spec=importlib.util.spec_from_file_location('candidate',Path(__file__).resolve().parents[1]/'runtime/provider.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
checks=[]
for unit in ('m','mm'):
 for basis in ('metadata','explicit_declaration'):
  r=m.unit_report(dict(source_unit=unit,unit_basis=basis,unit_declaration='Original source declared unit' if basis=='explicit_declaration' else ''))
  assert (r['length_unit'],r['area_unit'],r['volume_unit'])==(unit,unit+'^2',unit+'^3')
  assert r['coordinate_factor']==1 and not r['coordinate_conversion'] and r['cfd_readiness']=='NOT_ASSESSED' and not r['volume_mesh']
  checks.append(unit+'/'+basis)
for params in ({},{'source_unit':'cm'},{'source_unit':'m','unit_basis':'guessed'},{'source_unit':'m','unit_basis':'explicit_declaration','unit_declaration':''}):
 try:m.unit_report(params)
 except ValueError:checks.append('refused '+str(params))
 else:raise AssertionError(params)
# Evaluate the actual success-summary dictionary expression independently of tool execution.
import ast
source=ast.parse((Path(__file__).resolve().parents[1]/'runtime/provider.py').read_text())
summary=next(node.args[0] for node in ast.walk(source) if isinstance(node,ast.Call) and isinstance(node.func,ast.Attribute) and node.func.attr=='summary' and isinstance(node.args[0],ast.Dict) and any(isinstance(k,ast.Constant) and k.value=='source_unit' for k in node.args[0].keys))
for unit in ('m','mm'):
 values=eval(compile(ast.Expression(summary),'<actual native summary>','eval'),{'report':dict(source_unit=unit,classification='fixture'),'expected':'synthetic_sha'})
 assert values['source_unit']==unit
 checks.append('actual summary '+unit)
print(json.dumps(dict(status='PASS',checks=checks,scope='pure unit report only; no tool/geometry/science'),indent=2))
