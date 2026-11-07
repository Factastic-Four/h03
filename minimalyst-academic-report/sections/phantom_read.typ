#import "../lib.typ": *

== Phantom Read

#show: case-group

=== Phantom read at READ UNCOMMITTED

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. It holds 10 rows (`payment_id` 1 to 10). The rows that matter are those with `amount < 100`: `payment_id = 6` (75.00) and `payment_id = 10` (50.00). That is 2 rows before the run. `payment_id = 11` does not exist yet.

#sec[Prediction before running]

T1 will see T2's insertion of the row `payment_id = 11` regardless if it is uncommitted or not because of the nature of READ UNCOMMITTED allowing T1 to read uncommitted records. Phantom Read can occur.

#sec[Setup]

- Isolation level T1: READ UNCOMMITTED (connection 8)
- Isolation level T2: READ UNCOMMITTED (connection 9)
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirmed in both sessions with `SELECT @@transaction_isolation;` -\> READ-UNCOMMITTED.

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;`], [`SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;`],
  [2], [`SELECT @@transaction_isolation;` -\> READ-UNCOMMITTED], [`SELECT @@transaction_isolation;` -\> READ-UNCOMMITTED],
  [3], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [4], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 2 rows (ids 6, 10)], [],
  [5], [], [`INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 1, 1, 75.00, '2026-11-01 22:55:00');` (not committed)],
  [6], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 3 rows (ids 6, 10, *11*), phantom row is visible even though T2 has not committed], [],
  [7], [], [`COMMIT;`],
  [8], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 3 rows (ids 6, 10, *11*)], [],
  [9], [`COMMIT;`], [],
)
]

#sec[Result]

- What T1 saw: T1 saw 2 rows at time 4, then 3 rows from time 6 onward, because T2 had inserted row 11 but not yet committed.
- What T2 saw: Nothing special. Transaction was committed, but table was affected even before that.
- Anomaly occurred? (yes \/ no): Yes
- Matched prediction? (yes \/ no, and why): Yes. READ UNCOMMITTED lets a transaction see rows that other transactions have not committed, so T1 saw the new row 11 before T2 committed, as predicted.

#screenshots(
  ("phantom-read_read-uncommitted_01", [T1 got the phantom read immediately after T2 performed the transaction before committing.], (T1: 451.778pt)),
)

=== Phantom read at READ COMMITTED

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. It holds 10 rows (`payment_id` 1 to 10). The rows that matter are those with `amount < 100`: `payment_id = 6` (75.00) and `payment_id = 10` (50.00). That is 2 rows before the run. `payment_id = 11` does not exist yet.

#sec[Prediction before running]

T1 will  see `payment_id = 11` after T2 commits the insertion of the row. This is because READ COMMITTED will only let T1 read the committed record. If T2 did not commit the insertion of `payment_id = 11`, then T1 will not be able to see it. Phantom Read can occur.

#sec[Setup]

- Isolation level T1: READ COMMITTED (connection 8)
- Isolation level T2: READ COMMITTED (connection 9)
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirmed in both sessions with `SELECT @@transaction_isolation;` -\> READ-COMMITTED.

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;`], [`SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;`],
  [2], [`SELECT @@transaction_isolation;` -\> READ-COMMITTED], [`SELECT @@transaction_isolation;` -\> READ-COMMITTED],
  [3], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [4], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 2 rows (ids 6, 10)], [],
  [5], [], [`INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 1, 1, 75.00, '2026-11-01 22:34:00');` (not committed)],
  [6], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 2 rows (ids 6, 10), the uncommitted row is not visible], [],
  [7], [], [`COMMIT;`],
  [8], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 3 rows (ids 6, 10, *11*), phantom row appears], [],
  [9], [`COMMIT;`], [],
)
]

#sec[Result]

- What T1 saw: From time 4 to 6 only 2 rows exist. At time 8 an additional row appears in the table, namely `payment_id = 11`.
- What T2 saw: Nothing special. Transaction was committed.
- Anomaly occurred? (yes \/ no): Yes
- Matched prediction? (yes \/ no, and why): Yes, the phantom read occurred after T2 committed. Time 6 shows that it was not visible yet because T2 hasn't committed.

#screenshots(
  ("phantom-read_read-committed_01", [Phantom read occurs after T2 commits]),
)

=== Phantom read at REPEATABLE READ

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. It holds 10 rows (`payment_id` 1 to 10). The rows that matter are those with `amount < 100`: `payment_id = 6` (75.00) and `payment_id = 10` (50.00). That is 2 rows before the run. `payment_id = 11` does not exist yet.

#sec[Prediction before running]

T1 will not see the phantom row because REPEATABLE READ takes a snapshot at T1's first read in the transaction. Since T1's initial query for `amount < 100` returned 2 rows (`payment_id = 6` and `payment_id = 10`), the addition of `payment_id = 11` with `amount = 75` from T2 will not be reflected in T1's later reads, even after T2 commits. A phantom read will not occur.

#sec[Setup]

- Isolation level T1: REPEATABLE READ (connection 8)
- Isolation level T2: REPEATABLE READ (connection 9)
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirmed in both sessions with `SELECT @@transaction_isolation;` -\> REPEATABLE-READ.

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`], [`SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`],
  [2], [`SELECT @@transaction_isolation;` -\> REPEATABLE-READ], [`SELECT @@transaction_isolation;` -\> REPEATABLE-READ],
  [3], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [4], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 2 rows (ids 6, 10), snapshot is taken here], [],
  [5], [], [`INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 1, 1, 75.00, '2026-11-01 22:47:00');` (not committed)],
  [6], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 2 rows (ids 6, 10)], [],
  [7], [], [`COMMIT;`],
  [8], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 2 rows (ids 6, 10), no phantom row even though T2 has committed], [],
  [9], [`COMMIT;`], [],
  [10], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 3 rows (ids 6, 10, *11*), the new snapshot after T1 ended its transaction], [],
)
]

#sec[Result]

- What T1 saw: From time 4 to 8, before T1 committed, T1 only sees 2 rows even after T2 committed at time 7. T1 only saw 3 rows at time 10, after it committed at time 9 (a read after COMMIT uses a new snapshot).
- What T2 saw: Nothing special. Transaction was committed.
- Anomaly occurred? (yes \/ no): No. Inside T1's transaction (times 4, 6 and 8) every read returned the same 2 rows (ids 6, 10). The 3rd row at time 10 is a read after T1's `COMMIT`, which starts a new snapshot, so it is not a phantom. InnoDB's snapshot hides new rows from plain `SELECT`s at REPEATABLE READ, although the textbook says a phantom is allowed at this level. A locking read (`FOR UPDATE`) does show the new row (see the REPEATABLE READ lock experiment, Run 1).
- Matched prediction? (yes \/ no, and why): Yes. We predicted no phantom read, and none occurred inside T1's transaction. T1 stayed on the snapshot taken at its first read (time 4) until it committed, so T2's committed row was hidden at time 8. Row 11 only appeared at time 10, after T1's `COMMIT` ended the transaction and the next read took a new snapshot.

#screenshots(
  ("phantom-read_repeatable-read_01", [T1 reads 2 rows at times 4, 6 and 8 even after T2 commits; the 3rd row only appears at time 10, after T1 commits and gets a new snapshot]),
)

=== Phantom read at SERIALIZABLE

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. It holds 10 rows (`payment_id` 1 to 10). The rows that matter are those with `amount < 100`: `payment_id = 6` (75.00) and `payment_id = 10` (50.00). That is 2 rows before the run. `payment_id = 11` does not exist yet.

#sec[Prediction before running]

T1 will block T2's insertion operation because SERIALIZABLE will allow T1 to lock the selected range for `amount < 100`. So when T2 tries to execute, it is physically blocked until T1 commits or rolls back its transaction.

#sec[Setup]

- Isolation level T1: SERIALIZABLE (connection 8)
- Isolation level T2: SERIALIZABLE (connection 9)
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirmed in both sessions with `SELECT @@transaction_isolation;` -\> SERIALIZABLE.

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;`], [`SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;`],
  [2], [`SELECT @@transaction_isolation;` -\> SERIALIZABLE], [`SELECT @@transaction_isolation;` -\> SERIALIZABLE],
  [3], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [4], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 2 rows (ids 6, 10), range is now locked], [],
  [5], [], [`INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 1, 1, 75.00, '2026-11-01 23:06:00');` -\> *blocked*, waiting on T1's lock],
  [6], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 2 rows (ids 6, 10), T2 is still blocked], [],
  [7], [`COMMIT;` (releases the range lock)], [],
  [8], [], [The blocked `INSERT` from step 5 now completes -\> Query OK, 1 row affected],
  [9], [], [`COMMIT;`],
)
]

#sec[Result]

- What T1 saw: Nothing special. No phantom read occurred. When T1 did the initial query at time 4, it locked the table from T2 to edit.
- What T2 saw: When T2 attempted to insert the row at time 5, it got locked and ended up waiting for T1 to commit or abort its transaction so it would unlock the table.
- Anomaly occurred? (yes \/ no): No
- Matched prediction? (yes \/ no, and why): Yes, T2 got locked after T1 did its query and only proceeded with its transaction after T1 committed. It was able to emulate a serializable schedule.

#screenshots(
  ("phantom-read_serializable_01", [T2 got locked for 17.48s until T1 committed; blocking a phantom read]),
)
