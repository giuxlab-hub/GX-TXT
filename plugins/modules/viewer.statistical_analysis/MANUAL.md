# Statistical Analysis Viewer

Open Viewers → Statistical Analysis. Select a scientific Dataset, then a question
from the installed statistical Analysis providers. The catalog supplies methods,
configuration types, defaults and availability. Only fields used by the selected
method are shown. Select scalar Variable IDs from their choices; for repeatable
variable lists enter stable IDs separated by semicolons. Expert settings opens the
existing module Configuration owner. Optional selections use its public selection
contract. Blank selection means the full source.

Run selected method submits exactly that provider through the existing targeted
Standard Analysis queue. It does not enable the provider on Analysis or tick Run.
A disabled Analysis-page module remains an available public service; a genuinely
missing/incompatible provider reports unavailable. Cancel controls that actual
invocation. Descriptive, grouped, weighted, distribution, outliers, correlation,
PCA, hypothesis tests, ANOVA and resampling retain their existing algorithms,
canonical publications, scientific assumptions and reports. Other installed
providers are discovered rather than encoded as a permanent ten-method authority.

Descriptive preview calls Numeric and CORE Statistical Result Semantics without
publishing a Dataset or assuming an uncertainty model. Display source is a shared
Native2D scatter view. Official provider-generated graphs remain with the normal
Plot/Graph owners; Inspect publications and the Results checkbox browser expose
actual canonical outputs and declared scientific reports. No Viewer-private plot
or statistical estimator is introduced.

Workspace state preserves typed values, dynamic choices, source/plot bindings and
invocation identity. Numeric restoration may canonicalize an equivalent floating
literal (for example 0.95 to its binary64 decimal representation); its value does
not change. Session guards prevent applying state to another scientific source.

STATISTICAL_ANALYSIS_VIEWER_API_v1 supplies providers, submit module request,
status module run and cancel module run independently of GUI visibility. Its
headless request uses the existing session token, sources, typed config and
repeatable table snapshots. No Run selection mutation is required.

Import the official design into Viewer Interface Builder to inspect, save,
generate and reimport the complete interface. handlers.tcl is preserved by
regeneration and delegates to the accepted public numerical/Analysis owners.
Safe Preview never starts science. See the dev106 acceptance report for actual
Debian tests, independent numerical evidence and explicitly unverified cases.

## Python and Octave metadata and request construction

The provider-owned Script Bridge registration exposes
`STATISTICAL_ANALYSIS_VIEWER_API_v1@1`: `apiInfo`, `design`, `handlers`,
`providers` and `table`. Both languages use the shared Bridge registry and
standard installed-module activation. API version is an integer; provider
availability/host-only/Analysis visibility flags are booleans, with typed
request-field lists and Configuration metadata. Discovery does not admit a run.
Design and handler maps are inert declarations: command-name strings grant no
callback or invocation authority.

`table` accepts one list/cell of strings and delegates to the existing Tcl table
constructor. It returns `api_id=REPEATABLE_CONFIG_API_v1` and ordered rows with
`id=row1,row2,...` and `values.variable`. Empty lists and repeated IDs retain
their original meaning. Strings, numbers, booleans, structs or nested cells in
place of that string list are refused. Contents are inert selection IDs; no
Dataset existence/type validation, numeric computation or publication occurs.

```python
selection = gxtxt_api_call("STATISTICAL_ANALYSIS_VIEWER_API_v1", "table",
                           [["temperature", "pressure"]])
```

```octave
selection = gxtxt_api_call('STATISTICAL_ANALYSIS_VIEWER_API_v1', 'table', ...
                           {{'temperature', 'pressure'}});
```

`api/service.tcl` is the headless public owner. Workspace metadata uses
`api/workspace.tcl` and loads GUI handlers only when its native open callback
restores a live view; ordinary GUI opens use `api/viewer.tcl` and the existing
backend loader. `open`,
`workspaceOpen` and `dispatch` remain host-only because they operate on live Tk
and native Viewer/Workspace lifecycle contexts. The native Tcl `submit`,
`status` and `cancel` services also remain with their admitting host: their
Standard Analysis queue uses that process's `analysisPipe`,
`targetedAnalysisActive` and event callbacks, with native receipt/output paths.
A separate Bridge process cannot drive or cancel that queue, and querying its
live receipt from another process would classify it as interrupted. The exact
technical exclusions are next to those procedure definitions. This restriction
does not exclude the pure metadata/table operations or grant a substitute queue.
