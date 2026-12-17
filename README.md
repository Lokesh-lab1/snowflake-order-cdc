# Order CDC that survives retries and late events

A synthetic warehouse exercise. A cancelled order gets an older update after deletion. Can a dashboard still report the correct live total?

| Batch | Input | Expected live total |
|---|---|---:|
| Initial load | Duplicate, negative amount and conflicting versions | $19.50 |
| Changes | Stale update, cancellation and new sale | $15.00 |
| Retry | Same changes | $15.00 |
| Late arrival | Update older than cancellation | $15.00 |

## Run the demo

**Snowflake** — Open a fresh session with an active warehouse and a sandbox database and schema. Run [demo.sql](demo.sql) once from top to bottom. It uses only temporary objects. Warehouse charges may apply. Check the first exceptions result for order 3 (invalid) and 4 (conflict), the final active rows for orders 1 and 5, and the last result for PASS.

**Local** — Run **python check.py** with Python 3.12. SQLite executes the same views, batches and final assertion. A conditional upsert substitutes for Snowflake MERGE. This validates the logic only. Snowflake execution remains unverified.

## Design decisions

[Delta selection](delta.sql) deduplicates exact repeats before ranking valid events. A conflict at the newest valid sequence blocks that order for this batch. [MERGE](merge.sql) keeps the highest sequence, including a delete marker. Consumers filter on op = 'U'. Removing the marker too early would let delayed updates bring deleted rows back.

Assume one writer, complete snapshots per update and a monotonically increasing sequence per order. Same-version conflicts across batches are ignored by the version guard. The exception view is batch-local. A production deployment should persist rejects and event fingerprints before rotating the input, reconcile upstream counts and serialize writers.

The standalone SQL files are embedded in demo.sql. Keep them in sync when editing. The test checks both copies.
