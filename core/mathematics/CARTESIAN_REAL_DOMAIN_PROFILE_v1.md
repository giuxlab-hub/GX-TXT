# Exact Cartesian real-domain checks

This internal CORE component fills an exact typed-domain proof gap. Original
Mathematics Workspace2 already checks ordered sampled branch intervals and uses
the public Numeric owner for actual values. It does not prove C02 Cartesian set
inclusion, typed predicate partitions or exact arbitrary scalar boundaries.
The new component consumes the existing native/full C02 schemas, original DAG,
reviewed binding/policy and scalar/Unit/type gates; it does not parse expressions
or replace Numeric evaluation. It remains uninstalled until independent review.

`OrderedRealContext` uses original `check_scalar` and `_integer_text`, preserving
source representations while ordering rational-valued integer, rational,
decimal and finite IEEE scalars exactly. IEEE values use their exact significand
and binary exponent, including signed zeros and subnormals. Decimal powers have
an arithmetic-bit reservation before construction. The per-request limits are
4096 distinct values and8388608 conservatively retained bits; no global integer
conversion limit changes, floating comparison or guessed named-constant values.

Derived range arithmetic has a separate request-owned budget. Before each
Fraction addition, multiplication, division, negation or bounded integer power,
numerator/denominator bit lengths give a conservative result-size bound. Refuse
before constructing a result above1048576bits or exceeding8388608cumulative
reserved bits. Reservations cover cell representatives, finite-index anchors
and all expression endpoints/intermediates retained in memo tables across the
whole request. Canonical reductions do not refund reservations. This closes the
01source-only-budget defect where a tiny shared repeated-squaring DAG could
construct exponentially large derived endpoints with few source values/nodes.
The bound is conservative arithmetic accounting, not a wall-clock guarantee;
the original managed worker CPU/memory/lifecycle limits remain mandatory.

The initial domain profile proves real continuous Cartesian rectangles and
Cartesian exclusions in identical original dimensionless coordinates. Original
Unit context and coordinate references/roles must match authoritative Symbols.
Every scalar declaration must use unit1, preventing ignored conversion scales.
Discrete lattices, other domain representations/coordinate frames, physical
scale arithmetic, complex branches and unknown symbolic boundaries need their
own supported profile. This is explicit incomplete coverage, not removal of
the full P012 obligations. Training and held-data coverage truth is not proved.

All endpoint, scalar-literal and zero cuts partition each real coordinate into
point cells and open interval cells, including unbounded rays. Their Cartesian
product is bounded to65536 cells and1000000 counted proof steps. A representative
classifies only rectangular set membership, which is constant on each cell.
No function sample at that representative is evaluated. Inclusion is proved
over every cell: admitted evaluation must stay inside the definition set and
requested queries inside admitted evaluation. Endpoint closures and exclusions
participate exactly; distinct domain slots cannot borrow an identity.

Expression guards use conservative exact interval reasoning over each entire
definition cell, with memoized source-node results. Predicates must have constant
proved truth throughout a cell; unresolved nonlinear predicates refuse. Declared
disjoint piecewise branches cannot overlap, and an undefined unmatched cell
cannot be part of the stated definition domain. Only the selected branch body
is checked on its cell, preserving guarded expressions without evaluating an
inactive undefined branch. All Boolean condition operands are checked.

Real logarithms require strict positivity, square roots nonnegativity and
division/negative integer powers nonzero denominators/bases. Supported arithmetic
and elementary ranges are conservative; inability to prove a guard refuses,
never establishes an invalidity theorem or substitutes finite sampling. Finite
index hulls use original FiniteIndexLaw anchor offsets/steps rather than an
enumeration or excluded raw endpoints. An explicitly typed empty sum returns
the original checked zero rule without inspecting an unused body. Series body
domain checks never authorize infinite evaluation or convergence claims.

Power semantics follow the sealed SCI `power_domain_rule01` clarification and
actual original Numeric `array_binary(power,0,0)` call. The named initial
nonnegative-integer-monomial rule gives exponent0=>1, including base0, for
polynomial/geometric profiles. This is not a universal claim about0^0. For a
positive noninteger rational exponent the real guard is base>=0; for a negative
exponent base>0. Negative bases receive no implicit odd real-root substitution:
the existing Numeric owner uses elementwise power and refuses non-real results.
Its existing complex_binary has no power operation. Exact huge exponents still
require a separate transport/precision check before any Numeric evaluation.

The receipt proves only this bounded domain/preimage profile. It explicitly
does not prove finite numerical results, evaluator precision/huge exponent
transport, total operation work, coefficient/inference/retained-state truth,
source permissions, installed provider/rule authority, convergence or whole
mathematical admission. Unsupported cases remain unfinished product scope.
