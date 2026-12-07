# Dataset contract and presentation coverage

In Configuration → Runtime → Contracts, `registered` means an installed semantic owner declares the identifier. Module activation controls execution separately. `missing_provider` means no installed semantic declaration. Module input/output references, a historical Dataset or a saved preference can each put a name in this list. `conflict` identifies incompatible declarations. The details show declared producers and consumers.

Open and embedded Preview have separate selections. The contract-level list can include a component whose match depends on the actual Dataset, its format, scientific roles, authenticated metadata, or producer. A disabled module needs to be enabled in its ordinary Configuration page. CORE fallback remains available when a choice is unavailable or ambiguous. Automatic Preview contributions are displayed separately because several complementary components can contribute to one Dataset. An Open viewer invoked from the Viewers menu can exist without a direct contract Open binding.

## Current specialist routes

| Canonical contract | Route and limits |
| --- | --- |
| spectrum.nmr_multidimensional | The multidimensional NMR acquisition module imports real, processed 2-D and 3-D NMRPipe spectra. Direct Open selects the original spectrum for contours or slices. Optional NMR Spectral Calibration reports header axes, verified source identity and extrema. Historical imports without recorded spectral widths identify that limitation. |
| spectrum.family | Optional Processed XAS Spectral Family shows the authenticated acquisition, omissions and the first 64 stored samples. Native2D plots separate member series in recorded energy units; it draws markers without connecting gaps. It requires the XAS processed-family schema and measured/coordinate binding. |
| timeseries.table | Scientific Time Trace and Oscilloscope Waveform are existing Preview components. The oscilloscope component requires the matching Rigol source and time/signal roles. |
| spectrum.scientific, measurement.numeric_array | Scientific Spectrum and Scientific Frame provide existing Preview components. Their component activation and the Dataset's actual schema determine the visible tabs. |
| curve_family.table, table.generic | The digitized-family Preview uses the attributed digitizer metadata. Arbitrary tables are inspected through CORE. |
| document.text, document.uml | The Markdown and UML components have dedicated visualizer declarations. Markdown requires the matching document kind. Other document.text values may use different routes. |

## Scope of the remaining identifiers

No semantic Dataset owner is required merely to dispatch the following raw input selectors. The acquisition owner reads a file, validates the particular format and emits one or more canonical Datasets. Consumers and historical references remain visible. Developing an independent Dataset Preview for the raw selector would require a canonical publication contract first.

| Input selector | Existing interpretation | Acceptance criterion if promoted to a Dataset |
| --- | --- | --- |
| raw.aia.andi.chrom, raw.metrohm.icnet.chw | Chromatography acquisition source | Import authentic AIA and CHW independently. Verify detector channels, original signal and retention units before resolving any peak integration. |
| raw.audio, raw.audio.wav | Audio input and WAV acquisition | Check encoded bytes, channel order, signed samples and sample rate on stereo with channels of different amplitudes. |
| raw.crystal, raw.volumetric_field | Crystal geometry or volumetric source | Verify cell basis, origin, ordered scalar axes, periodicity and density units with a nonorthogonal cell. |
| raw.geometry | Mesh, CAD or scalar-volume file | Validate format-specific reader, units, source digest, named arrays and extents. Reject incompatible files. |
| raw.image | Raster acquisition input | Preserve encoded bytes, dimensions, channel order, calibration and orientation across import. |
| raw.json | Input shared by distinct domain acquisition modules | Select the owning domain and validate its schema against authentic, incompatible component and publication records. |
| raw.molecule | Molecular file input | Admit supported topology, coordinate unit, dimensionality and conformers. Verify original bytes on a multi-conformer fixture. |
| raw.nmr, raw.spectrum, raw.xas | Spectroscopic input families | Exercise the corresponding acquisition reader. Verify nuclei or coordinate quantities, order, units, dimensions, omitted samples and original payload. |
| raw.pdf, raw.text | Document file inputs | Preserve bytes and encoding; reject unsupported files without executing content. |
| raw.sketch | Sketch exchange input | Round-trip coordinate frame, units and ordering of open and closed primitives. |
| raw.tektronix_current_log, raw.touchstone | Instrument and network-parameter input | Verify original time and current units or frequency, port order, complex representation and reference impedances. |

`application/sla`, `model/obj` and `model/step` occur as media selectors in 3D Viewer consumers. Test an authentic corresponding geometry.mesh or model.cad input with its declared format and original units. Media selection alone does not establish a separate canonical scientific schema.

`curve3d.table` and `field.scalar_grid` occur as historical consumer declarations. No installed canonical producer declares those outputs. Before implementing either schema, recover a producer-authenticated example and identify stable X/Y/Z or grid ordering, coordinate units, orientation, topology and missing-value policy. Compare against an independent geometric or physical oracle. For field.scalar_grid, first establish whether it differs from the currently produced field.scalar_3d. An unconditional alias could reinterpret existing data. Both require domain-owner review before registering or migrating historical data.

## Engineering priorities for further embedded coverage

The ordinary Dataset Browser retains canonical source inspection. The table below identifies the additional work for a scientifically qualified embedded component. Effort describes the implementation and qualification needed. The inventory accompanying the integration receipt records actual Open and Preview availability under each tested profile.

| Canonical contract(s) | Component boundary, priority and effort | Reproducible acceptance test |
| --- | --- | --- |
| chromatography.aia.raw, chromatography.icnet.raw | Medium priority. Use the existing acquisition metadata, a verified signal/channel binding and bounded Table Stream or the domain decoder. Resolve time unit and detector identity before drawing with Plot v4. | Import a two-detector run, select each trace and compare original signed signal at matching retention times. |
| chromatography.aia.peaks, chromatography.icnet.peaks | Medium. Display integrated peaks only when boundaries, units and method are recorded. Share trace linkage with the chromatography Viewer. | Show two overlapping peaks, missing boundaries and an absent parent trace. Compare recorded areas; require a diagnostic when interpretation is uncertain. |
| geometry.sketch | Medium. Reuse the canonical Sketch decoder and Native2D scene owner. Keep per-axis units and distinct primitive frames. | Round-trip open polylines and mixed s/V axes; compare endpoints and entity order after source changes. |
| audio.source, audio.waveform | Medium. Existing CORE audio preview can create a waveform when its renderer and settings permit. A measurement-scale component needs a bounded audio decoder, channel layout, clock and explicit amplitude scale. | Compare asymmetric stereo impulses in both channels at exact sample indices. Test truncation, disabled decoder and source replacement. |
| field.scalar_3d, structure.crystal | High effort. A reusable native volume/slice adapter needs bounded memory, spatial transforms, selected scalar array, units and missing-data rules. Coordinate with crystal and Native3D owners. | Compare a plane through an anisotropic volume and a nonorthogonal cell against canonical samples and world coordinates. |
| geometry.mesh, model.cad | High effort. Embed the native mesh or CAD reader with validated units, tessellation tolerance, bounded triangle budget and cancellation. | Compare a known dimension in STEP and a mesh with two components. Cancel a large import and check that no geometry remains attached to the next Dataset. |
| molecular.structure | Medium. Reuse the molecular resource owner and native Molecule Viewer through a bounded embeddable scene contract. Require explicit conformer, frame, topology and length units. | Select two different conformers, compare bonds and atom distances to their original SDF and verify complete disposal on source change. |
| image.raster | Medium. A quantitative embedded component requires the raster owner for calibrated pixel readout, bit depth, orientation and channel semantics. CORE can show the enabled inline representation. | Compare a non-square, rotated 16-bit image at known pixels and physical coordinates; test unavailable calibration. |
| scientific.publication, electronics.component.record | Medium. Domain-specific typed resource cards need identifiers, citations, pin checks and bounded attachment access through their respective owners. | Display two editions or part revisions, then remove an optional attachment. Preserve record identity and show the missing attachment accurately. |
| document.pdf, code.source | Low. Existing permitted document and text inspection covers common cases. Embedded extensions should use a bounded PDF renderer or encoding-aware, read-only code view. | Inspect two pages and a UTF-8 source with markup-like text. Verify byte identity and safe literal display. |
| raw.csv, table.generic, curve_family.table | Low for a universal extension. Generic tables can have unrelated variable meanings. Specialist components must qualify roles, member grouping, coordinate associations and units at Dataset level. | Use two same-shaped tables with different roles. Only the matching specialized component may supply its interpretation. |
| spectrum.table, spectrum.scientific, spectrum.family, timeseries.table, measurement.numeric_array | Medium for additional specialist layouts. Retain existing components, choose axes and distinguish amplitude, power, complex coordinates, member index and frequency units. Avoid assuming all wide tables share the XAS long-form schema. | Compare an uneven frequency grid and descending XAS data, a missing sample, a 3-D array with known hyperslab, and mixed-domain variables. |
| mathematical.function | Medium. Use Mathematics Explorer and its authenticated Function and Study APIs. An embedded graph requires a supported evaluation domain, parameter bindings, revision pin, bounded evaluation budget and discontinuity handling. | Plot a stored Function with a hole and an interval bound. Verify that rendering does not infer values at the hole or mutate its definition. |
