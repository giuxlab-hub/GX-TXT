<!-- SPDX-License-Identifier: GPL-3.0-only -->

# Netlist Dataset Contract v1

The GX-TXT Contract Registry identifies this Dataset as `circuit.netlist`. Its canonical payload is a UTF-8 JSON object with media type `application/vnd.gxtxt.netlist+json`, schema `gxtxt.electrical_netlist.v1`, and integer version `1`. Netlists are file-shaped Datasets with no numeric Variables. The Session's canonical registry and Dataset Authority own the payload, its SHA-256, metadata, and import transaction.

A Netlist Dataset stores electrical relationships independently of the source syntax. Each circuit or subcircuit definition has its own scope. An instance may reference a model or subcircuit definition and map ordered instance terminals to that subcircuit's ordered formal ports. Definitions are stored once. No flattened instances, schematic coordinates, simulated samples, or simulator launch settings are generated.

## Payload

All top-level fields in this table are required. Collections may be empty. Nullable fields use JSON `null`. IDs, names, expressions, and units are strings. Positions and line numbers are positive integers. Numbers are finite JSON numbers in the stated unit when one is known. Additional fields may extend v1 without changing the meaning of its existing fields.

| Field | Type and meaning |
| --- | --- |
| `schema`, `version` | Exact schema identifier and integer version. A different major schema requires an explicit reader. |
| `source` | Object with original basename `filename`, source `format`, nullable `dialect`, display `encoding`, lowercase `sha256`, and `original_base64`. Base64 decodes to the complete original byte sequence, including BOM, line endings, comments, and trailing data. |
| `title` | Source deck title or null. The canonical Dataset ID remains separate. |
| `scopes` | Array of scope objects. Each has `id`, `name`, `kind` (`global`, `circuit`, or `subcircuit`), nullable `parent_scope_id`, ordered `ports`, and nullable `source`. A port has `id`, `position`, original `name`, and `node_id` within the definition. Parent definitions precede children. |
| `nodes` | Array of nodes with `id`, `name`, `scope_id`, and `connections`. Each connection contains `component_id`, `terminal_id`, and `position`. Global nodes have the global scope. A local node is unique to its own scope even when its spelling matches a node elsewhere. |
| `components` | Array of instances with `id`, original `identifier`, simulator-independent `type`, `type_label`, `scope_id`, ordered `terminals`, nullable `value`, nullable `reference`, `parameters`, `control_references`, and `source`. A terminal has `id`, `position`, nullable `role`, original `node_name`, `node_id`, and nullable `definition_port_id`. `control_references` preserves non-node operands such as the name of a controlling source or coupled inductor. |
| `parameters` | Array of scoped declarations with `id`, `name`, `scope_id`, `declaration` (`param` or `subcircuit_default`), original `expression`, nullable `number` and `unit`, `evaluation`, and `source`. Instance arguments live on their instance. |
| `models` | Array of model definitions with `id`, original `name`, source-specific `type` and `expression`, `scope_id`, structured `parameters` (`name` and `expression`), and `source`. Models may exist with no instances. |
| `commands` | Source-ordered directives and inert command records with original `name`, `arguments`, `scope_id`, interpretation `status`, nullable `object_id`, and `source`. An object reference can identify a model, subcircuit, or dependency declaration. |
| `dependencies` | Array of original external file references with `id`, `directive`, original `reference`, nullable portable `relative_path` and library `section`, `resolution`, `detail`, and `source`. A recorded presence check describes the import-time filesystem only. |
| `dataset_references` | Array of optional links to other canonical GX-TXT Datasets. A reference has a same-Session `dataset_id`, a purpose `role`, and optional `canonical_sha256` for a pinned revision. These references are data, and consumers resolve them against the canonical catalog and check the digest when present. SPICE itself provides no such links, so the SPICE importer writes an empty array. |
| `statements` | Source cards with `kind`, `scope_id`, `status`, nullable `object_id`, and `source`. The original bytes and source ranges recover statements with no structured interpretation. Blank lines remain in the original byte sequence. |
| `diagnostics` | Array of `severity` (`warning` or `error`), stable diagnostic `code`, English `message`, and `source`. |
| `summary` | Completeness `state` (`complete` or `partial`) and integer counts for `recognized`, `preserved`, `unresolved_parameters`, `unresolved_values`, `missing_dependencies`, `warnings`, `errors`, `components`, `nodes`, `parameters`, and `subcircuits`. The counts span Main and all definition scopes before expansion. Ground is counted once when used. |

A source can optionally record `dialect_origin` and a `generator` object with `name`, nullable `version`, and nullable `platform`. For LTspice, the origin is `netlister_stamp`, `schematic_header_and_backanno`, or `selected`.

A `source` location has inclusive `first_line` and `last_line` in the original source. Fields based on a continued card join its logical parts. The exact physical spelling and layout are recoverable from the original bytes. Source spans and opaque object IDs are stable for a given payload revision. Consumers should hold the Dataset ID plus canonical SHA-256 when persisting a reference to an internal object. IDs are local to the Dataset and distinct from source names.

A component `value` holds the original `expression`, a nullable `scalar_expression`, nullable `number` and `unit`, and `evaluation`. Evaluation can be `static`, `definition_defaults`, `unresolved`, or `opaque`. A subcircuit default value does not account for a caller's overrides. An instance `reference` holds `kind` (`model` or `subcircuit`), original `name`, and nullable `definition_id`. Missing or ambiguous definitions and incompatible port counts leave the unavailable links empty. Terminal order and polarity remain explicit. A simulator can attach further semantics to the retained expressions and commands.

An interpreted card has status `recognized`. A partially interpreted card has status `partial`; one held only as source has status `preserved`. Statements may also be labeled `comment` or `title`. Import completeness measures the importer's own coverage. Simulation validity and readiness are separate.

A behavioral device can specify a `value.form` of `voltage_expression`, `current_expression`, `power_expression`, or `resistance_expression`. The expression retains the original assignment and its simulator syntax. A runtime-dependent behavioral value is opaque and has a null number.

## Access and persistence

A trusted GX-TXT module can discover the contract through the Contract Registry and use the registered host API.

```tcl
::GX::modulePublicApiActivate contract.netlist NETLIST_DATASET_API_v1
set record [::GX::NetlistDataset::read $datasetId]
set topology [dict get $record netlist]
set exactSource [dict get $record original_bytes]
```

`read datasetId ?session?` returns `dataset_id`, `canonical_sha256`, the decoded `netlist` dictionary, and `original_bytes`. It performs a bounded canonical payload read and checks both the payload digest and the original source digest. It does not expose a path, run code, or require the preview module. This host API is available to installed modules and viewers. Standard Session storage keeps the original and the structured view together in the same canonical payload. Same-Session Dataset references and original external file references are retained with the payload rather than rebound by the reader.

Compatible producers may publish this representation through GX-TXT's existing owned-file publication path. They must declare the output contract and populate the required relationships and provenance. The v1 reader admits canonical local JSON payloads up to 16 MiB within the native JSON node budget. The original source is bounded to 1 MiB for SPICE and 8 MiB for EAGLE schematic XML.

## EAGLE schematic connectivity

EAGLE schematic imports use source format eagle_schematic and electrical intent schematic_connectivity. The original XML, source hash and generator version remain available through the same Netlist Dataset reader. The optional sheets collection records page provenance. The EAGLE schematic root shares named electrical nets across pages, and each connection preserves its originating sheet, component, gate and pin. The optional device_definitions collection records the source library/device and gate-to-pad definitions, including pins associated with multiple footprint pads. Schematic-only supplies and graphical objects can appear in schematic_symbols. Supply connections are retained as declarations on the corresponding node. The absence of circuit simulation models, parameters or directives is valid for this source.
