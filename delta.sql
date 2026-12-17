-- A source sequence is strictly increasing within an order.
-- Exact replays are harmless. Quarantine conflicting versions.
WITH unique_events AS (
    SELECT DISTINCT order_id, seq_no, op, cents
    FROM demo_order_events
    WHERE order_id IS NOT NULL AND seq_no > 0
      AND ((op = 'U' AND cents >= 0) OR (op = 'D' AND cents IS NULL))
), ranked AS (
    SELECT *,
           COUNT(*) OVER (PARTITION BY order_id, seq_no) AS variants,
           DENSE_RANK() OVER (PARTITION BY order_id ORDER BY seq_no DESC) AS freshness
    FROM unique_events
)
SELECT order_id, seq_no, op, cents
FROM ranked WHERE freshness = 1 AND variants = 1
