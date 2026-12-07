# Datasets

Each imported or computed Dataset has a stable ID, scientific contract, variable schema and provenance. Acquisition preserves the RAW source and publishes canonical data; analysis modules publish further Datasets through the Dataset Publication API.

Inspect and edit variable labels, units, semantic roles and Use flags through the Dataset view. These interpretation changes do not rewrite the original source. Attach scientific notes to a Dataset when needed; they remain separate from producer metadata.

In the Dataset Browser, hold the left mouse button on a Dataset name, drag it to the destination namespace row, and release. The pointer icon beside the name activates the Dataset. Press Escape to cancel a drag. Group members stay together when you drag the Group row and confirm the move. To move just one member, detach it first.

In **Dataset → Variables**, use **Up** and **Down** to move within a column. **Tab** and **Shift+Right Arrow** move right. **Shift+Left Arrow** moves left. Navigation skips unavailable cells and scrolls the focused cell into view. An open choice list keeps its normal arrow keys. Use **Save Schema** to save edits to an imported Dataset.

Analysis modules select Datasets by ID, and modules with several inputs use a source map. A source map selects inputs; scientific alignment, joins and resampling remain explicit operations.

See [Acquisition / Import](acquisition.md) and [Analysis modules](analysis.md).

## Transfer Dataset Namespaces between Sessions

In the Dataset Browser, right-click a Namespace and choose **Export Namespace ZIP…**. To select several roots, open **Export Namespace ZIP…** from Dataset Actions. The review lists the selected roots, descendants, Datasets and Groups, including empty Namespaces. Check the list, choose **Choose ZIP…** and keep the SHA-256 shown after export.

In the destination Session, choose **Import Namespace ZIP…**. The review shows the incoming and destination identities, the archive digest and any unresolved external Dataset references. Choose an action for each colliding Dataset.

- **Keep both** gives the incoming Dataset an available three-digit suffix such as `_001`. Review the proposed names for the imported Namespaces and Groups as well.
- **Replace** keeps the existing Dataset ID. Compare the old and incoming digests and inspect the affected references before confirming. Prior results keep their recorded revisions and may now be stale. Recompute them explicitly if the new data should be used.
- **Cancel** closes the review. If the Session, archive or affected references change before import, reopen the review to see the current choices.

An older Dataset may omit an explicit Variable shape. The transfer preserves its original schema declaration. When an explicitly declared version-three schema has inconsistent rank and dimensions, the diagnostic identifies the Dataset and Variable. Keep the archive and recover the declaration from the original producer or a verified copy before retrying.

## Reopen a stored mathematical Function

A Function Dataset can contain a formula without any rows of sampled values. In the Dataset Browser, activate the Dataset using its pointer icon and choose **Open**. After a successful read, the Function Viewer shows the saved definition. If it reports a read failure, check the status of the corresponding Job when one is listed. For an opened Function, check **Scientific details** for coordinate order, units and domain before sampling. In Mathematics Explorer, press **F1** and follow the stored Function walkthrough for illustrated examples.

To evaluate an existing Function, open **Mathematics Explorer → Algebra**, select it as an operand and choose **Evaluate samples…** when available. Enter the coordinates in the Function’s units. Older Function Datasets retain their declared operations. A stored finite prefix can support numerical evaluation even when its parent infinite series has no certified value. For an ordered finite sum, read the unit and scope of the addition-roundoff bound alongside the value.

For a Fourier fit, distinguish its observation interval from its reconstruction interval. For example, a fit observed from 3 to 10.5 ms may allow evaluation through 11 ms. Its value at 11 ms is an extrapolation. Values inside the observation interval are also model evaluations. Consult the original measurement Dataset for the observations themselves.

## Explicit publication and Dataset ZIP (dev-051)

Dataset ZIP... exports/imports one canonical Dataset, preserving payload format, scientific schema, metadata and notes. Import reviews integrity and collisions; choose a new ID to retain both resources. Fitter samples do not appear here until explicitly published. Curve Fit Publish as Dataset creates a new result Dataset; accepting a CORE curve is a separate operation. See [publication guide](../guides/PUBLISHING_MODULE_OUTPUT_AS_DATASET.md).
