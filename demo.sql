-- Run in a fresh worksheet session with a sandbox schema selected.
CREATE TEMPORARY TABLE demo_order_events (
    order_id INTEGER, seq_no INTEGER, op VARCHAR(1), cents INTEGER
);
CREATE TEMPORARY TABLE demo_order_state (
    order_id INTEGER, seq_no INTEGER, op VARCHAR(1), cents INTEGER
);
CREATE TEMPORARY VIEW demo_order_delta AS
-- BEGIN DELTA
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
-- END DELTA
;
CREATE TEMPORARY VIEW demo_order_exceptions AS
WITH valid AS (
    SELECT DISTINCT * FROM demo_order_events
    WHERE order_id IS NOT NULL AND seq_no > 0
      AND ((op = 'U' AND cents >= 0) OR (op = 'D' AND cents IS NULL))
)
SELECT order_id, seq_no, 'conflict' AS reason FROM valid
GROUP BY order_id, seq_no HAVING COUNT(*) > 1
UNION ALL
SELECT order_id, seq_no, 'invalid' FROM demo_order_events
WHERE NOT COALESCE(order_id IS NOT NULL AND seq_no > 0
    AND ((op = 'U' AND cents >= 0) OR (op = 'D' AND cents IS NULL)), FALSE);

INSERT INTO demo_order_events VALUES
    (1,1,'U',1000),(1,2,'U',1250),(1,2,'U',1250),(2,1,'U',700),
    (3,1,'U',-1),(4,1,'U',500),(4,1,'U',501);
MERGE INTO demo_order_state t USING demo_order_delta s
ON t.order_id = s.order_id
WHEN MATCHED AND s.seq_no > t.seq_no THEN
    UPDATE SET seq_no = s.seq_no, op = s.op, cents = s.cents
WHEN NOT MATCHED THEN
    INSERT (order_id, seq_no, op, cents)
    VALUES (s.order_id, s.seq_no, s.op, s.cents);
SELECT * FROM demo_order_exceptions ORDER BY order_id;
-- Replacement batch with a stale update, a delete and a new order.
DELETE FROM demo_order_events;
INSERT INTO demo_order_events VALUES (1,1,'U',1000),(2,3,'D',NULL),(5,1,'U',250);
MERGE INTO demo_order_state t USING demo_order_delta s
ON t.order_id = s.order_id
WHEN MATCHED AND s.seq_no > t.seq_no THEN
    UPDATE SET seq_no = s.seq_no, op = s.op, cents = s.cents
WHEN NOT MATCHED THEN
    INSERT (order_id, seq_no, op, cents)
    VALUES (s.order_id, s.seq_no, s.op, s.cents);
MERGE INTO demo_order_state t USING demo_order_delta s
ON t.order_id = s.order_id
WHEN MATCHED AND s.seq_no > t.seq_no THEN
    UPDATE SET seq_no = s.seq_no, op = s.op, cents = s.cents
WHEN NOT MATCHED THEN
    INSERT (order_id, seq_no, op, cents)
    VALUES (s.order_id, s.seq_no, s.op, s.cents);
-- A delayed update must not resurrect order 2.
DELETE FROM demo_order_events;
INSERT INTO demo_order_events VALUES (2,2,'U',800);
MERGE INTO demo_order_state t USING demo_order_delta s
ON t.order_id = s.order_id
WHEN MATCHED AND s.seq_no > t.seq_no THEN
    UPDATE SET seq_no = s.seq_no, op = s.op, cents = s.cents
WHEN NOT MATCHED THEN
    INSERT (order_id, seq_no, op, cents)
    VALUES (s.order_id, s.seq_no, s.op, s.cents);
SELECT * FROM demo_order_state WHERE op='U' ORDER BY order_id;
-- Expected one PASS row.
SELECT CASE WHEN COUNT(*)=3
    AND SUM(CASE WHEN order_id=1 AND seq_no=2 AND op='U' AND cents=1250 THEN 1 ELSE 0 END)=1
    AND SUM(CASE WHEN order_id=2 AND seq_no=3 AND op='D' AND cents IS NULL THEN 1 ELSE 0 END)=1
    AND SUM(CASE WHEN order_id=5 AND seq_no=1 AND op='U' AND cents=250 THEN 1 ELSE 0 END)=1
    THEN 'PASS' ELSE 'FAIL' END AS test_result
FROM demo_order_state;
