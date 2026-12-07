# Changelog

## Run-scoped publication

- Give each successful join an independent CSV and report path. Publish only the request from the completed invocation.

## Distribution note — GX-TXT v0.9.7.2
- Promoted `sequence.table_join` plugin version 3 to protected `CORE / OFF` distribution status.
- Join ordering, overlap rejection, metadata propagation, and publication behavior are unchanged.

## v3
- Propagate variable units and semantic roles through Dataset Publication API v1.
- Validate unit/role consistency across source segments.
- Preserve the no-rescaling/no-interpolation scientific policy.

## v2
- Dynamic multi-source join and Dataset Publication API output.
