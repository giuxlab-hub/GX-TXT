# Sample a Laplace transform or store its formula

Open a Session and choose **Study → Unilateral Laplace transform…**. The mode determines what you can publish. **Step**, **Exponential**, **Damped sine** and **Damped cosine** evaluate analytic transforms at selected complex coordinates. **Rectangular pulse (formal)** stores a Function with its integral, parameters, units and domain.

## Evaluate a 3 V step

1. Select **Step**. Enter amplitude `3000` and signal unit `mV`.
2. Set **Re(s)** to `2` in reciprocal seconds. Enter `-4 0 4` for **Im(s) samples** in rad/s.
3. Choose **Evaluate transform**. For this causal step, F(s) = 3/s in the example’s SI units and s = 2 + iω. The integral converges for Re(s) > 0. A nonzero step evaluated on the boundary requires a different real coordinate.

![Review of the 3000 mV step showing the convergence condition and three complex samples](figures/laplace/step-review.png)

Read the rows in the order you entered them. At −4 rad/s the transform is 0.3 + 0.6i V·s. At zero imaginary coordinate it is 1.5 V·s. At +4 rad/s it is 0.3 − 0.6i V·s. That middle value is evaluated at s = 2 per second.

Enter an unused Dataset ID and choose **Publish Graph**. Open the result from **Plots**. The horizontal axis is the imaginary coordinate at the fixed real coordinate. The two traces show the real and imaginary parts in V·s. The lines in this example connect the three evaluated samples.

![Native Graph of real and imaginary transform values at the three signed angular frequencies](figures/laplace/step-graph.png)

## Store the formal transform of a finite pulse

Select **Rectangular pulse (formal)**. Enter amplitude `2000`, unit `mV` and pulse duration `0.25` seconds, then choose **Review expression**. The signal equals its stated amplitude A over the interval from 0 to T and vanishes outside it. Its finite duration gives convergence throughout the complex plane.

![Review expression showing the finite pulse integral and its value at the removable singularity](figures/laplace/pulse-review.png)

For s ≠ 0 the integral gives F(s) = A(1 − exp(−sT))/s. At s = 0 use the pulse area AT. In this example it is 500 mV·s, equivalent to 0.5 V·s.

Enter an unused Dataset ID and choose **Store Function**. Open that Dataset in the Function Viewer. On **Formula**, inspect its integration limits, exponential kernel and differential. Choose **Copy whole formula LaTeX** and wait for the copy confirmation before pasting. The **LaTeX** tab also displays the stored notation. Review again after changing the amplitude, unit or duration.

![Stored Function with integral from zero to T and controls for whole-formula LaTeX](figures/laplace/pulse-function.png)
