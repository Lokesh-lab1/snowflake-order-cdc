MERGE INTO demo_order_state t USING demo_order_delta s
ON t.order_id = s.order_id
WHEN MATCHED AND s.seq_no > t.seq_no THEN
    UPDATE SET seq_no = s.seq_no, op = s.op, cents = s.cents
WHEN NOT MATCHED THEN
    INSERT (order_id, seq_no, op, cents)
    VALUES (s.order_id, s.seq_no, s.op, s.cents);
