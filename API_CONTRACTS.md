# GX-TXT public API contracts

## Use existing Workspaces and Function Datasets in P012

A saved Mathematics Explorer Workspace, a published Function and a sampled table have different uses. Keep the original Workspace to edit its declarations, Parameters and branches. Historical schema 1 Workspaces retain their format. Schema 2 uses its own versioned Workspace provider. Open a saved Algebra result to inspect its formula and LaTeX. To publish a new result after reopening, let the Explorer verify both operand revisions, run Apply and select the completed result. [Workspace model formats](docs/api/MATHEMATICS_EXPLORER_MODEL_v2.md) · [Save and reopen an Algebra calculation](plugins/modules/viewer.mathematics_explorer/docs/COMMANDS.md)

To retain the mathematical definition as a Dataset, save the Workspace, select the Function and choose **Publish → Publish selected Function Dataset…**. The corresponding Script operation is `MATHEMATICS_EXPLORER_API_v1/publishFunctionDataset`. It uses the original saved source reference and verifies its revision at commit. A canonical `mathematical.function` Dataset carries its definition, current parameter values, units, domain, provenance and notation. Its numeric variable list can be empty. For coordinate and response columns, choose **Publish → Sampled Dataset…**. [Mathematics Explorer guide](plugins/modules/viewer.mathematics_explorer/docs/USER_GUIDE.md) · [Script operations and required APIs](docs/api/MATHEMATICAL_MODEL_PROVIDER_API_v1.md)

### Read a published Function from a registered Script Job

Use the Dataset ID in the active Session. The examples below use the first operand from the Algebra tutorial. The public read returns the stored GXMF bytes in `function_uint8` and the verified Dataset revision in its receipt. Keep that full revision when recording a dependency. [Practice Session, API declarations and examples](plugins/modules/viewer.mathematics_explorer/docs/STORED_FUNCTIONS.md)

**Python**

```python
from gxtxt import gxtxt_api_call

api = "MATHEMATICAL_MODEL_PROVIDER_API_v1"
result = gxtxt_api_call(api, "read_dataset_function", ["algebra.operand.a"])
print(result["receipt"]["dataset_revision"])
```

**GNU Octave**

```octave
api = 'MATHEMATICAL_MODEL_PROVIDER_API_v1';
result = gxtxt_api_call(api, 'read_dataset_function', {'algebra.operand.a'});
disp(result.receipt.dataset_revision);
```

For typed scientific fields, call `inspect_dataset_function` with the same Dataset ID and decode `logical_uint8` as UTF-8 JSON. Its source binding identifies the full revision, provider, Unit context and carrier digest. For sampling, check `sample_evaluation_available` in the read receipt. When available, `evaluate_dataset_function` checks the stored policy and the requested coordinates. A formal series may be readable for its notation while only a separately declared finite prefix permits numerical evaluation. [Stored Function operations](docs/api/MATHEMATICAL_MODEL_PROVIDER_API_v1.md)

When moving a script to a newer framework, read the original Dataset using the installed provider. A registered historical read contract can authenticate the original bytes and notation. Scientific execution has its own admission requirements. A failed read or unavailable operation leaves the historical record available for diagnosis. To replace a Function Dataset owned by the same producer in its namespace, call `MATHEMATICAL_MODEL_PROVIDER_API_v1/publish_function` with the provider ID, the new `function_uint8` and publication options. Set `dataset_id` to the original ID, `replace_owned` to true and `expected_revision` to the complete `receipt.dataset_revision` from the prior read. A stale revision requires a fresh read and review of the change. [Provider admission and replacement semantics](docs/api/MATHEMATICAL_MODEL_PROVIDER_API_v1.md)

### Move a registered Graph script from Plot v3 to Plot v4

The older Script examples select `PLOT_DATASET_API_v3`. Keep that API for a
historical script that still requires its behavior. For a Plot v4 workflow,
declare `PLOT_DATASET_API_v4@4` in Script Registry and check the installed
`api_info` descriptor in the active Job. Use the current registered
`open_plot`, `load_spec`, `validate_spec` and `create_plot` operations.
Keep stable Dataset and Variable IDs in the PlotSpec, and record both IDs
returned for the new Graph Variant. [Historical v3 Script calls](docs/api/PLOT_DATASET_API_v3.md#script-bridge-operations-gx-txt-dev-037) · [Current Plot v4 contracts](docs/api/PLOT_DATASET_API_v4.md)

Run the Octave example in a Session with a saved Plot v4 XY Variant. You can
create one with **Publish → Graph…** in Mathematics Explorer. In both examples
use the Variant ID reported by GX-TXT. [Sampled Dataset and Graph publication](plugins/modules/viewer.mathematics_explorer/docs/USER_GUIDE.md#native-graph-interaction-and-persistence)

```octave
api = 'PLOT_DATASET_API_v4';
info = gxtxt_api_call(api, 'api_info', {});
version = info.api_version;
if ischar(version), version = str2double(version); endif
assert(strcmp(info.api_name, api) && version == 4);
% Use the ID of the existing XY Variant in this Session.
source = gxtxt_api_call(api, 'open_plot', {'plot.dataset.xy', 'p0001'});
spec = gxtxt_api_call(api, 'load_spec', {source, 0});
spec.title = 'Saved voltage trace';
assert(gxtxt_api_call(api, 'validate_spec', {spec}));
saved = gxtxt_api_call(api, 'create_plot', {spec, 'variant'});
disp(saved.graph_id);
disp(saved.variant_id);
disp(gxtxt_api_call(api, 'source_fingerprint', {saved}));
```

Start a fresh Python Job in the same Session. Substitute the Variant ID
printed by Octave for `p0002`. The title, source Unit assignments and
fingerprint identify the retained PlotSpec.

```python
from gxtxt import gxtxt_api_call

api = "PLOT_DATASET_API_v4"
ref = gxtxt_api_call(api, "open_plot", ["plot.dataset.xy", "p0002"])
spec = gxtxt_api_call(api, "load_spec", [ref, 0])
assert spec["title"] == "Saved voltage trace"
print(gxtxt_api_call(api, "source_fingerprint", [ref]))
```

For a saved XYZ grid, open the `plot.dataset.xyz` Variant and load its
admitted PlotSpec. Call `create_plot` with kind `variant` and the original
Variant ID as the third argument. `build_scene` prepares the persistent
representation without opening a Viewer. Keep the returned Graph and Variant
IDs for a cold `open_plot`. The worked voltage surface illustrates the native
Graph and the row and column convention for grid data. [Voltage surface workflow](plugins/modules/viewer.mathematics_explorer/docs/VOLTAGE_SURFACE.md)

## Author a mathematical Function provider

Start with the scientific object that a user must be able to reopen. Specify its inputs, representation, units, valid domain and the operations you can substantiate. The installed Fourier provider is a worked example. It constructs a finite fitted Function from a published Fourier Study. It preserves the DC term and the ordered cosine and sine coefficients, including fitted terms beyond the chosen retained order. Its source records the measured time interval separately from the interval on which reconstruction is permitted. [Fourier Study and reference values](plugins/modules/viewer.mathematics_explorer/docs/FOURIER_STUDY.md) · [Fourier source and validation](core/mathematics/retained_fourier_function_v1.py)

### Declare the provider and its operation

1. Give the provider a unique ID and version. In its installed `plugins/models/<directory>/model.ini`, declare the new mathematical model with `[meta]` fields `id`, `version`, `api_version=1` and `kind=mathematical_provider`. Add `[mathematical_provider]` with `api_version=1` and the basename of the adjacent JSON manifest. Startup discovery locates that declaration. [Example descriptor](plugins/models/function.fourier_partial_sum_v1/model.ini) · [Discovery and compatibility with fitting models](docs/api/MATHEMATICAL_PROVIDER_DISCOVERY_v1.md)
2. Describe each operation in the provider manifest (C01). Give it a version, ordered arguments, schema references, units and domain policy, classification, required APIs and execution budget. Name the registered owner and actual dependencies. The Fourier declaration names the construction operation `construct_function`. Its required argument, `recipe`, contains `job_id` for the original Study, `output_dataset_id` for its reconstruction, `retained_order` and `title`. The request schema admits orders from 0 through 32. The scientific owner also checks that the particular fit supports the requested order. [Fourier manifest](plugins/models/function.fourier_partial_sum_v1/provider.json) · [Recipe schema](core/mathematics/runtime/retained_fourier_request_v1.schema.json) · [Declaration and argument checks](docs/api/MATHEMATICAL_PROVIDER_MANIFEST_v1.md)
3. Bind the implementation through the installed runtime. The Fourier entry in `fourier_profiles` pins its profile. The profile pins the rule implementation and its backend manifest. The host verifies the original Study publication and its sources. A family requiring a new rule, schema, notation generator or dispatcher needs a corresponding trusted framework integration. Copying the example IDs or hashes would point at the original implementation. The Fourier Study’s registered Script calls `construct_declared_function` with the provider ID and UTF-8 recipe bytes in a uint8 vector. It passes the returned `function_uint8` to the separate `publish_function` operation. [Runtime catalog](core/mathematics/runtime/catalog.json) · [Fourier profile](plugins/models/function.fourier_partial_sum_v1/profile.json) · [Fourier host](core/python/gxtxt_retained_fourier_host_v1.py) · [Fourier construction and publication Job](plugins/modules/viewer.mathematics_explorer/lib/fourier_function_job.py)

### Check the declaration from a registered Job

Declare `MATHEMATICAL_MODEL_PROVIDER_API_v1` in the Script. These examples check the installed Fourier manifest without fitting data or publishing a Dataset. On a successful call, `manifest_declaration_valid` is true and `mathematical_admission` is false. `manifest_raw_sha256` identifies the exact manifest bytes. [Registered Script binding](core/script_bindings/mathematical_model_provider.py)

**Python**

```python
from gxtxt import gxtxt_api_call

receipt = gxtxt_api_call("MATHEMATICAL_MODEL_PROVIDER_API_v1",
                         "validate_declaration", ["function.fourier_partial_sum_v1"])
print(receipt["provider_id"], receipt["manifest_raw_sha256"])
```

**GNU Octave**

```octave
receipt = gxtxt_api_call('MATHEMATICAL_MODEL_PROVIDER_API_v1', ...
                         'validate_declaration', {'function.fourier_partial_sum_v1'});
disp(receipt.provider_id);
disp(receipt.manifest_raw_sha256);
```

### Qualify the scientific result and its notation

Construct the complete source (C02) from the admitted inputs. Preserve the typed current values, units, coordinate order, domain roles and provenance. For a fitted Function, retain the original fitted state and its precision. For a formal Function, state which evaluations are available and under what policy. Generate the notation (C03), including LaTeX, from the same source. Bind notation elements to the source they represent and verify the correspondence when reading the Function. In the Fourier example, changing a retained coefficient or the phase origin must fail validation against the original fit. [Source identities](core/mathematics/SOURCE_IDENTITIES_v1.md) · [Notation requirements](docs/api/MATHEMATICAL_NOTATION_LAYOUT_v1.md) · [Fourier source verification](core/mathematics/retained_fourier_function_v1.py)

Exercise the new capability through its registered Python and Octave calls. Compare a supported result with an independent scientific reference and test a substantive refusal, such as a sample outside its admitted interval. Publish through the canonical Dataset owner, close the Session, then reopen and inspect the original Function and LaTeX. Verify the recorded revision, units and source identities. When changing an existing provider, retain the exact registered historical contracts for compatible reads. A change in scientific meaning needs its own version and qualification. [Historical read and publication contracts](docs/api/MATHEMATICAL_MODEL_PROVIDER_API_v1.md) · [Reopen and inspect a stored Function](plugins/modules/viewer.mathematics_explorer/docs/STORED_FUNCTIONS.md)

## P011 public API contracts

These are current functional contracts. The owner withdrew the earlier
pre-implementation API inventory requirement. This document makes no temporal
inventory claim. Independent execution and source provenance belong to exact
candidate matrices and the packaged public API Catalog.

Private CORE registered-result and retention observers use the same existing
versioned base64/LF reply envelope for success and failure. A missing or changed
root is refused with its original cause, never initialized by observation.
Cleanup errors supplement the primary failure. This does not change public
callable limits, Script permissions or the ordinary one-shot supervisor protocol.
Retention proofs revalidate every captured root/database physical identity after
the worker batch and after host response handling. An absent or replaced root
refuses the observation; no zero-retention certificate is inferred from it.

| Contract | Surface and ownership |
| --- | --- |
| CURVE_VIEWER_API_v2 | Trusted owning GUI host: nativeReceipt, Plot Dataset discovery, open/add, explicit publishPlot and workspaceSave. Source/Graph/Variant/renderer ownership remains CORE. |
| CURVE_VIEWER_API_v1 | Existing datasetIds Script Bridge heuristic retained. open/add delegate supported canonical bindings. Legacy scene snapshot reports GXTXT CURVE_VIEWER LEGACY_SNAPSHOT_UNAVAILABLE rather than fabricating a different shape. |
| PLOT_DATASET_API_v4 | Existing scientific kind/PlotSpec/Graph/Variant/widget/render/export owners. The eight additive host operations are previewSpecSource, previewSpecExportCommand, previewSpecScene, previewSpecAcquire, previewSpecReceipt, previewSpecCamera, previewSpecControls and previewSpecRelease. Camera actions include Fit/Reset. They reuse the original Native3D host and worker; acquisition does not publish. |
| PLOT_DATASET_API_v4 specEquivalent | Validates complete 2D/3D PlotSpecs and compares canonical object-key order through CORE typed codecs/JSON. The shared plot_xyz_spec shape preserves the former Viewer XYZ encoding through its existing alias. Arrays, values and ownership/source fields remain significant; no publication, mutation or Script grant. |
| CURVE_FIT API | Original public fit operations and numerical semantics retained. GUI-only unchanged Preview reuse requires exact successful receipt, settings/selection/source identity and live canonical bytes; explicit Recompute executes the original solver. |
| UI_FIELD_API_v1 | Additive trusted-host uiFieldFormNote appends read-only prose inside an existing owned contained-scroll form; no input/Apply or Script authority. Existing uiFieldInspectionColumnsFit owns measured table fonts/row heights/column widths. |
| Scientific History | Existing capture/restore/commit and auxiliary channel. Layout/view/tabs use bounded auxiliary state; scientific changes preserve full source/fit/resource receipts and existing backup/Clear guards. |
| Native2D Plot receipt | Existing NATIVE_PLOT_BACKEND_v1/API1 adds requested_axis_limits; widgetReceipt returns existing native requested_limits separately from effective aspect-expanded limits. Workspace restore/persistence uses the request, typed render manifests preserve both. No numeric/aspect algorithm or public C ABI change. |
| Native3D | Existing C ABI, geometry/topology/camera/projection/units and explicit margins retained; automatic figure text-band calculation corrected. Exact exports/build/source receipt included. |
| MCP compatibility | Inert original metadata then actual OCTAVE_SCRIPT_BRIDGE_API_v1/API1, compatible transport2/binarydescriptor2/authorized_direct runtime. Optional capabilities derive from actual API IDs/versions/operation sets, with precise missing-contract diagnostics. |

MCP adapter component0.2.0 and SDK2.3.0 are separate from the GX-TXT framework
patch. Standard MCP initialization negotiates SDK-supported handshake versions;
HTTP headers enforce that transport profile. Public framework capabilities are
then checked independently. Authentication, canonical Session grants, author/run
review, resource leases and original API restrictions remain unchanged.
See integrations/mcp/README.md for exact negotiation and supported profiles.

The public API Catalog is rebuilt by its existing trusted packaging owner using
actual declarations and binding provenance. A catalog entry documents a contract;
it does not grant host, Script Bridge or C++ execution rights. New GUI commands
have no implicit generic Script permissions. Original ORION/SII contracts remain
frozen. Complete public module contracts are adjacent to each module/API owner.

## P011-bis additive candidate contracts

- Direct curve parameter metadata uses `gxtxt.curve_parameter_metadata.v1` from
  the original Numeric curve model owner. CORE captures its optional context,
  validates ID/label/order/axis-role consistency and resolves physical units.
  Existing generic `basis_controls` requests remain valid and unchanged.
- Native Ceres returned-state cost reporting adds an optional atomic three-field
  convention/backend-summary extension. Old all-absent receipts remain valid;
  partial extensions and contradictory conventions are refused. Numeric equations,
  solver options and genuine stopping statuses are retained. Fresh multistart
  selection uses the corrected returned-state robust costs.
- Five pure Fitter result-reading operations use the existing committed reader;
  observational native Workspace reads preserve an owned writer's current view,
  otherwise use committed readers. Mutations retain exclusive writer ownership.
  Query/inverse workflows keep their original temporary Document/Job owners.
- Registered Project retained metadata is optional and includes every exact source
  file and manifest Resource under the original CORE Project verifier. Single-file
  historical model resources remain valid. Independent model-code export retains
  its single-file contract and precisely refuses an incomplete Project export.
- The existing same-account Job EventServer adds one fixed bounded live lease
  predicate for exact original owned processes. It returns no environment strings,
  commands or write capability. Unknown/legacy/same-lease processes remain protected;
  no new generic Script Bridge/MCP grant or scheduler is introduced.

Final frozen runtime validation remains required. Registered computation reuses
the original tracked callable admission and Job, stages the original typed result
as an owned Resource, and imports through the retained parent native writer's
atomic CAS. Read-only resultInfo cannot import or acknowledge. Genuine completion,
Preview import, acceptance and publication remain separate outcomes. Import
failure preserves its primary exception and current draft, retains the actual
artifact before handling acknowledgement, and reports exact native limits.

NATIVE_WORKSPACE_API_v1 advertises optional host_value_transport GXVAL001 with
no Store mutation or Script operations. The separate CORE owned-channel service
is also host-only; actual capability checks preserve the original protected-send,
credential and authentication contracts. See SCRIPT_JOB_API_v1.md for bounds.
