# Quadratic Lagrangian and Hamiltonian Functions

This provider declares one Cartesian degree of freedom. Choose a Lagrangian to store
\(L(q,v)=(m v^2-kq^2)/2\), or a Hamiltonian to store
\(H(q,p)=p^2/(2m)+kq^2/2\). The coordinate and its velocity or canonical momentum
vary independently over the entire real state plane. For positive mass, the velocity derivative of L is p = mv and the Legendre
substitution H = pv − L gives the declared Hamiltonian. The mass must be positive.
The stiffness may be positive, zero or negative.

Call `construction_context` and `construct_declared_function` through
`MATHEMATICAL_MODEL_PROVIDER_API_v1` with provider ID
`function.variational_quadratic_v1`. For example, the following recipe declares
a mass of 1.5 kg and stiffness of −4 kg/s².

```json
{
  "recipe": {
    "kind": "hamiltonian",
    "coordinate_label": "x",
    "mass_kg": {"kind": "rational", "numerator": "3", "denominator": "2"},
    "stiffness_n_per_m": {"kind": "integer", "decimal": "-4"}
  }
}
```

The C02 source retains the actual display label, ordered free variables, two fixed
Parameters and an exact arithmetic DAG. The C03 serializer renders the same DAG
and records the values of both Parameters. Registered inputs are `m` and `m/s`
for the Lagrangian, or `m` and `kg*m/s` for the Hamiltonian. Mass uses `kg`,
stiffness uses `kg/s^2` (one N/m), and output uses `kg*m^2/s^2` (one joule).
The Unit Registry currently gives its electrical `J` spelling a separate dimension
key. Automatic conversion between that spelling and the mechanical output is
unavailable. The declaration proves every mechanical Unit plan on the full state
plane. Its exact gram-based intermediate has scale 1000 and the conversion to
the declared energy coordinates has ratio 1/1000.

Exact parameter encodings accept canonical integers or reduced rationals with a
positive denominator. The coordinate label is an ASCII letter followed by up to
31 ASCII letters, digits or underscores, distinct from the other symbols in the
selected formula. The Function carries a notation-only policy. A Legendre state
calculation or a path calculation uses its own separately registered operation.
The declaration contains no trajectory, sampled observations or energy-conservation
claim.

`publish_function` stores the constructed carrier in the selected Session's
native mathematical Function Dataset. `read_dataset_function` authenticates and
returns its retained bytes. `inspect_dataset_function` presents the admitted
definition, symbols, parameter values, Units, domain, notation and provenance.
