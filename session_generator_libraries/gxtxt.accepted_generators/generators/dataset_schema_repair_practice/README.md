<!-- SPDX-License-Identifier: GPL-3.0-only -->

# Dataset Schema Repair Practice

This training Session contains six synthetic temperature and humidity readings. It is intentionally generated with two errors in the variable declarations. The raw and canonical CSV files are identical and contain all six readings.

1. In **Dataset**, activate `training.schema_repair`, select **Validation**, and choose **Validate Schema**.
2. Choose **Edit Variable Schema**. The first failing variable is `v0002 — temperature_K`. **Use Suggested IDs** finds `v0001`, the persistent ID for `time_s`.
3. Select `v0003 — humidity_pct` and set **Shape** to `6`, the number of CSV rows.
4. Choose **Validate Schema** again. Once the draft passes, select **Apply Fixes**.
5. Choose **Verify Payload**, then switch to **Preview**. You can reopen the Session to check that the repairs persisted.

Generate a Session with a different name to repeat the exercise.
