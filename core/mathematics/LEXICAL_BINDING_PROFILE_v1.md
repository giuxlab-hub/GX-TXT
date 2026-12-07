# Initial common lexical relationship profile

`check_lexical_bindings(definition, symbols)` runs after native bounded decoding
and complete installed root/node schema checks. It reuses the original
DefinitionGraph for node identity, reachability, cycles, edges and depth. This
internal component has no file discovery, callback, evaluator or public API.

The gate checks unique authoritative Symbol identities, declared output roles,
resolved typed Symbol/constant/parameter references, exact bound-Symbol owner
membership, and the finite-sum/formal-series lexical body relationships. The
initial reviewed operator profile binds one integer index through the actual
ordered body edge. A source scope_map cannot invent a different visible region
or capture a free input. Unsupported binder semantics need another reviewed
profile; a new family name alone does not select a rule or grant authority.

A binder_id identifies one distinct owning operator node. That whole node may
be DAG-shared across many occurrences. Independent sums use distinct binder IDs
and bound Symbol IDs, with explicit alpha-renaming when copied; visible labels
may match. This inverse owner uniqueness is an explicit imperative invariant
consistent with Symbol ownership, semantics/body and policy/claim associations.
It is not a guarantee already supplied by JSON Schema or a universal CAS rule.
Free/closed body subexpressions may still be shared between scopes.

A PRESENT parent_binder_id must name the uniform immediate enclosing binder
BEFORE this owner's body is entered, across every root-to-owner path. Self,
missing, sibling, cyclic and ambiguous parent claims refuse. Omission makes no
parent claim; it does not invent a top-level default or forbid closed whole-node
sharing under different outer scopes. A scalar nearest-parent/ambiguous-state
join runs alongside the active-set intersection. Entering a new binder body
resets the immediate parent to that owner even if its incoming state was
ambiguous. This is an explicit imperative relationship rule, not a uniqueness
or parent property already established by JSON Schema.

For each DAG node, the checker intersects active binder-ID sets from every
incoming source edge in topological order. A binder is added only on its actual
reviewed body edge. A bound reference succeeds only when its owner is active on
ALL root-to-reference paths. Thus a shared leaf used inside and outside its sum
fails, regardless of traversal order; sharing the entire sum remains valid.
There is no expression unfolding or first-occurrence Boolean cache. The original
node/edge/depth budgets also bound this dataflow; a sixty-level doubled-child
DAG needs one visit per node/edge despite describing 2^60 occurrence paths.

The receipt proves only these local declaration and lexical relationships.
`binder_rule_authority_checked`, `provider_admission`, and
`mathematical_admission` remain false. It does not authenticate a proposed rule,
provider, Unit context or notation cache; validate parameter state, scalar types,
indexed policies, domains or scientific meaning; or authorize publication or
execution. The common owner must bind the receipt to immutable source and all
remaining original-owner admission gates. Isolated SCI lexical negatives are
local-predicate checks, not evidence of complete pipeline admission with refreshed
provider/Unit/notation prerequisites.
