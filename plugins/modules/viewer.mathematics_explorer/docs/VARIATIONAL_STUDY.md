# Compare a prescribed path with a solved trajectory

Open **Study → Lagrangian action and residual…** in a Session. For a mass m and stiffness k the Study uses L(q,v) = ½mv² − ½kq². The action is the time integral of L, measured in J·s. For variations that vanish at the endpoints, a stationary path satisfies R = m q″ + kq = 0 throughout the interior. R is a force measured in newtons.

## Evaluate a path you supply

1. Choose **Straight-line reference**, mass `2` kg and stiffness `3` N/m, then **Evaluate path**. The prescribed displacement increases from 1 m to 3 m in one second at a constant 2 m/s.
2. Compare the exact action of −2.5 J·s with the 17-point trapezoidal result of −2.50390625 J·s. The acceleration is zero on this reference, so R = kq. Its endpoint values are +3 N and +9 N. The positive residual in the interior shows that this imposed path does not satisfy the oscillator equation.
3. To use observations, select **Dataset trajectory**, choose the Dataset, and identify its time and displacement variables. Supply 3–512 finite, strictly increasing time coordinates with corresponding displacements and compatible physical units. Choose **Evaluate path** after changing a source or setting.

![Straight-line reference Review showing the signed action difference, interior peak and endpoint residuals](figures/variational/reference.png)

Time differences amplify measurement noise. Endpoints use one-sided estimates. Compare endpoint residuals separately from the interior and consider the sampling interval when interpreting either. **Publish Graph** saves a Dataset with time, displacement, velocity, Lagrangian, momentum and signed residual. The prescribed-path Graph displays displacement, Lagrangian and residual against time.

## Solve from initial conditions

Choose **Solve initial-value problem** to integrate m q″ = −kq. Use mass `2` kg, stiffness `8` N/m, initial position `0.75` m, initial velocity `-0.5` m/s, duration `3.141592653589793` seconds and `65` output samples. Choose **Solve and review**. The natural angular frequency is 2 rad/s, so this interval covers one period.

Enter an unused Dataset ID, choose **Publish Graph**, and reopen the Graph from the Session. The four panels show position, velocity, mechanical energy and the sampled residual. The initial energy is 2.5 J. Read the scale of the energy panel before interpreting the small numerical drift. At the ends, the sampled differentiation rule can give much larger residuals than in the interior.

![Reopened solved trajectory showing one oscillation, energy close to 2.5 J and larger endpoint residuals](figures/variational/solved-graph.png)

## Fix both endpoints of a free-particle path

Choose **Fixed-endpoint free particle** in the path selector. Enter the mass,
duration, initial and final positions, and the number of equal velocity
intervals. To require a position at an interior time, enter its knot index and
position. Knot 0 is the start. With four intervals over four seconds, knot 2
is at two seconds.

For a 2 kg particle moving from 0 m to 4 m in 4 s, choose four intervals.
With the two waypoint fields empty, **Solve and review** gives 1 m/s on every
interval and an action of 4 kg·m²/s. Fixing the position at knot 2 to 0.5 m
changes the interval velocities to 0.25, 0.25, 1.75 and 1.75 m/s. The minimum
action is then 6.25 kg·m²/s. The kink represents the imposed waypoint.

![Fixed-endpoint Study showing the prescribed 0.5 m position at knot 2, four interval velocities and the action](figures/variational/free_particle_review.png)

Choose **Publish Graph** to store the time and displacement Dataset and its native Graph. After reopening the Session, the Graph uses the same Dataset. Its slope changes at the prescribed position of 0.5 m at 2 s.

![Displacement in metres against time in seconds, with the slope changing at the prescribed interior position](figures/variational/free_particle_graph.png)

If all prescribed positions coincide, the unique minimum is the constant
path. The numerical solver can stop at its starting point with status 102.
In that case the Study reports the solver status and checks the returned
velocities, kinetic action, both first variations, equality residuals,
reconstructed equality multipliers and stationarity norm for exact zero.
The SQP backend also returns its own multiplier estimates. The Study uses
the reconstructed equality multipliers for the physical position sensitivities. With positive mass and time step,
zero attains the lower bound on kinetic action. Any discrepancy prevents
publication under this qualification.

The Job minimizes the interval kinetic action for a piecewise-linear position.
It checks the numerical first variation against the constant velocity expected
on each span between fixed positions. The displayed velocity gradient has units
kg·m. Only variations preserving the declared positions are admissible.
**Publish Graph** stores the calculated knot positions in the Dataset and draws
straight segments between them. The provenance retains the constraints, the
interval velocities, the first variation and the solver diagnostics.

## Store a state or a Function

Choose **Study → Legendre transform at one state…** for a single instant. Each row describes an independent Cartesian coordinate. Enter the position, velocity, positive mass and signed stiffness in the displayed units, then choose **Evaluate state**.

In the example below, the east coordinate has q = 3 m, v = −1.5 m/s, m = 2 kg and k = 4 N/m. The north coordinate has q = −2 m, v = 2 m/s, m = 3 kg and k = −2 N/m. The ordered momenta are −3 and +6 kg·m/s. Their kinetic and potential energies sum to 22.25 J. After checking the comparison, **Store state Dataset** saves both coordinates and the total Hamiltonian in one row.

![Reviewed east and north coordinates showing both signed momenta and the total Hamiltonian](figures/variational/state.png)

For a reusable quadratic formula, choose **Study → Declare quadratic Lagrangian or Hamiltonian…**. Select **Lagrangian L(q,v)** or **Hamiltonian H(q,p)**, name the coordinate and enter the mass and stiffness. Choose **Review Function**, then **Store Function** with an unused Dataset ID. Open the Dataset in the Function Viewer to inspect its notation, parameters and units.
