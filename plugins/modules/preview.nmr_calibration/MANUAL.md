# NMR spectral calibration

Enable NMR Spectral Calibration in Preview configuration, then select a processed 2-D or 3-D NMRPipe Dataset from the multidimensional NMR acquisition module. The calibration pane identifies the canonical source, array shape, header labels, nuclei, axis endpoints in acquisition order and observed frequencies. The intensity extrema come from the acquisition record. The importer omits NaNs when computing each extremum.

The display uses verified acquisition metadata and the registered payload digest. It does not rescan the spectrum, reorder descending axes or estimate missing calibration. For contours, crosshairs, planes and projections use the Multidimensional NMR Viewer.

For older acquisitions that did not record the original spectral width, the pane identifies that limitation for each axis and shows its available header information. New acquisitions record the NMRPipe header width in Hz to distinguish an actual calibration from a reader default.
