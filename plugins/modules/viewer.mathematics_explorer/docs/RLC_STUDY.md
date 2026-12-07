# Compare series and parallel RLC responses

With the same three components, a voltage-driven series circuit and a current-driven parallel circuit produce different Bode Graphs. This walkthrough uses an ideal 100 Ω resistor, a 0.01 H inductor and a 1 µF capacitor. Enter the capacitance as `1e-6` F.

## Review the series circuit

In an open Session, choose **Study → Series RLC frequency response…**. The input voltage drives all three components in series. The output is the voltage across the capacitor.

1. Enter `100` for resistance, `0.01` for inductance and `1e-6` for capacitance.
2. Select **Hz** and enter `100 1000 1591.5494309189535 10000` under **Frequency samples**. The third frequency is where the inductor and capacitor reactances cancel. If you select **rad/s**, enter angular frequencies instead. The same cancellation point is 10,000 rad/s.
3. Choose **Review response**. Review uses the frequencies you enter. The example pictured below uses 121 samples from 10 Hz to 100 kHz. Its highest sampled gain is about 1.24 dB.

![Series circuit Review showing impedance magnitude and capacitor voltage gain for 121 samples](figures/rlc/series-review.png)

At angular frequency ω = 2πf, write s = jω. The input impedance in ohms is Z = R + sL + 1/(sC). The capacitor voltage ratio is (1/(sC))/Z. At reactance cancellation, Z = 100 Ω and the ratio for these component values is −j. That gives a gain of 0 dB and a phase of −90°. The gain reaches its peak at a lower frequency.

## Publish and reopen the Graph

Enter an unused **New Dataset ID** and a **Graph title**, then choose **Publish Graph**. If you change the components, frequencies or frequency unit, review the new response before publishing. The HDF5 Dataset retains both frequency coordinates and the complex impedance and transfer values. The native Graph shows gain in dB above phase in degrees, with frequency in Hz on a logarithmic axis. Reopen the saved Graph from the Session’s Plots list.

![Reopened series Graph showing the capacitor voltage gain and phase versus frequency in Hz](figures/rlc/series-bode.png)

If publication reports an error after saving the Dataset, use the Dataset ID in the report to inspect the saved values. An allocated Graph reference can survive an initialization failure before the Graph can be opened. If the Graph was saved and rendering failed later, look for it in the Session’s Plots list.

## Compare the parallel circuit

Choose **Study → Parallel RLC current response…**. Use the same component values and frequencies, and choose **Review response**. Here the source injects current into three parallel branches. The Graph measures resistor current divided by injected current.

The input impedance in ohms is Z = 1/(1/R + 1/(sL) + sC). The resistor current ratio is Z/R. At 10,000 rad/s the two reactive branch currents cancel. The input impedance is 100 Ω, and the current ratio is 1, with 0 dB gain and 0° phase.

![Parallel circuit Review showing the sampled impedance and resistor current gain](figures/rlc/parallel-review.png)

The 121-point sweep pictured here includes 1,584.89 Hz near resonance. Its highest sampled gain is just below 0 dB. Include 1,591.5494309189535 Hz explicitly to evaluate resonance for these component values.

Publish with a second unused Dataset ID so that both tables remain available. The parallel Graph peaks near resonance and falls away on both sides. Its phase passes through 0°. The series Graph above shows the capacitor voltage, whose phase passes through −90° at the same resonance.

![Reopened parallel Graph showing resistor current gain and phase versus frequency in Hz](figures/rlc/parallel-bode.png)
