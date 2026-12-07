<!-- SPDX-License-Identifier: GPL-3.0-only -->

# Electrochemical Reaction Workflow Lab

Use GX-TXT to test two virtual models. You will balance a closed electron-transfer reaction, change a rate constant, and drive an open electrode reaction with a current Dataset. All inputs are synthetic. The reference tables contain analytical predictions calculated when the Session is generated. Your runs create separate Datasets.

## Start here

1. Open **Viewers → Chemistry & Structures → Electrochemical Reaction Workflow**. This exercise uses viewer 0.2.7 or later and Octave.
2. In **Import & Run**, select the requested **Network JSON Dataset** and click **Import selected Dataset**. Leave **Source namespace** blank when the current Session namespace is Base. If you have switched namespaces, enter `base`.
3. In **Jobs**, wait for the import Job to complete. Use **Check Job status** if needed, then select **Read Job result**. This last action loads the imported model into the editor. Confirm that **Species** lists the committed species. If a late status update replaces the result in Jobs, click **Read Job result** again.
4. For each run, set the **Output Dataset prefix** above the tabs to the suggested name or another unused prefix. Click **Integrate network** in **Import & Run**. Wait for the Job to complete and read its result in **Jobs**. The result names the model Dataset and nine result tables. Use an unused prefix for every rerun.

The Session starts with five Datasets in two groups. Select model and current inputs by the exact IDs below. The **Reference Models** tab is for the separate ELEC batches.

## 1. Balanced iron–cerium electron transfer

Import `echem.fe_ce.model`.

**Reaction** **Fe²⁺ + Ce⁴⁺ → Fe³⁺ + Ce³⁺.** Both sides have one Fe atom, one Ce atom, and formal charge +6. The model uses a well-mixed 1 L volume, 0.010 mol of each reactant initially, and a synthetic concentration-based rate constant of 0.1 m³/(mol·s).

1. Predict which species gain or lose an electron. In **Reactions**, load channel `redox` by ID and compare the signed stoichiometric coefficients with the separate kinetic orders.
2. Click **Validate network** and read the completed Job result. Compare the reported composition status with your balance calculation.
3. Integrate with prefix `student.fe_ce`. Open `student.fe_ce.amounts` and `echem.fe_ce.reference` in Curve Viewer. Use `time_s` for X and `v_Fe2` for Y on both Datasets. Try plotting `v_Fe3` as well. You can also compare the final rows in Dataset Preview.
4. In **Parameters**, enter ID `k` and choose **Load parameter by ID**. Change its value to `0.2`, keep its unit `m^3/mol/s`, and click **Add or update parameter**. Integrate using `student.fe_ce_fast`. Compare its `v_Fe2` with `Fe2_double_k` from the reference.

With equal starting reactant amounts, the expected remaining Fe(II) is `n(t) = n0 / (1 + k*n0*t/V)`. At 2 s there should be 3.33333 mmol of Fe(II) at the original rate and 2.00000 mmol at the doubled rate. Inspect the `balance_residual` table for Fe, Ce and formal charge. These residuals should be close to zero. A useful numerical comparison for the Fe/Ce amounts is within 1 µmol of the reference at the saved times.

**Try a validation failure.** In **Species**, enter `Fe3` and choose **Load species by ID**. Change its formal charge from 3 to 2, commit the row, and validate. The known homogeneous reaction should fail its charge balance. Restore charge 3 and recommit, or import the original model again. The original source Dataset is preserved.

## 2. Current-driven copper deposition

Import `echem.cu.model` and read the import result. The model contains the boundary half-reaction **Cu²⁺ + 2e⁻ → Cu(s)**. The external circuit supplies electrons, so the model accounts for charge crossing the boundary. Initial Cu(II) is 20 µmol in 100 mL. Current is a positive cathodic magnitude. The model assumes 100% current efficiency.

1. In **Time Inputs**, check that **Committed time inputs** lists `drive`. The imported model already includes the unreviewed binding below. Its rate law refers to this symbol. To inspect the full binding, use **Export to JSON text** in **Import & Run**.

   | Field | Value |
   |---|---|
   | Forcing symbol | `drive` |
   | Canonical forcing table Dataset | `echem.cu.current` |
   | Elapsed-time Variable ID | `time_min` |
   | Numeric value Variable ID | `current_A` |
   | Source namespace | `base` |
   | Original zero-based row start | `0` |
   | Bounded row count | `5` |

2. Click **Review Dataset inputs**. In **Jobs**, wait for completion and click **Read Job result**. This adopts the reviewed source binding. The viewer converts minutes to seconds and interpolates current linearly between the knots.
3. Integrate with prefix `student.copper`. Compare `student.copper.amounts` with `echem.cu.reference` using `time_s`, `v_Cu2`, and `v_Cu0`. At 24 s the reference charge is 0.48 C and the deposit is about 2.48742 µmol. The remaining Cu(II) is about 17.51258 µmol. Aim for agreement within 1 nmol.
4. Inspect `student.copper.external_exchange`. Its `v_formal_charge` column should be about −4.97485 µmol of elementary-charge equivalents at 24 s. The same charge entry in `student.copper.balance_residual` should be close to zero. Copper itself is conserved. The external-exchange table reports charge equivalents in mol, while the reference's `charge_C` reports the positive circuit charge in coulombs.

Use the trapezoid area between adjacent current knots to reproduce the analytical reference. Faraday's law gives `n(Cu) = Q/(2F)` with `F = 96485.33212 C/mol`. For another check, enter the binding values from the table in **Time Inputs**, change **Bounded row count** to `3`, and click **Add or rebind forcing (review required)**. Review the binding and read the review result. The source now ends at 12 s. A 24 s run must fail because interpolation cannot extend beyond the reviewed interval. Restore the count to `5`, commit, and review again.

## Assumptions and further reading

These exercises model amount balances at constant volume. The supplied rate law and current profile are teaching inputs. They provide no prediction of electrode potential, transport limits, speciation, or real cell efficiency. Follow along entirely in GX-TXT.

- [Fe(II)/Ce(IV) redox stoichiometry, King Saud University teaching material](https://faculty.ksu.edu.sa/sites/default/files/mqrr_353_kym.pdf#page=11)
- [Faraday’s laws of electrolysis, IUPAC Gold Book](https://goldbook.iupac.org/terms/view/09075)
- [2022 CODATA constants, NIST](https://physics.nist.gov/cuu/pdf/JPCRD2022CODATA.pdf)
