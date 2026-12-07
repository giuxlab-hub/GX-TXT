# Retained scaled-polynomial consistency rule

`scaled_polynomial_semantics_v1.check_scaled_polynomial` checks the exact
finite binary64 subset of the original Numeric `polynomial_export` state.
It consumes an original checked `RetainedState`, preserves its bytes and
returns a data proof. It does not discover or register producers, capture
Unit or Source authority, invoke Numeric, or publish a mathematical Dataset.

The seven fields are `kind`, `coefficients`, `scaled_coefficients`,
`x_center`, `x_scale`, `degree` and `scaling`. Each owns a distinct block.
Numeric fields retain binary64 two-dimensional vector/scalar shape; text
retains exact UTF-8 character-row shape. Degree is an exact integer0..63
and determines both coefficient lengths. Leading zero coefficients remain
valid retained order. Scale is positive. `none` requires center0/scale1;
`center_scale` requires positive degree. Degree0 uses `none`.

Scaled coefficients are authoritative. Physical coefficients form a derived
immutable view. The rule proves their affine coefficient identity using
`OrderedRealContext` for exact rational values of original finite bits and
`BoundedRealArithmetic` for every derived arithmetic operation. It does not
sample a polynomial or introduce another numerical evaluator. Signed-zero
bytes remain distinct source representations while both denote exact zero
in the proof.

At degree63 the coefficient transform requires6051 derived operations,
with64 final comparisons and arrays bounded to64 elements. The existing
per-result1048576-bit and cumulative8388608-bit derived reservation bounds
apply to the entire proof; original source-literal bounds remain separate.
The complete seven-block state is bounded to1077 decoded bytes.

`CoefficientConsistencyUnavailable` means a state is outside this exact
subset. Original fitting can round the physical transform; such a result
is not declared corrupt and no coefficient is repaired. Budget exhaustion
uses the original arithmetic owner's refusal. Neither a successful proof
nor an old data receipt grants producer/profile/backend, Unit, parameter,
inference, source permission, numerical evaluation or mathematical admission.

Scientific use requires a separately installed versioned profile, exact
current source/dependency/Unit observations and common C02/C03 admission.
Numerical execution must use the actual registered original
`NUMERIC_API_v1/polynomial_evaluate` operation and its original guards.
