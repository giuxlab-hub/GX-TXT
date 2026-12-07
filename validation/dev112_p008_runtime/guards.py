"""Bounded runtime diagnostic edge cases; see SCRIPT_CATALOG.md."""
import importlib.util
import json
import os
from pathlib import Path
import sys
from unittest.mock import patch

framework, output = (Path(value).resolve() for value in sys.argv[1:])
assert output.is_relative_to(Path(__file__).resolve().parents[3]) and not output.exists()
output.mkdir(mode=0o700)
for key, name in {'XDG_CONFIG_HOME': 'config', 'XDG_CACHE_HOME': 'cache',
        'XDG_DATA_HOME': 'data', 'XDG_STATE_HOME': 'state', 'TMPDIR': 'tmp',
        'GXTXT_JOB_ROOT': 'jobs', 'GXTXT_RESOURCE_ROOT': 'resources',
        'GXTXT_RESOURCE_STORAGE': 'resource_storage', 'GXTXT_INSTALLATION_ROOT': 'installation'}.items():
    directory = output / name
    directory.mkdir(mode=0o700)
    os.environ[key] = str(directory)
sys.path.insert(0, str(framework / 'core/python'))
def load(name, relative):
    spec = importlib.util.spec_from_file_location(name, framework / relative)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module
latex = load('p008_latex_guards', 'core/python/gxtxt_latex_environment.py')
environment = load('p008_environment_guards', 'core/python/gxtxt_python_environment.py')
results = {}
invalid = ['--help', '../article.cls', '/etc/passwd', 'foo/*.sty', 'article.cls\nfoo.sty',
           'foo.sty;id', 'foo.sty bar.sty', 'a' * 201 + '.sty', '', 'article', 'a\\b.sty']
with patch.object(latex, 'probe') as probe:
    for query in invalid:
        try:
            latex.lookup(query)
        except ValueError:
            pass
        else:
            raise AssertionError('Invalid TeX query admitted: ' + repr(query))
    probe.assert_not_called()
results['invalid_queries_rejected_before_probe'] = invalid
with patch.object(latex.shutil, 'which', return_value=None):
    results['missing_tool'] = latex.lookup('article.cls')
assert results['missing_tool']['status'] == 'unavailable'
for label, response, expected in [
    ('not_located', dict(status='test failed', text='', exit_code=1), 'not located'),
    ('failed', dict(status='test failed', text='controlled diagnostic error', exit_code=2), 'lookup failed'),
    ('timeout', dict(status='unavailable', text='controlled timeout', exit_code=-1), 'lookup failed'),
    ('located', dict(status='available', text='/controlled/article.cls', exit_code=0), 'found')]:
    with patch.object(latex.shutil, 'which', return_value='/controlled/kpsewhich'), \
         patch.object(latex, 'probe', return_value=response) as probe:
        results[label] = latex.lookup('article.cls')
        probe.assert_called_once_with(['/controlled/kpsewhich', '--', 'article.cls'])
    assert results[label]['status'] == expected
assert 'does not prove' in results['not_located']['message']
results['actual_probe_timeout'] = latex.probe([sys.executable, '-B', '-c', 'import time; time.sleep(5)'])
assert results['actual_probe_timeout']['status'] == 'unavailable'
windows = environment.resolve('winreg', [str(output)])
assert windows['status'] == 'MISSING' and windows.get('platform_applicability') == 'windows_only'
with patch.object(environment.sys, 'platform', 'win32'):
    unresolved_windows_host = environment.resolve('winreg', [str(output)])
    assert 'platform_applicability' not in unresolved_windows_host
results['platform_qualification'] = windows
(output / 'winreg.py').write_text('# Private inert local module shadow; never imported.\n')
local = environment.resolve('winreg', [str(output)])
assert local['status'] == 'AVAILABLE' and 'platform_applicability' not in local
results['local_shadow'] = local
source_error = environment.analyze('def broken(:\n')
assert source_error['status'] == 'ERROR'
results['static_syntax_error'] = source_error
assert environment.analyze('if False:\n    import winreg\n')['imports'][0]['status'] == 'UNKNOWN'
assert environment.analyze('try:\n    import winreg\nexcept ImportError:\n    pass\n')['imports'][0]['status'] == 'OPTIONAL'
assert environment.analyze('import winreg\n')['imports'][0]['status'] == 'MISSING'
(output / 'guards.json').write_text(json.dumps(results, indent=2) + '\n')
print('PASS: literal TeX query admission/absence/failure/timeout and Python platform/static distinctions')
