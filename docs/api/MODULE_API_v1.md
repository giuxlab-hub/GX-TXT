# Standard Module API v1 — native profile used by GX-TXT Pipeline v0.6.1

## P031 Preview activation scope correction

For `kind=preview`, `moduleIsEnabled` and the public operational-info projection
read framework Configuration `preview.module_enabled`. `moduleSetEnabled`
changes its unsaved live choice under existing host/user authority; explicit
Configuration Save persists it. Safe initial default is OFF. Dataset matching,
dependency readiness, package/version admission and loaded state are separate.

`selectedModuleIds` and Manifest serialization contain Session-scoped modules
only. Legacy Preview IDs in Session/experiment selections are non-authoritative
and are ignored without rewriting files on read. Non-Preview enabled/run flags,
Acquisition ALWAYS policy, ordinary dependency validation and protected package
ownership are preserved. A Session cannot enable a globally OFF Preview through
a consumer dependency. Child Preview execution receives the existing validated,
ephemeral framework snapshot; it is not a saved Session activation mechanism.

## Default activation for existing Sessions

An installed selectable `kind=viewer` or `kind=service` with `default_enabled=1`
may declare `session_default_enabled=1` in its `[meta]` section. When a saved
Manifest omits the module from both `[module_state] enabled` and `disabled`, the
loader applies the installed default and resolves the declared dependencies. This
lets an independent Viewer and its services open inside Sessions saved before
they were installed. Manifest writers record opted-in modules that were turned
off as `[module_state] disabled`, so their explicit state survives reopening.
Viewer launcher preferences and ordinary scientific module selection keep
their existing behavior. Interface Builder can export the opt-in through the
Viewer design's `session_default_enabled` field.

## Central and local Configuration contributions (dev094)

Every installed descriptor participates in CORE Configuration discovery, including
disabled, nonselectable, CORE and ALWAYS modules. `[config] fields=...` and
`[config.<key>]` remain the existing Session module configuration authority.
`persistent_default=1` explicitly adds a saved User-default scope. Session-only
fields remain configurable without silently manufacturing global preferences.

Optional field metadata: `configuration_id` for a stable legacy registry ID,
`application=immediate|next_invocation|restart`, constraints/help/visibility/read-only
policy, typed choices, and module-owned validator/structured-field callbacks.
`[configuration] entrypoint=api/settings.tcl` sources only a safe lightweight
schema contribution inside the installed module root, never its scientific Viewer.
Formally registered fields carry stable `module_id` and `module_key`; they also
participate in existing Manifest save/load, even if registered after GUI startup.

Both settings surfaces consume the public
[Configuration API contract](CONFIGURATION_API_v1.md). See the installable
[`module_configuration` example](../examples/module_configuration/README.md)
for typed User defaults, Session inheritance and a repeatable table without CORE
or global GUI edits. Catalog loading notifies existing projections; discovery
alone does not enable/reset modules or import scientific runtime data.

GPL-3.0-or-later

## Rule

A module is available only if it has a descriptor at:

```text
plugins/modules/<stable-id>/module.ini
```

v0.6.1 does not use compatibility descriptors. A module without a conforming descriptor is not discovered, shown in the GUI, saved as enabled, or placed in a queue.

## Required descriptor structure

```ini
[meta]
api_version=1
id=curvefit.family_global
kind=analysis
name=Curve Family Fitting
version=1
runner=standard_octave
selectable=1
default_enabled=0

[inputs]
contracts=curve_family.table

[outputs]
files=fit_parameters.csv;fit_summary.txt;fit_predictions.csv;render_cache.mat;01_curve_family_fit.png

[graphs]
ids=curvefit.family.overlay

[config]
fields=dataset_id;model_id;solver

[config.dataset_id]
type=dataset
label=Input dataset
default=curve_family.primary
required=1
```

Supported configuration widget types currently include `string`, `integer`, `double`, `choice`, `boolean`, `dataset`, `model`, `file`, `path`, and `analysis_definition`.

`analysis_definition` is the v0.8.1 selector for Scientific Analysis Definition API v1 resources. It is separate from `model`: mathematical models remain mathematical resources, while analysis definitions describe reusable data-flow through framework operations.

## Acquisition modules

Acquisition modules use `kind=acquisition`, `runner=standard_tcl`, and declare a native handler:

```ini
[runner]
handler=generic_csv
```

or:

```ini
[runner]
handler=rigol_csv
```

The acquisition module receives configuration from its descriptor. The Rigol module may reuse the proven Octave CSV worker internally, but legacy GX-TXT experiment fields are not part of its public contract.

## Analysis modules and bindings

An analysis module declares what it needs by semantic input role, not by hard-coded source column position:

```ini
[bindings]
roles=x;family;y

[binding.x]
label=Independent X
required=1
preferred_model_field=x_column
semantic_role=independent
```

Resolution order is:

1. explicit user binding in the manifest/GUI;
2. preferred variable declared by the selected mathematical model;
3. a canonical variable carrying the requested semantic role;
4. failure if the role is required and cannot be resolved.

The analysis module therefore knows **what role it needs**, while the framework decides **which dataset variable supplies it**.

## Runner contract

`standard_octave` receives a generated `runtime.ini`, containing:

- module ID;
- session and output directory;
- dataset ID/path/contract/columns;
- selected model;
- resolved variable bindings;
- module configuration.

New analysis modules must not require edits to `buildAnalysisQueue`. The queue is generated from enabled/runnable descriptors.


## Output contract enforcement (v0.6.1)

For `standard_octave`, `[outputs] files=` is executable contract data, not documentation only. The standard wrapper runs Octave and then verifies that every declared relative output file exists. A non-zero Octave status or a missing required output makes the module run fail. This prevents a generated `runtime.ini` from being mistaken for a completed analysis.

Module-specific environment variables must not be injected globally. The standard queue exports only generic graphics/runtime settings; settings belonging to a module must travel through its descriptor-generated `runtime.ini`.

## v0.6.2: module-owned plot configuration

Analysis modules may declare one or more graphs in `[graphs]` and describe each graph through `[graph.<plot-id>]` plus `[graph.<plot-id>.config.<key>]` sections. The GUI builds the module plot controls from those sections, persists them as `[module_plot.<module-id>.<plot-id>]`, and copies them into the runtime INI as `[plot.<plot-id>]`.

This keeps plot semantics inside the module contract. The core only supplies generic graphics, artifact/rerender and print infrastructure. See `PLOT_MODULE_API_v1.md`.

Instrument metadata uses a separate schema because an instrument is an experiment resource, not an acquisition or analysis job. See `INSTRUMENT_MODULE_API_v1.md`.


## v0.6.3: standard legend editor capability

Native plot descriptors may declare `supports_legend=1` and `legend_editor=standard`. The core resolves the plot graph ID from the module descriptor and enables the shared legend editor without hard-coded knowledge of the module or PNG filename. A renderer declaring this capability must use `gxtxt_plot_legend(...)`; direct calls to Octave `legend(...)` are not conformant because they bypass saved overrides.


## v0.6.4: current presentation state on rerender

A native module with descriptor-defined plots must not assume that the `runtime.ini` created during the numerical analysis is still current. The framework regenerates the runtime before each rerender. Per-graph legend settings are exported as `[legend.<graph-id>]` sections. A native renderer using the standard legend editor passes its parsed runtime configuration to `gxtxt_plot_legend(..., graph_id, runtime_cfg)`. This makes the module runtime the authoritative path while retaining the historical TSV environment override as a fallback.


## Plot annotations

Plot annotation support is a plot capability, not an analysis-module special case. A graph descriptor may opt into `supports_annotations=1` and `annotation_editor=standard`. The module does not parse annotation JSON and does not alter its base PNG. See `PLOT_ANNOTATION_API_v1.md`.

## Graph providers

A Standard Module API analysis module may implement Graph Provider API v1. The module descriptor declares the plot types it can offer; the core handles experiment selection, Manifest Format 2 state, runtime delivery and output-contract checking. The scientific renderer decides how each enabled graph is calculated from the module's results/cache.

See `GRAPH_PROVIDER_API_v1.md` and `PLOT_MODULE_API_v1.md`.


## Graph Provider API

An analysis module may expose arbitrary stable graph IDs through `[graphs]` and `[graph.<id>]`. The graph list is module-owned; the framework discovers it and provides selection, descriptor-generated configuration, manifest persistence, runtime delivery, output validation, legend/annotation services and plot discovery. See `GRAPH_PROVIDER_API_v1.md`.

A module does not require a core Tcl change to add another graph.


## Common graphics inheritance

Common presentation is intentionally separate from module-specific scientific configuration. Effective values resolve as:

```text
Global graphics -> optional module graphics override -> plot-specific override
```

This preserves a homogeneous publication style across modules by default. A module-specific override is opt-in and individual blank/inherit fields keep the global value.

## v0.7.8: full model-plugin location

For a selected mathematical model, `runtime.ini` now publishes `model.descriptor_path` and `model.plugin_dir` in addition to the existing model function/script/parameter metadata. A consumer may inspect additional sections in the model descriptor itself. The core does not interpret optional model-specific capability sections.

Optional `[parameters] units` is a semicolon-separated list of declared physical
units in `names` order. CORE carries it unchanged as `model.param_units` and as
`param_units` in each selected model resource section. Empty declarations do not
imply dimensionless parameters. Consumers validate the length and retain explicit
unspecified entries. This field is independent of symbolic `X`/`Y` relationships
in scalar fitting model cards; CORE does not silently convert one into the other.

## v0.7.8: descriptor-driven file/path fields

Module and graph configuration may use `type=file` or `type=path`. The common GUI creates an Entry + `Browse...` control. Optional metadata:

```ini
must_exist=1
extensions=.csv;.txt
path_kind=file|directory
dialog_title=Choose file
```

`type=string` remains unchanged. Path existence is validated before standard runtime generation when `must_exist=1`.

## v0.7.8: shared scientific-support helpers

Plugin authors should use `gxtxt_read_parameter_set` / `gxtxt_validate_parameter_set` for `parameter,value` files and `gxtxt_read_model_domain` / `gxtxt_validate_model_domain` / `gxtxt_classify_model_domain` for convex-hull model domains. See `PARAMETER_SET_API_v1.md` and `MODEL_DOMAIN_API_v1.md`.

## v0.7.8: Plugin Progress API v1

Long-running plugins may use the public, optional Progress API. `standard_octave` jobs receive framework-owned module/run identity and may call the `gxtxt_progress_*` helpers. The core consumes the reserved structured protocol separately from ordinary logging and renders determinate/indeterminate status without blocking Tk. See `PROGRESS_API_v1.md`.


## v0.8.1: Scientific Analysis Definition API v1

Modules may select a global or module-local analysis definition with `type=analysis_definition`. Optional descriptor filters are `scope=all|global|local`, `kind=...`, and `capabilities=...`. The standard runtime publishes the selected definition ID, descriptor path, plugin directory, scope and capabilities. See `SCIENTIFIC_ANALYSIS_DEFINITION_API_v1.md`.

## v0.8.2+: framework-owned final Axes/Grid application

Native renderers use the shared graphics APIs and export through `gxtxt_print_png_atomic(...)`. The common PNG finalizer resolves the Graph Provider ID and applies final per-plot/per-panel Axes/Grid overrides centrally. `gxtxt_plot_apply_graph_axes(...)` remains a supported helper/compatibility API, but a plugin does not need a graph-specific workaround merely to receive GUI Grid/Axes state. Legend handling remains independent through `gxtxt_plot_legend(...)`.

## v0.8.3: Scientific Analysis binding bridge

Scientific Analysis Definition variables may use `binding=<role>` to resolve a Standard Module API binding from runtime `[bindings]`. Optional variables use `required=0`. This is the supported bridge between module semantic roles and declarative analysis variables; modules should not create a second column-mapping mechanism. See `SCIENTIFIC_ANALYSIS_DEFINITION_API_v1.md`.

## v0.8.3: optional Render Cache API v1

A module may declare:

```ini
[render_cache]
api_version=1
rerender_from_cache=1
```

The standard runtime then exposes `[render_cache_api]` with API version, standard `render_cache.mat` path and rerender capability. This is additive: modules that omit the section keep their historical module-owned cache format and loader. See `RENDER_CACHE_API_v1.md`.

## v0.8.4: Documentation API v1 is mandatory for plugin authors

New or updated plugins MUST declare a `[documentation]` section conforming to `DOCUMENTATION_API_v1.md`. GX-TXT v0.8.4 keeps older descriptors without the section loadable with `legacy_missing` status for backward compatibility. Plugin authors must not rely on that exception; future releases may silently enforce documentation conformance during normal discovery/execution.

Minimal module declaration:

```ini
[documentation]
api_version=1
guide=README.md
api_refs=MODULE_API_v1
examples=
changelog=
```

## v0.8.4: descriptor-driven Analysis parameters and preflight

A `type=analysis_definition` configuration field automatically gains framework-owned `Parameters...` and `Preflight...` actions. Parameters are declared in the selected Analysis Definition, persisted through Manifest Format 2, and emitted as runtime `[analysis_parameters]`. Modules MUST NOT create a private Tcl parameter editor for the same contract.

Preflight uses module bindings/contracts and Analysis Definition metadata without performing scientific calculations. Octave execution also validates the definition.

## v0.8.4: Scientific Analysis operation expansion

`SCIENTIFIC_ANALYSIS_DEFINITION_API_v1.md` now documents explicit non-row-aligned alignment/join/resample, interpolation, feature extraction, correlation/regression/model fitting bridge, unit conversion, and strict dimensional expressions. Standard Module API version remains 1 because these are additive framework capabilities.

## v0.8.4: standard Render Cache provenance

Opt-in modules may use the new Render Cache API v1 provenance constructors and `gxtxt_render_cache_from_analysis()` instead of manually copying a normal `gxtxt_analysis_run()` result. Legacy module-owned cache formats remain valid.

## v0.8.5: N-source dataset map for analysis modules

Standard Module API v1 now supports an additive multi-source dataset map for analysis modules. A module opts in with `[analysis_sources]`; existing single-`dataset_id` modules are unchanged.

Minimal descriptor:

```ini
[analysis_sources]
api_version=1
ids=primary
dynamic=1

[analysis_source.primary]
required=1
contracts=curve_family.table
```

The framework owns the Analysis-panel Add/Remove source table, resolves Dataset API IDs to runtime paths, persists the map in Manifest Format 2, and emits `[analysis_sources]` / `[analysis_source.<id>]` runtime sections.

Bindings may use `source.variable`:

```text
x=primary.Vg1_V
sigma_y=uncertainty.sigma_total
```

An unqualified legacy binding remains valid and means `primary.<variable>`.

The source-map layer performs no scientific alignment. Use Scientific Analysis Definition operations such as `align`, `join`, `resample`, or `interpolate` explicitly.

Normative reference: `ANALYSIS_SOURCE_MAP_API_v1.md`.

## v0.8.8: Dataset Publication API v1

A Standard Module API analysis module that creates a reusable dataset must request framework publication instead of modifying `metadata/datasets.ini`. Runtime `[dataset_publication_api]` exposes the publication request directory. The framework validates successful module output, computes SHA-256, enforces dataset ownership, registers metadata, saves the Dataset Registry, and refreshes dataset-aware GUI controls. See `DATASET_PUBLICATION_API_v1.md`.

Working-directory profiles introduced in v0.8.8 are application/user state, not module descriptor state. See `WORKING_DIRECTORY_PROFILES_API_v1.md`.

---

## v0.8.9 addendum — pluggable `standard_tcl` acquisition handlers

GX-TXT v0.8.9 adds **Acquisition Handler Plugin API v1**. `kind=acquisition`, `runner=standard_tcl` modules are no longer restricted to the historical `generic_csv` and `rigol_csv` algorithms.

New acquisition formats MUST declare a plug-in handler through `[acquisition_handler]`; they MUST NOT add format-specific branches to the core dispatcher.

See:

```text
docs/api/ACQUISITION_HANDLER_PLUGIN_API_v1.md
docs/guides/WRITING_ACQUISITION_PLUGIN.md
```

The framework retains ownership of session lifecycle, RAW provenance, SHA-256, Dataset Registry and common Preview/Variables integration. The plug-in owns only format recognition/parsing/metadata/canonicalization.

## v0.9.5 host-independence requirement for official plugins

CORE and official scientific plugins MUST remain independent of the Tcl/Tk desktop host. Production plugin code must use public GX-TXT descriptors/runtime/APIs rather than direct Tk widgets, GUI callbacks or `gxtxt_pipeline.tcl` internals. Tcl is allowed for host-independent handlers. See `PLUGIN_HOST_INDEPENDENCE_RULE_v1.md` and `tools/check_plugin_host_independence.py`.

## Dependency public APIs in `standard_octave` runtime configuration

For a Standard Module that declares dependencies through `meta.depends`, GX-TXT exposes each dependency's declared public APIs in the generated `runtime.ini`.

For example, a module declaring:

```ini
[meta]
depends=math.numeric
```

receives a section equivalent to:

```ini
[public_api.NUMERIC_API_v1]
module_id=math.numeric
module_version=...
api_version=1
capabilities=...
octave_entrypoint=/absolute/framework-resolved/path/gxtxt_numeric_v1.m
octave_function=gxtxt_numeric_v1
```

Consumers must use these runtime fields for dependency API discovery rather than reconstructing paths such as `plugins/modules/<dependency>`. The framework validates that advertised entrypoints remain inside the dependency module and exist before writing them. Duplicate API IDs across declared dependencies are rejected as ambiguous.

This runtime metadata is discovery information. The dependency's own descriptor remains authoritative, and the consumer should still validate the API version and every capability it requires.

## Framework-owned graph resources (dev-051)

CORE registers GRAPH_NOTES_API_v1, GRAPH_METADATA_API_v1, PORTABLE_RESOURCE_API_v1 and the operational PLOT_ANNOTATION_API_v1; plugins consume these services without declaring themselves providers. A graph opts into annotations in `[graph.<id>]` with `supports_annotations=1`, `annotation_editor=standard`, `annotation_types=text;line;arrow;rectangle;ellipse`, `annotation_coordinate_spaces=figure_norm`. Public CRUD validates that declaration. Notes/metadata and presentation use stable graph/Variant identity; Manifest Format 2 stores resource references. See the dedicated API contracts and consolidated inventory. Filesystem resource import/export is host-only, while safe graph-resource operations are registered for Python and Octave.

## Optional Experiment duplication declaration

A module may add `[experiment_duplication] api_version=1` and exact provider/schema
preparation declarations, independently of Module API v1 installation and execution.
See [Experiment Duplication Policy API v1](EXPERIMENT_DUPLICATION_POLICY_API_v1.md)
and the [module author guide](../developer/EXPERIMENT_DUPLICATION_POLICY.md).
Capability discovery is available headlessly and through Python/Octave. Missing or
invalid declarations never make a module defective: Duplicate Experiment uses disabled
selectable-module defaults, cleared Run/input bindings, and documented optional-state
omission. Numerical algorithms, Dataset/Workspace/Graph publication and normal execution
remain under their existing contracts. No plugin filesystem cloning callback is needed.

## Experiment Duplication Policy authoring (dev080)

New or substantially updated GX-TXT modules MUST declare an Experiment Duplication Policy using the public CORE contract when they introduce module-owned Session-persistent state. Modules with no additional privately owned persistent state SHOULD use the minimal explicit empty policy supported by the API.

This MUST is an authoring requirement, not an installation or execution gate. Existing and third-party modules without a policy remain installable and runnable. Their custom configuration may be completely reset in a duplicate; safe omission and fresh configuration are intentional outcomes.

```ini
[experiment_duplication]
api_version=1
```

The minimal policy authorizes no custom configuration copies. Only explicitly classified, independently reusable preparation is eligible. CORE controls mandatory Dataset, Workspace, graph, observation, output and cache exclusions, validates dependencies/ownership and handles transactions. Existing Dataset, Metadata, Publication, Provenance, Script Registry, Interactive Document and Managed Resource APIs remain authoritative. Standard registries provide coarse legacy ownership; arbitrary private keys, filenames and source code are not classification authorities.

Do not implement private filesystem copying or ask CORE to recognize a module by name. Use capability/version discovery and the public `EXPERIMENT_DUPLICATION_POLICY_API_v1` validation contract. Generic scientific field types and declared bindings are excluded even when named `input`. Unlisted configuration resets; selectors and paths start empty. Module execution is explicitly reconfigured on fresh data.

See [the policy author guide](../developer/EXPERIMENT_DUPLICATION_POLICY.md) and runnable `examples/experiment_duplication_policy/` Python/Octave Builder projects. Builder 1.2.0 uses the same flat descriptor policy contract, preserves schema-version-1 A/B/W project fields and unchanged script bytes, and supplies a minimal policy on rebuild. Old generated ZIPs remain valid without rebuilding.

## dev089 Acquisition activation policy

`moduleIsAlwaysAvailable id` derives ALWAYS from descriptor `kind=acquisition`
or existing `selectable=0`. `moduleIsEnabled` and the owning implementation of
`moduleSetEnabled` use that policy. All installed acquisition providers are
invocable without Analysis membership; this does not change `core`, package
ownership, version, source or prerequisite checks. ALWAYS is its sole operational
status; package protection is shown separately in Configuration. Selectable Analysis
modules retain their existing explicit flags and dependency rules. No additional
activation registry or scientific Script Bridge operation is introduced.

## dev097 operational classification

`moduleOperationalClass id` derives one of `ALWAYS`, `CORE_ANALYSIS`, `ANALYSIS`,
or `SELECTABLE_PROVIDER` from the existing descriptor. `moduleAnalysisEligible id`
is true only for the two selectable analysis classes. `moduleOperationalState id`
formats `ALWAYS`, `CORE / ON|OFF`, or `ON|OFF`. `moduleOperationalInfo id` returns
those facts plus `core_protected`, `always_available`, `analysis_enableable`,
`run_eligible` and `enabled`. Unknown IDs fail. Package protection continues to
use `moduleIsCore`; no descriptor ownership bit or stable module ID changes.

The existing `MODULE_API_v1` Script Bridge exposes read-only `operational_class`
and `operational_info`, each taking the module ID. Information flags are real
booleans in Python/Octave. Analysis activation and run selection exclude every
ALWAYS module, including historical acquisition descriptors with selectable=1.
Saved acquisition toggles cannot disable import or select an analysis run.
The existing selection serializer retains selectable Viewer/export availability;
those six shipped provider choices are managed in Configuration → Modules.
Analysis lists, groups and CORE filters use the shared eligibility predicate.

### Transitive disable

`moduleSetEnabled id 0` disables enabled consumers transitively through the
registered dependency graph. A disabled dependency cannot leave an indirect
consumer enabled. Each module is marked OFF before visiting its enabled
consumers, so shared dependencies and cycles terminate. Always-available
services retain their existing protection. Explicit `cascade=0` retains the
existing noncascading behavior used when restoring a bulk module selection.

## Saved activation and always-available providers

Restoring `module_state.enabled` distinguishes scientific activation from CORE
or UI provider availability. An always-available Viewer/service remains available
but does not implicitly enable its optional scientific dependencies merely
because a Session is opened. Modules explicitly selected by the saved manifest
continue to resolve their declared dependencies through the existing activation
owner, including legacy manifests that omit a required dependency from the list.
Run-selection restoration retains its existing separate contract. The saved
manifest is read without rewriting it or changing scientific Dataset contents.

## Contextual standard configuration presentation (MP032)

Opt-in: [config] presentation=contextual_v1. This is a generic extension
of the native Standard Module Analysis form, not a module-private window
or scientific execution path. The source map is shown first. Configuration
IDs, values, runtime keys and Manifest Format 2 are unchanged.

Each [config.<key>] may declare active_when as inert choice predicates:
controller:value1,value2;other_controller:value3 is AND; | separates OR
alternatives. A controller must be a declared choice field and each target
a declared value. Missing active_when means always active. Inactive rows
are hidden, not reset; active fields are created on demand. Existing
inactive repeatable tables are not validated or transported to a runtime;
inactive Selection/Temporal Set resources are not resolved, and inactive
UI Field drafts are not committed for that runtime. All saved values stay
in the Manifest. This is a declarative applicability contract, not a
replacement for execution validation. Runtime adapters must ignore inactive
scalar fields; scalar values remain serialized. Other module descriptors
retain the original layout and validation behavior. A choice changing the
active fields schedules a single coalesced idle layout; traces and pending
layout callbacks are removed on widget destruction.

For a grouped choice, declare ui_groups=group1;group2, with
[config.<key>.group.<group>] label and values. Every declared choice ID
appears exactly once. Optional [config.<key>.value.<id>] label and help
supply human-readable labels and contextual instructions; persisted value
is still the ID. Selecting a category containing no current choice selects
its first declared operation, with no automatic execution or publication.
An unavailable saved ID is displayed, never silently replaced.

Existing string fields may declare ui_picker=single, ordered, or source.
single is an editable Variable-ID combobox plus a metadata selection dialog;
ordered retains a semicolon-separated ordered list and offers Add/Remove/
Move up/Move down; source offers actual source-role IDs. The picker uses
the current Analysis Source Map and enabled rank-one canonical schema,
shows IDs, labels, dtype and unit, and performs no data processing. Use
ui_source_role=primary (default) or ui_source_role_field=<config key>
for a dynamic role. On Apply, source/Session/schema must still match;
unavailable IDs are rejected, and Cancel makes no changes. Text entry
remains possible, and scientific validation stays with the runtime owner.
ui_heading adds a section label above a field.

Repeatable tables may declare ui_compact=1 and ui_hint; they use full
form width. On existing string columns, ui_picker=source or variable
offers a native editable dropdown; ui_source_column=<same row role field>
or ui_source_index=1/2 resolves the selected role; otherwise
ui_source_role=primary. Optional column active_when uses the same
declarative grammar; ui_dynamic_columns=1 refreshes the visible columns
when controlling choices change. Hidden column values remain saved and
are not checked in runtime table validation; the adapter must ignore them.
No new independent registry, background timer, automatic substitution,
or mathematical implementation. This revision does not add result preview
or alter Dataset Transform plan/execute ownership.

### Read-only table result preview (MP034)

A contextual standard_octave Analysis module may opt in with
[runner] preview_mode=read_only_table_v1. The native form adds Preview
result... below the active fields. It calls the registered runner with
--config and --preview-result pointing to a private run-local result packet,
using the same standard runtime configuration authority and existing
Parallel Execution, one foreground child. A preview-capable runner must
not open publication writers, register Datasets, or overwrite Analysis
reports. All private scratch is retired when the request completes.
No periodic polling or background work is introduced by this form.

The UTF-8 JSON packet is gxtxt.analysis.preview.v1: operation, authority,
contract, total_rows, column_count, schema (up to 512 descriptors with
id/label/dtype/unit), sample_ids (up to 24), part_count, parts (up to 128
descriptors with dataset_id,row_count,sample_count,sample_columns, each
column an ordered array of display strings), recipe (text), note.
Samples are up to 20 rows, may be reduced for many parts, and long text
may be shortened. Show exact total dimensions separately from the sample.
The host checks current Session/source revisions and requested visible
output IDs on return. Preview is a read-only snapshot, not an execution
grant or persistent plan. Run uses the same adapter again with the
current configuration, with ordinary publication revision/collision checks.
Close is available after the computation returns; no cancellation or
progress guarantee beyond the existing foreground process status.

### Contextual form layout refinements (MP035)

Contextual forms adapt scalar label width and grouped choice layout to the
actual viewport. Compact repeatable tables reflow to labeled rows when
the available width cannot accommodate their columns. Reflow changes
geometry only: existing widgets, ordered row IDs, drafts and runtime keys
are preserved. The variable picker filters its canonical metadata by ID,
label, dtype or unit (case-insensitive substring); filtering does not
change the chosen list. Both lists have horizontal and vertical scrolling.
Optional ui_help on existing fields is displayed by the shared native
tooltip authority. Preview failure shows the first diagnostic and a
recovery instruction; Show details exposes the original bounded trace.
This is a presentation extension only; no new scientific admission,
publication or background execution is introduced.
