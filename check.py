"""Run the same batches and views with a portable reference implementation of MERGE."""
import sqlite3
from pathlib import Path

demo = Path('demo.sql').read_text()
merge = Path('merge.sql').read_text()
assert demo.count(merge) == 4
assert Path('delta.sql').read_text() in demo
db = sqlite3.connect(':memory:')
reference = """
INSERT INTO demo_order_state
SELECT * FROM demo_order_delta WHERE TRUE
ON CONFLICT(order_id) DO UPDATE SET
    seq_no=excluded.seq_no, op=excluded.op, cents=excluded.cents
WHERE excluded.seq_no > demo_order_state.seq_no;
"""
parts = demo.split(merge)
for i, block in enumerate(parts[:-1]):
    db.executescript(block)
    if i == 0:
        db.execute('CREATE UNIQUE INDEX state_key ON demo_order_state(order_id)')
        assert db.execute('SELECT * FROM demo_order_exceptions ORDER BY 1').fetchall() == [
            (3, 1, 'invalid'), (4, 1, 'conflict')]
    db.executescript(reference)
    current = db.execute('SELECT * FROM demo_order_state ORDER BY 1').fetchall()
    if i == 0:
        assert current == [(1,2,'U',1250),(2,1,'U',700)]
    else:
        assert current == [(1,2,'U',1250),(2,3,'D',None),(5,1,'U',250)]
    print('Step', i+1, current)
assert db.execute(parts[-1].split(';',1)[1]).fetchone() == ('PASS',)
print('PASS: portable model. Snowflake MERGE requires a separate warehouse run.')
