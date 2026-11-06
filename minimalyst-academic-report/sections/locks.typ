#import "../lib.typ": *

== Lock Experiments

#show: case-group

=== Lock experiments at READ UNCOMMITTED

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

#sec[Prediction before running]

T1 blocks until T2 rolls back, then returns `100.00`. Locking reads take locks even at READ UNCOMMITTED.

#sec[Setup]

- Isolation level T1: READ UNCOMMITTED
- Isolation level T2: READ UNCOMMITTED
- Isolation level T3: READ UNCOMMITTED
- Set the level BEFORE `START TRANSACTION` in all three sessions.

#labeled[Interleaving][
#interleaving(("T1", "T2", "T3",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;`], [`SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;`], [`SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;`],
  [2], [`START TRANSACTION;`], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [3], [], [`UPDATE payment SET amount = 999.00 WHERE payment_id = 1;` (not committed, holds an exclusive lock)], [],
  [4], [], [], [`SELECT amount FROM payment WHERE payment_id = 1;` -\> 999.00 (plain read, no lock, dirty read)],
  [5], [`SELECT amount FROM payment WHERE payment_id = 1 FOR SHARE;` -\> blocked, waiting for T2's lock], [], [],
  [6], [], [`ROLLBACK;` (lock released)], [],
  [7], [the `FOR SHARE` from time 5 completes -\> 100.00 (after 11.37 sec)], [], [],
  [8], [], [], [`SELECT amount FROM payment WHERE payment_id = 1;` -\> 100.00],
  [9], [`COMMIT;`], [], [`COMMIT;`],
)
]

#sec[Result]

- What T1 saw: its `FOR SHARE` read did not return until T2 rolled back (11.37 sec), then returned `100.00` at time 7.
- What T2 saw: its `UPDATE` succeeded (1 row changed), then it rolled back, so 999.00 was never committed.
- What T3 saw: `999.00` at time 4 (a dirty read), then `100.00` at time 8.
- Anomaly occurred? (yes \/ no): Split. No for T1: its `FOR SHARE` needed a shared lock on payment 1, which could not be granted while T2 held an exclusive lock, so it had to wait for T2 to finish and never saw the uncommitted 999.00. Yes for T3: its plain `SELECT` takes no lock at READ UNCOMMITTED, so it read the uncommitted 999.00, which was later rolled back.
- Matched prediction? (yes \/ no, and why): Yes. Locking reads still take locks at READ UNCOMMITTED, so T1 blocked until T2 released its lock, while T3's plain read bypassed locking entirely. The lock only protects a reader that asks for it. The cost is that T1 was stalled for 11.37 seconds.

#screenshots(
  ("lock-experiments_read-uncommitted_01", [T2 updates payment 1 without committing; T1's FOR SHARE read is blocked while T3's plain read returns 999.00], (:), ("T1", "T2", "T3")),
  ("lock-experiments_read-uncommitted_02", [After T2 rolls back, T1's FOR SHARE read returns 100.00 (11.37 sec) and T3's plain read returns 100.00], (:), ("T1", "T2", "T3")),
)

=== Lock experiments at READ COMMITTED

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

#sec[Prediction before running]

T2's `UPDATE` blocks until T1 commits, because T1's `FOR UPDATE` holds an exclusive lock on payment 1. T1's second read returns `100.00` again, so the non-repeatable read from the baseline `READ COMMITTED` case does not occur. Once T1 commits, T2's `UPDATE` completes.

#sec[Setup]

- Isolation level T1: READ COMMITTED
- Isolation level T2: READ COMMITTED
- Set the level BEFORE `START TRANSACTION` in both sessions.

==== Run 1: Exclusive lock with FOR UPDATE

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;`], [`SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;`],
  [2], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [3], [`SELECT amount FROM payment WHERE payment_id = 1 FOR UPDATE;` -\> 100.00 (holds an exclusive lock)], [],
  [4], [], [`UPDATE payment SET amount = 90.00 WHERE payment_id = 1;` -\> blocked, waiting for T1's lock],
  [5], [`SELECT amount FROM payment WHERE payment_id = 1;` -\> 100.00 (same as time 3)], [],
  [6], [`COMMIT;` (lock released)], [],
  [7], [], [the `UPDATE` from time 4 completes -\> 1 row affected (after 31.67 sec)],
  [8], [], [`COMMIT;`],
)
]

#sec[Result]

- What T1 saw: `100.00` at time 3 and `100.00` at time 5. Both reads matched.
- What T2 saw: its `UPDATE` did not return until T1 committed (31.67 sec), then changed 1 row.
- Anomaly occurred? (yes \/ no): No. T1 held an exclusive lock on payment 1 from time 3 until its commit, so T2 could not change the row between T1's two reads.
- Matched prediction? (yes \/ no, and why): Yes. The baseline `READ COMMITTED` case showed the reader's second read returning the new value. The lock removes that anomaly by making the writer wait. The cost is that T2 was stalled for 31.67 sec, and had T1 not committed within the lock wait timeout (default 50 sec), T2 would have failed with `ERROR 1205: Lock wait timeout exceeded`.

#screenshots(
  ("lock-experiments_read-committed_01", [T1 locks payment 1 with FOR UPDATE and T2's UPDATE is blocked]),
  ("lock-experiments_read-committed_02", [After T1 commits, T2's UPDATE completes (31.67 sec)]),
)

==== Run 2: Deadlock with FOR SHARE

#sec[Starting data]

Reset with `sql/reset.sql` before this run, so `payment_id = 1` is back to `amount = 100.00`. Same two sessions as Run 1, both at READ COMMITTED.

#sec[Prediction before running]

Both `FOR SHARE` reads succeed, because shared locks are compatible with each other. Then each `UPDATE` needs an exclusive lock on payment 1, which cannot be granted while the other session holds its shared lock. Each session ends up waiting for the other, so InnoDB detects a deadlock, rolls one transaction back with `ERROR 1213`, and lets the other continue.

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;`], [`SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;`],
  [2], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [3], [`SELECT amount FROM payment WHERE payment_id = 1 FOR SHARE;` -\> 100.00 (holds a shared lock)], [],
  [4], [], [`SELECT amount FROM payment WHERE payment_id = 1 FOR SHARE;` -\> 100.00 (also holds a shared lock)],
  [5], [`UPDATE payment SET amount = 90.00 WHERE payment_id = 1;` -\> blocked, waiting for T2's shared lock], [],
  [6], [], [`UPDATE payment SET amount = 80.00 WHERE payment_id = 1;` -\> `ERROR 1213 (40001): Deadlock found when trying to get lock; try restarting transaction`],
  [7], [the `UPDATE` from time 5 completes -\> 1 row affected (after 24.40 sec)], [],
  [8], [`COMMIT;`], [],
  [9], [`SELECT amount FROM payment WHERE payment_id = 1;` -\> 90.00], [],
)
]

#sec[Result]

- What T1 saw: its `FOR SHARE` read returned `100.00`. Its `UPDATE` waited 24.40 sec, until T2 was chosen as the deadlock victim, then succeeded.
- What T2 saw: `ERROR 1213` on its `UPDATE`. InnoDB rolled back T2's whole transaction and released its shared lock.
- Anomaly occurred? (yes \/ no): No read anomaly was tested in this run. The point is the cost of locking: a deadlock occurred and InnoDB rolled back T2.
- Matched prediction? (yes \/ no, and why): Yes. Two shared locks can coexist, but neither session can upgrade to exclusive while the other holds shared, so neither can proceed.
- Note: The 24.40 sec is the time between T1's `UPDATE` and T2's `UPDATE` in this manual run. InnoDB resolved the deadlock immediately once T2 issued its statement.

#screenshots(
  ("lock-experiments_read-committed_03", [T1's UPDATE is blocked after both sessions hold FOR SHARE]),
  ("lock-experiments_read-committed_04", [T2 receives ERROR 1213 and T1's UPDATE completes]),
)

=== Lock experiments at REPEATABLE READ

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before EACH run. It holds 10 rows (`payment_id` 1 to 10). The rows with `amount < 100` are `payment_id = 6` (75.00) and `payment_id = 10` (50.00). `payment_id = 11` and `12` do not exist yet. `amount` has no index; `customer_id` does (`idx_customer_id`).

#sec[Prediction before running]

- Run 1 (no lock): T1's plain `SELECT`s keep returning 2 rows because of the snapshot, but a `FOR UPDATE` read is a current read and returns 3 rows after T2 commits. A phantom occurs.
- Run 2 (`FOR UPDATE` on `amount < 100`): T2's `INSERT` blocks until T1 commits, and T1's re-read returns the same 2 rows. Because `amount` has no index, InnoDB scans the whole clustered index and locks every record and gap, so any insert would block.
- Run 3 (`FOR UPDATE` on `customer_id = 1`): T2's insert for customer 1 blocks, but an insert for customer 7 goes through immediately, because only the customer 1 index range is locked.

#sec[Setup]

- Isolation level T1: REPEATABLE READ
- Isolation level T2: REPEATABLE READ
- Set the level BEFORE `START TRANSACTION` in both sessions.

==== Run 1: Phantom without a lock

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`], [`SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`],
  [2], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [3], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 2 rows (ids 6, 10), snapshot taken], [],
  [4], [], [`INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 1, 1, 75.00, '2026-11-04 20:00:00');`],
  [5], [], [`COMMIT;`],
  [6], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 2 rows (ids 6, 10), snapshot still hides row 11], [],
  [7], [`SELECT payment_id, amount FROM payment WHERE amount < 100 FOR UPDATE;` -\> 3 rows (ids 6, 10, *11*), phantom], [],
  [8], [`COMMIT;`], [],
)
]

#sec[Result]

- What T1 saw: 2 rows at times 3 and 6, then 3 rows at time 7 when it used a locking read.
- What T2 saw: its `INSERT` and `COMMIT` ran without waiting, because T1 held no locks.
- Anomaly occurred? (yes \/ no): Yes. A snapshot read hides the new row, but a current read inside the same transaction sees it.
- Matched prediction? (yes \/ no, and why): Yes. T1's plain `SELECT`s read from the snapshot taken at time 3, so row 11 stayed hidden at time 6. `FOR UPDATE` is a current read: it ignores the snapshot and reads the latest committed data, so it returned row 11 at time 7. T1 saw two different result sets for the same range within one transaction, which is a phantom read.

#screenshots(
  ("lock-experiments_repeatable-read_01", [T1 reads 2 rows with plain SELECTs, then 3 rows with FOR UPDATE after T2 commits]),
)

==== Run 2: Range lock on an unindexed column

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`], [`SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`],
  [2], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [3], [`SELECT payment_id, amount FROM payment WHERE amount < 100 FOR UPDATE;` -\> 2 rows (ids 6, 10), holds next-key locks], [],
  [4], [], [`INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 1, 1, 75.00, '2026-11-04 20:05:00');` -\> blocked, waiting for T1's lock],
  [5], [`SELECT payment_id, amount FROM payment WHERE amount < 100 FOR UPDATE;` -\> 2 rows (ids 6, 10), no phantom], [],
  [6], [`COMMIT;` (locks released)], [],
  [7], [], [the `INSERT` from time 4 completes -\> 1 row affected (after 26.09 sec)],
  [8], [], [`COMMIT;`],
)
]

#sec[Result]

- What T1 saw: 2 rows at time 3 and the same 2 rows at time 5.
- What T2 saw: its `INSERT` did not return until T1 committed (26.09 sec), then added 1 row.
- Anomaly occurred? (yes \/ no): No. T1's `FOR UPDATE` locked the scanned records and the gaps between them, so no row could be inserted into the range.
- Matched prediction? (yes \/ no, and why): Yes. T2's row (amount 75) was in the locked range, so its `INSERT` waited for T1's commit. Cost: `amount` is unindexed, so InnoDB scanned the whole clustered index and the lock should cover every record and gap, not just rows under 100. Run 3 shows the narrower, indexed case for contrast.

#screenshots(
  ("lock-experiments_repeatable-read_02", [T1 locks the amount \< 100 range with FOR UPDATE and T2's INSERT is blocked]),
  ("lock-experiments_repeatable-read_03", [After T1 commits, T2's INSERT completes (26.09 sec)]),
)

==== Run 3: Range lock on an indexed column

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`], [`SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`],
  [2], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [3], [`SELECT payment_id, customer_id FROM payment WHERE customer_id = 1 FOR UPDATE;` -\> 3 rows (ids 1, 2, 3), locks only the customer 1 index range], [],
  [4], [], [`INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 7, 1, 75.00, '2026-11-04 20:10:00');` -\> 1 row affected immediately (customer 7 is outside the locked range)],
  [5], [], [`INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (12, 1, 1, 75.00, '2026-11-04 20:11:00');` -\> blocked, waiting for T1's lock],
  [6], [`SELECT payment_id, customer_id FROM payment WHERE customer_id = 1 FOR UPDATE;` -\> 3 rows (ids 1, 2, 3), no phantom], [],
  [7], [`COMMIT;` (locks released)], [],
  [8], [], [the `INSERT` from time 5 completes -\> 1 row affected (after 29.49 sec)],
  [9], [], [`COMMIT;`],
)
]

#sec[Result]

- What T1 saw: 3 rows at time 3 and the same 3 rows at time 6.
- What T2 saw: the customer 7 insert was not blocked; the customer 1 insert waited 29.49 sec for T1's commit.
- Anomaly occurred? (yes \/ no): No for customer 1's range.
- Matched prediction? (yes \/ no, and why): Yes. Compared with Run 2, the index makes the lock narrower, so only inserts into the locked range wait. The lock follows the index used to find the rows, so how well that column is indexed decides how many unrelated writers get blocked.

#screenshots(
  ("lock-experiments_repeatable-read_04", [T2's insert for customer 7 succeeds while its insert for customer 1 is blocked by T1's range lock]),
  ("lock-experiments_repeatable-read_05", [After T1 commits, T2's customer 1 INSERT completes (29.49 sec)]),
)

=== Lock experiments at SERIALIZABLE

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before Run 1 only (Run 2 was not reset, see below). It holds 10 rows (`payment_id` 1 to 10). The rows with `amount < 100` are `payment_id = 6` (75.00) and `payment_id = 10` (50.00). `payment_id = 8` (customer 4, `amount = 200.00`) is an unrelated row outside that range. `payment_id = 11` does not exist yet.

#sec[Prediction before running]

- Run 1 (`LOCK TABLES payment WRITE`): T2's `INSERT` blocks until T1 runs `UNLOCK TABLES`, and T1's re-read returns the same 2 rows. No phantom occurs.
- Run 2 (cost): under `WRITE`, T2 cannot even read an unrelated row (`payment_id = 8`); its plain `SELECT` blocks until T1 unlocks. The baseline SERIALIZABLE case only blocked inserts into the range, so the explicit table lock is much coarser.

#sec[Setup]

- Isolation level T1: SERIALIZABLE
- Isolation level T2: SERIALIZABLE
- Set the level BEFORE `START TRANSACTION` in both sessions.
- T1 does NOT run `START TRANSACTION`: `LOCK TABLES` implicitly commits any open transaction, so T1 runs `LOCK TABLES` directly.

==== Run 1: Phantom prevented by LOCK TABLES WRITE

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;`], [`SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;`],
  [2], [`LOCK TABLES payment WRITE;`], [`START TRANSACTION;`],
  [3], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 2 rows (ids 6, 10)], [],
  [4], [], [`INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 1, 1, 75.00, '2026-11-04 21:40:00');` -\> blocked, waiting for T1's table lock],
  [5], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 2 rows (ids 6, 10), no phantom], [],
  [6], [`UNLOCK TABLES;` (lock released)], [],
  [7], [], [the `INSERT` from time 4 completes -\> 1 row affected (after 18.52 sec)],
  [8], [], [`COMMIT;`],
)
]

#sec[Result]

- What T1 saw: 2 rows at time 3 and the same 2 rows at time 5.
- What T2 saw: its `INSERT` did not return until T1 unlocked the table (18.52 sec), then added 1 row.
- Anomaly occurred? (yes \/ no): No. T1 held a write lock on the whole table, so nothing could be inserted between its two reads.
- Matched prediction? (yes \/ no, and why): Yes. `LOCK TABLES ... WRITE` takes a table-level lock that T2's `INSERT` must wait on before InnoDB's row and gap locks even come into play, so it blocks T2 regardless of isolation level.

#screenshots(
  ("lock-experiments_serializable_01", [T1 holds LOCK TABLES payment WRITE and T2's INSERT is blocked]),
  ("lock-experiments_serializable_02", [After UNLOCK TABLES, T2's INSERT completes (18.52 sec)]),
)

==== Run 2: Cost of the table lock on an unrelated read

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;`], [`SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;`],
  [2], [`LOCK TABLES payment WRITE;`], [`START TRANSACTION;`],
  [3], [`SELECT payment_id, amount FROM payment WHERE amount < 100;` -\> 3 rows (ids 6, 10, 11)], [],
  [4], [], [`SELECT amount FROM payment WHERE payment_id = 8;` -\> blocked, waiting for T1's table lock],
  [5], [`UNLOCK TABLES;`], [],
  [6], [], [the `SELECT` from time 4 completes -\> 200.00 (after 25.08 sec)],
  [7], [], [`COMMIT;`],
)
]

#sec[Result]

- What T1 saw: 3 rows at time 3 (ids 6, 10, 11; row 11 is left over from Run 1).
- What T2 saw: a plain read of a row that has nothing to do with T1's range waited 25.08 sec for the unlock.
- Anomaly occurred? (yes \/ no): No, but the table lock blocked work that caused no anomaly.
- Matched prediction? (yes \/ no, and why): Yes. In the baseline `phantom-read_serializable` case, T1's range lock only made T2's insert into the range wait; reads of other rows were not blocked. `LOCK TABLES ... WRITE` blocks every reader and writer, so it serializes the whole table.
- Note: T2 was waiting on a table metadata lock, governed by `lock_wait_timeout` (default 1 year), not InnoDB's 50 sec row lock timeout. T2 would have waited indefinitely if T1 never unlocked.

#screenshots(
  ("lock-experiments_serializable_03", [T2's SELECT of payment 8 is blocked while T1 holds LOCK TABLES payment WRITE]),
  ("lock-experiments_serializable_04", [After UNLOCK TABLES, T2's SELECT returns 200.00 (25.08 sec)]),
)
