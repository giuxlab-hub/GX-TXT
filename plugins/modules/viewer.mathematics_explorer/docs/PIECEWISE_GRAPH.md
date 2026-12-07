# Study a saved piecewise Function

This example uses the stored Function `sci_piecewise_repeated_label`. On its negative branch the response is x. On its nonnegative branch the response is x². Both branches have the display name **shared**. Their source node IDs, **negative** and **nonnegative**, identify which expression supplies each sample.

1. Open the example Session in GX-TXT. In **Mathematics Explorer**, open **Study** and choose **Study a piecewise Function…**.
2. Select the Function under **Function Dataset** and enter **9** under **Maximum samples**. Leave both window fields empty to study the complete stored interval. For a narrower range, enter both window bounds in the coordinate Unit.
3. Choose **Review intervals**. The report gives the node ID, interval, sample count and first and last sampled coordinate for each branch. Changes to the selected Function, sample allowance or window require a fresh review.

![Native Study report for nine samples, showing the negative and nonnegative source nodes.](figures/piecewise/interval-review.png)

The interval `[−2, 0)` receives five samples. Its last coordinate appears as `-5e-324`, the nearest binary64 number below zero. The interval `[0, 2]` receives four samples and owns the value at zero. With an unbounded branch, enter a finite window before reviewing. If the sample allowance cannot cover all the selected intervals, increase it within the Function’s stored limit or narrow the window.

## Save the sampled Graph

Enter a **New Dataset ID prefix** that is available in the Session and a **Graph title**, then choose **Publish Graph**. The report gives the committed Dataset IDs and Graph reference. The publisher creates one sample table and one Graph series per connected interval. This keeps disconnected branches separate when the Graph is reopened. Each table records the original Function Dataset and revision, the branch, and the source and execution profiles used to obtain its values.

For a historical Function, Study checks interval boundaries and evaluates each branch with the Unit definitions authenticated when the Function is opened. If these belong to an earlier Unit Registry, each published table records both the original and the active Registry fingerprints.

In this example, the GUI created `gui125_piecewise.part1`, `gui125_piecewise.part2` and `plot.dataset.xy/p0001`. The Graph contains nine samples. The last negative coordinate and zero fall on the same screen pixel at this scale; the two saved tables distinguish them. The right-hand branch is drawn through its four stored samples.

![Native Graph with the negative and nonnegative series labelled by interval.](figures/piecewise/published-graph.png)

## Read the shape of the published Graph

For the stored Function, f(x) = x on [−2, 0) and f(x) = x² on [0, 2]. Both coordinates have Unit `1`. Locate the two branches and their join in the published Graph above. The following results follow from the stored expressions.

- **Sign and roots.** The response is negative on [−2, 0), zero only at x = 0, and positive on (0, 2].
- **Extrema.** Both branches increase. The minimum is f(−2) = −2 and the maximum is f(2) = 4. The Function increases through its root at the join.
- **Slope.** The derivative is 1 on (−2, 0) and 2x on (0, 2). At zero the Function is continuous, but the one-sided slopes are 1 and 0. There is no single tangent at the join.
- **Signed integral.** From −2 to 0 the contribution is −2. From 0 to 2 it is 8/3. Their sum is 2/3.

**Curvature** measures how quickly the tangent direction turns per unit of arc length. For these dimensionless Euclidean coordinates, its magnitude on a smooth graph is κ = |f″| / (1 + (f′)²)^(3/2). Use equal coordinate scales when interpreting the shape visually. The straight branch has zero curvature. The quadratic branch has constant second derivative 2, yet its curvature decreases as 2 / (1 + 4x²)^(3/2). At x = 1/2 the saved Function evaluates to 1/4 and its analytical curvature is 1/√2. At the corner x = 0 ordinary smooth-curve curvature is undefined. Neither open branch changes concavity.

The Graph connects nine sampled values. Read a branch's table to inspect the coordinates behind a segment. In a separate evaluation of this same saved Function, squaring the smallest positive binary64 input rounded to zero. The source expression remains positive there. A rounded zero alone cannot establish another root, and the corners of drawn segments cannot establish curvature.

**Cancel Job** requests cancellation of the active operation. Wait for its terminal status in the report or in **Jobs**. Closing the Study dialog leaves a running Job accessible in **Jobs**. If a later Graph operation fails after Dataset publication, use the committed Dataset IDs and any Graph reference in the report to inspect what was saved.
