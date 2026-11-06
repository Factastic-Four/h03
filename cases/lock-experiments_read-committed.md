# Case: lock-experiments-read-committed

## Owner

Nathan P. Trinidad

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row
that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

## Prediction before running

T2's `UPDATE` blocks until T1 commits, because T1's `FOR UPDATE` holds an exclusive lock on payment 1. T1's second read returns `100.00` again, so the non-repeatable read from the baseline `READ COMMITTED` case does not occur. Once T1 commits, T2's `UPDATE` completes.

## Setup

- Isolation level T1: READ COMMITTED
- Isolation level T2: READ COMMITTED
- Set the level BEFORE `START TRANSACTION` in both sessions.

## Run 1: Exclusive lock with FOR UPDATE

### Interleaving

| Time | T1 | T2 |
|------|----|----|
| 1 | `SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;` | `SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;` |
| 2 | `START TRANSACTION;` | `START TRANSACTION;` |
| 3 | `SELECT amount FROM payment WHERE payment_id = 1 FOR UPDATE;` -> 100.00 (holds an exclusive lock) | |
| 4 | | `UPDATE payment SET amount = 90.00 WHERE payment_id = 1;` -> blocked, waiting for T1's lock |
| 5 | `SELECT amount FROM payment WHERE payment_id = 1;` -> 100.00 (same as time 3) | |
| 6 | `COMMIT;` (lock released) | |
| 7 | | the `UPDATE` from time 4 completes -> 1 row affected (after 31.67 sec) |
| 8 | | `COMMIT;` |

### Result

- What T1 saw: `100.00` at time 3 and `100.00` at time 5. Both reads matched.
- What T2 saw: its `UPDATE` did not return until T1 committed (31.67 sec), then changed 1 row.
- Anomaly occurred? (yes / no): No. T1 held an exclusive lock on payment 1 from time 3 until its commit, so T2 could not change the row between T1's two reads.
- Matched prediction? (yes / no, and why): Yes. The baseline `READ COMMITTED` case showed the reader's second read returning the new value. The lock removes that anomaly by making the writer wait. The cost is that T2 was stalled for 31.67 sec, and had T1 not committed within the lock wait timeout (default 50 sec), T2 would have failed with `ERROR 1205: Lock wait timeout exceeded`.

### Screenshots

![T1 locks payment 1 with FOR UPDATE and T2's UPDATE is blocked](../screenshots/lock-experiments_read-committed_01.png)

![After T1 commits, T2's UPDATE completes (31.67 sec)](../screenshots/lock-experiments_read-committed_02.png)

## Run 2: Deadlock with FOR SHARE

### Starting data

Reset with `sql/reset.sql` before this run, so `payment_id = 1` is back to `amount = 100.00`. Same two sessions as Run 1, both at READ COMMITTED.

### Prediction before running

Both `FOR SHARE` reads succeed, because shared locks are compatible with each other. Then each `UPDATE` needs an exclusive lock on payment 1, which cannot be granted while the other session holds its shared lock. Each session ends up waiting for the other, so InnoDB detects a deadlock, rolls one transaction back with `ERROR 1213`, and lets the other continue.

### Interleaving

| Time | T1 | T2 |
|------|----|----|
| 1 | `SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;` | `SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;` |
| 2 | `START TRANSACTION;` | `START TRANSACTION;` |
| 3 | `SELECT amount FROM payment WHERE payment_id = 1 FOR SHARE;` -> 100.00 (holds a shared lock) | |
| 4 | | `SELECT amount FROM payment WHERE payment_id = 1 FOR SHARE;` -> 100.00 (also holds a shared lock) |
| 5 | `UPDATE payment SET amount = 90.00 WHERE payment_id = 1;` -> blocked, waiting for T2's shared lock | |
| 6 | | `UPDATE payment SET amount = 80.00 WHERE payment_id = 1;` -> `ERROR 1213 (40001): Deadlock found when trying to get lock; try restarting transaction` |
| 7 | the `UPDATE` from time 5 completes -> 1 row affected (after 24.40 sec) | |
| 8 | `COMMIT;` | |
| 9 | `SELECT amount FROM payment WHERE payment_id = 1;` -> 90.00 | |

### Result

- What T1 saw: its `FOR SHARE` read returned `100.00`. Its `UPDATE` waited 24.40 sec, until T2 was chosen as the deadlock victim, then succeeded.
- What T2 saw: `ERROR 1213` on its `UPDATE`. InnoDB rolled back T2's whole transaction and released its shared lock.
- Anomaly occurred? (yes / no): No read anomaly was tested in this run. The point is the cost of locking: a deadlock occurred and InnoDB rolled back T2.
- Matched prediction? (yes / no, and why): Yes. Two shared locks can coexist, but neither session can upgrade to exclusive while the other holds shared, so neither can proceed.
- Note: The 24.40 sec is the time between T1's `UPDATE` and T2's `UPDATE` in this manual run. InnoDB resolved the deadlock immediately once T2 issued its statement.

### Screenshots

![T1's UPDATE is blocked after both sessions hold FOR SHARE](../screenshots/lock-experiments_read-committed_03.png)

![T2 receives ERROR 1213 and T1's UPDATE completes](../screenshots/lock-experiments_read-committed_04.png)