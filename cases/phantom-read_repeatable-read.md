# Case: phantom-read-repeatable-read

## Owner

Stephen

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. It holds 10 rows
(`payment_id` 1 to 10). The rows that matter are those with `amount < 100`:
`payment_id = 6` (75.00) and `payment_id = 10` (50.00). That is 2 rows
before the run. `payment_id = 11` does not exist yet.

## Prediction before running

T1 will not see the phantom row because REPEATABLE READ takes a snapshot at T1's first read in the transaction. Since T1's initial query for `amount < 100` returned 2 rows (`payment_id = 6` and `payment_id = 10`), the addition of `payment_id = 11` with `amount = 75` from T2 will not be reflected in T1's later reads, even after T2 commits. A phantom read will not occur.

## Setup

- Isolation level T1: REPEATABLE READ (connection 8)
- Isolation level T2: REPEATABLE READ (connection 9)
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirmed in both sessions with `SELECT @@transaction_isolation;` -> REPEATABLE-READ.

## Interleaving

| Time | T1                                                                                                                                          | T2                                                                                                                                               |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1    | `SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`                                                                                  | `SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`                                                                                       |
| 2    | `SELECT @@transaction_isolation;` -> REPEATABLE-READ                                                                                        | `SELECT @@transaction_isolation;` -> REPEATABLE-READ                                                                                             |
| 3    | `START TRANSACTION;`                                                                                                                        | `START TRANSACTION;`                                                                                                                             |
| 4    | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 2 rows (ids 6, 10), snapshot is taken here                                  |                                                                                                                                                  |
| 5    |                                                                                                                                             | `INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 1, 1, 75.00, '2026-11-01 22:47:00');` (not committed) |
| 6    | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 2 rows (ids 6, 10)                                                          |                                                                                                                                                  |
| 7    |                                                                                                                                             | `COMMIT;`                                                                                                                                        |
| 8    | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 2 rows (ids 6, 10), no phantom row even though T2 has committed             |                                                                                                                                                  |
| 9    | `COMMIT;`                                                                                                                                   |                                                                                                                                                  |
| 10   | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 3 rows (ids 6, 10, **11**), the new snapshot after T1 ended its transaction |                                                                                                                                                  |

## Result

- What T1 saw: From time 4 to 8, before T1 committed, T1 only sees 2 rows even after T2 committed
  at time 7. T1 only saw 3 rows at time 10, after it committed at time 9 (a read after COMMIT
  uses a new snapshot).
- What T2 saw: Nothing special. Transaction was committed.
- Anomaly occurred? (yes / no): No. Inside T1's transaction (times 4, 6 and 8) every read returned
  the same 2 rows (ids 6, 10). The 3rd row at time 10 is a read after T1's `COMMIT`, which
  starts a new snapshot, so it is not a phantom. InnoDB's snapshot hides new rows from plain
  `SELECT`s at REPEATABLE READ, although the textbook says a phantom is allowed at this level.
  A locking read (`FOR UPDATE`) does show the new row (see the REPEATABLE READ lock experiment,
  Run 1).
- Matched prediction? (yes / no, and why): Yes. We predicted no phantom read, and none occurred
  inside T1's transaction. T1 stayed on the snapshot taken at its first read (time 4) until it
  committed, so T2's committed row was hidden at time 8. Row 11 only appeared at time 10, after
  T1's `COMMIT` ended the transaction and the next read took a new snapshot.

## Screenshots

![T1 reads 2 rows at times 4, 6 and 8 even after T2 commits; the 3rd row only appears at time 10, after T1 commits and gets a new snapshot](../screenshots/phantom-read_repeatable-read_01.png)
