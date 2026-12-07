# Weighted Regression Session Generator

Weighted Regression 1.0.2 creates a GX-TXT Session with two deterministic Datasets for the Regression analysis module.

| Dataset | Rows | Raw source |
| --- | ---: | --- |
| `regression.linear` | 41 | `raw/weighted_linear_regression.csv` |
| `regression.polynomial` | 61 | `raw/weighted_polynomial_fitting.csv` |

Both Datasets contain the dimensionless predictor `x` (unit `1`), the measured response `y`, reference response `reference_y`, and measurement standard uncertainty `sigma_y` in volts. The `weight_inv_variance` column contains `1/sigma_y²` in V⁻². The files `metadata/ground_truth_linear.txt` and `metadata/ground_truth_polynomial.txt` record the generating coefficients and seeds.

Open the generated Session and run **Analysis → Regression**. Its initial configuration fits `regression.linear` using `x`, `y` and `sigma_y` with **inverse_variance_uncertainty**. Regression calculates inverse-variance weights from the selected standard uncertainty. Results use the prefix `regression.linear.result`.

For the cubic fit, choose `regression.polynomial` as the primary source, select the same three variables, choose **polynomial** with degree **3**, and use a distinct output prefix such as `regression.polynomial.result`.

License: GNU GPL v3 or later.
