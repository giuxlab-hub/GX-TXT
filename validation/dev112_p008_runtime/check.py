"""Private actual-GUI/controlled runtime checks; see SCRIPT_CATALOG.md."""
import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import time
import tkinter
import traceback
from unittest.mock import patch

parser = argparse.ArgumentParser()
parser.add_argument('framework', type=Path)
parser.add_argument('output', type=Path)
parser.add_argument('--baseline', action='store_true')
args = parser.parse_args()
framework = args.framework.resolve()
output = args.output.resolve()
own = Path(__file__).resolve().parents[3]
assert output.is_relative_to(own) and not output.exists()
output.mkdir(mode=0o700)
original_home = os.environ.get('HOME')
for key, directory in {'XDG_CONFIG_HOME': 'config', 'XDG_CACHE_HOME': 'cache',
        'XDG_DATA_HOME': 'data', 'XDG_STATE_HOME': 'state', 'TMPDIR': 'tmp',
        'GXTXT_JOB_ROOT': 'jobs', 'GXTXT_RESOURCE_ROOT': 'resources',
        'GXTXT_RESOURCE_STORAGE': 'resource_storage', 'GXTXT_INSTALLATION_ROOT': 'installation'}.items():
    path = output / directory
    path.mkdir(mode=0o700)
    os.environ[key] = str(path)
os.environ['PYTHONDONTWRITEBYTECODE'] = '1'
sys.path.insert(0, str(framework / 'core/python'))
def load(name, path):
    spec = importlib.util.spec_from_file_location(name, framework / path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module
environment = load('p008_environment', 'core/python/gxtxt_python_environment.py')
credentials = load('p008_credentials', 'core/python/scientific_library_credentials_v1.py')
latex = load('p008_latex', 'core/python/gxtxt_latex_environment.py')
tk = tkinter.Tk()
tk.tk.call('set', 'argv0', '__p008_runtime_check__')
tk.tk.call('source', str(framework / 'gxtxt_pipeline.tcl'))
def text(value): return str(tk.tk.call('format', '%s', value))
def call(name, *values): return tk.tk.call('::GX::' + name, *values)
def variable(name, *values): return tk.tk.call('set', '::GX::' + name, *values)
def get(value, *keys): return tk.tk.call('dict', 'get', value, *keys)
def pump(seconds=.2):
    until = time.monotonic() + seconds
    while time.monotonic() < until:
        tk.update()
        time.sleep(.01)
def wait(test, seconds=30):
    until = time.monotonic() + seconds
    while time.monotonic() < until:
        pump(.05)
        if test():
            pump(.2)
            return
    raise AssertionError('Timed out waiting for private GUI request')
def write(name, value): (output / name).write_text(json.dumps(value, indent=2) + '\n')
errors = []
tk.tk.createcommand('bgerror', lambda message: errors.append(text(message)) or '')
fields = {'storage.cache_dir': 'product_cache', 'storage.temp_dir': 'product_tmp',
          'storage.session_root': 'sessions', 'scripts.user_root': 'scripts',
          'diagnostics.stderr_log_directory': 'diagnostics'}
for key, directory in fields.items():
    path = output / directory
    path.mkdir(mode=0o700)
    call('configurationRegister', key, ('group', 'P008 check', 'label', key,
         'type', 'path', 'default', str(path), 'scope', 'user'))
    call('configurationSet', key, str(path))
call('configurationSave', tuple(fields), 0)
call('defaults')
call('configurationSave', tuple(fields), 1)
call('loadModuleCatalog')
call('createNewSession', 'P008_RUNTIME_PRIVATE', '', 0)
call('launchGui')
pump(1)
results = {'framework': str(framework), 'baseline': args.baseline}
def check(identity, action):
    try:
        results[identity] = action()
    except Exception:
        results[identity] = {'failure': traceback.format_exc(),
                             'tcl_error': text(tk.tk.call('set', 'errorInfo'))}
    write('results.json', results)
def screenshot(name):
    pump(.2)
    subprocess.run(['/usr/bin/magick', 'import', '-window', 'root', str(output / name)],
                   check=True, timeout=10)
def ngspice():
    call('configurationOpenPage', 'runtime')
    raw = subprocess.run(['/usr/bin/ngspice', '--version'], capture_output=True,
                         text=True, timeout=5)
    status = call('runtimeToolStatus', 'spice')
    call('configurationGuiTestTool', 'spice')
    result = {'raw_exit': raw.returncode, 'raw_stdout': raw.stdout,
              'raw_stderr': raw.stderr, 'owner_status': text(status),
              'gui_status': text(variable('configurationUi(status)'))}
    screenshot('003-runtime.png')
    if not args.baseline:
        assert int(get(status, 'available')) == 1
        assert 'ngspice' in text(get(status, 'version')).lower()
        assert text(get(status, 'version')).strip('* ')
        # Explicitly configured executable exists but its version test fails.
        previous = text(call('configurationGet', 'runtime.spice'))
        call('configurationSet', 'runtime.spice', '/usr/bin/false')
        failed = call('runtimeToolStatus', 'spice')
        result['failed_probe'] = text(failed)
        assert 'Found /usr/bin/false; version test failed:' in text(get(failed, 'message'))
        call('configurationSet', 'runtime.spice', previous)
    return result
check('003', ngspice)
def credential_case():
    configuration = text(call('configurationPath'))
    ancestors = []
    for path in reversed(Path(configuration).parent.parents):
        ancestors.append({'path': str(path), 'mode': oct(stat.S_IMODE(path.stat().st_mode)),
                          'other_writable': bool(path.stat().st_mode & 0o022)})
    try:
        credentials.ProfileStore(configuration).list_profiles()
        private = {'accepted': True}
    except credentials.ProfileError as error:
        private = {'code': error.code, 'reason': error.reason, 'text': str(error)}
    dialog = text(call('_scientificLibraryCredentialsDialog'))
    tk.tk.call(dialog + '.profileActions.refresh', 'invoke')
    wait(lambda: 'disabled' not in text(tk.tk.call(dialog + '.profileActions.refresh', 'state')))
    status = text(tk.tk.call(dialog + '.status', 'cget', '-text'))
    result = {'configuration': configuration, 'ancestors': ancestors,
              'private_result': private, 'gui_status': status,
              'notice': text(tk.tk.call(dialog + '.notice', 'cget', '-text'))}
    screenshot('007-credentials.png')
    tk.tk.call('destroy', dialog)
    assert private.get('code') == 'integrity_failure' and private['reason'] == 'unsafe_storage'
    if not args.baseline:
        assert 'ancestor' in status.lower() and '0700' in status and '0600' in status
    return result
check('007', credential_case)
def imports_case():
    root = output / 'controlled_imports'
    root.mkdir(mode=0o700)
    (root / 'p008_import_fails.py').write_text('raise RuntimeError("P008_CONTROLLED_RUNTIME_FAILURE")\n')
    source = ('import math\nimport winreg\nimport p008_missing_required\n'
              'try:\n    import p008_optional_absent\nexcept ImportError:\n    pass\n'
              'if False:\n    import p008_conditional_absent\n'
              '__import__("p008_dynamic_name")\nimport p008_import_fails\n')
    file = root / 'entry.py'
    file.write_text(source)
    report = environment.audit_imports(dict(schema='gxtxt.python_import_audit_request.v1',
        scope='script', sources=[dict(path=str(file), root=str(root),
        sha256=hashlib.sha256(file.read_bytes()).hexdigest(), logical_id='private:controlled')]))
    inventory = environment.inventory(2000)
    selected = [row for row in inventory['entries'] if row['module'] in {'winreg', 'msvcrt', 'winsound', 'math'}]
    probes = {}
    for name in ['math', 'p008_missing_required', 'p008_import_fails']:
        run = subprocess.run([sys.executable, '-B', '-c', 'import ' + name],
            cwd=root, capture_output=True, text=True, timeout=5)
        probes[name] = {'exit': run.returncode, 'stderr': run.stderr}
    call('configurationOpenPage', 'scripts')
    variable('PythonEnvironment::inventory', environment.tcl(inventory))
    variable('PythonEnvironment::search', 'winreg')
    call('_pythonEnvironmentSearch')
    tree = '.top.nb.configuration.sections.scripts.python.modules'
    display = [text(tk.tk.call(tree, 'item', row, '-values')) for row in tk.tk.splitlist(tk.tk.call(tree, 'children', ''))]
    tk.tk.call(tree, 'xview', 'moveto', 1)
    screenshot('008-python.png')
    result = {'inventory': selected, 'source_report': report, 'controlled_runtime_probes': probes,
              'gui_inventory_rows': display}
    # Exercise normal host admission and the actual audit overlay on the same
    # inert source Project, rather than fabricating a callback response.
    files = tk.tk.call('dict', 'create', 'entry.py', source, 'p008_import_fails.py',
                      (root / 'p008_import_fails.py').read_text())
    metadata = call('scriptRegistryProjectSave', 'user', 'p008_runtime_check',
                    'P008 private import check', 'Python', 'entry.py', files)
    call('configurationOpenPage', 'runtime')
    call('pythonEnvironmentAuditOverlayOpen')
    variable('PythonAuditUI::scope', 'Registered Python source')
    variable('PythonAuditUI::reference', 'user:p008_runtime_check')
    call('pythonEnvironmentAuditScopeChanged')
    call('pythonEnvironmentAuditOverlayRefresh')
    wait(lambda: not text(variable('PythonAuditUI::request')), 60)
    overlay_report = variable('PythonAuditUI::report')
    result['registered_scope_summary'] = text(get(overlay_report, 'summary'))
    result['registered_scope_status'] = text(variable('PythonAuditUI::status'))
    result['registered_project'] = text(get(metadata, 'id'))
    call('pythonEnvironmentAuditOverlayClearFilter')
    overlay_tree = text(variable('PythonAuditUI::frame')) + '.results.tree'
    result['registered_visible_modules'] = [text(tk.tk.call(overlay_tree, 'item', row, '-text'))
        for row in tk.tk.splitlist(tk.tk.call(overlay_tree, 'children', ''))]
    screenshot('008-source-audit.png')
    call('pythonEnvironmentAuditOverlayClose')
    if not args.baseline:
        assert 'INAPPLICABLE' in ' '.join(display)
        rows = {row['module']: row for row in report['imports']}
        assert rows['p008_missing_required']['status'] == 'MISSING'
        assert rows['p008_optional_absent']['status'] == 'OPTIONAL'
        assert rows['p008_conditional_absent']['status'] == 'UNKNOWN'
        assert rows['p008_import_fails']['status'] == 'AVAILABLE'
        assert probes['p008_import_fails']['exit'] != 0
        assert 'not a runtime failure' in result['registered_scope_status']
        assert 'winreg (Windows only)' in result['registered_visible_modules']
    return result
check('008', imports_case)
def tex_case():
    # Exercise the existing bound without enumerating the installed TeX tree.
    root = output / 'tex_root'
    root.mkdir(mode=0o700)
    def fake_probe(command):
        if '-var-value=TEXMFDIST' in command:
            return dict(status='available', text=str(root))
        return dict(status='not detected', text='')
    with patch.object(latex.shutil, 'which', return_value='/controlled/kpsewhich'), \
         patch.object(latex, 'probe', side_effect=fake_probe), \
         patch.object(latex.os, 'walk', return_value=iter([(str(root), [], [f'p008_{n:05}.sty' for n in range(20001)])])):
        inventory = latex.inventory('')
    assert inventory['truncated'] and inventory['total'] == 20000
    call('configurationOpenPage', 'scripts')
    variable('LatexEnvironment::inventory', environment.tcl(inventory))
    variable('LatexEnvironment::search', 'article.cls')
    call('_latexEnvironmentSearch')
    subset_status = text(variable('LatexEnvironment::status'))
    raw = subprocess.run(['/usr/bin/kpsewhich', 'article.cls'], capture_output=True, text=True, timeout=5)
    result = {'subset_status': subset_status, 'inventory_total': inventory['total'],
              'truncated': inventory['truncated'], 'actual_target_exit': raw.returncode,
              'actual_target_stdout': raw.stdout, 'targeted_owner_exists': bool(tk.tk.call('info', 'commands', '::GX::latexEnvironmentLookup'))}
    if result['targeted_owner_exists']:
        call('latexEnvironmentLookup')
        wait(lambda: not text(variable('LatexEnvironment::request')))
        result['targeted_status'] = text(variable('LatexEnvironment::status'))
        result['targeted_inventory_unchanged'] = int(get(variable('LatexEnvironment::inventory'), 'total')) == 20000
        # An invalid target must not launch a request or bypass the filename guard.
        variable('LatexEnvironment::search', '../article.cls')
        call('latexEnvironmentLookup')
        assert not text(variable('LatexEnvironment::request'))
        result['invalid_query_status'] = text(variable('LatexEnvironment::status'))
        assert 'No paths' in result['invalid_query_status']
        variable('LatexEnvironment::search', 'article.cls')
        call('latexEnvironmentLookup')
        old_generation = int(variable('LatexEnvironment::generation'))
        variable('LatexEnvironment::search', 'p008-not-installed-20261112-runtime.sty')
        assert int(variable('LatexEnvironment::generation')) > old_generation
        assert not text(variable('LatexEnvironment::request'))
        pump(.3)
        tree = '.top.nb.configuration.sections.scripts.latex.items'
        assert not int(tk.tk.call(tree, 'exists', 'targeted'))
        result['query_edit_cancelled'] = True
        call('latexEnvironmentLookup')
        wait(lambda: not text(variable('LatexEnvironment::request')))
        result['not_located_status'] = text(variable('LatexEnvironment::status'))
        assert 'not located' in result['not_located_status'] and 'does not prove' in result['not_located_status']
        variable('LatexEnvironment::inventory', '')
        variable('LatexEnvironment::search', 'article.cls')
        call('latexEnvironmentLookup')
        wait(lambda: not text(variable('LatexEnvironment::request')))
        result['no_inventory_lookup_status'] = text(variable('LatexEnvironment::status'))
        assert 'found' in result['no_inventory_lookup_status'] and 'Locating' not in result['no_inventory_lookup_status']
        variable('LatexEnvironment::inventory', environment.tcl(inventory))
        call('latexEnvironmentLookup')
        wait(lambda: not text(variable('LatexEnvironment::request')))
    screenshot('009-tex.png')
    if not args.baseline:
        assert 'incomplete' in subset_status.lower() and 'absence' in subset_status.lower()
        assert 'found' in result['targeted_status'].lower() and result['targeted_inventory_unchanged']
    return result
check('009', tex_case)
def environment_case():
    missing = output / 'missing_global_root'
    assert not missing.exists()
    validated = text(call('configurationValidate', 'storage.session_root', str(missing)))
    for key in ['configurationUi(status)']:
        assert 'OS failure' not in text(variable(key))
    return {'missing_root': str(missing), 'exists': False, 'validated_deferred_path': validated,
            'credential_refusal_is_environmental': results.get('007', {}).get('private_result'),
            'note': 'A missing deferred root is not an OS failure; existing private Session creation succeeded. No permissions changed.'}
check('015', environment_case)
def source_case():
    call('configurationOpenPage', 'appearance')
    preview = '.top.nb.configuration.sections.appearance.canvas.content.source.python.text'
    parent = preview.rsplit('.', 1)[0]
    def ready(widget):
        owner = text(call('sourceSurfaceParent', widget))
        return (bool(int(call('sourceSurfaceReady', widget)))
                and not text(variable('SourceSurface::state(' + owner + ',timer)'))
                and not text(variable('SourceSurface::state(' + owner + ',request)')))
    def tags(widget):
        return {category: text(tk.tk.call(widget, 'tag', 'ranges', 'source_' + category))
                for category in ['keyword', 'comment', 'string', 'number', 'definition']}
    wait(lambda: ready(preview))
    before = tags(preview)
    tk.tk.call('.top.nb.configuration.sections.appearance.canvas', 'yview', 'moveto', 1)
    pump(.3)
    screenshot('026-preview-on.png')
    widget = parent.rsplit('.', 1)[0] + '.v_source_highlight_python'
    # Invoke the real boolean editor child, rather than a fabricated text sample.
    def descendants(path):
        answer = []
        for child in tk.tk.splitlist(tk.tk.call('winfo', 'children', path)):
            answer.append(text(child)); answer.extend(descendants(child))
        return answer
    checkbox = next(child for child in [widget] + descendants(widget)
                    if text(tk.tk.call('winfo', 'class', child)) in {'TCheckbutton', 'Checkbutton'})
    assert text(variable('configurationUi(source.highlight.python)')) == '1'
    tk.tk.call(checkbox, 'invoke')
    tk.tk.call(parent.rsplit('.', 1)[0] + '.preview', 'invoke')
    pump(.4)
    wait(lambda: ready(preview))
    after = tags(preview)
    screenshot('026-preview-off.png')
    # Preview is an unsaved styling draft and must not turn existing editors off.
    effective_after_preview = text(call('configurationGet', 'source.highlight.python'))
    # Open the installed original module's genuine editor, preserving its owner.
    api = framework / 'plugins/modules/analysis.python_script/api/python_script_editor_api_v1.tcl'
    if not tk.tk.call('info', 'commands', '::GX::PythonScriptEditor::_ensureUi'):
        tk.tk.call('source', str(api))
    call('PythonScriptEditor::_ensureUi')
    call('PythonScriptEditorUI::open')
    editor = text(variable('PythonScriptEditorUI::ui(text)'))
    source = '# Private P008 draft\nimport math\ndef value(x):\n    return math.sin(x) + 2.5\n'
    call('sourceSurfaceReplace', editor, source)
    wait(lambda: ready(editor))
    editor_on = tags(editor)
    call('configurationSet', 'source.highlight.python', 0)
    wait(lambda: ready(editor))
    editor_off = tags(editor)
    screenshot('026-editor-off.png')
    call('configurationSet', 'source.highlight.python', 1)
    wait(lambda: ready(editor))
    editor_restored = tags(editor)
    assert text(call('sourceSurfaceGet', editor)) == source
    result = {'checkbox': checkbox, 'preview_on': before, 'preview_off': after,
              'effective_after_preview': effective_after_preview,
              'editor_on': editor_on, 'editor_off': editor_off,
              'editor_restored': editor_restored, 'source_preserved': True}
    write('026_source.json', result)
    if not args.baseline:
        assert any(before.values()) and not any(after.values())
        assert any(editor_on.values()) and not any(editor_off.values()) and any(editor_restored.values())
    return result
check('026', source_case)
results['background_errors'] = errors
results['home_unchanged'] = os.environ.get('HOME') == original_home
write('results.json', results)
print(json.dumps({key: 'FAILED' if isinstance(value, dict) and 'failure' in value else 'recorded'
                  for key, value in results.items()}))
tk.destroy()
assert results['home_unchanged']
assert not any(isinstance(value, dict) and 'failure' in value for value in results.values())
