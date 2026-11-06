# Case: dirty-read-read-committed

## Owner

Carlos

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row
that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

## Prediction before running

T1 will see only the committed value `100.00` at both reads, because READ COMMITTED only lets a
transaction read committed data. T2's uncommitted `999.00` will be invisible to T1. No dirty read
will occur.

## Setup

- Isolation level T1: READ COMMITTED (connection 18)
- Isolation level T2: READ COMMITTED (connection 19)
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirmed in both sessions with `SELECT @@transaction_isolation;` -> READ-COMMITTED.

## Interleaving

| Time | T1                                                           | T2                                                                         |
| ---- | ------------------------------------------------------------ | -------------------------------------------------------------------------- |
| 1    | `SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;`    | `SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;`                  |
| 2    | `SELECT @@transaction_isolation;` -> READ-COMMITTED          | `SELECT @@transaction_isolation;` -> READ-COMMITTED                        |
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
- Matched prediction? (yes / no, and why): yes. At READ COMMITTED every read returns only the 
    latest committed version of a row. T2's update was still uncommitted at time 5, so T1 was shown
    the last committed value, 100.00 (READ COMMITTED does not prevent a non-repeatable read: had T2
     committed instead of rolling back, T1's second read would have returned 999.00).

## Screenshots

![T1 reads 100.00 at both reads under READ COMMITTED](../screenshots/dirty-read_read-committed_01.png)
