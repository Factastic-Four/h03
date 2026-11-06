# Case: dirty-read-repeatable-read

## Owner

Carlos

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row
that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

## Prediction before running

T1 will see only the committed value `100.00` at both reads, because REPEATABLE READ reads from a
snapshot of committed data. T2's uncommitted `999.00` will never appear in that snapshot. No dirty
read will occur.

## Setup

- Isolation level T1: REPEATABLE READ (connection 28)
- Isolation level T2: REPEATABLE READ (connection 29)
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirmed in both sessions with `SELECT @@transaction_isolation;` -> REPEATABLE-READ.

## Interleaving

| Time | T1                                                           | T2                                                                         |
| ---- | ------------------------------------------------------------ | -------------------------------------------------------------------------- |
| 1    | `SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`   | `SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`                 |
| 2    | `SELECT @@transaction_isolation;` -> REPEATABLE-READ         | `SELECT @@transaction_isolation;` -> REPEATABLE-READ                       |
| 3    | `START TRANSACTION;`                                         | `START TRANSACTION;`                                                       |
| 4    |                                                              | `UPDATE payment SET amount = 999.00 WHERE payment_id = 1;` (not committed) |
| 5    | `SELECT amount FROM payment WHERE payment_id = 1;` -> 100.00 |                                                                            |
| 6    |                                                              | `ROLLBACK;`                                                                |
| 7    | `SELECT amount FROM payment WHERE payment_id = 1;` -> 100.00 |                                                                            |
| 8    | `COMMIT;`                                                    |                                                                            |

## Result

- What T1 saw: `100.00` at time 5, then `100.00` at time 7
- What T2 saw: its `UPDATE` succeeded (1 row changed), then it rolled back
- Anomaly occurred? (yes / no): no. T1 never saw the uncommitted 999.00
- Matched prediction? (yes / no, and why): yes. At REPEATABLE READ, InnoDB builds a consistent
  snapshot of the committed data at T1's first read and T1 keeps reading from it for the rest of
  the transaction. T2's uncommitted change is not part of any committed state, so T1 cannot see
  it. For a dirty read the result is the same as READ COMMITTED; the two levels differ for the next
  anomaly, because if T2 had committed, T1 would still see 100.00 here, while at READ COMMITTED
  it would see the new value.

## Screenshots

![T1 reads 100.00 at both reads under REPEATABLE READ](../screenshots/dirty-read_repeatable-read_01.png)
