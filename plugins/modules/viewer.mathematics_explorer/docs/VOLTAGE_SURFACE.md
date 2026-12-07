# Study a saved voltage surface

The example Function `m05_octave_active` stores `z = x(1 + 2y)`, with x and z in volts and y dimensionless. Its declared domain is `−2 ≤ x ≤ 1` V and `0 ≤ y ≤ 1`. Use the example Session containing this Function. Review evaluates the chosen coordinates. Publication saves those values as a separate Dataset and creates a native Graph.

1. In Mathematics Explorer, choose **Study**, then **Study a physical surface…**. Select `m05_octave_active` under **Function Dataset**.
2. Enter `-2 0 1` in **X coordinates (V)** and `0.25 1` in **Y coordinates (1)**. Choose **surface** under **Graph style**.
3. Choose **Review grid**. The status shows the declared domain, the two axis ranges and the response range across six grid points. The coordinates form a rectangular grid. Every selected x is paired with every selected y. Editing the coordinates requires a fresh review.

![Physical Study after reviewing three voltage coordinates and two dimensionless coordinates. The six responses range from minus six to three volts.](figures/voltage/review.png)

Read the three results in increasing X order (−2 V, 0 V, 1 V).

- At y = 0.25, the responses are −3 V, 0 V and 1.5 V.
- At y = 1, the responses are −6 V, 0 V and 3 V.

4. Enter an unused **New Dataset ID** and a **Graph title**. Choose **Publish Graph**. Wait for the Job to finish and check the reported Dataset and Graph identities. In the illustrated Session they are `gui134_surface` and `plot.dataset.xyz/p0001`.
5. Reopen the saved Graph from the Session tree. Its axes retain the units of the stored Function. At 100% zoom the full 1600 × 900 image can extend beyond the window. Use the scrollbars to see its edges or choose **Fit**.

![Reopened native Graph with the voltage response on the z-axis and the two physical inputs on the x- and y-axes.](figures/voltage/reopened-graph.png)

A request outside the Function's closed domain produces a Job error. Correct the coordinates and review again. If rendering fails after publication, inspect the reported Dataset and Graph identities before retrying.

## Locate the minimum and maximum on a rectangle

After **Review grid**, choose **Find rectangle extrema**. The calculation covers the closed rectangle from the first to the last coordinate on each axis. It uses the admitted bilinear Function and its fixed parameter. The result identifies whether you selected the full declared domain or a subrectangle.

On the example grid above, the minimum is −6 V at X = −2 V, Y = 1 and the maximum is 3 V at X = 1 V, Y = 1. For these bounds the domain also includes lower Y values outside the reviewed rectangle. For a different example, X bounds −0.5 and 0.5 V and Y bounds 0.25 and 0.5 give a minimum of −1 V and a maximum of 1 V.

The Function is affine along each axis when the other is fixed. Its value inside the rectangle is a weighted average of the four corner values. The result lists every corner attaining either extremum and every complete edge shared by two such adjacent corners. Exact rational values are computed from the stored binary64 coordinates and parameter. The displayed Numeric evaluations retain the rounding of the original provider. This operation is available for the declared bilinear voltage Function.

Python and Octave can call `MATHEMATICS_EXPLORER_API_v1/analyzeSurfaceExtrema` with the stored Dataset ID, a `grid_yx` request with two binary64 bounds on each axis, and the expected Dataset revision. Each extremum has exact `numerator` and `denominator` strings, attaining `corners` and `edges`. The separate corner records contain coordinates and the registered `evaluated_z`, and the report includes the original source and sampling receipt.

## Draw contour lines from the sampled grid

Choose **contour3** and enter the number of response levels to draw. The default is 12. Review the grid and publish using a new Dataset ID. The Graph retains the full sampled grid and its physical units. Changing the number of levels affects the Graph drawing only.

In the six-point example, five levels span −6 V to 3 V. The native renderer draws lines at −3.75 V, −1.5 V and 0.75 V. Each extreme touches a single corner, so neither extreme produces a line segment. Between grid edges, the drawing uses straight segments to approximate the contour.

## Read the sampled partial derivatives

For an interior example, enter `-2 -0.5 0 1` for X and `0 0.25 1` for Y, then choose **Review grid**. In **Sampled partial derivatives**, select X = −0.5 V and Y = 0.25, then **Evaluate partials**. The X component is 1.5 V/V and the Y component is −1 V/1. Each is computed along its own coordinate, holding the other coordinate fixed.

Select X = −2 V, keep Y = 0.25 and choose **Unavailable** for endpoints. The X component is unavailable and the interior Y component is −4 V/1. Choose **One-sided** to evaluate the X component using the first two voltage coordinates.

## Reproduce the grid in a registered Job

Read the stored Function with `MATHEMATICAL_MODEL_PROVIDER_API_v1/read_dataset_function`. Use its Dataset revision when calling `MATHEMATICS_EXPLORER_API_v1/publishSurfaceGraph`. The public operation receives the Function ID, a grid request and publication options. The grid request uses coordinate IDs x and y, Units V and 1, and layout `grid_yx`. Supply the three X coordinates and two Y coordinates shown above as binary64 vectors. Rows of the published response matrix correspond to Y, and columns correspond to X. Set `output_id` to a new Dataset ID, specify a title, and set `expected_dataset_revision` to the revision you read. Select `surface`, `mesh` or `contour3` as the style. For `contour3`, the optional `contour_levels` setting requests 2 to 512 evenly spaced response levels. The result identifies the committed Dataset and Graph.

## Read the sampled values in Python or GNU Octave

In the Script editor for the example Session, choose Python or GNU Octave. Both examples read the saved Function on the same grid. The rows follow the dimensionless Y coordinates 0, 0.25 and 1. The columns follow the X coordinates −2, −0.5, 0 and 1 V.

### Python

```python
import numpy as np
from gxtxt import gxtxt_api_call

source = "m05_octave_active"
x = np.array([-2.0, -0.5, 0.0, 1.0])
y = np.array([0.0, 0.25, 1.0])
request = dict(layout="grid_yx", coordinate_ids=["x", "y"], coordinate_units=["V", "1"], x=x, y=y)
sample = gxtxt_api_call("MATHEMATICAL_MODEL_PROVIDER_API_v1", "sample_surface_dataset", [source, request])
field = sample["samples"]["z"]
assert sample["dataset"]["coordinate_units"] == ["V", "1"] and sample["dataset"]["response_unit"] == "V"
assert np.array_equal(field, (1 + 2*y[:, None]) * x)
print(field)
```

### GNU Octave

```octave
source = 'm05_octave_active';
x = [-2; -0.5; 0; 1];
y = [0; 0.25; 1];
query = struct('layout','grid_yx','coordinate_ids',{{'x','y'}}, ...
               'coordinate_units',{{'V','1'}},'x',x,'y',y);
sample = gxtxt_api_call('MATHEMATICAL_MODEL_PROVIDER_API_v1','sample_surface_dataset',{source,query});
z = sample.samples.z;
assert(isequal(z,(1+2*y)*x.') && strcmp(sample.dataset.response_unit,'V'));
assert(isequal(sample.dataset.coordinate_units(:),{'V';'1'}));
disp(z);
```

Both Jobs return this voltage matrix. The middle row is the slice at Y = 0.25. The assertions check the response against the declared formula and verify the reported units.

| Y | X = −2 V | X = −0.5 V | X = 0 V | X = 1 V |
| ---: | ---: | ---: | ---: | ---: |
| 0 | -2 V | -0.5 V | 0 V | 1 V |
| 0.25 | -3 V | -0.75 V | 0 V | 1.5 V |
| 1 | -6 V | -1.5 V | 0 V | 3 V |
