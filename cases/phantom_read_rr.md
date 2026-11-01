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
 
| Time | T1                                                                                                   | T2                                                                                                                                               |
| ---- | ---------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1    | `SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`                                           | `SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`                                                                                       |
| 2    | `SELECT @@transaction_isolation;` -> REPEATABLE-READ                                                 | `SELECT @@transaction_isolation;` -> REPEATABLE-READ                                                                                             |
| 3    | `START TRANSACTION;`                                                                                 | `START TRANSACTION;`                                                                                                                             |
| 4    | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 2 rows (ids 6, 10), snapshot is taken here |                                                                                                                                           |
| 5    |                                                                                                      | `INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 1, 1, 75.00, '2026-11-01 22:47:00');` (not committed) |
| 6    | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 2 rows (ids 6, 10)                   |                                                                                                                                                  |
| 7    |                                                                                                      | `COMMIT;`                                                                                                                                        |
| 8    | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 2 rows (ids 6, 10), no phantom row even though T2 has committed |                                                                                                                         |
| 9    | `COMMIT;`                                                                                            |                                                                                                                                                  |
| 10   | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 3 rows (ids 6, 10, **11**), the new snapshot after T1 ended its transaction |                                                                                                                         |


## Result

- What T1 saw: From time 4 to 8, before T1 committed, T1 only sees 2 rows even after T2 committed at time 7. T1 only saw 3 rows after it committed at time 9.
- What T2 saw: Nothing special. Transaction was committed.
- Anomaly occurred? (yes / no): Yes
- Matched prediction? (yes / no, and why): No, I did not account for the snapshot refreshing after T1 commits. The reason why T1 did not see the extra row even after T2 committed was because it was stuck at the same snapshot until T1 itself was the one to commit.

## Screenshots

![Phantom read occurs after T1 commits, T2 still affected the table.](../screenshots/phantom_read_rr_1.png)
