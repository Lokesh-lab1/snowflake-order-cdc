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

**Local** — Run **python check.py** with Python 3.12. SQLite executes the same views, batches and final assertion. A conditional upsert substitutes for Snowflake MERGE. This validates the logic only. The warehouse run below separately verified the native MERGE statements.

## Snowflake warehouse validation

**PASS · 17 December 2026 · X-Small warehouse**

The worksheet used the SQL from [demo.sql](demo.sql) with session-specific temporary object names. An extra temporary audit table recorded the state after each MERGE. The four checks compared active cents, stored rows and exception counts against the expected values.

| Batch | Active total | Stored rows | Exceptions | Result |
|---|---:|---:|---:|---|
| Initial load | $19.50 | 2 | 2 | PASS |
| Cancellation and new order | $15.00 | 3 | 0 | PASS |
| Replay | $15.00 | 3 | 0 | PASS |
| Late update | $15.00 | 3 | 0 | PASS |

Order 3 had a negative amount. Order 4 had conflicting values at the same sequence. Both appeared in the exception view.

The final row-level assertion returned **PASS**. Orders 1 and 5 remained active at $12.50 and $2.50. Order 2 retained its sequence 3 deletion marker, so its delayed sequence 2 update could not restore it. This run tested correctness on synthetic data. It did not measure production throughput.

### Snowflake query results

**Batch validation** · Line 92 checks totals in cents, stored rows and exception counts after each merge. All four batches passed.

![Four Snowflake batches passed with active totals of 1950, 1500, 1500 and 1500 cents](snowflake-batch-validation.jpg)

**Final state** · The output below belongs to lines 86–91. The assertion checks the exact order IDs, versions, operations and amounts, including the retained deletion marker.

![Snowflake returned PASS for the final three-row state](snowflake-final-state.jpg)

## Design decisions

[Delta selection](delta.sql) deduplicates exact repeats before ranking valid events. A conflict at the newest valid sequence blocks that order for this batch. [MERGE](merge.sql) keeps the highest sequence, including a delete marker. Consumers filter on op = 'U'. Removing the marker too early would let delayed updates bring deleted rows back.

Assume one writer, complete snapshots per update and a monotonically increasing sequence per order. Same-version conflicts across batches are ignored by the version guard. The exception view is batch-local. A production deployment should persist rejects and event fingerprints before rotating the input, reconcile upstream counts and serialize writers.

The standalone SQL files are embedded in demo.sql. Keep them in sync when editing. The test checks both copies.
