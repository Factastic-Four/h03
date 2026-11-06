#import "../lib.typ": *

== Dirty Read

#show: case-group

=== Dirty read at READ UNCOMMITTED

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

#sec[Prediction before running]

T1 will see T2's uncommitted `999.00`, because READ UNCOMMITTED lets a transaction read changes that other transactions have not committed. After T2 rolls back, T1 will see `100.00` again. A dirty read will occur.

#sec[Setup]

- Isolation level T1: READ UNCOMMITTED (connection 9)
- Isolation level T2: READ UNCOMMITTED (connection 8)
- Set the level BEFORE `START TRANSACTION` in both sessions.

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;`], [`SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;`],
  [2], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [3], [], [`UPDATE payment SET amount = 999.00 WHERE payment_id = 1;` (not committed)],
  [4], [`SELECT amount FROM payment WHERE payment_id = 1;` -\> 999.00], [],
  [5], [], [`ROLLBACK;`],
  [6], [`SELECT amount FROM payment WHERE payment_id = 1;` -\> 100.00], [],
  [7], [`COMMIT;`], [],
)
]

#sec[Result]

- What T1 saw: `999.00` at time 4, then `100.00` at time 6
- What T2 saw: its `UPDATE` succeeded (1 row changed), then it rolled back, so 999.00 was never committed
- Anomaly occurred? (yes \/ no): yes. T1 read a value that was never committed and later disappeared
- Matched prediction? (yes \/ no, and why): yes. READ UNCOMMITTED is the least strict level. Reads do not wait for locks and do not ignore uncommitted changes, so T1 sees the newest version of the row even though T2 has not committed it. When T2 rolled back, that value stopped existing, so T1 had acted on data that was never part of the committed database. This is why READ UNCOMMITTED is the only level that allows a dirty read.

#screenshots(
  ("dirty-read_read-uncommitted_01", [T1 reads 999.00 at READ UNCOMMITTED, then 100.00 after T2 rolls back]),
)

=== Dirty read at READ COMMITTED

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

#sec[Prediction before running]

T1 will see only the committed value `100.00` at both reads, because READ COMMITTED only lets a transaction read committed data. T2's uncommitted `999.00` will be invisible to T1. No dirty read will occur.

#sec[Setup]

- Isolation level T1: READ COMMITTED (connection 18)
- Isolation level T2: READ COMMITTED (connection 19)
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirmed in both sessions with `SELECT @@transaction_isolation;` -\> READ-COMMITTED.

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;`], [`SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;`],
  [2], [`SELECT @@transaction_isolation;` -\> READ-COMMITTED], [`SELECT @@transaction_isolation;` -\> READ-COMMITTED],
  [3], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [4], [], [`UPDATE payment SET amount = 999.00 WHERE payment_id = 1;` (not committed)],
  [5], [`SELECT amount FROM payment WHERE payment_id = 1;` -\> 100.00], [],
  [6], [], [`ROLLBACK;`],
  [7], [`SELECT amount FROM payment WHERE payment_id = 1;` -\> 100.00], [],
  [8], [`COMMIT;`], [],
)
]

#sec[Result]

- What T1 saw: `100.00` at time 5, then `100.00` at time 7
- What T2 saw: its `UPDATE` succeeded (1 row changed), then it rolled back
- Anomaly occurred? (yes \/ no): no. T1 never saw the uncommitted 999.00
- Matched prediction? (yes \/ no, and why): yes. At READ COMMITTED every read returns only the latest committed version of a row. T2's update was still uncommitted at time 5, so T1 was shown the last committed value, 100.00 (READ COMMITTED does not prevent a non-repeatable read: had T2 committed instead of rolling back, T1's second read would have returned 999.00).

#screenshots(
  ("dirty-read_read-committed_01", [T1 reads 100.00 at both reads under READ COMMITTED], (T1: 386.883pt)),
)

=== Dirty read at REPEATABLE READ

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

#sec[Prediction before running]

T1 will see only the committed value `100.00` at both reads, because REPEATABLE READ reads from a snapshot of committed data. T2's uncommitted `999.00` will never appear in that snapshot. No dirty read will occur.

#sec[Setup]

- Isolation level T1: REPEATABLE READ (connection 28)
- Isolation level T2: REPEATABLE READ (connection 29)
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirmed in both sessions with `SELECT @@transaction_isolation;` -\> REPEATABLE-READ.

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`], [`SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`],
  [2], [`SELECT @@transaction_isolation;` -\> REPEATABLE-READ], [`SELECT @@transaction_isolation;` -\> REPEATABLE-READ],
  [3], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [4], [], [`UPDATE payment SET amount = 999.00 WHERE payment_id = 1;` (not committed)],
  [5], [`SELECT amount FROM payment WHERE payment_id = 1;` -\> 100.00], [],
  [6], [], [`ROLLBACK;`],
  [7], [`SELECT amount FROM payment WHERE payment_id = 1;` -\> 100.00], [],
  [8], [`COMMIT;`], [],
)
]

#sec[Result]

- What T1 saw: `100.00` at time 5, then `100.00` at time 7
- What T2 saw: its `UPDATE` succeeded (1 row changed), then it rolled back
- Anomaly occurred? (yes \/ no): no. T1 never saw the uncommitted 999.00
- Matched prediction? (yes \/ no, and why): yes. At REPEATABLE READ, InnoDB builds a consistent snapshot of the committed data at T1's first read and T1 keeps reading from it for the rest of the transaction. T2's uncommitted change is not part of any committed state, so T1 cannot see it. For a dirty read the result is the same as READ COMMITTED; the two levels differ for the next anomaly, because if T2 had committed, T1 would still see 100.00 here, while at READ COMMITTED it would see the new value.

#screenshots(
  ("dirty-read_repeatable-read_01", [T1 reads 100.00 at both reads under REPEATABLE READ], (T1: 393.967pt)),
)

=== Dirty read at SERIALIZABLE

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

#sec[Prediction before running]

T1's first read will block, because T2 holds an exclusive lock on payment 1 from its uncommitted `UPDATE`, and at SERIALIZABLE InnoDB makes a plain `SELECT` take a shared lock. When T2 rolls back and releases its lock, T1's read will complete and return the committed `100.00`. No dirty read will occur.

#sec[Setup]

- Isolation level T1: SERIALIZABLE (connection 35)
- Isolation level T2: SERIALIZABLE (connection 34)
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirmed in both sessions with `SELECT @@transaction_isolation;` -\> SERIALIZABLE.

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;`], [`SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;`],
  [2], [`SELECT @@transaction_isolation;` -\> SERIALIZABLE], [`SELECT @@transaction_isolation;` -\> SERIALIZABLE],
  [3], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [4], [], [`UPDATE payment SET amount = 999.00 WHERE payment_id = 1;` (not committed, holds an exclusive lock)],
  [5], [`SELECT amount FROM payment WHERE payment_id = 1;` -\> blocked, waiting for T2's lock], [],
  [6], [], [`ROLLBACK;` (lock released)],
  [7], [the `SELECT` from time 5 completes -\> 100.00 (after 48.53 sec)], [],
  [8], [`SELECT amount FROM payment WHERE payment_id = 1;` -\> 100.00], [],
  [9], [`COMMIT;`], [],
)
]

#sec[Result]

- What T1 saw: its first read did not return until T2 rolled back (48.53 sec), then returned `100.00`. The second read was also `100.00`
- What T2 saw: its `UPDATE` succeeded (1 row changed), then it rolled back
- Anomaly occurred? (yes \/ no): no. T1 never saw the uncommitted 999.00
- Matched prediction? (yes \/ no, and why): yes. SERIALIZABLE is the strictest level. In InnoDB a plain `SELECT` at this level behaves like `SELECT ... FOR SHARE`, so it needs a shared lock on the rows it reads. T2 already held an exclusive lock on payment 1, and a shared lock cannot be granted while an exclusive lock is held, so T1 had to wait. The dirty read is prevented because T1 cannot read the row until T2 finishes. The cost is concurrency: T1 was stalled for 48.53 seconds, and had T2 not finished before the lock wait timeout (default 50 seconds), T1 would have failed with `ERROR 1205: Lock wait timeout exceeded`.

#screenshots(
  ("dirty-read_serializable_01", [T1 is blocked at its first SELECT while T2 holds the lock]),
  ("dirty-read_serializable_02", [After T2 rolls back, T1 returns 100.00 (48.53 sec)], (T1: 393.967pt)),
)
