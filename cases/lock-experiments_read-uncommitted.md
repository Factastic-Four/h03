# Case: lock-experiments-read-uncommitted

## Owner

Nathan P. Trinidad

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row
that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

## Prediction before running

T1 blocks until T2 rolls back, then returns `100.00`. Locking reads take locks even at READ UNCOMMITTED. 

## Setup

- Isolation level T1: READ UNCOMMITTED 
- Isolation level T2: READ UNCOMMITTED 
- Isolation level T3: READ UNCOMMITTED
- Set the level BEFORE `START TRANSACTION` in all three sessions.

## Interleaving

| Time | T1 | T2 | T3 |
|------|----|----|----|
| 1 | `SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;` | `SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;` | `SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;` |
| 2 | `START TRANSACTION;` | `START TRANSACTION;` | `START TRANSACTION;` |
| 3 | | `UPDATE payment SET amount = 999.00 WHERE payment_id = 1;` (not committed, holds an exclusive lock) | |
| 4 | | | `SELECT amount FROM payment WHERE payment_id = 1;` -> 999.00 (plain read, no lock, dirty read) |
| 5 | `SELECT amount FROM payment WHERE payment_id = 1 FOR SHARE;` -> blocked, waiting for T2's lock | | |
| 6 | | `ROLLBACK;` (lock released) | |
| 7 | the `FOR SHARE` from time 5 completes -> 100.00 (after 11.37 sec) | | |
| 8 | | | `SELECT amount FROM payment WHERE payment_id = 1;` -> 100.00 |
| 9 | `COMMIT;` | | `COMMIT;` |

## Result

- What T1 saw: its `FOR SHARE` read did not return until T2 rolled back (11.37 sec), then returned `100.00` at time 7.
- What T2 saw: its `UPDATE` succeeded (1 row changed), then it rolled back, so 999.00 was never
  committed.
- What T3 saw: `999.00` at time 4 (a dirty read), then `100.00` at time 8.
- Anomaly occurred? (yes / no): Split. No for T1: its `FOR SHARE` needed a shared lock on payment 1, which could not be granted while T2 held an exclusive lock, so it had to wait for T2 to finish and never saw the uncommitted 999.00. Yes for T3: its plain `SELECT` takes no lock at READ UNCOMMITTED, so it read the uncommitted 999.00, which was later rolled back.
- Matched prediction? (yes / no, and why): Yes. Locking reads still take locks at READ UNCOMMITTED, so T1 blocked until T2 released its lock, while T3's plain read bypassed locking entirely. The lock only protects a reader that asks for it. The cost is that T1 was stalled for 11.37 seconds.

## Screenshots

![T2 updates payment 1 without committing; T1's FOR SHARE read is blocked while T3's plain read returns 999.00](../screenshots/lock-experiments_read-uncommitted_01.png)

![After T2 rolls back, T1's FOR SHARE read returns 100.00 (11.37 sec) and T3's plain read returns 100.00](../screenshots/lock-experiments_read-uncommitted_02.png)
