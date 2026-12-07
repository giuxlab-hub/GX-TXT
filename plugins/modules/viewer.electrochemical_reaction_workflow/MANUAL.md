# Electrochemical Reaction Workflow

Open the viewer under **Chemistry & Structures**. Build a model in the Network,
Species, Parameters, Reactions, and Time Inputs tabs. **Import & Run** validates
or integrates the model. **Jobs** shows the Supervisor status and published
Dataset IDs. Use Curve Viewer to plot those Datasets.

**Reference Models** holds ELEC’s fixed reduced and fast batches. They require
their reviewed Session sources. The fast batch also requires the matching
reduced checkpoints.

## 1. Species and initial conditions

In **Network**, enter a stable Network ID, constant volume[m^3], start/end
time[s], retained sample count and solver settings. Click **Apply settings**. This is a well-mixed, constant-volume model; electrode,
current, transport and pH laws are not supplied automatically.

In **Species**, choose **New empty species draft**. Enter ID, formula label,
formal charge, initial value and physical unit. Choose amount or concentration;
the native model converts to mol, using the declared volume for concentration.
Supported examples are mol and mol/m^3. Unsupported units are refused: do not
merely change a unit label on a number.

Enter **Element symbol** and **Element atom count**, click **Apply element to
species draft**, and repeat for each element. Zero removes an element. Click
**Add or update species** to commit the row. Generated composition JSON is an
optional advanced view, not a required editing method. Load/Delete species by ID
for later changes. Correct reaction references after deleting a species.

Formula is a label, not a formula parser. Explicit elements and charge govern
bookkeeping. Unknown charge or unknown/zero-only elements remain UNVERIFIED.
Use **Signed bookkeeping reservoir** only for an intentionally signed accounting
state. The per-species negative amount tolerance[mol] is separate from solver
tolerances.

## 2. Parameters

In **Parameters**, choose **New empty parameter draft**, enter ID, finite
value and physical unit, then **Add or update parameter**. Load/Delete by ID are
available. A first-order amount constant may have unit 1/s. Parameter and species
IDs must differ; t[s] and V[m^3] are reserved.

## 3. Reaction sequence

In **Reactions**, choose **New empty channel draft**. Enter ID, choose
homogeneous or boundary, and choose mass_action or expression.

For each participant enter species ID, signed stoichiometric coefficient and
independent kinetic order, then **Apply participant to channel draft**. Reactants
have negative coefficients, products positive. Order 0 omits a kinetic factor.
Stoichiometry and kinetic order are different: for 2 A→B, A may have coefficient −2
and order 2. **Remove participant** removes both entries. Click **Add or update
channel** when the draft is complete. Generated maps remain optional.

For mass_action, enter a declared constant parameter ID. Amount basis uses n
and requires mol/s; concentration basis uses n/V and requires mol/m^3/s, then
multiplies by V. For expression, enter a safe mathematical expression using
species IDs, parameters, t and V. Public Numeric checks grammar, units and domain.
Example amount law: `V*k*(A/V)^2`, with k[m^3/(mol*s)].

Channels are directed with nonnegative rates. A↔B is two explicit channels with
separate laws; A→B→C is two channels and three species. No reserved ELEC reaction
or fixed case batch is needed. Boundary channels explicitly account for exchange;
do not use them to hide an inconsistent closed-system reaction.

## 4. Review, import and export

Apply each row before review/run. **Import & Run** displays the
committed data. **Export to JSON text** and **Import JSON text** exchange model data locally without calculating a trajectory.
The delivered reversible/consecutive/nonlinear_dimer/open_source files are
fictional engineering examples, not validated chemical mechanisms.

For native file import, use Acquisition → Text documents/source code, classify
the JSON as document.text, and set a fresh Dataset ID in the pending source row.
Select the canonical Dataset and enter its namespace if it differs from the current namespace → **Import selected Dataset**.
After success, use **Read Job result** on the Jobs tab to load
its validated data. Truncated source is refused.

Set a fresh **Output Dataset prefix** above the tabs before publishing or
integrating. **Publish model Dataset** creates PREFIX.network. The Dataset navigator's **Export
Dataset ZIP…** exports the canonical model/provenance. Named configurations use
**Save as Workspace** or the shared Workspace controls.

## Time inputs

Use **Time Inputs** to bind a numeric Dataset to a symbol used in a rate
expression. Supply the Dataset, stable Variable IDs, and row window. The time
Variable must explicitly declare an elapsed clock and have convertible time
units. The time samples must increase strictly and cover the simulation
interval. Add the binding, run **Review Dataset inputs**, then read the result
in **Jobs** to adopt the reviewed source identity. Review the binding again if
the source changes. Interpolation is linear and values outside the reviewed
time range are refused.

## 5. Native execution and plots

**Validate network** checks references, units, rate domains and
declared balances. Missing composition is not a chemical-conservation PASS.
**Integrate network** runs the model. Inspect the actual
Supervisor Job and canonical receipt; failed/cancelled or partial bundles are
not accepted simulations.

Success creates PREFIX.network plus nine numeric tables: amounts, concentrations,
rates, extents, balance_totals, external_exchange, balance_residual,
kinematic_residual and diagnostics. In ordinary **Curve Viewer**, open amounts
or concentrations, select **time_s** as X and **v_SPECIES** as Y. Use its normal
editable series/styles/plots; this module adds no plotting infrastructure.

time_s is the actual solver-returned state timestamp. requested_time_s is the
separate requested endpoint target, not a replacement state timestamp. Amounts
and extents are mol, concentrations mol/m^3, rates mol/s. Formal-charge balance
is mol elementary-charge equivalents, not C. Results retain actual solver/backend
and integration protocol provenance.

## Scope of the checks

The model is dn/dt=S*r, dxi/dt=r. The public solver runs on adjacent retained
target intervals, carrying actual terminal clock/state forward. This changes the
generic protocol from 0.2.0 and costs one solver initialization per interval.
Every provider-returned row and retained endpoint is checked; this is not a
continuous-time positivity proof. Small negatives within declared tolerances
remain unchanged and counted. Larger non-reservoir negatives fail and remain
raw Job artifacts, without numeric canonical publication. Domain errors are
distinct. Nonfinite computed concentrations, totals, exchanges or residuals fail
as NumericalDomain before any numeric table publication. Declared balance uses a term-scaled arithmetic-roundoff bound, not an
absolute chemical tolerance or proof that the chemistry is correct.

Physical laws, parameters and observation mapping require scientific justification.
The mathematical/CORE contracts, engineering evidence and native qualification
checklist are separate technical documents in the delivered archive.

Limits: 48 species, 128 channels, 14 parameters, 64 combined expression symbols including
t,V, 256 KiB network data, and 2..10001 retained targets. Target count also determines
restart cost. Unsupported units/domains/references are refused explicitly.
