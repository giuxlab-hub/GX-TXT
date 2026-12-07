# Fourier partial sums from a measured curve

In **Mathematics Explorer → Study → Fourier partial sums…**, select the source Dataset, time variable and response variable. Enter the physical period in the unit shown beside **Period**. The fitted order determines how many harmonics the model estimates. The retained order determines how many of those fitted harmonics to draw in the partial sum. Use zero to see the DC level on its own.

Select **Fit and review**. The report names the source, period, phase origin, frequency, solver and response unit. Scroll down for the individual cosine and sine coefficients, amplitudes and phases. The sample table shows the first eight observations in their original order. The maximum residuals cover all observations.

![Fourier controls reviewing a sixteen-observation Dataset with an eight millisecond period, two fitted harmonics and one retained harmonic.](figures/fourier/fit-and-review.png)

## A 125 Hz example

The measured time starts at 3 ms. With a period of 8 ms, the fundamental is 125 Hz. For phase θ = 2π(t − 3 ms)/(8 ms), these observations follow (2 + 1.5 cos θ + 0.7 sin(2θ)) V.

The fitted order of two recovers the 2 V DC level, the 1.5 V first cosine and the 0.7 V second sine. Retaining only the first harmonic removes the 250 Hz component. The maximum discrepancy at the measured times grows from about 4.44 × 10⁻¹⁶ V to 0.7 V. On irregular samples, changing **Fitted harmonics** can change every coefficient. Changing **Retained orders** preserves the retained coefficients from the full fit.

## Publish and read the Graph

Enter a new Dataset ID and select **Publish Graph**. The derived HDF5 Dataset contains the display time grid, the full fit and its partial sum. The Graph links to the original observations and the new reconstruction. An open marker identifies a measurement, the solid curve follows the full fit, and the dashed curve follows the partial sum.

![Native Graph with open markers at sixteen observed times, a solid full fit and a dashed first-order partial sum. The axes show milliseconds and volts.](figures/fourier/observations-and-partial-sum.png)

The model phase convention is Aₖ cos(kθ − φₖ). Phase is undefined for exactly zero amplitude and sensitive to rounding when the amplitude is very small. A full-period uniform grid can use orthogonal discrete Fourier coefficients. Other admitted grids use least squares. Both residuals describe agreement at the observed coordinates. Establishing convergence of a continuous Fourier series requires information beyond these samples.

## Compare several orders

Enter `1 0 2` in **Retained orders (space-separated)** with **Fitted harmonics** set to 2. Select **Fit and review**. Each row gives the maximum absolute error for that order at all measured times. The report follows the order you entered. A duplicate or out-of-range order must be corrected before publication.

In this example, the order-zero line is the fitted DC level of 2 V. The first-order curve preserves the first harmonic. The full second-order fit includes both harmonics. **Publish Graph** records the three curves and the original observations, with their common physical time axis. In the Graph below, the legend shows the marker and line pattern for each series.

![Native Fourier Graph showing original observations as open circles, order one as a dashed line, the DC level as a dotted line and the full fit as a solid line.](figures/fourier/fourier-legend.png)

## Store and reopen a fitted Function

After **Publish Graph** succeeds, choose **Store Function…**, select the retained order, and enter a new Dataset ID and title. To compare two orders later, store each under its own ID. The 125 Hz example above gives 2 V throughout the admitted reconstruction interval for order zero. At 4 ms, order one gives 3.060660171779821 V and order two gives 3.760660171779821 V.

Open the stored Dataset in the Dataset Browser. **Formula** shows the included harmonics, the phase definition and their coefficients. **Scientific details** identifies the measured time and response variables, their units, the fitted order and the distinction between measurement and display bounds. Select **LaTeX** to inspect the complete typeset representation. A portable Session carries the stored Function and its checked source references.

![Native Function Viewer at 640 by 480 showing the complete sum from harmonic 1 through 2, the phase definition and the beginning of the coefficient table.](figures/fourier/stored-fourier-function.png)

### Sample the saved Function from a script

Declare `MATHEMATICAL_MODEL_PROVIDER_API_v1` in a Python or GNU Octave Script Job. Replace `sweep_function_2` with the Dataset ID you used in **Store Function…**. The examples request five time coordinates in milliseconds and read the modeled voltage in volts.

```python
import numpy as np
from gxtxt import gxtxt_api_call

api = "MATHEMATICAL_MODEL_PROVIDER_API_v1"
reply = gxtxt_api_call(api, "evaluate_dataset_function",
                       ["sweep_function_2", np.array([11.0, 4.0, 10.5, 4.0, 3.0])])
samples = reply["evaluation"]["result"]
print(samples["xq"], samples["coordinate_unit"], samples["yq"], samples["unit"])
```

```octave
api = 'MATHEMATICAL_MODEL_PROVIDER_API_v1';
reply = gxtxt_api_call(api, 'evaluate_dataset_function', {'sweep_function_2', [11, 4, 10.5, 4, 3]});
samples = reply.evaluation.result;
disp(samples.xq); disp(samples.coordinate_unit); disp(samples.yq); disp(samples.unit);
```

The rows follow the requested order, including repeated coordinates. In the order-two example, both requests at 4 ms give 3.760660171779821 V. The 11 ms result is a fitted extrapolation beyond the last observation at 10.5 ms. The saved reconstruction ends at 11 ms, so a request at 11.5 ms is refused.

In Algebra, select the stored Function and choose **Evaluate samples…**. The read receipt's `sample_evaluation_available` field reports this capability. The list returned by `list_algebra_operations` contains binary Algebra rules and is empty for this provider. Stored Fourier Functions support value sampling. Model tangents and ordinary first derivatives have separate provider requirements.

In the sample table, **Outside observed interval** refers to the original observation times. In this example the 3 ms and 10.5 ms endpoints both show **No**. The 11 ms row shows **Yes**. Every voltage in the table is a model estimate. To inspect an actual measurement, open the source Dataset named in **Scientific details**.

![The five-row Algebra table shows Yes at 11 ms, No at both observation endpoints and both 4 ms entries, and gives both time intervals below the table.](figures/fourier/algebra-samples-observed-interval.png)
