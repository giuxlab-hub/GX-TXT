"""Actual Plugin Install and Documentation owners, synthetic offline guide fixtures."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import sys
import subprocess
import time
import tkinter
import traceback
import zipfile

p = argparse.ArgumentParser()
p.add_argument('framework', type=Path)
p.add_argument('output', type=Path)
p.add_argument('--gui', action='store_true')
a = p.parse_args()
out = a.output.resolve()
out.mkdir(mode=0o700)
(out / 'phase.txt').write_text('preparing\n')
framework = out / 'framework'
shutil.copytree(a.framework.resolve(), framework, ignore=shutil.ignore_patterns('.git', 'validation', '__pycache__'))
for k, v in {'XDG_CONFIG_HOME': 'config', 'XDG_CACHE_HOME': 'cache', 'XDG_DATA_HOME': 'data',
             'XDG_STATE_HOME': 'state', 'TMPDIR': 'tmp', 'GXTXT_JOB_ROOT': 'jobs',
             'GXTXT_RESOURCE_ROOT': 'resources', 'GXTXT_RESOURCE_STORAGE': 'resource_storage',
             'GXTXT_INSTALLATION_ROOT': 'installation'}.items():
    path = out / v
    path.mkdir(mode=0o700)
    os.environ[k] = str(path)
os.environ['PYTHONDONTWRITEBYTECODE'] = '1'
os.environ.pop('LIBGL_ALWAYS_INDIRECT', None)
os.environ['LIBGL_ALWAYS_SOFTWARE'] = '1'
fixtures = out / 'fixtures'
fixtures.mkdir()


def package(pid, part='one', order=1, guide='example.general', version='1.0', component='',
            framework_version='0.9.8.10-dev-111', patch='005', html=None, language='Italiano', extra=None):
    files = {'index.html': (html or '<!doctype html><html><head><meta charset="utf-8"><link rel="stylesheet" href="style.css"></head><body><h1>Guida offline</h1><p>Local reading asset.</p><a href="section.html">Section</a></body></html>').encode(),
             'section.html': b'<html><body><h1>Local section</h1><a href="index.html">Home</a></body></html>',
             'style.css': b'body { background: #eef5ff; color: #132341; }'}
    files['plugin-package.ini'] = f'[package]\napi_version=1\nid={pid}\ntype=guide\nversion={version}\nname=Offline guide {pid}\nframework_min=999.0\nframework_max=0.0\n'.encode()
    files['documentation-package.ini'] = f'''[documentation_package]
api_version=2
id={pid}
guide_id={guide}
guide_title=Example offline guide
edition=2026.1
title=Part {part}
part_id={part}
part_order={order}
framework_version={framework_version}
framework_patch={patch}
entrypoint=index.html
entry_sha256={hashlib.sha256(files['index.html']).hexdigest()}
license=CC-BY-4.0
origin=Synthetic validation fixture
component_id={component}
component_version={'0.0-test' if component else ''}
language={language}
source_url=https://giux-lab.it/example-guide
'''.encode()
    if extra:
        files.update(extra)
    files['SHA256SUMS.txt'] = ''.join(f'{hashlib.sha256(value).hexdigest()}  {name}\n' for name, value in sorted(files.items())).encode()
    path = fixtures / f'{pid}-{version}-{len(list(fixtures.iterdir()))}.zip'
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED) as z:
        for name, value in files.items():
            info = zipfile.ZipInfo(name)
            info.external_attr = 0o100644 << 16
            z.writestr(info, value)
    return path


wm_log = (out / 'wm.log').open('w')
wm = None
root = tkinter.Tk()
tk = root.tk
tk.call('set', 'argv0', '__p009_guide_validation__')
tk.call('source', str(framework / 'gxtxt_pipeline.tcl'))

def c(name, *args): return tk.call('::GX::' + name, *args)
def text(v): return str(tk.call('format', '%s', v))
def get(v, *args): return tk.call('dict', 'get', v, *args)
def pump(seconds=.2):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        root.update()
        time.sleep(.01)

def native_copy(handle):
    instances = tk.call('set', '::GX::HTMLViewer::instances')
    parent = text(get(instances, handle, 'parent'))
    x = int(tk.call('winfo', 'rootx', parent)) + 40
    y = int(tk.call('winfo', 'rooty', parent)) + 50
    subprocess.run(['xdotool', 'mousemove', '--sync', str(x), str(y), 'click', '1'], check=True)
    pump(.2)
    subprocess.run(['xdotool', 'key', '--clearmodifiers', 'ctrl+a', 'ctrl+c'], check=True)
    pump(.3)
    return text(tk.call('clipboard', 'get'))


def require(value, reason):
    if not value:
        raise AssertionError(reason)

def reject(name, fn):
    try:
        fn()
    except tkinter.TclError as exc:
        results[name] = {'pass': True, 'rejection': str(exc)}
        return
    raise AssertionError(name + ' was accepted')

errors = []
tk.createcommand('bgerror', lambda msg: errors.append(text(msg)) or '')
results = {}
try:
    for key, value in {'storage.cache_dir': 'product_cache', 'storage.temp_dir': 'product_tmp',
                       'storage.session_root': 'sessions', 'storage.export_dir': 'exports',
                       'scripts.user_root': 'scripts', 'diagnostics.stderr_log_directory': 'diagnostics'}.items():
        path = out / value
        path.mkdir()
        c('configurationRegister', key, ('group', 'P009 fixture', 'label', key, 'type', 'path', 'default', str(path), 'scope', 'user'))
        c('configurationSet', key, str(path))
    c('configurationSave', ('storage.cache_dir', 'storage.temp_dir', 'storage.session_root',
                            'storage.export_dir', 'scripts.user_root', 'diagnostics.stderr_log_directory'), 0)
    c('defaults')
    c('loadModuleCatalog')
    second = package('validation.guide.two', 'second', 20)
    first = package('validation.guide.one', 'first', 10)
    single = package('validation.component', guide='example.component', component='viewer.interface_builder')
    missing = package('validation.missing', guide='example.missing', component='viewer.not_installed')
    for file in (second, first, single, missing):
        c('pluginInstallPackage', str(file), 'install', '', 'guide')
    parts = c('documentationBrowserGuideParts')
    require([text(get(row, 'part_id')) for row in parts] == ['first', 'second'], 'multipart order')
    require(text(c('moduleField', 'validation.guide.one', 'descriptor', '')) == '', 'guide acquired module descriptor')
    require('Guida offline' in text(c('documentationBrowserRead', 'content:validation.guide.one')), 'offline source missing')
    reject('guide_only_filter', lambda: c('pluginInstallPackage', str(first), 'install', '', 'module'))
    reject('bundled_component_identity', lambda: c('pluginInstallPackage', str(package('viewer.interface_builder', guide='bad.component')), 'install', '', 'guide'))
    rows = c('pluginGuideList')
    require(len(rows) == 4, 'guide registry list')
    require(all(text(get(row, 'status')) == '⚠ Advisory' for row in rows), 'advisories missing')
    require(any('Referenced component missing' in text(get(row, 'notices')) for row in rows), 'missing component notice')
    results['install_offline_order_advisories'] = {'pass': True, 'parts': [text(get(row, 'id')) for row in parts], 'rows': [text(row) for row in rows]}
    # Remove/reinstall in the opposite sequence; order must stay explicit.
    c('pluginUninstall', 'guide', 'validation.guide.one')
    c('pluginUninstall', 'guide', 'validation.guide.two')
    c('pluginInstallPackage', str(first), 'install', '', 'guide')
    c('pluginInstallPackage', str(second), 'install', '', 'guide')
    require([text(get(row, 'part_id')) for row in c('documentationBrowserGuideParts')] == ['first', 'second'], 'opposite sequence order')
    results['reverse_install_order'] = {'pass': True}
    wrong_sha = package('validation.badsha', guide='bad.sha')
    with zipfile.ZipFile(wrong_sha) as z:
        wrong_files = {i.filename: z.read(i) for i in z.infolist()}
    wrong_files['style.css'] += b'altered'
    with zipfile.ZipFile(wrong_sha, 'w') as z:
        for name, value in wrong_files.items():z.writestr(name, value)
    reject('source_asset_hash', lambda: c('pluginInstallPackage', str(wrong_sha), 'install', '', 'guide'))
    oversized = package('validation.oversized', guide='bad.size', extra={'large.txt': b'x' * (8*1024*1024+1)})
    reject('resource_limit', lambda: c('pluginInstallPackage', str(oversized), 'install', '', 'guide'))

    reject('identity_collision', lambda: c('pluginInstallPackage', str(package('validation.duplicate', part='first', order=30)), 'install', '', 'guide'))
    reject('order_collision', lambda: c('pluginInstallPackage', str(package('validation.order', part='other', order=10)), 'install', '', 'guide'))
    reject('javascript_asset', lambda: c('pluginInstallPackage', str(package('validation.js', guide='bad.js', extra={'payload.js': b'alert(1)'})), 'install', '', 'guide'))
    reject('active_html', lambda: c('pluginInstallPackage', str(package('validation.active', guide='bad.active', html='<html><script>alert(1)</script></html>')), 'install', '', 'guide'))
    reject('remote_resource', lambda: c('pluginInstallPackage', str(package('validation.remote', guide='bad.remote', html='<html><img src="https://example.org/x.png"></html>')), 'install', '', 'guide'))
    bad = package('validation.traversal', guide='bad.traversal')
    with zipfile.ZipFile(bad, 'a') as z: z.writestr('../escape.txt', 'escape')
    reject('zip_traversal', lambda: c('pluginInstallPackage', str(bad), 'install', '', 'guide'))
    linked = package('validation.link', guide='bad.link')
    with zipfile.ZipFile(linked, 'a') as z:
        info = zipfile.ZipInfo('link.html');info.external_attr = 0o120777 << 16;z.writestr(info, 'index.html')
    reject('zip_symlink', lambda: c('pluginInstallPackage', str(linked), 'install', '', 'guide'))
    duplicate = package('validation.zipduplicate', guide='bad.duplicate')
    with zipfile.ZipFile(duplicate, 'a') as z:z.writestr('index.html', 'duplicate')
    reject('zip_duplicate', lambda: c('pluginInstallPackage', str(duplicate), 'install', '', 'guide'))
    target = framework / 'plugins/guides/validation.guide.one'
    registry = framework / 'plugins/.registry/installed.ini'
    before = registry.read_bytes()
    assets = {p.relative_to(target).as_posix(): p.read_bytes() for p in target.rglob('*') if p.is_file()}
    update = package('validation.guide.one', 'first', 10, version='1.1')
    # Inject one deterministic owner persistence failure after staged replacement.
    tk.eval('rename ::GX::pluginRegistryWrite ::GX::p009_realRegistryWrite; proc ::GX::pluginRegistryWrite {} {error {P009 controlled registry failure}}')
    reject('update_rollback', lambda: c('pluginInstallPackage', str(update), 'update', 'validation.guide.one', 'guide'))
    require(registry.read_bytes() == before, 'update registry rollback')
    require({p.relative_to(target).as_posix(): p.read_bytes() for p in target.rglob('*') if p.is_file()} == assets, 'update tree rollback')
    reject('uninstall_rollback', lambda: c('pluginUninstall', 'guide', 'validation.guide.one'))
    require(registry.read_bytes() == before and target.exists(), 'uninstall rollback')
    tk.eval('rename ::GX::pluginRegistryWrite {};rename ::GX::p009_realRegistryWrite ::GX::pluginRegistryWrite')
    c('pluginInstallPackage', str(update), 'update', 'validation.guide.one', 'guide')
    require(text(c('pluginInstalledField', 'validation.guide.one', 'version')) == '1.1', 'update version')
    reject('downgrade', lambda: c('pluginInstallPackage', str(first), 'update', 'validation.guide.one', 'guide'))
    (target / 'style.css').write_text('body { color: red; }')
    reject('asset_tamper', lambda: c('documentationBrowserResolve', 'content:validation.guide.one'))
    require(any(text(get(row, 'integrity')) == 'failed' for row in c('pluginGuideList')), 'integrity status')
    c('pluginUninstall', 'guide', 'validation.guide.one')
    c('pluginInstallPackage', str(update), 'install', '', 'guide')
    oldpatch = (framework / 'PATCH_LEVEL.txt').read_text()
    (framework / 'PATCH_LEVEL.txt').write_text('005\n')
    require(all('Patch reference' not in text(get(row, 'notices')) for row in c('pluginGuideList')), 'notices did not refresh')
    (framework / 'PATCH_LEVEL.txt').write_text(oldpatch)
    results['update_uninstall_tamper_refresh'] = {'pass': True}
    # Ordinary executable package semantics and blocking compatibility survive.
    def ordinary_module(version, minimum='0.9.3'):
        path = fixtures / ('ordinary-' + version + '-' + minimum + '.zip')
        with zipfile.ZipFile(path, 'w') as z:
            z.writestr('plugin-package.ini', '[package]\napi_version=1\nid=validation.module\ntype=module\nversion=' + version + '\nframework_min=' + minimum + '\n')
            z.writestr('module.ini', '[meta]\napi_version=1\nid=validation.module\nname=Ordinary module fixture\nversion=' + version + '\nkind=analysis\nrunner=standard_tcl\nselectable=1\ndefault_enabled=0\ncore=0\n')
        return path
    reject('executable_framework_guard', lambda: c('pluginInstallPackage', str(ordinary_module('1.0', '999.0')), 'install'))
    module_v1 = ordinary_module('1.0')
    c('pluginInstallPackage', str(module_v1), 'install', '', 'module')
    require(text(c('moduleField','validation.module','version','')) == '1.0', 'ordinary executable discovery')
    c('pluginInstallPackage', str(ordinary_module('1.1')), 'update', 'validation.module', 'module')
    require(text(c('moduleField','validation.module','version','')) == '1.1', 'ordinary executable update')
    c('pluginUninstall', 'module', 'validation.module')
    require(text(c('moduleField','validation.module','descriptor','')) == '', 'ordinary executable uninstall')
    results['executable_package_regression'] = {'pass': True}
    bundle = package('validation.bundle', guide='bad.bundle')
    with zipfile.ZipFile(bundle, 'a') as z:
        z.writestr('plugin-bundle.ini', '[bundle]\napi_version=1\nid=validation.bundle\nversion=1.0\n[packages]\npaths=.\n')
    reject('guide_bundle_preflight', lambda: c('pluginBundleOpen', str(bundle)))
    # A per-part edition may advance without forcing other parts to uninstall.
    edition_zip = package('validation.guide.one', 'first', 10, version='1.2')
    with zipfile.ZipFile(edition_zip) as z:
        edition_files = {i.filename:z.read(i) for i in z.infolist()}
    edition_files['documentation-package.ini'] = edition_files['documentation-package.ini'].replace(b'edition=2026.1', b'edition=2026.2')
    edition_files['SHA256SUMS.txt'] = ''.join(f'{hashlib.sha256(value).hexdigest()}  {name}\n' for name,value in sorted(edition_files.items()) if name != 'SHA256SUMS.txt').encode()
    with zipfile.ZipFile(edition_zip,'w') as z:
        for name,value in edition_files.items():z.writestr(name,value)
    c('pluginInstallPackage', str(edition_zip), 'update', 'validation.guide.one', 'guide')
    require(len(c('documentationBrowserGuideParts')) == 2, 'part edition update broke logical guide')
    results['independent_edition_update'] = {'pass': True}
    # Installed component reference notices refresh through normal catalog load.
    descriptor = Path(text(c('moduleField','viewer.interface_builder','descriptor','')))
    component_before = descriptor.read_text()
    component_version = text(c('moduleField','viewer.interface_builder','version',''))
    descriptor.write_text(component_before.replace('version=' + component_version + '\n', 'version=1.2.999\n', 1))
    c('loadModuleCatalog')
    current = next(row for row in c('pluginGuideList') if text(get(row,'id')) == 'validation.component')
    require(text(get(current,'installed_component')) == '1.2.999', 'component version notice did not refresh')
    descriptor.write_text(component_before);c('loadModuleCatalog')
    results['component_notice_refresh'] = {'pass': True}
    (out / 'PACKAGE_RESULT.json').write_text(json.dumps(results, indent=2) + '\n')
    if a.gui:
        wm = subprocess.Popen(['xfwm4', '--replace', '--sm-client-disable', '--compositor=off'], stdout=wm_log, stderr=subprocess.STDOUT)
        time.sleep(.3)
        c('launchGui');pump(.6)
        c('configurationOpenPage', 'computation');pump(.3)
        require(text(tk.call('.top.nb.configuration.sections','select')).endswith('.runtime'), 'legacy Computation navigation relocation')
        # Edit the real relocated widgets, Save through the original form owner.
        modals = []
        tk.eval('rename tk_messageBox ::p009_messageBox')
        tk.createcommand('tk_messageBox', lambda *args: modals.append([text(v) for v in args]) or 'yes')
        for key, value in [('computation.default_workers', '2'), ('computation.max_workers', '3')]:
            widget = text(get(tk.call('set', '::GX::configurationGuiEditors'), key))
            tk.call(widget + '.entry', 'delete', 0, 'end');tk.call(widget + '.entry', 'insert', 0, value)
        tk.call('.top.nb.configuration.actions.save', 'invoke');pump(.1)
        require(text(c('configurationGet', 'computation.default_workers')) == '2', 'worker default save')
        require(text(c('configurationGet', 'computation.max_workers')) == '3', 'worker maximum save')
        reject('worker_validation', lambda: c('configurationValidate', 'computation.default_workers', '-1'))

        notebook = '.top.nb.configuration.sections'
        require(not int(tk.call('winfo', 'exists', notebook + '.computation')), 'Computation tab remains')
        runtime = text(tk.call('set', '::GX::configurationUi(runtime_content)'))
        for key in ('computation.default_workers', 'computation.max_workers'):
            widget = text(get(tk.call('set', '::GX::configurationGuiEditors'), key))
            require(widget.startswith(runtime + '.resources.'), 'worker control not in Runtime resources')
        tk.call(runtime.rsplit('.', 1)[0], 'yview', 'moveto', 1);pump(.2)
        subprocess.run(['import', '-window', 'root', str(out / 'runtime.png')], check=True)

        c('configurationOpenPage', 'modules')
        kinds = notebook + '.modules.kinds'
        require(text(tk.call(kinds, 'tabs')[-1]) == kinds + '.guides', 'Guides not rightmost')
        tk.call(kinds, 'select', kinds + '.guides');pump(.3)
        guide_tree = kinds + '.guides.split.list.tree'
        require(len(tk.call(guide_tree, 'children', '')) == 4, 'Guides list missing rows')
        tk.call('set', '::GX::ConfigurationGuides::query', 'not_installed')
        c('configurationGuidesRefresh');require(len(tk.call(guide_tree, 'children', '')) == 1, 'guide search')
        tk.call('set', '::GX::ConfigurationGuides::query', '');c('configurationGuidesRefresh')
        subprocess.run(['import', '-window', str(tk.call('winfo', 'id', '.')), str(out / 'guides.png')], check=True)
        # Four P009-02 metadata searches use the real browser views.
        found = {}
        for category, variable, query in [('library_importers','libraryImporterQuery','electronics'),('exports','exportQuery','stl'),('acquisition','acquisitionQuery','*.jdx')]:
            tk.call(kinds, 'select', kinds + '.' + category)
            tk.call('set', '::GX::ConfigurationModules::' + variable, query)
            c('configurationModulesRefresh', category);pump(.1)
            tree = kinds + '.' + category + '.browser.split.list.tree'
            found[query] = len(tk.call(tree, 'children', ''))
            require(found[query] > 0, 'metadata search missing: ' + query)
        preview = kinds + '.preview'
        tk.call(kinds, 'select', preview);pump(.1)
        preview_views = tk.call('set', '::GX::ConfigurationPreviewComponents::views')
        instance = text(get(preview_views, preview, 'instance'))
        preview_root = text(get(preview_views, preview, 'root'))
        tk.call('set', '::GX::ConfigurationPreviewComponents::query(' + instance + ')', 'spectrum.scientific')
        tk.call('::GX::ConfigurationPreviewComponents::_Filter', preview)
        found['spectrum.scientific'] = len(tk.call(preview_root + '.list.tree', 'children', ''))
        require(found['spectrum.scientific'] > 0, 'actual Preview dataset_contracts search')

        results['metadata_search'] = {'pass': True, 'found': found}
        # Exercise all three Guides buttons through their actual Tk callbacks.
        ui_package = package('validation.gui', guide='example.gui')
        tk.call(kinds, 'select', kinds + '.guides')
        tk.eval('rename ::GX::pluginInstallChoosePackage ::GX::p009_realChooser')
        tk.createcommand('::GX::pluginInstallChoosePackage', lambda title: str(ui_package))
        tk.call(kinds + '.guides.actions.install', 'invoke');pump(.2)
        require(text(c('pluginInstalledField', 'validation.gui', 'version')) == '1.0', 'GUI Install owner routing')
        tk.call(guide_tree, 'selection', 'set', 'validation.gui');c('configurationGuidesSelect')
        ui_package = package('validation.gui', guide='example.gui', version='1.1')
        tk.call(kinds + '.guides.actions.update', 'invoke');pump(.2)
        require(text(c('pluginInstalledField', 'validation.gui', 'version')) == '1.1', 'GUI Update owner routing')
        tk.call(guide_tree, 'selection', 'set', 'validation.gui');c('configurationGuidesSelect')
        tk.call(kinds + '.guides.actions.uninstall', 'invoke');pump(.2)
        require(not int(c('pluginRegistryIsManaged', 'validation.gui')), 'GUI Uninstall owner routing')
        tk.eval('rename ::GX::pluginInstallChoosePackage {};rename ::GX::p009_realChooser ::GX::pluginInstallChoosePackage')
        c('pluginManagerDialog');pump(.2)
        manager_rows = [tk.call('.gxPluginManager.tree', 'item', item, '-values') for item in tk.call('.gxPluginManager.tree', 'children', '')]
        require(any(text(row[1]) == 'guide' and text(row[6]).startswith('Guide') for row in manager_rows), 'Plugin Manager Guide inventory')
        tk.call('destroy', '.gxPluginManager')
        results['gui_actions'] = {'pass': True, 'modal_receipts': modals}

        (out / 'phase.txt').write_text('HTML main guide\n')
        c('documentationBrowserMainGuideShow', 'content:validation.guide.one')
        tk.call('.top.nb', 'select', '.top.nb.help');pump(3)
        parent = '.top.nb.help.right.tabs.html'
        handle = text(tk.call('set', '::GX::DocumentationManual::state(' + parent + ',tutorial_handle)'))
        require(bool(handle), 'shared HTML handle unavailable')
        (out / 'xwindows.txt').write_text(subprocess.check_output(['xwininfo', '-tree', '-root'], text=True))
        (out / 'html_instances.txt').write_text(text(tk.call('set', '::GX::HTMLViewer::instances')))
        receipt = tk.call('::GX::HTMLViewer::inspect', handle)
        require(text(get(receipt, 'state')) == 'ready', 'HTML renderer not ready: ' + text(receipt))
        copied = native_copy(handle)
        require('Guida offline' in copied and 'Local reading asset.' in copied, 'real main HTML DOM readback')
        results['shared_html'] = {'pass': True, 'receipt': text(receipt), 'native_copy': copied}

        subprocess.run(['import', '-window', 'root', str(out / 'html.png')], check=True)
        tk.call('::GX::HTMLViewer::navigate', handle, ('action','relative','target','section.html'));pump(2)
        require('Local section' in native_copy(handle), 'offline relative navigation')
        c('documentationBrowserMainGuideStep', 1);pump(2)

        require(text(tk.call('set', '::GX::DocumentationManual::state(' + parent + ',current)')) == 'content:validation.guide.two', 'next part navigation')
        host = text(c('documentationBrowserOpenModuleWindow', 'viewer.interface_builder'));pump(.2)
        ids = tk.call('set', '::GX::DocumentationManual::state(' + host + ',tutorial_ids)')
        require('content:validation.component' in [text(v) for v in ids], 'existing component selector missing guide')
        index = [text(v) for v in ids].index('content:validation.component')
        tk.call(host + '.tabs.tutorial.choice', 'current', index)
        tk.call(host + '.tabs', 'select', host + '.tabs.tutorial');c('documentationBrowserTutorialSelected', host);pump(2)
        component_handle = text(tk.call('set', '::GX::DocumentationManual::state(' + host + ',tutorial_handle)'))
        require('Guida offline' in native_copy(component_handle), 'component guide native DOM readback')
        subprocess.run(['import', '-window', 'root', str(out / 'component.png')], check=True)
        # Missing components stay openable from the original indexed Help tree.
        c('documentationBrowserShow', 'content:validation.missing');pump(2)
        missing_handle = text(tk.call('set', '::GX::DocumentationManual::state(' + parent + ',tutorial_handle)'))
        tk.call('raise', '.');pump(.2)
        require('Guida offline' in native_copy(missing_handle), 'missing component guide unreadable')
        c('documentationBrowserShow', 'core:getting_started');pump(.1)
        require('Getting' in text(tk.call('.top.nb.help.right.text','get','1.0','end-1c')), 'preserved Markdown main Help')

        tk.call('wm', 'geometry', '.', '720x520');c('configurationOpenPage', 'runtime');pump(.3)
        subprocess.run(['import', '-window', str(tk.call('winfo', 'id', '.')), str(out / 'compact.png')], check=True)
        results['gui'] = {'pass': True, 'rightmost': text(tk.call(kinds,'tabs')[-1]), 'background_errors': errors}
        require(not errors, 'background GUI errors: ' + repr(errors))
    c('pluginRegistryLoad');c('documentationBrowserRefresh')
    require(len(c('documentationBrowserGuideParts')) == 2, 'cold registry/index reload lost multipart')
    results['registry_reopen'] = {'pass': True}
    # A genuinely fresh interpreter reloads installed packages and saved defaults.
    code = '''import json,sys,tkinter
from pathlib import Path
t=tkinter.Tcl();t.call('set','argv0','__p009_cold__');t.call('source',str(Path(sys.argv[1])/'gxtxt_pipeline.tcl'))
t.call('::GX::defaults');t.call('::GX::loadModuleCatalog')
parts=t.call('::GX::documentationBrowserGuideParts')
assert len(parts)==2
assert 'Guida offline' in str(t.call('::GX::documentationBrowserRead','content:validation.guide.one'))
if sys.argv[2]=='1':
 assert str(t.call('::GX::configurationGet','computation.default_workers'))=='2'
 assert str(t.call('::GX::configurationGet','computation.max_workers'))=='3'
print(json.dumps({'pass':True,'parts':len(parts),'workers':str(t.call('::GX::configurationGet','computation.default_workers'))}))
'''
    cold = subprocess.run([sys.executable, '-I', '-B', '-c', code, str(framework), '1' if a.gui else '0'], capture_output=True, text=True, timeout=30)
    require(cold.returncode == 0, 'cold process: ' + cold.stderr)
    results['cold_process'] = json.loads(cold.stdout)

except Exception:
    results['failure'] = {'traceback': traceback.format_exc(), 'tcl': text(tk.call('set', 'errorInfo'))}
finally:
    (out / 'RESULT.json').write_text(json.dumps({'results': results, 'background_errors': errors}, indent=2) + '\n')
    root.destroy()
    if wm is not None:
        wm.terminate()
        wm.wait(timeout=5)
    wm_log.close()
if 'failure' in results:
    raise SystemExit(json.dumps(results['failure'], indent=2))
print(json.dumps({'pass': True, 'checks': list(results), 'output': str(out)}))
