# Installed mathematical provider discovery

This internal discovery projection extends the original
`loadModuleCatalog_v052_api` owner of `plugins/models/*/model.ini`.
It does not register a public Script API or grant mathematical admission.

An installed descriptor may add this optional section:

```ini
[mathematical_provider]
api_version=1
manifest=provider.json
```

The descriptor retains its original `[meta] id` and `version`. A new provider
that supplies no legacy fitting contract uses `meta.kind=mathematical_provider`.
This reserved kind is excluded from the original Tcl `modelCatalog/modelOrder`
and both original Octave fitting catalog scanners, even if the descriptor also
contains a `function`, `[fitting]` or `[regional_fit]` section. The family declared
inside a future admitted manifest remains extensible; this kind is a discovery
protocol distinction rather than a list of mathematical families.

Older descriptors without the extension retain their existing fields, order,
defaults and fitting interpretation. An existing legacy descriptor may adopt
the optional extension and appear in both projections without changing its
legacy record. Model IDs remain unique across both projections. Missing IDs,
duplicate IDs and unsupported original descriptor API versions retain the
original loader errors.

`::GX::modelProviderOrder` follows the original sorted descriptor discovery.
`::GX::modelProviderCatalog(id)` contains internal host metadata:
`provider_id`, `provider_version`, `name`, `descriptor`, `declaration_state`,
`error_code`, `mathematical_admission`, and, only for a discovered declaration,
`manifest`. `_modelProviderDescriptor` retrieves a record or refuses an unknown
ID. These host paths are not a public API or permission grant.

The companion name must be an ASCII basename ending in `.json`, at most 128
characters. The original installed root selects the location. The `plugins`,
`models`, and individual model directories must be real directories; the
descriptor and companion must be plain files. Linked ancestors within that
root, linked companions, path components, missing files and invalid extension
versions produce an unavailable provider record without removing a legacy
model. The stable discovery errors are `ProviderDeclarationVersion`,
`ProviderIdentity`, `ProviderManifestName`, and `ProviderManifestFile`.
Reloading clears both provider projections so removed providers cannot linger.

`discovered` means only that an inert declaration and companion location were
found. Manifest bytes are deliberately not read or interpreted at startup.
`mathematical_admission` is always false. A malformed JSON or scientifically
false manifest can therefore still have a discovered location. Consumers must
never infer executable, schema, provider, operation or mathematical authority
from this record, a filename, a claimed hash or an API reference-only catalog.

The future bounded admission owner must recheck the installed source boundary,
hold immutable bytes, compute external source/manifest hashes, validate the
complete local schema closure and original public operation/dependency owners,
and recheck source changes before committing any admitted result. Discovery's
file checks do not supply that lease or close a filesystem race. Dataset content
must never select companion paths, register code, schemas or callbacks. No
currently discovered declaration is admitted merely by installing this helper.
