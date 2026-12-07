# Mathematical source and Unit Registry identities

These internal trusted-host helpers use the original native CORE JSON owner.
They create no Dataset, Workspace, provider, source permission or scientific
admission. The original public numerical and Workspace APIs are unchanged.

`::GX::MathematicalSource::project JSON_BYTES OBJECT_SCHEMA_ID` requires explicit
UTF-8 bytes and a trusted caller-selected schema identity. It returns three
domain-separated SHA256 identities and `mathematical_admission 0`. The caller
must already hold the original source/Resource context and must perform full
schema, type, unit, scope, provider, retained-state and notation checks before
publication or accepted canonical reading. This operation cannot establish
algebraic equivalence or physical validity.

The immutable projection domains are:

| Identity | Projection ID |
| --- | --- |
| Definition | `urn:gxtxt:mathematics:source-projection:definition:v1` |
| Metadata | `urn:gxtxt:mathematics:source-projection:metadata:v1` |
| Complete notation source | `urn:gxtxt:mathematics:source-projection:complete:v1` |
| Original active units | `urn:gxtxt:units:projection:registry-context:v1` |

The mathematical wrapper has exactly `projection_id`, `object_schema_id`,
`source_schema` and `value`. Definition selects provider, definition, symbols,
constants, parameters, domains, unit_context, scientific_status,
evaluation_policy and scientific_assumptions. It removes only each root Symbol's
direct label; nested fields and array order survive. Metadata contains sections
scientific_status, evaluation_policy, convergence, inference,
scientific_assumptions, provenance, metadata and unit_context, plus the ordered
Symbol ID/label pairs. Complete source removes only root notation, retaining
identity, labels, inference, provenance, presentation and every other source
field. No recursive omission by field name is allowed. No digest is embedded
into the source projection that defines itself.

`::GX::unitRegistryContextCapture` reads the actual current original owner and
returns one closed snapshot. `::GX::unitRegistryContextCheck SNAPSHOT` verifies
its exact declarations/hash and compares a fresh original-owner capture. It
never imports units or replaces Mathematics schema2's original comparison.
The wrapper has projection_id, api_id=`UNIT_REGISTRY_API_v1`, api_version=1 and
context. Each exact symbol maps to the original nine text fields: label,
description, owner_plugin, canonical_unit, conversion_kind, scale, offset,
to_canonical and from_canonical. Numeric-looking text is never reformatted.
The active unit set may change through ordinary module activation; callers
must capture again after establishing their provider context.

The unit snapshot has schema=`gxtxt.unit_registry.context.v1`, projection_id,
api_id, api_version, context and fingerprint_sha256. Check returns matched=1,
fingerprint_sha256 and identity_only=1. This is a trusted Tcl owner contract,
not an untrusted-byte input boundary. Any future public/import route must first
use the bounded original byte/Resource/schema path. Matching declarations do
not establish a physical law, compatible dimension or valid numerical model.

The shared canonical codec preserves Unicode scalar sequences, array order,
exact tagged scientific values and signed-zero bits. Mathematical parsing has
16 MiB aggregate, 1 MiB decoded strings, 131072 Value nodes and depth64 caps.
Unit capture permits at most4096 exact symbols and applies explicit text/total
bounds without truncating original declarations. Projection wrappers and JSON
escaping consume additional budgets. A carrier at the input maxima can safely
refuse projection; future complete object admission must reserve that overhead.
No promise is made that every maximum-size transport object is publishable.

These generic domains are distinct from earlier uninstalled P012 proposal URNs.
They produce new hashes and are never aliases for earlier proposal digests.
Old fixtures/receipts remain unchanged. Changing any rule requires a new
projection version; changing only a label cannot redefine scientific identity.
