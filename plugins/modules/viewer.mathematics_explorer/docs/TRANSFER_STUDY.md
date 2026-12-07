# Read a continuous transfer response

Use **Study → Continuous transfer response…** to evaluate a dimensionless output/input ratio at the frequencies you choose. Each input stage accepts a proper transfer function of order zero, one or two. Enter real coefficients in descending powers of s with seconds as the time base.

## Check a single stage

1. Select **Single stage (A)**. Enter numerator `1 2` and denominator `1 4 3`. The model is H(s) = (s + 2)/[(s + 1)(s + 3)].
2. Choose **Hz**, enter `0.1 0.3 1 3 10 30 100`, and choose **Review response**.
3. Check the numerator zero at −2 and denominator poles at −3 and −1, all in reciprocal seconds. Setting s = 0 gives a DC gain of 2/3. Review lists the entered polynomial roots before cancellation. Its stability indicator tests the denominator roots. Establishing internal stability also requires information about the physical realization.

![Single-stage Review with the two denominator roots, numerator zero and DC gain of 0.666666667](figures/transfer/single-review.png)

## Compare two stages

Enter numerator `1` for each stage. Use `1 1` for the stage A denominator and `2 1` for stage B. Choose **rad/s** and enter `1 2`. Choose **Review response** after changing the combination.

- **Cascade (A then B)** assumes ideal stages without loading. At 1 rad/s their product is −0.1 − 0.3i.
- **Ideal parallel sum (A + B)** and **Ideal parallel difference (A − B)** add or subtract the two complex responses at each frequency.
- **Response quotient (A / B)** uses B as the divisor. At 1 rad/s the result is 1.5 + 0.5i. Both stages must have defined responses there, and B must be nonzero. Swapping the two coefficient sets gives 0.6 − 0.2i.

## Publish a sweep containing a notch

Return to **Single stage (A)**. Enter numerator `1 0 49`, denominator `1 4 3`, and frequencies `1 7 100` in **rad/s**. Choose **Review response**, enter an unused **New Dataset ID**, and choose **Publish Graph**. Open the saved Graph from **Plots**.

At 7 rad/s, s = 7i makes the numerator zero. The Dataset keeps all three rows. The middle row has zero complex response, gain −∞ dB, undefined phase and a finite-Bode flag of 0. Each Graph panel shows markers for the two finite observations. The Graph uses Hz on its frequency axis, so the marker for 1 rad/s appears at about 0.159 Hz. Add more sample frequencies and review again to resolve the shape around the notch.

![Reopened notch Graph showing two finite observations in the gain and phase panels](figures/transfer/notch.png)
