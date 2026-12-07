# Trigonometry and plane geometry

For ordinary function declarations, see the [elementary expression commands](USER_GUIDE.md#elementary-editor-expressions-and-trigonometric-identities). This Study remains the existing typed degree/radian calculation and geometry interface.

In Mathematics Explorer, open **Study → Trigonometry and plane geometry…**. Choose the calculation and the angle unit, enter the values and select **Calculate**. The result appears in the same dialog. Editing an input clears the displayed result. Switching calculations restores the inputs and angle unit you last used for that calculation in this dialog.

## Angle and phase shift

Enter **30 deg** for Angle and **60 deg** for Phase shift. Their sum is 90 degrees. The shifted point is at the top of the unit circle. The Study displays cosine as −0, sine as 1 and tangent as undefined. The degree input allows the Study to recognize this exact quarter turn. For a nearby angle, the tangent can have a very large finite magnitude and its sign depends on which side of the pole you entered.

![The Study displays the unit-circle coordinates and undefined tangent for 30 degrees plus 60 degrees.](figures/trigonometry/quarter-turn.png)

Choose **Unit circle…** to see both directions. The open circle marks the original angle. The diamond marks the angle after the phase shift. Click either marker or use its **Project** control to read the cosine on the X axis and sine on the Y axis. For the original 30° angle these are approximately 0.8660254 and 0.5. For the shifted 90° angle they are 0 and 1. The controls also work when both markers occupy the same position. Editing the original inputs clears the drawing until the next successful calculation.

![The dashed blue radius ends at the open circle for 30 degrees. Its horizontal and vertical projections mark the cosine and sine. The diamond sits at the top of the unit circle for 90 degrees.](figures/trigonometry/unit-circle-projection.png)

Use **Inverse trigonometry** for a dimensionless input. For 0.5 the principal arcsine is 30 degrees and the principal arccosine is 60 degrees. Arcsine and arccosine require inputs between −1 and 1. Arctangent accepts other finite real inputs.

## Periodic curves

In **Angle and phase shift**, select **Calculate**, then **Periodic curves…**. Choose **Sine** or **Cosine**. The horizontal axis shows displacement δ from the entered angle θ, covering one full turn in either direction. The solid line shows the original angle plus δ. The dashed line also includes the entered phase shift φ. A positive phase shift moves each peak to the left.

For θ = 30° and φ = 60°, the sine readouts at δ = 0 are approximately 0.5 and exactly 1. They match the vertical coordinates of the two unit-circle points. With **Cosine** selected, compare the horizontal coordinates instead. In radians, θ = π/6 and φ = −π/3 give sine readouts of approximately +0.5 and −0.5.

![The two native sine curves for a 30-degree angle and a 60-degree phase shift.](figures/trigonometry/periodic-sine.png)

Each turn has 64 equal angular steps. Radian coordinates on the plot are rounded representations of these fractions of a turn. Re-evaluating a rounded coordinate very close to a zero crossing can change the sign of a value close to zero.

Use **Fit view** to restore the displayed extent. Switching between sine and cosine or reopening the periodic window reuses the reviewed samples. After changing an input, select **Calculate** again before opening the new curves.

## Polar and Cartesian coordinates

For **Cartesian to polar**, enter X = 3, Y = 4 and coordinate unit mm. The radius is 5 mm and the angle is approximately 53.1301 degrees counterclockwise from positive X. At the origin the radius is zero and the direction is undefined.

The signed principal direction comes from the Numeric two-argument arctangent. The second direction uses the registered nonnegative polar frame. Near its angular cut the frame may display zero while the signed result still identifies the direction of a small displacement. **Polar to Cartesian** takes the angle and a nonnegative radius in the chosen coordinate unit.

## Triangle laws

For **Triangle · cosine law**, enter sides 3 and 4 mm and an included angle of 90 degrees. The opposite side is 5 mm. The Study evaluates the equivalent half-angle form of c² = a² + b² − 2ab cos C to retain small differences between nearly equal sides.

![The cosine-law Study returns the third side in millimetres.](figures/trigonometry/triangle.png)

For **Triangle · sine law**, enter **Side a opposite A** = 5 cm, **Angle A** = 90 degrees and **Angle B** = 30 degrees. The remaining angle is 60 degrees, side b is 2.5 cm and side c is approximately 4.33013 cm. The calculation uses b/a = sin B / sin A and c/a = sin C / sin A. All three interior angles must be positive.

Each calculation has a registered Job in the current Session. **Cancel Job** acts on that calculation. The Study presents its results directly and leaves the scientific Dataset Registry untouched.
