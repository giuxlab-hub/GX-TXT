# Complete binary Dataset objects

Dataset Publication API v2 supports a `complete_object` writer capability.
Canonical Dataset API v2 supports `read_object`. These extend the original
provider registries and transaction; numeric Variable writes retain their
existing CSV/HDF5 paths. A complete object has no dummy dimensions or Variables.
Its Registry record uses `representation_kind=complete_object`, binary storage,
an exact byte count, its installed format/media identity and whole-file SHA256.
Variable Schema v2/v3 inspection returns an empty list without rewriting the
object as a table. Unknown row/sample counts remain `-1`.

Trusted installed code registers an owner with:

```tcl
::GX::datasetBinaryObjectProviderRegister provider_id \
    {contract CONTRACT extension .EXT format FORMAT media_type TYPE} \
    admission_command_prefix max_bytes
```

The command prefix is installed code authority, supplied through the original
provider registry. Source objects and Script arguments cannot register it.
This infrastructure registers no mathematical provider by itself. In
particular, requesting `mathematical.function` with a numeric writer refuses.
A future installed mathematical owner must implement the complete current
provider, source, types/Units/domains, parameter/retained/inference and faithful
notation admission requirements before it can publish such a Dataset.

The owner selects an exact contract, extension, format, media type and byte
budget (1 through 16 MiB plus the 64-byte carrier header). Its admission command
receives `phase bytes context previous_receipt`, where phase is `admit` or
`recheck`. This is a trusted CORE callback contract, not a public Script callback
facility. Context comes from the original publication plan or captured canonical
read descriptor. The callback must refuse absent or stale source permissions,
implementation/dependency/Unit context and any content-specific admission.

The bounded receipt contains exactly `metadata` and `authority`. Metadata
requires `object_schema_id`; optional source definition, metadata and view SHA256
identities and `source_projection_id` retain their existing owner semantics.
Only these fields may enter the Registry. Authority stays private and must be
rechecked against current original owners. A recheck must return the same receipt
or refuse. This transport contract does not turn identity equality into
mathematical or execution permission.

CORE callers use the existing Prepare/OpenWriter lifecycle, request the
`complete_object` capability, then call `datasetPublicationV2WriteObject writer
bytes` and the original Finalize or Abort. The managed adapter
`datasetPublicationV2WriteObjectResource writer values` accepts only a delegated
uint8 Resource in the current original execution scope; there is no numeric
conversion, user path, text JSON bulk reply or Document/Workspace allocation for
algebra bytes. Public Python/Octave operation wiring and final coverage/policy
reconciliation are separate integration work.

The original Resource owner reserves the staging file. The writer preserves its
inode, admits exact bytes before writing, checks a fresh bounded native capture,
then rechecks bytes and content authority before finalization and inside the
original Dataset commit transaction. Provider registration changes refuse.
Original namespace, ownership, immutable, replacement revision/CAS, staging,
durable undo, metadata and receipt owners remain responsible for commit/abort.
The native `writeReservedSource absolute_path expected_identity bytes max_bytes`
opens only the existing reservation with no-follow and nonblocking flags. It
checks the actual descriptor's regular/single-link/empty state and all nine held
identity fields before writing any bytes, then verifies descriptor and named
identity afterward. It never creates or truncates a file. The original CORE
transaction still owns staging and abort cleanup.

Readers open through `datasetAccessOpen session dataset_id` and call
`datasetAccessReadObject handle`. Each read obtains fresh exact bytes, checks
both physical identity and the stored integrity SHA, and rechecks content
authority. Cold reopening admits the persisted bytes through the installed owner
again. Unknown or unavailable owners refuse; there is no CSV fallback.
Canonical handles hold the installed command and capabilities before opening.
They compare current registration before dispatch and invoke that held command;
close uses the original owner even after registration changes. Publication also
checks its held writer registration after the final content-owner recheck.

`::GX::NativeDocument::boundedSourceCapture absolute_path max_bytes` is a trusted
native primitive, independent of Document instances. It reuses the original
literal-ancestor/no-follow/nonblocking regular single-link descriptor capture,
with a budget of1..16777280 bytes checked before allocation and during reads.
It always reads the descriptor, because rapid same-inode writes can share all
filesystem timestamps. The old4MiB `sourceCapture` command and immutable Document
snapshot cache retain their existing signatures and behavior. No native C ABI
change is required. Each interpreter permits at most eight object readers and
eight object writers; ordinary Job lifetime/resource limits still apply.
