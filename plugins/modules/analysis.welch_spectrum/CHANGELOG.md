## 1.2.0 — dev097 candidate

- Welch spectrum Plot variants now render at their saved width and height. Each dimension inherits independently, and rerendering preserves the shared Plot Dataset graph and the scientific spectrum.

- Final aggregation uses public Numeric and versioned CORE interpretation.
- Captured statistics accompany publication, reports and cache-only rendering.
- Zero PSD has undefined finite dB and peak states; unavailable graphs preserve
  the prior owned artifact in history.
- Scientific Dataset/Variable identities and segment normalization are retained.

# Changelog

## 1.1.0 — 2026-09-26

- Use the public `NUMERIC_API_v1` binding in workers for FFT, detrending and window generation; retain Welch PSD scaling and aggregation semantics.

## 1.0.0

- Initial external `analysis.welch_spectrum` release for GX-TXT 0.9.7.84.
- Added Dataset-native Welch averaged PSD, ASD and mean-amplitude calculation.
- Reused GX-TXT Temporal Window Sets for segment size, step/overlap, parent Selection and partial-window policy.
- Added regular-axis metadata sampling and explicit-axis uniformity validation.
- Added deterministic batched execution through CORE Parallel Execution API v1.
- Added Publication v2 / Storage Auto canonical `spectrum.table` output.
- Added cache-aware Auto / Recalculate / Render only execution.
- Added variant-capable Welch spectrum Graph Provider with PSD dB, PSD linear, ASD and mean-amplitude views.
- Added bundled deterministic `welch_psd` Session Generator and student exercise.
