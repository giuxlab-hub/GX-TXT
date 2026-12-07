# Find the original Mathematics Explorer commands

## Save and reopen an Algebra calculation

Choose the result under **View formula**, then **File → Save model**. In a fresh GX-TXT process, open the same Session. In Mathematics Explorer choose **File → Open…**, open the saved document and select **Algebra**. The Workspace retains its ordered results and the selected formula. You can inspect and copy its full LaTeX while GX-TXT checks current input revisions.

![The reopened Workspace shows a saved sum, its inspector, and the controls for the current operands.](figures/algebra/reopened-algebra-workspace.png)

When both inputs pass verification, **Apply** becomes available. To publish again, run a new calculation on those verified inputs, wait for its result and select that result before choosing **Publish result…**. If an input has changed or is unavailable, read the status for the failed check. The original saved formula remains available for inspection.

Select an operand or result under **View formula**, select a term on its Canvas and zoom or scroll. Switch to another entry and back to see the saved selection for that occurrence. **File → Save model** keeps each entry’s view for reopening. An older Workspace without a saved view for an entry uses its default view.

![Operand B reopens with the selected expression enlarged and a status message about revision verification.](figures/algebra/reopened-algebra-occurrence.png)

### Keep a Workspace layout

In **Settings → Tabs**, choose which pages to show. Hiding the current page selects another visible page. In **Settings → Panels**, hide **Algebra formula canvas** to give more space to History. The selected result and the History cursor stay in place.

![The expanded History pane shows an active addition, an undone addition and a message that the layout has changed.](figures/algebra/changed-layout.png)

Use **File → Save model** to retain this Workspace’s selected tab, panels and split. Before the first save the Viewer uses user defaults. **Restore default layout** restores the view controls. The pending calculation can still be cancelled using **Workspace → Cancel Algebra request** when its operation palette is hidden.

![The saved Workspace layout has its inspector hidden and the unsaved-layout notice has cleared.](figures/algebra/saved-layout.png)

In a compact window, use **Tab** to move among the visible controls. The status beneath the pane shows unsaved layout changes.

![The compact layout keeps History and the unsaved-layout status visible.](figures/algebra/compact-layout.png)

## Open, save and publish

Use **File → New** to start a model, **File → Open…** to reopen a saved model, and **File → Save model** to save your current model and its view in the Session. These are the former **New**, **Open...** and **Save model** toolbar buttons.

After saving the model you want to publish, use **Publish → Sampled Dataset…** for the former **Publish Dataset...** button. Use **Publish → Graph…** for the former **Publish Graph...** button. In the dialog, enter an unused Dataset ID for a three-slot model. For a named model, enter a new ID prefix for its component Datasets.

## Plot, analyze and integrate

All four calculation commands are in **Operations**.

- **Plot / Refresh** draws the current model in the Graphs page.
- Choose **roots**, **intersections** or **extrema** before using **Analyze**. For a named model, first select the function. Analyze then lets you set an optional X interval and, for intersections, choose the second function. A three-slot Workspace starts the calculation directly using its selected analysis mode.
- **Integrate selected** integrates the selected function or branch of a named model. A historical Workspace with three function slots shows **Integrate F1** and integrates the first function.
- **Cancel calculation** becomes available while an eligible calculation is running.

A named model can have multiple functions and branches. Check the selected function and branch in the inspector before integrating.

![Operations menu with Integrate selected in a named model](figures/commands/named-operations.png)

A three-slot Workspace reopens with its original controls. Here the first slot contains a sine function, and the menu identifies the target as F1.

![Operations menu with Integrate F1 in a historical three-slot Workspace](figures/commands/legacy-operations.png)

## Keyboard and Workspace controls

Press **Alt+F** for File, **Alt+O** for Operations or **Alt+P** for Publish. Press **Tab** to focus a menu button and **Space** to open it. Use the arrow keys to move between entries, **Enter** to choose one, or **Escape** to dismiss the menu.

Use **Workspace** for Session document actions such as opening the Workspace Manager or duplicating a saved Workspace. **Settings** controls the visible pages and panels. **F1** opens the Mathematics Explorer manual.
