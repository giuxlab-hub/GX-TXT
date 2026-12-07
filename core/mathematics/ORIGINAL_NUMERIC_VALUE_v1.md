# Original Numeric input data preparation

`prepare_original_numeric_value` consumes a verified `RetainedState` and returns
fresh Python containers plus readonly exact arrays suitable for the existing
Numeric/wire owners. It changes representation only. It does not select a model
family, discover a producer profile, call an evaluator, import Units, interpret
fit or covariance claims, or grant scientific/source permissions.

The complete retained format is logical row major. Numeric arrays use the
original ScientificBinary dtype table and retain their actual native shape and
little-endian bytes. The original wire writer alone writes column-order buffers.
Cells use the original `CellArray(items, shape)` contract: the adapter reorders
container items from row-major to column-order storage without exchanging axes.
Fields and their source order remain intact. A prepared value owns its fresh
containers; editing those containers does not edit the retained source.

All thirteen existing binary dtypes are preserved, including exact uint64 above
2^53, logical values, negative zero and interleaved complex components. The
adapter does not turn nonfinite diagnostic bytes into accepted parameter values.
Original producer and Numeric rules still determine where those data are legal.

The current original native wire has at least two numeric/cell dimensions. This
adapter refuses lower-rank declarations rather than silently expanding them.
Current text handling preserves UTF-8 character rows and native0-by-0 empty text;
other character shapes require an additional reviewed owner representation.
Struct arrays are not collapsed into scalar structs. Exact symbolic scalars are
not rounded to binary64: an explicit original-owner conversion/precision policy
is required before native evaluation. These limitations affect available
operations, not the complete carrier's ability to retain its original data.

The prepared-data receipt leaves producer-profile admission, original Numeric
invocation and source/mathematical permission false. Actual restore/evaluate
operations remain the original registered owners. Calling an existing Numeric
API with owned synthetic data does not admit a mathematical.function Dataset,
accept a physical fit, establish covariance or substitute for common C02/C01,
Unit, parameter, domain, source and fresh-notation checks.
