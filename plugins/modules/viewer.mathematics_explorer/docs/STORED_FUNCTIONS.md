# Inspect a stored mathematical function

## Edit a copy in Mathematics Explorer

Open the published Function in the Dataset Browser. Once its formula is visible, choose **Create editable Workspace…**. GX-TXT checks the displayed revision and opens a new Mathematics draft if its editor can represent the definition, Units and domain. If another model has unsaved changes, the usual Save, Discard and Cancel choices apply. The source Viewer reports the reason when a Function cannot be copied.

Edit the parameters or expression in the new Workspace. Choose **File → Save model** to give the copy its own Workspace identity. The saved Workspace records the source Dataset ID, revision, carrier checksum and Unit context. Editing or saving the copy leaves the published Function intact.

This chapter describes read-only inspection of stored mathematical Function Datasets: retained polynomials, scalar expressions, indexed sums, formal series, finite prefixes, piecewise definitions and two-coordinate scalar fields. Open a published definition through the Dataset browser; the Viewer does not edit its scientific source.

A mathematical Function Dataset stores a definition, its current Parameters and Constants, Units, domains and provenance. It can contain no sampled table. An empty numeric-variable list therefore does not mean that the mathematical definition is empty.

Enable **Mathematics Explorer** in **Modules** to use its Function Viewer. Dataset Open respects the selected compatible visualizer.

## Add two saved Functions in Algebra

Use a fresh practice Session. This example publishes two distinct dimensionless Function Datasets. Each stores the polynomial `2x + 1` on the closed interval from −1 to 2.

1. In the Python Script editor, choose **File → Import .py…** and open `examples/mathematics_algebra/create_operands.py`. Set **Scope** to `session` and **Script ID** to `create_operands`. If the API field is hidden, enable **View → Additional required APIs**. Enter `MATHEMATICAL_MODEL_PROVIDER_API_v1@1;NUMERIC_API_v1@1` and choose **File → Save**.
2. Choose **Run → Open Script Runner…**, leave `operand` set to `A` and click **Run Job**. Wait for the Job to complete. Run it again with operand `B`. The Dataset Browser now contains `algebra.operand.a` and `algebra.operand.b`. Each run creates one Dataset and refuses an occupied ID. If a run was interrupted, check the Browser before retrying the missing operand.
3. Open **Mathematics Explorer → Algebra**. Choose `algebra.operand.a` under **Operand A** and `algebra.operand.b` under **Operand B**. Wait for both sources to load. Inspect their parameters, dimensionless units and domain on the Canvas and in the inspector.

![A selected Function and its fixed parameters, units and closed domain on the Algebra page.](figures/algebra/selected-function.png)

Choose **Add Functions**, then **Apply**. Select the completed addition under **View formula**. Both operands use the coordinate `(x − 1)/2` and have scaled coefficients 4 and 3. The sum has scaled coefficients 8 and 6. Its displayed expression `8((x − 1)/2) + 6` gives `4x + 2` in the original coordinate. The inspector preserves the two source citations in operand order. **Copy whole formula LaTeX** includes the stored formula and its qualifications.

![The selected sum on the Canvas and its scientific details in the inspector.](figures/algebra/addition-result.png)

**Apply** keeps a result in the calculation Job. To create a Function Dataset, select the intended addition under **View formula**, choose **Publish result…**, and enter an unused **New Dataset ID** and a **Dataset label**. **Cancel** returns to the calculation. After **Publish**, wait for the reported Dataset ID. Reopen that ID from the Dataset Browser to inspect its stored formula and provenance.

![The publication dialog names the selected result and offers separate Dataset ID and label fields.](figures/algebra/publish-selected-result.png)

For a numerical check, select the published sum as an operand and wait for revision verification. Choose **Evaluate samples…** and enter `-1 0 0.5 1 2`. The corresponding values are −2, 2, 4, 6 and 10. The two original declarations and their sum use Unit 1. The reported exactness applies to addition of the stored binary64 coefficients.

### Run the addition from Python or GNU Octave

With both operands in the same Session, register one of the examples below as a Session script in the corresponding language. Declare the same two required APIs as for the starter. The script lists the provider’s operations, submits the addition and prints its ordered operand IDs. The returned `function_uint8` contains the Function. This read-only calculation leaves the Dataset list intact.

### Python

```python
from gxtxt import gxtxt_api_call

api = "MATHEMATICAL_MODEL_PROVIDER_API_v1"
provider = "polynomial.scaled_binary64_v1"
operations = gxtxt_api_call(api, "list_algebra_operations", [provider])
operands = {"left": "algebra.operand.a", "right": "algebra.operand.b"}
result = gxtxt_api_call(
    api, "apply_algebra_operation",
    [provider, "gxtxt.polynomial.add.v1", operands, "Sum of A and B"],
)
print(result["receipt"]["operand_datasets"])
```

### GNU Octave

```octave
api = 'MATHEMATICAL_MODEL_PROVIDER_API_v1';
provider = 'polynomial.scaled_binary64_v1';
operations = gxtxt_api_call(api, 'list_algebra_operations', {provider});
operands = struct('left', 'algebra.operand.a', 'right', 'algebra.operand.b');
result = gxtxt_api_call(api, 'apply_algebra_operation', ...
    {provider, 'gxtxt.polynomial.add.v1', operands, 'Sum of A and B'});
disp(result.receipt.operand_datasets);
```

### Publish the sum and evaluate the saved Function

To keep the sum in the Session, append the corresponding block to the same registered script after the addition. Choose an unused Dataset ID for each run. Publication checks the revisions of both inputs again. If an operand has changed since Apply, review its current definition and repeat the addition before publishing.

**Python**

```python
import numpy as np

target = {"dataset_id": "algebra.sum.python", "label": "Sum of A and B"}
saved = gxtxt_api_call(api, "publish_function", [provider, result["function_uint8"], target])
x = np.array([-1.0, 0.0, 0.5, 1.0, 2.0])
sample = gxtxt_api_call(api, "evaluate_dataset_function", [saved["dataset_id"], x])
print(saved["dataset_id"], sample["evaluation"]["result"]["yq"])
```

**GNU Octave**

```octave
target = struct('dataset_id', 'algebra.sum.octave', 'label', 'Sum of A and B');
saved = gxtxt_api_call(api, 'publish_function', {provider, result.function_uint8, target});
x = [-1, 0, 0.5, 1, 2];
sample = gxtxt_api_call(api, 'evaluate_dataset_function', {saved.dataset_id, x});
disp(saved.dataset_id);
disp(sample.evaluation.result.yq);
```

For the two practice operands, the five dimensionless values are −2, 2, 4, 6 and 10 in query order. Publication commits the Dataset before the sample call runs. If sampling fails or the Job is interrupted after publication, look up the chosen ID in the Browser before running the script again. Use that ID to reopen or evaluate the saved sum.

## Open the definition

1. Open the Session and select the **Dataset** tab.
2. Expand the Dataset's namespace in the Datasets browser.
3. Activate its pointer glyph. With keyboard focus in the browser, move to the row with the arrow keys and press **Return**, **keypad Enter** or **Space**. Highlighting a row alone does not change the active Dataset.
4. Use **Open** in the Dataset toolbar. The Function Viewer reads the canonical stored definition before displaying it.

**Shift+F10** or the **Menu** key opens the selected row's ordinary context menu. Its **Activate Dataset** command uses the same activation safeguards.

![The Dataset browser with the published degree-63 demonstration Dataset activated.](figures/functions/dataset-browser.png)

## Work with two stored scalar expressions

Open **Algebra** and choose two dimensionless scalar Function Datasets with matching inputs, units and declared domains. Select the operation and choose **Apply**. Inspect the formula, then choose **Publish** to save a new Function. Publication checks both source revisions again. A stored symbolic Function can be reopened and its provenance inspected. Numerical sampling requires a provider that declares an evaluator.

| Operation | Left Function | Right Function | Stored result |
|---|---|---|---|
| **Subtract Functions** | `x²` | `3x` | `x² − 3x` |
| **Multiply Functions** | `x²` | `3x` | The ordered product `x² · (3x)` |
| **Divide Functions** | `x²` | `1 + x²` | `x² / (1 + x²)` |
| **Raise Function to Integer Power** | `1 + x²` | A constant Function whose definition is the integer `−2` | `(1 + x²)⁻²` |

For example, on the closed interval [−2, 2], the denominator `1 + x²` lies between 1 and 5. The quotient equals 0 at the origin and 4/5 at either endpoint. Trying `x² / x²` on the same interval produces a domain refusal because the denominator vanishes at zero. The original interval remains part of each operand's definition.

For scaling, use a constant Function on the same domain as one operand of **Multiply Functions**. For integer powers, the right operand must contain one exact integer literal from −16 through 16. A negative power requires a base that can be proved nonzero throughout the declared domain. The scalar provider follows the zero-exponent convention `u⁰ = 1` on the admitted domain of `u`. Each result records both Dataset identities and revisions, including the constant Function used as a factor or exponent.

## Inspect a Function published by Curve Fitter

In Curve Fitter, save the Workspace, select the desired accepted linear or polynomial fit, and use **Results → Results and publication → Publish accepted fit as Function Dataset…**. Activate the newly published Dataset in the Browser and choose **Open**. The Function keeps the accepted model and its measurement provenance. Opening or sampling it uses that saved result.

When reading samples, use the coordinate and response units shown for the selected fit. For example, take eleven observations at integer times from 0 to 10 s, with voltages given by `1 + t/2 + t²/4` for numerical time `t` in seconds. At 5 s, an ordinary least-squares linear fit to all eleven points predicts 12.25 V. A quadratic fit to the same observations predicts 9.75 V. For a reverse fit the query is in the original Y unit and the returned response is in the original X unit. In a registered Python or Octave Script, inspect `coordinate_unit`, `unit`, `orientation` and the per-point `is_extrapolated` flag returned by `evaluate_dataset_function`.

## Measure a slope from sampled fit values

For the slope of the fitted model **at a particular coordinate**, choose **Evaluate model tangents** in the Algebra sample dialog. Enter one or more coordinates in the fit’s independent-variable unit. Each row gives the fitted response and its analytical tangent at that point. You may enter coordinates in any order or repeat a coordinate. The training flag belongs to that point.

For the worked quadratic below, the model tangent at 1 s is 1 V/s. The sampled slope at that same coordinate uses its two neighbors and gives 1.5 V/s. A reverse fit of time against voltage displays s/V. The original saved coefficients supply the calculation, including the fitted coordinate scaling and translation.

In **Mathematics Explorer → Algebra**, select a saved linear or polynomial fit as an operand. Choose that operand under **View formula**, then **Evaluate samples…**. Enter 2 to 4,096 strictly increasing coordinates in the fit’s independent-variable unit. Choose **Evaluate sampled slopes**.

For each interior coordinate, the table gives the difference between the two neighboring fitted responses divided by the distance between those neighbors. Each endpoint uses its nearest pair. With only two coordinates, both rows show the same slope. The unit is response per independent variable. A forward voltage fit against time gives V/s. A reverse time fit against voltage gives s/V.

For the quadratic example above, enter `0 1 4 5 10` seconds. At 1 s the two neighbors are 0 s and 4 s. Their fitted voltages are 1 V and 7 V, giving **1.5 V/s** over that interval. The tangent to the fitted quadratic at 1 s has slope **1 V/s**. Changing the sample coordinates can change the measured slope.

The secant’s extrapolation flag reads **Yes** when either endpoint of that secant falls outside the fit’s training interval. A row inside the training interval can therefore carry this warning. **Last result** identifies the calculation that produced the displayed rows. After editing the coordinates, run the calculation again to see the new values.

### Read the same sampled slopes from a Script

These examples use a published Function with Dataset ID `historical_later_polynomial`. Use the ID of your saved fit and enter coordinates in its independent-variable unit. A registered Script needs `MATHEMATICAL_MODEL_PROVIDER_API_v1@1` and `NUMERIC_API_v1@1`. The first call evaluates the saved model at your coordinates. The second computes the secants from those returned values.

**Python**

```python
import numpy as np
from gxtxt import gxtxt_api_call

dataset = "historical_later_polynomial"
q = np.array([0., 1., 4., 5., 10.])
sample = gxtxt_api_call("MATHEMATICAL_MODEL_PROVIDER_API_v1", "evaluate_dataset_function", [dataset, q])
r = sample["evaluation"]["result"]
slopes = gxtxt_api_call("NUMERIC_API_v1", "differentiate", [r["xq"], r["yq"], {}])
print(r["orientation"], r["unit"], "per", r["coordinate_unit"])
print(np.column_stack((r["xq"], r["yq"], slopes["dy_dx"])))
```

**GNU Octave**

```octave
dataset = 'historical_later_polynomial';
q = [0; 1; 4; 5; 10];
sample = gxtxt_api_call('MATHEMATICAL_MODEL_PROVIDER_API_v1', 'evaluate_dataset_function', {dataset, q});
r = sample.evaluation.result;
slopes = gxtxt_api_call('NUMERIC_API_v1', 'differentiate', {r.xq, r.yq, struct()});
disp([r.orientation, ' ', r.unit, ' per ', r.coordinate_unit]);
disp([r.xq, r.yq, slopes.dy_dx]);
```

Both examples print the coordinate, fitted response and sampled slope in that order. For the quadratic above, the row at 1 s contains 1.75 V and 1.5 V/s. The query-point extrapolation flags are available in `is_extrapolated` on the Function result. To qualify a slope, check the two samples used for its secant.

## Read the formula and its scientific context

The **Formula** page displays the stored mathematical definition. Wide definitions have horizontal and vertical scrollbars. **Zoom in**, **Zoom out** and **Fit selection** control the displayed formula.

The example below retains every coefficient, including zeros. It contains 64 scaled coefficients, center and scale: 66 current fixed Parameters. The display preserves that stored definition rather than silently simplifying away its Parameters.

![The native Function Viewer showing the first terms and current Parameters of the complete retained degree-63 polynomial.](figures/functions/function-definition.png)

Use **Scientific details** for readable symbols, Units, current Parameter values, domains, assumptions and scientific qualifications. **Provenance** explains the producer and sources. **Technical data** contains the separate serialized representation for detailed inspection.

**Copy selected text** copies the selected mathematical occurrence. **Copy whole formula LaTeX** copies the complete stored formula's LaTeX snippet. These are different scopes; selecting one symbol does not limit the whole-formula copy.

A declared mathematical model is not automatically an accepted fit. Its Parameters do not imply observations, uncertainty, covariance, convergence or an accuracy guarantee. Read the qualifications shown with the object. A formula view also does not create a sampled scientific graph.

The Viewer is read only. Close it with **Close** when finished. If the original Dataset or its scientific context changes during a read, GX-TXT must retain its safeguards rather than display a result as current without verification.

## Current Parameters and declared Constants

Read **Scientific details** to distinguish a Parameter's current fixed value from
a declared Constant. The example shows `p = 2`, scalar Constant `c = 3` and
Boolean Constant `b = true`. Symbols keep their distinct roles and Units; a
Boolean Constant is identified as Boolean rather than given an invented physical
Unit. The displayed values belong to the stored definition.

![Scientific details show the actual stored Parameter, scalar Constant and Boolean Constant, including the reason uncertainty is not applicable.](figures/functions/fixed-parameters-constants.png)

“Not applicable” is a qualification, not a claim of zero uncertainty. Read its
reason. Declaring a fixed value does not create observations, a covariance
matrix, a fit or a convergence result.

## Evaluate a saved voltage decay

A voltage that decays from 2.5 V with a time constant of 1.75 s has the formula `A*exp(-x/tau)`. In Mathematics Explorer, give the independent variable `x` the unit `s`, the output the unit `V`, and the fixed parameters `A` and `tau` the values 2.5 V and 1.75 s. Set the closed domain to [0, 7] s. The exponent is dimensionless because `x` and `tau` have the same unit.

Save the Workspace, select the Function and choose **Publish → Publish selected Function Dataset…**. In this example the new Dataset ID is `m01_exponential_decay`. Open it in the Dataset Browser. **Formula** shows the declared expression and parameter values. **Copy whole formula LaTeX** copies the complete notation. The displayed products of an integer and a power of two encode the stored values exactly. For example, `7881299347898368 × 2⁻⁵²` is 1.75.

![Formula Viewer showing the voltage decay, the seconds and volts attached to its symbols, and its fixed parameters.](figures/functions/physical-exponential-decay.png)

To evaluate the published revision, declare `MATHEMATICAL_MODEL_PROVIDER_API_v1` in a registered Python or GNU Octave Script Job. Substitute your Dataset ID if you used a different one. Each call returns the coordinates and values in matching order.

```python
import numpy as np
from gxtxt import gxtxt_api_call

times = np.array([0.0, 1.75, 3.5])
reply = gxtxt_api_call("MATHEMATICAL_MODEL_PROVIDER_API_v1",
                       "evaluate_dataset_function", ["m01_exponential_decay", times])
curve = reply["evaluation"]["result"]
print(curve["coordinate_unit"], curve["unit"])
print(np.column_stack((curve["xq"].ravel(), curve["yq"].ravel())))
```

```octave
times = [0; 1.75; 3.5];
reply = gxtxt_api_call("MATHEMATICAL_MODEL_PROVIDER_API_v1", ...
                       "evaluate_dataset_function", {"m01_exponential_decay", times});
curve = reply.evaluation.result;
disp({curve.coordinate_unit, curve.unit});
disp([curve.xq(:), curve.yq(:)]);
```

| Time (s) | Voltage (V), rounded |
| ---: | ---: |
| 0 | 2.5 |
| 1.75 | 0.919698603 |
| 3.5 | 0.338338208 |

At one time constant the voltage is the initial value divided by e. The endpoint at 7 s is included and gives approximately 0.0457891 V. A coordinate outside the saved domain is refused. These values evaluate a declared model with fixed parameters. A fitted confidence interval would require observations and a statistical model.

## Domains and coordinate order

Scientific details distinguish the definition domain, admitted evaluation domain
and requested query or sampling domain. These roles need not be identical. Check
boundary inclusion and the declared coordinate order before interpreting a
formula. A definition with two input coordinates remains one scalar output field.

![The native Formula page displays a scalar field with two ordered input coordinates and their declared domains.](figures/functions/two-coordinate-field.png)

The Formula page presents the stored declaration; it does not sample the field
or publish a numeric Graph. A numerical result requires an applicable operation
and its own admission and provenance.

## Indexed sums, formal series and finite prefixes

An indexed sum displays its binder, start, stop, step and boundary inclusion.
Read these together; a printed endpoint alone does not specify the traversal.

![A stored finite indexed sum retains its explicit index traversal and domain qualifications.](figures/functions/finite-sum.png)

A formal infinite series can carry a finite policy without turning the infinite
series into a finite value. Its formula remains formal. **Unknown** convergence
means this object supplies no certified convergence conclusion. Displaying the
series or having a finite policy does not provide such a proof.

![A formal series remains an infinite declaration even when the details identify an available finite policy.](figures/functions/formal-series.png)

An actual finite-prefix definition is a separate bounded expression. Inspect its
explicit finite range and qualifications. It does not, by itself, establish the
value or convergence of the parent infinite series.

![The separate finite-prefix Dataset displays its bounded expression and finite qualification.](figures/functions/finite-prefix.png)

### Read a Graph of a finite geometric prefix

For a three-term geometric prefix, the sampled value is `1 + q + q²`. At
`q = 0.25` the value is `1.3125`. At `q = 0.5` it is `1.75`. Both axes are
dimensionless. These values describe the three retained terms.

![Scatter plot of the evaluated three-term geometric prefix, with the coordinate on the horizontal axis and the finite-prefix value on the vertical axis.](figures/functions/finite-prefix-sample-graph.png)

The Graph uses the published table's `coordinate` and `prefix_value` Variables.
Open the table to inspect the samples in query order. In the illustrated run,
two rows requested `q = 0.5`, so they occupy the same point on the scatter
plot. The table retains both rows. Its `addition_bound` column bounds rounding
in the ordered additions of the delivered terms before conversion to the output
format. Convergence of the infinite series is a separate question.

### Inspect and plot individual terms

Suppose a stored finite Function named `finite_f` has three terms, `k × x` volts for indices 0, 1 and 2, with a dimensionless coordinate. To compare individual terms, request their indices explicitly. The selection `[2, 0, 2]` keeps the requested order, including the repeated index. For coordinates −0.5, 0 and 0.5, the first and third requested terms both give −1, 0 and 1 V. The middle term is zero throughout.

In a registered Python Script, request the terms from the Model Provider. To retain a Graph, supply a new output prefix and the source revision returned by the public reader.

```python
import numpy as np
from gxtxt import gxtxt_api_call

api = 'MATHEMATICAL_MODEL_PROVIDER_API_v1'
source_id = 'finite_f'
x = np.array([-0.5, 0.0, 0.5])
selection = {'indices': [2, 0, 2], 'coordinate_unit': '1'}
terms = gxtxt_api_call(api, 'evaluate_dataset_terms', [source_id, x, selection])
print(terms['evaluation']['result']['values'], terms['evaluation']['result']['unit'])

source = gxtxt_api_call(api, 'read_dataset_function', [source_id])
options = {'output_id': 'finite_overlay', 'title': 'Selected finite terms',
           'expected_dataset_revision': source['receipt']['dataset_revision']}
graph = gxtxt_api_call('MATHEMATICS_EXPLORER_API_v1', 'publishFiniteTermsGraph',
                       [source_id, x, selection, options])
print(graph['dataset_ids'], graph['graph']['variant_id'])
```

The corresponding read-only GNU Octave request uses the same source Dataset and coordinate unit.

```octave
api = 'MATHEMATICAL_MODEL_PROVIDER_API_v1';
selection = struct('indices', [2; 0; 2], 'coordinate_unit', '1');
terms = gxtxt_api_call(api, 'evaluate_dataset_terms', ...
                       {'finite_f', [-0.5; 0; 0.5], selection});
disp(terms.evaluation.result.values);
disp(terms.evaluation.result.unit);
```

![The reopened Graph shows the two coincident series for index 2 and the zero-valued series for index 0](figures/functions/selected-finite-terms.png)

Open the saved Graph from **Plots**. The three legend entries follow the selection order. Two coincide at every coordinate because they represent the same requested term. The published Dataset IDs end in `.term1`, `.term2` and `.term3` by selection position. Inspect the source tables to distinguish repeated series and signed zero. Use the Function’s total evaluation separately when you need the sum and its addition-rounding bound.

## Piecewise definitions

Read piecewise branches in their stored order, including each condition and the
otherwise case. An explicit undefined otherwise case remains undefined. The
Viewer does not fill gaps or infer continuity across boundaries.

![The native piecewise display retains the ordered branches and explicit undefined otherwise case.](figures/functions/piecewise-definition.png)

### Sample the ordinary first derivative

In **Mathematics Explorer → Algebra**, select the stored Function, wait for its formula, then open **Evaluate samples…**. A piecewise Function whose source declares ordinary differentiation offers **Evaluate ordinary derivative**. Enter the coordinates in the order you want to inspect them. Use **Evaluate** to return to Function values at those coordinates.

The current provider supports dimensionless polynomial branches. Each result row identifies the selected branch when the coordinate belongs to the definition. At a branch boundary, a derivative requires a two-sided neighborhood, continuity with the stored value, and matching one-sided slopes. The Qualification column explains corners, jumps, endpoints and coordinates outside the permitted domains. These rows have an empty derivative cell. A branch outside the supported polynomial calculations reports why its derivative is unavailable.

An evaluated row shows the numerical derivative, its absolute error bound when representable, and whether the value agrees with the reference derivative rounded to binary64. The bound applies to the numerical evaluation of the stored definition. Historical value-only Functions retain their declared evaluation operations.

Registered Python and Octave scripts can inspect the same source capability and request the same rows. In these examples, `dataset_id` identifies the selected canonical Function in the active Session.

```python
import numpy as np
from gxtxt import gxtxt_api_call

api = "MATHEMATICAL_MODEL_PROVIDER_API_v1"
source = gxtxt_api_call(api, "read_dataset_function", [dataset_id])
if source["receipt"].get("ordinary_first_derivative_available", False):
    query = np.array([-0.5, 0.0, 0.5], dtype=np.float64)
    reply = gxtxt_api_call(api, "evaluate_dataset_function_derivative", [dataset_id, query])
    for row in reply["evaluation"]["result"]["rows"]:
        if row["status"] == "evaluated":
            print(row["coordinate"], row["value"], reply["evaluation"]["result"]["unit"])
        else:
            print(row["coordinate"], row["status"])
```

```octave
api = 'MATHEMATICAL_MODEL_PROVIDER_API_v1';
source = gxtxt_api_call(api, 'read_dataset_function', {dataset_id});
if isfield(source.receipt, 'ordinary_first_derivative_available') && source.receipt.ordinary_first_derivative_available
  query = [-0.5; 0.0; 0.5];
  reply = gxtxt_api_call(api, 'evaluate_dataset_function_derivative', {dataset_id, query});
  rows = reply.evaluation.result.rows;
  for k = 1:numel(rows)
    disp(rows{k});
  endfor
endif
```

The execution receipt records which polynomial models required a registered Numeric execution. A request consisting entirely of gaps or discontinuities can return qualified rows without starting a Numeric child.

## Compose a fitted polynomial with a Mathematics function

Suppose a Mathematics function maps time to voltage, and a retained Curve Fitter polynomial maps voltage back to time. Their composition takes a time, evaluates the Mathematics function first, and passes that voltage to the fitted polynomial. The stored notation `h(u) = F₁(F₂(u))` puts the outer fit first. The source references identify the two actual Function Datasets and the revisions used.

In this example, the right operand is `m22.workspace.g`. It maps the closed interval from 2 to 8 s to 0.5–1.25 V. The left operand, `reverse_quadratic`, is a reverse fit with admitted input from −1 to 2 V and output in seconds. The entire inner image lies inside the outer fit’s input interval. At 2 s, the inner result is 0.5 V and the outer result is approximately 1.660288104 s. The numerical result retains the original fit’s approximation. Repeated coordinates produce repeated rows in the original query order.

Use the logical Dataset IDs from your Session when supplying the operands. Choose a new Dataset ID for publication. A request outside the inner support is refused. Keep both original Functions available when reopening or evaluating the composition.

In the Algebra tab, select the retained Curve Fitter polynomial under **Operand A** and the Mathematics function under **Operand B**. Choose **Compose Fitter after Mathematics** and click **Apply**. Inspect the resulting formula and its two sources, then choose **Publish result…** to store the composition as a new Function Dataset. **Evaluate samples…** accepts coordinates in the inner function’s input unit.

![Algebra Canvas showing h(u) = F₁(F₂(u)), the two source Datasets, and the input and output units in seconds](figures/functions/fitter-after-mathematics.png)

Here the published Function `m22.nested` is selected as Operand A. The Canvas identifies `reverse_quadratic` as F₁ and `m22.workspace.g` as F₂. The Inspector shows seconds for both the input and the output. Select **Copy whole formula LaTeX** to copy the displayed Function’s mathematical notation.

### Registered Python Script

```python
import numpy as np
from gxtxt import gxtxt_api_call

api = 'MATHEMATICAL_MODEL_PROVIDER_API_v1'
provider = 'function.quantity_nested_polynomial_v1'
operation = 'gxtxt.quantity.compose-fitted-polynomial.v1'
operands = {'left': 'reverse_quadratic', 'right': 'm22.workspace.g'}
result = gxtxt_api_call(api, 'apply_algebra_operation',
                       [provider, operation, operands, 'Fitter after Mathematics'])
saved = gxtxt_api_call(api, 'publish_function',
                      [provider, result['function_uint8'], {'dataset_id': 'm22.nested'}])
sample = gxtxt_api_call(api, 'evaluate_dataset_function',
                       [saved['dataset_id'], np.array([2., 4.])])
print(sample['evaluation']['result']['yq'], sample['evaluation']['result']['unit'])
```

### Registered Octave Script

```octave
api = 'MATHEMATICAL_MODEL_PROVIDER_API_v1';
provider = 'function.quantity_nested_polynomial_v1';
operation = 'gxtxt.quantity.compose-fitted-polynomial.v1';
operands = struct('left', 'reverse_quadratic', 'right', 'm22.workspace.g');
product = gxtxt_api_call(api, 'apply_algebra_operation', ...
                         {provider, operation, operands, 'Fitter after Mathematics'});
target = struct('dataset_id', 'nested_from_octave');
saved = gxtxt_api_call(api, 'publish_function', {provider, product.function_uint8, target});
readback = gxtxt_api_call(api, 'read_dataset_function', {saved.dataset_id});
assert(isequal(readback.function_uint8, product.function_uint8));
sample = gxtxt_api_call(api, 'evaluate_dataset_function', {saved.dataset_id, [2; 4]});
assert(strcmp(sample.evaluation.result.unit, 's'));
disp([sample.evaluation.result.xq, sample.evaluation.result.yq]);
```

## Copy and navigation

Select a mathematical occurrence to read its selected-expression text. The same
symbol can occur more than once; selection belongs to that occurrence. The
**Home** and arrow keys navigate the formula's selectable occurrences.
**Ctrl+C** or **Copy selected text** copies that selection's accessible text.
**Copy whole formula LaTeX** still copies the complete stored formula.

**Copy Scientific details** and the corresponding Provenance copy command copy
their readable pages. **LaTeX** and **Technical data** provide separate views of
the representation. Copying text or switching pages does not edit the canonical
Dataset or evaluate the function.

## Copy or export a LaTeX snippet

In the Dataset Browser, open the Function row's context menu with a right-click or **Shift+F10**. Choose **Copy LaTeX** to copy the complete stored formula, or **Export LaTeX snippet…** to choose a UTF-8 file outside the scientific Session. The row menu uses the highlighted Dataset. The Dataset toolbar menu uses the active Dataset.

Choose **Open Formula Preview** to inspect the notation first. The Formula and LaTeX pages both offer copy and export. The status line identifies the source Dataset and the LaTeX packages its snippet requires. The fragment includes the mathematical qualifications stored with the formula. When using it in an article, include the listed packages in the document preamble.

You can cancel while the Viewer checks a source or while the file chooser is open. If the displayed source changes, reopen its current Formula Preview before copying or exporting. Replacing an existing snippet file requires confirmation.

![The Dataset Browser row menu offers the formula preview, clipboard copy and file export for the selected Function.](figures/functions/latex-snippet-browser-menu.png)

### Insert a stored Function into a Scientific LaTeX Article

Open **Scientific LaTeX Article** in the Session that holds the Function. Create or open an article and place the caret in its source. To replace a word or paragraph, select that text. Choose **Insert Formula from Dataset…**, select the **Function Dataset**, then choose **Review formula**.

The example below uses `public_ast_scalar_real`, a stored definition of f(x) = x² on [−2, 2]. Reading the notation requires no numerical evaluation. Its input and output are real and dimensionless. Review shows the Dataset revision, the definition fingerprint and the complete TeX, including its domain and scientific qualifications. Add any missing packages listed in the review to the article preamble. This example requires `amsmath` and `amssymb`.

![Article editor reviewing the stored square function for display math, with its revision, required packages and qualified TeX visible.](figures/functions/article-review.png)

Choose **Display math** for a separate equation, **Inline math** for a formula in a paragraph, or **Aligned display** for a standalone aligned display. Use **Existing math fragment** if the insertion point is already inside math delimiters. A long qualified definition may need a display of its own.

Choose **Insert formula** after checking the preview. GX-TXT checks the source revision and the article selection again. If the article or selection has changed, close the dialog, set the insertion point again and review the Function. If the Dataset has changed, review its current revision before inserting. The inserted TeX is a static copy that you can edit in the article. **Undo** restores the selected text in one edit and **Redo** reapplies the insertion. **Save** preserves the edited article source. Choose **Build** to compile it, then **Open PDF preview** to inspect the result.

## Add, multiply, or scale stored piecewise Functions

In **Algebra**, choose two current piecewise Function Datasets with value
evaluation declared. Choose **Add Functions**, review the result, then
publish it under a new Dataset ID. Both Functions must use the same declared
coordinate, Units and domain, including exclusions and endpoint conventions.

The result preserves the order and revisions of both operands. Each row of
its definition applies to the first matching branch from each operand. A
shared gap remains undefined. An ordinary derivative is unavailable for the
new sum. In particular, equal slopes on both sides of a jump do not define a
derivative at the jump.

Registered Python and Octave Scripts can use `apply_algebra_operation` with
provider `function.piecewise_real_v1`, operation
`gxtxt.piecewise.pointwise-add.v1`, and `left` and `right` Dataset IDs. Pass
the result carrier to the original `publish_function` operation to save it.
Older piecewise Datasets retain their original read and evaluation permissions.

![Algebra showing the accepted piecewise addition result](figures/stored-functions/piecewise-addition.png)

This example shows addition. The displayed formula keeps the separate
branches of the result visible.

For two current compatible piecewise Datasets, choose **Multiply Functions**
to multiply their selected branches on the shared domain. To multiply one
Function by a constant, select it on the left, choose **Scale Function**, and
enter a finite dimensionless factor. Both operations preserve the original
endpoint choices and gaps. Scaling by zero still leaves a gap undefined.
Review the branch notation, then choose **Publish** and supply a new Dataset
ID to make the result available for cold reads and sampling. These operations
produce values only. The derived Functions carry no ordinary derivative
declaration.

Script operation IDs are `gxtxt.piecewise.pointwise-multiply.v1` (ordered
`left`, `right` Dataset IDs) and `gxtxt.piecewise.scale.v1` (`source` Dataset ID
and an exact typed `factor`, for example `{"kind":"integer","decimal":"-2"}`).

### Work through a product with overlapping branches

Open a new practice Session and start the Python Script editor.

1. Choose **File → Import .py…** and open
   `examples/mathematics_algebra/create_piecewise_operand.py`.
2. Set **Scope** to `session` and **Script ID** to `create_piecewise_operand`.
   If the API field is hidden, enable **View → Additional required APIs**.
   In that field, enter
   `MATHEMATICAL_MODEL_PROVIDER_API_v1@1;NUMERIC_API_v1@1` and choose **File → Save**.
3. Choose **Run → Open Script Runner…**, set `operand` to `A`, and click
   **Run Job**. Wait for the Job to publish `tutorial.piecewise.a`.
4. Run the same saved script with `operand` set to `B` to publish
   `tutorial.piecewise.b`. If a run is interrupted, check the Dataset Browser
   for its ID before submitting it again.

Select `tutorial.piecewise.a` and `tutorial.piecewise.b` in **Algebra**.
Both coordinates are dimensionless and use the closed interval [−2, 2].
A equals x below zero and x + 1 at and above zero. B's first branch gives
2x throughout the interval. Its second branch gives 101 for x ≥ 0, but the
first matching branch takes priority. Choose **Multiply Functions**, click
**Apply**, and inspect the guarded terms on the Canvas. Choose
**Publish result…** to save the product under a new Dataset ID.

The product equals 2x² below zero and 2x² + 2x at and above zero. Evaluating
it at −1, 0 and 1 gives 2, 0 and 4. The result is continuous at zero and
has different one-sided slopes there. To compare it with constant scaling,
choose A, select **Scale Function**, enter −2 and apply. At the same three
coordinates the scaled Function gives 2, −2 and −4.

## Extrema of a finite piecewise Function

The Piecewise Function Study can find the minimum and maximum of a stored, dimensionless real Function whose active branches are polynomials of degree at most two. The source must explicitly authorize the operation. The practice script `examples/mathematics_algebra/create_piecewise_operand.py` accepts `extrema=yes` to publish a separate example such as `tutorial.piecewise.a.extrema`.

Select the Function and choose **Find extrema**. Leaving both window bounds empty uses the declared domain. Enter two finite bounds to restrict the Study and select which endpoints to include. The result gives a coordinate, branch and unit for each attaining point, or the interval for a constant branch. An open boundary can contribute an unattained infimum or supremum. A domain consisting of one included point has equal minimum and maximum. An empty domain has neither. A gap removes its points from the Study.

The public operation `MATHEMATICS_EXPLORER_API_v1/analyzePiecewiseExtrema` takes the Dataset ID, its current revision and an optional window with `lower`, `upper`, `lower_closed` and `upper_closed`. The returned `study_json` contains the exact rational bounds and the registered Numeric witness receipt for a nonempty result. Unsupported degree, an unbounded effective component, incompatible units or an unrepresentable required witness produce a refusal. Earlier evaluation-only Functions keep their original permissions.
