# Mathematical Model Provider API v1

The shared installed Python and Octave Script Bridge registers
`MATHEMATICAL_MODEL_PROVIDER_API_v1`. Three operations validate installed
declarations and complete argument structure. `evaluate_model` additionally
admits the installed retained polynomial profile and delegates evaluation to
the original registered Numeric owner. `construct_function` builds a complete
declared retained-polynomial function with current fixed Parameters and faithful
C03 notation. `publish_function` and `read_function` perform complete semantic
admission through the original Dataset transaction and access owners. These
operations do not fit parameters or infer a model from observations.

`construct_declared_function` uses the installed C01 construction operation for
complete typed AST recipes. It keeps current Parameter values and faithful
notation under the actual original Unit and source/runtime owners, without
activating a Numeric evaluator. `read_dataset_function` chooses the installed
owner from the first canonical carrier capture and performs the same complete
admission; a body provider ID is lookup data, never execution permission.

| Operation | Arguments | Result |
| --- | --- | --- |
| `validate_declaration` | Installed provider ID | Original bounded declaration receipt |
| `prepare_text` | Provider ID, operation ID, UTF-8 named JSON text | Declaration and ordered argument/default structure receipts; at most 32 KiB of text |
| `prepare_arguments` | Provider ID, operation ID, uint8 vector containing UTF-8 named JSON | Same receipts through an original execution-owned binary Resource; at most 16 MiB of input and normalized named JSON |
| `evaluate_model` | Provider ID, uint8 named JSON vector, finite float64 query vector | `{receipt, result}` with guarded installed-state admission and the original Numeric evaluation result |
| `construct_function` | Provider ID, uint8 named JSON vector, `{lower, upper}` declared support, title | `{receipt, function_uint8}` with the complete native GXMF mathematical carrier |
| `construction_context` | Installed declared-construction provider ID | Current inert Unit, provider/binder, operator and recipe-schema declarations; no permission or mathematical admission |
| `construct_declared_function` | Provider ID, uint8 named JSON vector containing `{"recipe": complete_typed_recipe}` | Same native carrier and complete current-source receipt, without numerical evaluation or commit |
| `publish_function` | Provider ID, complete GXMF uint8 vector, logical options | Original committed canonical Dataset receipt |
| `read_function` | Provider ID, canonical Dataset ID | `{receipt, function_uint8}` with automatic complete admission and the original native bytes |
| `read_dataset_function` | Canonical Dataset ID | Same admitted result with original installed owner selection from the exact captured canonical body |
| `inspect_dataset_function` | Canonical Dataset ID | `{receipt, logical_uint8}`: complete typed logical inspection JSON in an original owned uint8 vector, at most 64 MiB |
| `list_algebra_operations` | Installed provider ID | Installed operation descriptors with named operands and classification |
| `apply_algebra_operation` | Provider ID, operation ID, operand structure, title | Native Function carrier and operation receipt |

## Registered Python and Octave workflow

Declare `MATHEMATICAL_MODEL_PROVIDER_API_v1@1:mathematical_model_provider` in the
Script Registry. Add `NUMERIC_API_v1@1` when the selected provider requires
its registered Numeric owner. Use
[the installed Script Bridge coverage manifest](SCRIPT_BRIDGE_REGISTERED_COVERAGE_v2.json)
for the operation names, ordered contracts, source pins and installed provider
declarations. The API and provider declarations identify separate scopes. For
example, `validate_declaration` validates the installed provider declaration,
while `prepare_text` and `prepare_arguments` check the named argument structure.
The corresponding authority, semantic admission and execution flags remain false.
Each subsequent operation applies its own scientific and ownership checks.

These examples use `named_json` containing exactly `{"state": ...}` from a
complete retained polynomial proposal compatible with the currently installed
`polynomial.scaled_binary64_v1` profile. Use a current declared, unfitted
proposal for `2x+1`, with dimensionless input and output and closed support
from −1 to 2. Supply the original owner and dependency fields from that
proposal. The text example requires at most 32 KiB of UTF-8. Larger inputs
within the owned-vector bound can go directly to `prepare_arguments`.
Choose a fresh Dataset ID in the current Session for each run.

```python
import json
import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_api_require

api = "MATHEMATICAL_MODEL_PROVIDER_API_v1"
provider = "polynomial.scaled_binary64_v1"
gxtxt_api_require(api + "@1:mathematical_model_provider")
call = lambda operation, *args: gxtxt_api_call(api, operation, list(args))

# Prepare the same named JSON through both registered transports.
blob = np.frombuffer(named_json.encode("utf-8"), dtype=np.uint8).reshape(-1, 1).copy()
declaration = call("validate_declaration", provider)
prepared = call("prepare_text", provider, "evaluate", named_json)
binary = call("prepare_arguments", provider, "evaluate", blob)
assert declaration["manifest_declaration_valid"]
assert prepared["arguments"]["argument_order"] == ["state"]
assert prepared["arguments"] == binary["arguments"]
assert not binary["arguments"]["execution_authorized"]

# Evaluate ordered dimensionless coordinates, including the repeated endpoint.
points = np.array([2., -1., 0.5, 2., 0.], dtype=np.float64)
sample = call("evaluate_model", provider, blob, points)
np.testing.assert_array_equal(sample["result"]["yq"].ravel(), [5, -1, 2, 5, 1])
assert sample["receipt"]["registered_execution_performed"]

domain = {"lower": {"kind": "integer", "decimal": "-1"},
          "upper": {"kind": "integer", "decimal": "2"}}
constructed = call("construct_function", provider, blob, domain, "Declared polynomial")
saved = call("publish_function", provider, constructed["function_uint8"],
             {"dataset_id": "retained_polynomial_example"})
reopened = call("read_function", provider, saved["dataset_id"])
assert reopened["receipt"]["mathematical_dataset_admission"]

# Read and display the stored definition through the original logical projection.
inspected = call("inspect_dataset_function", saved["dataset_id"])
logical = json.loads(inspected["logical_uint8"].tobytes(order="F"))["logical_source"]
print(logical["notation"]["latex"]["inline"])
```

```octave
api = 'MATHEMATICAL_MODEL_PROVIDER_API_v1';
provider = 'polynomial.scaled_binary64_v1';
gxtxt_api_require({[api '@1:mathematical_model_provider']});

% Prepare the same named JSON through both registered transports.
blob = uint8(unicode2native(named_json, 'UTF-8')(:));
declaration = gxtxt_api_call(api, 'validate_declaration', {provider});
prepared = gxtxt_api_call(api, 'prepare_text', {provider, 'evaluate', named_json});
binary = gxtxt_api_call(api, 'prepare_arguments', {provider, 'evaluate', blob});
assert(declaration.manifest_declaration_valid);
assert(isequal(prepared.arguments.argument_order(:), {'state'}));
assert(isequal(prepared.arguments, binary.arguments));
assert(!binary.arguments.execution_authorized);

% Evaluate ordered dimensionless coordinates, including the repeated endpoint.
points = [2; -1; 0.5; 2; 0];
sample = gxtxt_api_call(api, 'evaluate_model', {provider, blob, points});
assert(isequal(sample.result.yq(:), [5; -1; 2; 5; 1]));
assert(sample.receipt.registered_execution_performed);

domain = struct('lower', struct('kind', 'integer', 'decimal', '-1'), ...
                'upper', struct('kind', 'integer', 'decimal', '2'));
constructed = gxtxt_api_call(api, 'construct_function', ...
    {provider, blob, domain, 'Declared polynomial'});
saved = gxtxt_api_call(api, 'publish_function', ...
    {provider, constructed.function_uint8, struct('dataset_id', 'retained_polynomial_example')});
reopened = gxtxt_api_call(api, 'read_function', {provider, saved.dataset_id});
assert(reopened.receipt.mathematical_dataset_admission);

% Read and display the stored definition through the original logical projection.
inspected = gxtxt_api_call(api, 'inspect_dataset_function', {saved.dataset_id});
logical = jsondecode(native2unicode(inspected.logical_uint8(:).', 'UTF-8')).logical_source;
disp(logical.notation.latex.inline);
```

Construction returns an execution-owned uint8 carrier. Publication commits a
binary `mathematical.function` Dataset through the original Dataset owner.
Explicit read with `read_function` checks the requested provider and returns
the complete carrier. Use `read_dataset_function` when the canonical Dataset
must select its own installed provider. Inspection exposes the complete typed
symbols, current Parameters, domain and C03 notation for reporting.
Check `projection_only` and `evaluation_performed` before interpreting a
logical inspection result. LaTeX is inert notation for the approved presentation
owner. For numerical sampling use a separately advertised evaluation operation.

A required `state` set to null refuses with
`GXTXT:MathematicalProvider:ArgumentNull`. Invalid Bridge vector dtype or query
shape refuses with `GXTXT:ScriptBridge:InvalidArguments`. A corrupt carrier
refuses with `GXTXT:MathematicalProvider:Carrier` before publication. The current
Session uses its ordinary publication capability and logical Dataset options.

To publish directly from a saved Mathematics Explorer Workspace, Python and
Octave Jobs can call `MATHEMATICS_EXPLORER_API_v1/publishFunctionDataset` with
the original `functionSourceReference` and a new Dataset ID. Declare
`MATHEMATICS_EXPLORER_API_v1`, `MATHEMATICAL_MODEL_PROVIDER_API_v1`,
`NUMERIC_API_v1` and `CANONICAL_DATASET_API_v2`. The operation constructs and
publishes the exact saved declaration under the original Function providers.
The publication transaction rechecks the saved Workspace generation, revision
and digest before committing. The receipt identifies the canonical Dataset.

Publication options are limited to `dataset_id`, `label`, `dataset_namespace`,
`replace_owned` and `expected_revision`. Omit the ID to use the original CORE ID
generator. Replacement requires `replace_owned=true` and the full original
revision returned by `read_function`; it retains the same producer, namespace
write policy and canonical payload path. There is no implicit retry or overwrite
of another producer's Dataset. Successful publication belongs to the authentic
Script Job producer, using its original capability and namespace policy.

Publication and read operations decode the exact native GXMF carrier, run the original managed
argument proof for the selected current source contract, and check the complete C02/C03 in
the actual off-Tk Host against its actual original Unit authority. Current
Parameters, definition, domains, unfitted status, provenance and regenerated
notation must agree; a historical constructor receipt is not permission. The
fixed normal-bootstrap content provider binds the exact bytes, source/profile,
Unit context, Session incarnation and first target revision. Publication also
binds the original plan, writer and reserved staging identity. Final callback
and precommit checks use the same baseline without yielding or starting another
worker inside the Dataset transaction. The canonical representation is binary
`mathematical.function`, not a numeric table with fabricated Variables.

A read captures the canonical descriptor and exact payload under the original
short Dataset authority before managed semantic preparation. It then uses the
original AccessOpen/ReadObject/Close lifecycle under its read-only preparation,
rechecking the first full revision through result encoding. It acquires no
writer capability. The result receipt records `dataset_id`, `dataset_revision`,
`mathematical_dataset_admission=true`, and
`registered_execution_performed=false`. No evaluator runs during admission.

Each public operation retains the original monotonic validation deadline.
Late reads are refused; an already committed publication returns its original
commit receipt rather than retroactively aborting a successful transaction.
Cleanup can exceed the validation budget. The current scientific admission
retained-polynomial profile retains the constructor's installed Numeric `polynomial_fit`, configured
Octave/backend and complete source dependencies even though admission does not
invoke numerical evaluation. This is an explicit installed-profile dependency.
The declared AST profile has its own actual original Host source/runtime closure
and does not manufacture a retained state or Numeric delegate to meet that
dependency. The fixed GUI read service exposes only `read_dataset_function`;
construction, publication and numerical operations remain unavailable to that
read-only service.

Canonical `read_function`, `read_dataset_function` and logical inspection may
admit an exact historical definition contract explicitly registered in the
currently installed Model package. The fixed `same-scientific-sources.v1`
relation requires identical scientific sources, schema/operator registrations,
operation declarations, budgets, notation and profile meaning. Only the named
Host/backend references may differ. Historical raw provider/profile/backend
and catalog bytes remain immutable and digest-addressed; they are data, never
executed as a historical runtime. Unknown contracts or changed scientific
meaning refuse. The complete stored binding, embedded retained-state profile,
owner/dependencies, provenance, C03 notation and source projections are checked
against that single historical contract without rewriting the carrier.

The original Host and managed worker independently select the same contract.
Current installed source, runtime, Unit, registration, Resource, deadline and
full Dataset-revision guards remain mandatory and separate. The ordinary
`profile_sha256` receipt identifies the current runtime profile. An admitted
historical read additionally reports `read_contract` with exact historical
manifest/profile/backend/catalog digests, `historical_definition_contract_checked`
and `current_runtime_separately_checked`. This grants no construction,
publication, fitting or numerical-execution compatibility. Those operations
continue to require their existing exact current contracts.

`inspect_dataset_function` performs the same original canonical read and complete
source admission once, under its own registered operation. It keeps that read's
first full revision, source, provider/profile, Unit and execution Resource guards
through the actual logical-result encoding and cleanup. Existing read operations
retain exactly their original `{receipt, function_uint8}` result.

Decode `logical_uint8` as UTF-8 JSON with schema
`gxtxt.function.logical_inspection.v1`. `source_binding` preserves the original
Dataset ID/full revision, carrier digest/count, provider/profile, Unit fingerprint
and definition/metadata/view projection identities. `unit_context_sha256` identifies
the live Unit Registry checked during the read. When the reader authenticates a
different original registry, both the outer receipt and `source_binding` also carry
`source_unit_context_sha256`, equal to the fingerprint in the complete stored
`logical_source.unit_context`. A historical read with the same Unit context uses
the single shared fingerprint. `logical_source` contains the
same complete admitted C02/C03 records, including ordered symbols, Constants,
current Parameters, definition/binders, domain roles, finite policies, convergence
qualifications, inference, metadata, provenance, notation and presentation.
No numeric rows or sampled values are invented.

For a stored piecewise Function, evaluation and Graph interval planning use
the Unit authority authenticated for that Function. The evaluation Dataset
and execution receipt carry the same active `unit_context_sha256` as the read.
When the read also identifies a distinct `source_unit_context_sha256`, both
values accompany the samples and persist in the provenance of each Graph
series Dataset.

`resolved_values` adds source-linked current Parameter and Constant values.
Retained Parameters resolve their actual typed state/path/block/index; AST
Parameters use their current value, not a Symbol's declared default. Boolean
Constants remain Boolean. Exact scalar bits/rationals are preserved; an optional
`exact_real_view` has decimal-string numerator/denominator and a separate IEEE
negative-zero flag. Unsupported or over-budget readable conversions have an
explicit unavailable reason, leaving the original typed value unchanged.

The outer receipt adds `logical_schema`, `logical_sha256`, `logical_byte_count`,
`projection_only=true` and `evaluation_performed=false`. The original admitted
read's `mathematical_dataset_admission=true` remains its own authority; the
projection grants no new scientific, execution, publication or editor capability.
`capability_status.separate_registered_operations` exposes only the actual
current installed provider declaration, including for stored Fourier Functions.
The source's original provider manifest remains identified in `logical_source`.
Each operation must still perform its original
independent admission; inspection does not prove convergence, evaluate a model,
fit parameters or activate a missing capability. Python and Octave use the same
operation and original managed binary transport.

The initial declared AST construction contract supports current real/integer
scalar and Boolean declarations, scalar Constants and fixed current Parameter2
values, finite sums, formal series with UNKNOWN convergence, explicit finite
prefixes, piecewise sources and Cartesian scalar fields under its explicit
dimensionless Unit profile. The recipe uses the existing typed C02 properties
and exact registered operator pins. It contains all five distinct domain slots,
declared source precision, finite policies, scientific assumptions and metadata;
it contains no imported Unit authority, provider permission, old C02 identity,
provenance receipt or cached notation. The Host generates those current owners
and identities and requires actual Unit references to match its own capture.
Formal relations, physical/complex profiles, indexed coefficient components,
fitted inference and convergence proofs remain unavailable until their actual
semantic owners are implemented. A source constructor does not evaluate a sum
or infer convergence from a finite prefix.

Python and Octave clients can call `construction_context` to obtain current
original Unit references, the exact provider/binder binding and supported
operator schema pins before assembling typed recipe data. No private Tcl call,
local registry reconstruction or installation pathname is required. The result
is a snapshot, not a lease or capability: a changed Unit registry, provider,
operator catalog, recipe or source owner causes later construction to refuse.
The metadata result retains its actual original Host owner through encoding.

`construct_function` is a fixed CORE construction operation. Its named JSON is
exactly `{"state": complete_retained_state}`. The installed provider retains its
single original Numeric `evaluate` operation; construction does not pretend to
execute that numerical operation. `lower` and `upper` use the registered exact
scalar-value representation and must describe a finite ordered closed interval.
The title is a nonempty string of at most256 Unicode scalars. The initial profile
supports dimensionless x and y, degree0..63 and declared, unfitted model state.

Construction reuses the original managed state proof, actual current Unit
Registry context and held installed source/backend lifetime. The complete C02
contains the original seven-field state, current scaled coefficients and
normalization as fixed retained Parameters, exact affine consistency, declared
definition/admitted/requested support and explicitly absent training/inference.
Fresh C03 nodes and safe LaTeX show every term. Derived powers select the
definition root with actual degree and current coefficient-ordinal contexts.
The current source, Parameters, Units, domains and full regenerated notation
are checked together; an edited cached formula is not accepted.

The `UUID:retained-state` provenance reference resolves only within its checked
C02 owner. Full validation and exact owner/revision/canonical digest equality
precede a copy of the embedded model state. It is not an external installed
provider lookup or an access capability. The separate C01 provider reference
keeps its original installed declaration owner.

The complete function returns through the original owned uint8 Resource codec,
using the existing native GXMF header/hash/canonical-body format. The trusted
post-encoding check verifies the actual descriptor, dtype, shape, byte count,
bytes, receipt and current source/Unit lifetime. No bulk object enters the
bounded control channel. One original monotonic30-second deadline includes
managed state admission, construction and wire checks. The construction receipt
reports `registered_execution_performed=false`,
`mathematical_dataset_admission=false` and
`execution_or_publication_authority=false`. A successful construction grants no
writer, callback, path, namespace or Dataset transaction authority.

For example, Python passes `numpy.frombuffer(json_bytes, dtype=numpy.uint8)`;
Octave passes a row or column `uint8` vector containing the exact UTF-8 bytes.
The ordinary Bridge transports large arrays using its existing owned buffers.
Small inline vectors are placed in an original execution-scoped buffer. Neither
language supplies a path, reader token, callback, runtime profile, schema
registry or Unit declaration. A matrix, wrong dtype, empty vector or oversized
input refuses. No numerical casting or Fortran-order reinterpretation occurs.

The host retains the original validated buffer descriptor while the existing
managed mathematical worker runs. Only bounded file identity and digest fields
cross the 64 KiB control channel; bulk JSON is never Base64-expanded there.
The child reads and hashes the held source before and after validation. The
parent verifies both held and named buffer identity after the managed worker
has drained. This is content/lifetime validation, not a lock against another
writer. A changed, unavailable or retired original Resource cannot yield an
accepted result. Execution ownership is independent of a Document: no dummy
Document, Workspace, Session or scientific Unit is created for structure.

The worker retains its original installed provider/descriptor/manifest/schema
and code/runtime source fences, eight-request limit, 512 MiB address-space
limit, CPU and wall-time bounds, process-group ownership and cancellation.
The existing small-text, declaration-only and Document Resource routes retain
their contracts. Native JSON and combined normalized-value/depth/size limits
remain in force; a large transport does not relax a schema or argument budget.

Both receipts bind the exact original provider, manifest, schema snapshot,
operation/version, raw request, normalized named object, ordered arguments and
applied defaults. Boolean scope fields are real booleans in both languages.
`argument_structure_valid` does not admit a scientific value. Registered owner
authority, argument semantics, execution authorization, provider admission and
mathematical admission remain false. A retained recipe's initial value is not
a current fitted parameter. No result contains bulk source/default values or a
transferable local filename.

Bridge type/count errors use `GXTXT:ScriptBridge:InvalidArguments`.
Original bounded worker refusals use `GXTXT:MathematicalProvider:<category>`;
for example `ArgumentInput`, `ArgumentNull`, `SourceChanged` or `Unavailable`.
No fallback provider, guessed formula, implicit Save or mutation retry occurs.
Actual installed scientific provider/rule/delegate/source/Unit/parameter,
faithful notation and function-Dataset publication admission remains required.

For `evaluate_model`, the named JSON contains exactly `state`, holding the
complete original retained-state carrier. The currently installed profile is
`polynomial.scaled_binary64_v1`, version 1.0.0, with degree 0 through 63,
dimensionless quantities and the declared exact affine-consistency subset.
The state must name the actual installed owner, dependency versions and profile
digest. A historical proposed carrier is refused; no source is silently
relabelled, repaired or refitted. Public function-instance construction and
publication are not supplied by this operation.

Queries are a row or column float64 vector of 1 through 4,096 finite values;
Python also accepts a one-dimensional array. A matrix, wrong dtype, empty
vector or nonfinite value refuses before scientific execution. Query order
and duplicates are preserved. The result retains the original Numeric
`xq`, `yq`, `degree` and `derivative_order` fields. Private child-runtime data
does not appear in those values or the public Numeric type/shape sidecars.
For a single query, the original codec returns scalar `xq` and `yq`; multiple
queries return the original numeric arrays. The provider preserves this
representation and checks exact query count and coordinate correspondence.
The original Bridge real numeric scalar also represents one query, as required
by Octave's ordinary 1×1 encoding. It is retained without an additional numeric
cast. That scalar armor does not record its originating floating dtype;
integer and logical scalar armor remain distinct and are refused.

The Host holds the original argument Resource and complete original Unit
context, verifies installed package contents and the actually loaded Python
owners, and invokes `NUMERIC_API_v1/polynomial_evaluate` through the original
registered dispatcher. The original Numeric runner performs its ordinary
evaluation. Its fixed private guard observes the actual Octave child
executable, executable library mappings and resolved/executed function sources
before and after that operation. These are boundary observations, not
continuous tracing; profiler name resolution is qualified accordingly.

The final receipt binds the installed state/profile/backend, raw arguments,
query vector, original Unit context, child observations and Host observations.
`profile_state_semantics_admitted`,
`source_backend_and_unit_authority_checked` and
`registered_execution_performed` are true only after those checks succeed.
`mathematical_dataset_admission` remains false. Exact coefficient consistency
does not promise exact floating-point evaluation, statistical validity or
global error bounds. No fitting or uncertainty analysis occurs.

The installed declaration's wall-time budget bounds the complete guarded
operation. One Host monotonic deadline includes input admission, managed state
validation, original Numeric execution, authority rechecks and wire validation.
The original CORE Parallel launcher establishes the Numeric child's own group
and execs the same original Octave command. CORE's managed request owner applies
the remaining timeout, cancellation, escalation and drain. Late results are
refused with `GXTXT:MathematicalProvider:BudgetExceeded`; cancellation and
cleanup can extend completion beyond the declared execution deadline. The
current backend profile is Linux-specific. Legacy Numeric calls retain their
ordinary execution path.


### Retained polynomial addition

The polynomial model advertises `gxtxt.polynomial.add.v1`. Select two canonical
Function Dataset IDs in the `left` and `right` fields of the operand structure.
The result has a new Function identity, both source revisions and fresh LaTeX.
Addition uses the common closed portions of the definition, admitted and
requested domains. The initial profile supports dimensionless retained
polynomials. The scientific source remains binary64. The operation requires
exactly representable physical coefficients. It retains a shared scaled basis when
its sum is also representable and otherwise uses the exact physical basis. Each
canonical operand read and the output stage has its original maximum 30-second
budget. The combined operation allows up to 90 seconds and rechecks both source
revisions and payloads under the same Dataset Authority before returning.

The returned carrier is a proposed scientific result. The operation leaves
the two input Datasets and the canonical Dataset Registry unchanged.

## Evaluate a stored Function

The receipt from `read_dataset_function` exposes `sample_evaluation_available` for the admitted Dataset and its current provider. The evaluation call rechecks the stored permission, current registration, declared domain and active Units.

Call `evaluate_dataset_function(dataset_id, query_values)` from a managed Python or Octave Job. Pass a canonical Dataset ID and a nonempty vector of finite binary64 coordinates in the Function's input Unit. Coordinates can repeat. The retained scaled polynomial uses its complete saved state and its declared support. The Function's evaluation policy must allow numerical execution.

The result contains `dataset` with the portable Dataset revision, Function instance, scientific revision, source fingerprints and Units. The `evaluation` member carries the numerical actor's own `receipt` and `result`. For the retained polynomial, the original `xq` and `yq` appear under `evaluation.result`. The source and Unit guards remain held while the result is encoded. An unsupported source, out-of-domain query, stale revision or failed worker is reported to the caller.

A stored polynomial created by an earlier version retains its original profile and state bytes. GX-TXT compares its archived numerical actor, resolved functions and runtime with the installed actor before execution. The Dataset receipt identifies both profiles and the compatibility decision. Raw `evaluate_model` continues to require its current profile.

### Sampling a finite polynomial sum

Version 1.1.0 of `function.finite_sum_v1` accepts a declared source with `evaluation_policy.operations = ["evaluate"]`, `precision_intent = "binary64"` and the registered ordered reduction. Set the source's term, coordinate, work, storage and time allowances for the intended evaluation. Publish the constructed carrier through `publish_function`. Use its canonical Dataset ID with `evaluate_dataset_function` in Python or Octave. The Dataset's original domain, Units, index set and visit order determine the calculation.

The finite result contains ordered coordinates in `xq` and values in `values`. `coordinate_unit` and `unit` identify their Units. `column_indices` and `visit_indices` retain the declared columns and traversal. Each `absolute_addition_roundoff_bound` applies to the ordered addition of delivered terms before final Unit conversion. Its Unit is `bound_unit`, the summand Unit. For example, a value can be returned in mV and its addition bound in V. The result also reports the pre-conversion sum in `summed_terms`, the number of terms, the coordinate count, primitive work and reserved numeric bytes.

An earlier notation-only finite source keeps its original declaration and permitted operations. A source that explicitly permits evaluation still requires its admitted numerical actor when sampled. Reading a stored formula uses its original constructor, Unit and notation checks.

### Fixed static 6BX7-GT Function

The installed provider `function.koren_static_6bx7_v1` accepts a declared Function recipe containing `title` and `allow_sampling`. It retains the exact five published frozen coefficients, the original Koren evaluator and SPICE-adapter identities, and the convex hull of the 439-row packaged training reference. Construction and canonical Dataset publication use the existing Function operations. `read_dataset_function` selects this provider automatically from the held canonical carrier and reports `static_triode_sampling_available`.

`sample_static_triode_dataset(dataset_id, request)` accepts the exact ordered coordinate IDs `vak`, `vgk`, Units `V`, `V`, and an N-by-2 binary64 `points_xy` matrix. It returns the ordered binary64 current column in `mA`, the original coordinate matrix, and an N-by-1 `inside_training_hull` column with values 1 and 0. The stored budget admits up to 2,048 points inside the original closed coordinate envelope. A flag of 0 identifies extrapolation within that envelope without an accuracy claim. Shape, revision, source profile, evaluator, Units and exact sample receipts stay bound to the original canonical Function. The operation supports static current evaluation with the fixed coefficients. Derivative, refit, parameter variation, grid current, capacitance and dynamic operation are outside this profile.

#### Study static Koren parameters

Call `study_static_triode_parameters(dataset_id, request)` on a canonical fixed Koren Function that admits binary64 sampling. A canonical read reports `static_triode_parameter_study_available` separately from fixed-current sampling. Declare `MATHEMATICAL_MODEL_PROVIDER_API_v1@1` and have the registered Numeric provider enabled.

Supply the same ordered `coordinate_ids` (`vak`, `vgk`), `coordinate_units` (`V`, `V`), and N-by-2 binary64 `points_xy`. Set `study` to one of:

- `{kind: local_sensitivity}` to request an ordered nominal column and pairs of perturbations for `mu`, `Kp`, `Kvb`, `Kg1`, and `Ex`. The step sequence is 0.001, 0.0005, and 0.00025 relative to each frozen coefficient.
- `{kind: sweep, parameter_id: Kp, values: ...}` to request a nominal column and 1–128 binary64 values for one named coefficient. Values may be a scalar or an ordered row or column, with repetitions retained. Values must lie within the original coefficient descriptor's range.

All probes hold the supplied electrode voltages fixed and use the original static evaluator. The result binds the original Dataset and source revision, the ordered coefficient matrix, point and hull arrays, current in mA, and binary resolution flags to the checked Numeric receipt. Local sensitivity also gives the numerical Jacobian in mA per native coefficient unit, dimensionless elasticity, refinement differences, and derivative resolution flags. A missing derivative is reported as NaN with its corresponding resolution flag clear. The total number of physical point-by-coefficient probes, including the nominal and refinement probes, counts against the stored sample, work, byte and deadline budgets.

This caller-requested Study returns derived probes. Publication, refitting, parameter edits to the carrier, accuracy claims for extrapolation, and changes to the original canonical evaluation are outside its authority.

## Formal transform of a finite rectangular pulse

The installed provider `function.laplace_rectangular_pulse_v1` constructs the unilateral Laplace transform of a pulse of amplitude \(A\) on \([0,T]\), zero elsewhere. The integral is \(F(s)=\int_0^T A\exp(-st)\,dt\). For finite \(T>0\) it converges for every complex \(s\), including zero, where \(F(0)=AT\). The integration variable is time in seconds. The transform coordinate has units of reciprocal seconds and the transform carries signal units multiplied by seconds.

Call `construct_declared_function` with the provider ID and a uint8 column containing UTF-8 JSON. Pass a `recipe` with `title`, `signal_unit`, `amplitude` and `duration_s`. The last two fields each carry a binary64 scalar as an object with `kind` equal to `binary64` and `bits` equal to the 16 lowercase hex digits of its IEEE 754 representation, most significant byte first. For example, 2 V for 0.25 s uses `4000000000000000` and `3fd0000000000000`. Choose a registered linear signal unit. The constructor verifies both the units and the finite positive duration.

Use `publish_function` with the returned carrier to create a canonical Function Dataset. Both scripting languages can reopen it with `read_dataset_function` and inspect its notation and scientific declarations with `inspect_dataset_function`. The provider returns a formal integral. For sampled values of the supported step, exponential, damped sine and damped cosine, use the separate Numeric `laplace_causal_pair` operation.


### Publish an accepted polynomial fit from a registered Script

Obtain the committed result reference from Curve Fitter through
`DATASET_CURVE_FIT_API_v1.result_reference`. Declare that API and
`MATHEMATICAL_MODEL_PROVIDER_API_v1` in the Script Registry. Both managed Python
and GNU Octave use the same registered operations.

Pass provider `function.accepted_polynomial_v1` and a UTF-8 uint8 recipe
`{"recipe":{"reference":<fit result reference>,"title":"Accepted fit"}}` to
`construct_declared_function`. Retain its native carrier in the original script
execution. Call `publish_function` with that provider, carrier and normal logical
Dataset publication options. The original Curve Fitter verifies the committed
fit and measurement source at construction and again during publication. The
Script supplies neither fit coefficients nor observed-fit provenance.

Use `read_dataset_function` to reopen the published Function through the
existing retained read authority. It reads the published provenance as
historical evidence and does not rerun the fit.

`evaluate_dataset_function` accepts finite coordinates in the retained fit's
independent-axis unit. In `reply.evaluation.result`, `xq` holds these coordinates
and `yq` holds the fitted response. Both are N×1 arrays. Read
`coordinate_unit`, `unit` and `orientation` alongside them. The two columns
of `physical_points` always follow the source Dataset's X, Y order. For a
reverse fit (`x_of_y`), the first column holds the response and the second
holds the supplied coordinate.

`reply.dataset` identifies the Dataset. The `reply.evaluation.receipt` includes the training and evaluation intervals. Both include
their endpoints. Each `is_extrapolated` flag identifies a query outside the
training interval. A query outside the evaluation interval refuses the request.
For example, a reverse fit trained on 0–1 V with an evaluation interval of
−1–2 V accepts 1.5 V and marks the resulting point as extrapolated.

### Analytical tangents of an accepted fit

`evaluate_dataset_function_tangent(dataset_id, query_values)` returns the fitted response and its derivative with respect to the stored fit’s independent coordinate. It supports accepted linear and polynomial Functions. Supply one to 4,096 finite binary64 coordinates in the original predictor unit. The results follow your input order, including repeated coordinates.

Each row of `reply.evaluation.result.model_tangents` corresponds to the same row of `xq`, `yq`, `physical_points` and `is_extrapolated`. The tangent’s unit is the original `tangent_unit.numerator` divided by `tangent_unit.denominator`. Prefixes retain their scales. For a voltage fit against time the quantity is dV/dt. A reverse calibration of time against voltage returns dt/dV. A horizontal fitted response has a valid zero tangent.

The registered Numeric model query evaluates the analytical derivative of the saved polynomial with its original scaling and translations. The receipt identifies the saved model, registered actor, query coordinates, tangent method and binary64 result digest. The original training flags and evaluation bounds apply at each individual point. A request for a different provider, coordinates outside the evaluation interval or a nonfinite fitted-response derivative fails explicitly.

### Ordinary first derivatives of bounded piecewise polynomials

`evaluate_dataset_function_derivative(dataset_id, query_values)` reads an authenticated piecewise Function from a canonical Dataset. Its immutable binary64 evaluation policy must declare `operations = ["evaluate", "ordinary_first_derivative"]`. Historical value-only Functions keep their original permissions. Discover availability in the canonical read receipt under `ordinary_first_derivative_available`. Supply 1–4096 finite coordinates within the source's declared work and storage allowances.

The ordered result distinguishes evaluated derivatives, discontinuities, unequal one-sided slopes, endpoints without a two-sided definition neighborhood, coordinates outside the requested domains, and unsupported branch expressions. Only evaluated rows contain a derivative value. At a junction, the point value and both side limits must agree and both polynomial slopes must agree. The current provider requires dimensionless scalar coordinates and responses. Each evaluated row includes the original branch and a comparison with the rounded exact reference. The receipt identifies the registered polynomial runtime, query digest and original Unit authority. An all-undefined request can complete with no numerical execution. The accepted-fit tangent API retains its separate fitted-model semantics.

## Bounded study of an accepted Curve Fitter polynomial

Call `study_accepted_polynomial(dataset_id, request)` from a registered Python
or GNU Octave Session Script Job requiring `MATHEMATICAL_MODEL_PROVIDER_API_v1@1`
and `NUMERIC_API_v1@1`. Choose an admitted accepted polynomial Function Dataset.

Python:
```python
from gxtxt import gxtxt_api_call

request = dict(mode="roots", minimum=0.0, maximum=10.0, coordinate_unit="s")
result = gxtxt_api_call("MATHEMATICAL_MODEL_PROVIDER_API_v1",
                        "study_accepted_polynomial", [dataset_id, request])
print(result["status"], result["candidates"])
```

GNU Octave:
```octave
request = struct('mode','extrema','minimum',0.0,'maximum',10.0,'coordinate_unit','s');
result = gxtxt_api_call('MATHEMATICAL_MODEL_PROVIDER_API_v1',
                        'study_accepted_polynomial',{dataset_id,request});
disp(result.status);
disp(result.candidates);
```

The closed bounds must be finite, increasing, and inside the stored admitted
interval. Enter the original predictor Unit. Optional `x_tolerance` and
`response_tolerance` default to 1e−9 in the corresponding physical Units.
Supply `expected_dataset_revision` from the public Function read receipt when
the operation must remain bound to a particular selection.

The result records original predictor and response Units, evaluated endpoint and
candidate values, training extrapolation flags, scientific identity, source and
actor receipts, and the bounded solver's status and evaluation count. The
original Fitter response is checked at every candidate. Roots include an
original residual check. Extrema include the original model tangent and tangent
Units. Finite sampling can miss roots or extrema and establishes neither
multiplicity nor completeness. The operation makes no fit or Dataset changes.

Set `mode` to `integral` for a signed estimate of the fitted response integrated
over the original predictor. Use the same bounds and optional revision.
Root and extrema tolerance fields are unavailable in this mode. The original
Numeric trapezoidal rule integrates 513 original-model samples on the closed
interval and repeats on the nested 257-point grid. The result's `integral`
records the fine and coarse estimates, the observed absolute difference, the
fine-grid count outside the fit training interval and the authoritative
homogeneous Unit product. The difference provides neither an error bound nor
fit uncertainty. Absolute affine Units require an explicit physical
transformation. `quadrature` identifies the registered Numeric owners, and
`evaluation_receipt` binds the retained model and input/output sample digests.

### Shape of a stored fit

Choose **Study a fitted polynomial…** in Mathematics Explorer, then select
`shape`. The Study Job retains the signed second derivative, original fitted
response and training flags for 129 ordered coordinates in its report. Enter a
closed interval in the original predictor Unit within the admitted domain.
The original Numeric order-two polynomial evaluator differentiates the saved
fit, including its original normalization and predictor translation.
The response translation is a constant and has zero derivative.

The same Study is callable from a registered Session Job. For example, given a
stored voltage fit on an admitted interval from 0 to 2 seconds:

```python
request = dict(mode="shape", minimum=0.0, maximum=2.0, coordinate_unit="s")
result = gxtxt_api_call("MATHEMATICAL_MODEL_PROVIDER_API_v1",
                        "study_accepted_polynomial", [dataset_id, request])
print(result["second_derivative_unit"], result["candidates"], result["curvature"])
```

The signed samples are in the original fitted response Unit per squared
predictor Unit, such as V/s². The Unit record gives both original Unit identifiers
and their dimension key. Each inflection candidate interval carries opposite
sampled second-derivative signs and a training extrapolation flag. An isolated
zero or a sequence of sampled zeros without opposite signs does not produce a
candidate. The finite grid provides neither an exact inflection coordinate nor
a completeness guarantee.

For a fit with two canonical Unit `1` axes, select **Equal-scale Euclidean
metric** or add `metric="equal_scale_euclidean"` to the request. The Study then
adds first-derivative samples and unsigned graph curvature
`abs(f″)/(1 + f′²)^(3/2)`, using the analytic derivatives of the same fit.
`curvature.status` is `unavailable` with a reason when the explicit metric or
its required axes are absent. Physical second-derivative samples remain
available in their own Units. An unknown metric, wrong predictor Unit, stale
expected Dataset revision or interval outside the admitted domain is refused.


## Bounded intersection of two accepted Curve Fitter polynomials

Call `study_accepted_polynomial_intersections(left_dataset_id, right_dataset_id,
request)` from a Python or GNU Octave Session Script Job requiring
`MATHEMATICAL_MODEL_PROVIDER_API_v1@1` and `NUMERIC_API_v1@1`. Select two
distinct canonical accepted polynomial Function Datasets. Use the left fit's
original predictor Unit and explicit finite increasing `minimum` and
`maximum` inside the common admitted interval. Take optional
`expected_left_revision` and `expected_right_revision` from each original
public Function read receipt. Optional `x_tolerance` and
`response_tolerance` remain in the left predictor and response Units.

The same stored Unit context and predictor/response orientation are required.
The original Unit Registry supplies compatible positive proportional scales.
The solver uses one common coordinate frame and each original polynomial
basis. Both fits are reevaluated through their canonical owners at every
reported candidate and endpoint. The result includes original source and actor
receipts, both ordinates in the common response Unit, the original right
ordinate, residual qualification and separate training extrapolation flags.

The bounded solver's empty and indeterminate statuses are preserved. An
identical recorded evaluation basis is identified separately from a near-zero
sampled difference. Neither gives isolated roots. Sampling cannot prove
completeness or multiplicity. No fit or Dataset is created or saved.
