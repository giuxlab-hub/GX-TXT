"""Create an exact, private accepted-P007 baseline; see SCRIPT_CATALOG.md."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import zipfile

source, archive, target = map(lambda value: Path(value).resolve(), sys.argv[1:])
own = Path(__file__).resolve().parents[3]
assert target.is_relative_to(own) and not target.exists()
commit = 'a10f5a99fdab93e251efe9c415d5ad76d14c5259'
subprocess.run(['git', 'clone', '--shared', '--no-checkout', str(source), str(target)], check=True)
subprocess.run(['git', '-C', str(target), 'checkout', '--detach', commit], check=True)
with zipfile.ZipFile(archive) as zipped:
    manifest = json.loads(zipped.read('patch_notes/DEV112-P007/FILES.json'))
def postimages(value):
    if isinstance(value, dict):
        if len(value) == 6381 and all(isinstance(row, dict) and 'sha256' in row and 'mode' in row for row in value.values()):
            return value
        for child in value.values():
            found = postimages(child)
            if found:
                return found
records = postimages(manifest)
assert records and len(records) == 6381
mismatches = []
for name, record in records.items():
    path = target / name
    assert path.is_relative_to(target) and not path.is_symlink()
    if hashlib.sha256(path.read_bytes()).hexdigest() != record['sha256']:
        mismatches.append(name)
    path.chmod(record['mode'])
assert not mismatches, mismatches
evidence = dict(commit=commit, files=len(records), mismatches=mismatches,
                archive=str(archive), baseline=str(target), shared_objects_read_only=True)
(own / 'baseline_provenance.json').write_text(json.dumps(evidence, indent=2) + '\n')
print(json.dumps(evidence))
