# Case: dirty-read-serializable

## Owner

Carlos

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row
that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

## Prediction before running

T1's first read will block, because T2 holds an exclusive lock on payment 1 from its uncommitted
`UPDATE`, and at SERIALIZABLE InnoDB makes a plain `SELECT` take a shared lock. When T2 rolls back
and releases its lock, T1's read will complete and return the committed `100.00`. No dirty read
will occur.

## Setup

- Isolation level T1: SERIALIZABLE (connection 35)
- Isolation level T2: SERIALIZABLE (connection 34)
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirmed in both sessions with `SELECT @@transaction_isolation;` -> SERIALIZABLE.

## Interleaving

| Time | T1                                                                                   | T2                                                                                                  |
| ---- | ------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------- |
| 1    | `SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;`                              | `SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;`                                             |
| 2    | `SELECT @@transaction_isolation;` -> SERIALIZABLE                                    | `SELECT @@transaction_isolation;` -> SERIALIZABLE                                                   |
| 3    | `START TRANSACTION;`                                                                 | `START TRANSACTION;`                                                                                |
| 4    |                                                                                      | `UPDATE payment SET amount = 999.00 WHERE payment_id = 1;` (not committed, holds an exclusive lock) |
| 5    | `SELECT amount FROM payment WHERE payment_id = 1;` -> blocked, waiting for T2's lock |                                                                                                     |
| 6    |                                                                                      | `ROLLBACK;` (lock released)                                                                         |
| 7    | the `SELECT` from time 5 completes -> 100.00 (after 48.53 sec)                       |                                                                                                     |
| 8    | `SELECT amount FROM payment WHERE payment_id = 1;` -> 100.00                         |                                                                                                     |
| 9    | `COMMIT;`                                                                            |                                                                                                     |

## Result

- What T1 saw: its first read did not return until T2 rolled back (48.53 sec), then returned
  `100.00`. The second read was also `100.00`
- What T2 saw: its `UPDATE` succeeded (1 row changed), then it rolled back
- Anomaly occurred? (yes / no): no. T1 never saw the uncommitted 999.00
- Matched prediction? (yes / no, and why): yes. SERIALIZABLE is the strictest level. In InnoDB a
  plain `SELECT` at this level behaves like `SELECT ... FOR SHARE`, so it needs a shared lock on
  the rows it reads. T2 already held an exclusive lock on payment 1, and a shared lock cannot be
  granted while an exclusive lock is held, so T1 had to wait. The dirty read is prevented because
  T1 cannot read the row until T2 finishes. The cost is concurrency: T1 was stalled for 48.53
  seconds, and had T2 not finished before the lock wait timeout (default 50 seconds), T1 would
  have failed with `ERROR 1205: Lock wait timeout exceeded`.

## Screenshots

![T1 is blocked at its first SELECT while T2 holds the lock](../screenshots/dirty-read_serializable_01.png)

![After T2 rolls back, T1 returns 100.00 (48.53 sec)](../screenshots/dirty-read_serializable_02.png)
