# Case: phantom-read-read-committed

## Owner

Stephen

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. It holds 10 rows
(`payment_id` 1 to 10). The rows that matter are those with `amount < 100`:
`payment_id = 6` (75.00) and `payment_id = 10` (50.00). That is 2 rows
before the run. `payment_id = 11` does not exist yet.


## Prediction before running

 T1 will  see `payment_id = 11` after T2 commits the insertion of the row. This is because READ COMMITTED will only let T1 read the committed record. If T2 did not commit the insertion of `payment_id = 11`, then T1 will not be able to see it. Phantom Read can occur.

## Setup

- Isolation level T1: READ COMMITTED (connection 8)
- Isolation level T2: READ COMMITTED (connection 9)
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirmed in both sessions with `SELECT @@transaction_isolation;` -> READ-COMMITTED.

## Interleaving

| Time | T1                                                                                          | T2                                                                                                                                                              |
| ---- | ------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1    | `SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;`                                   | `SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;`                                                                                                       |
| 2    | `SELECT @@transaction_isolation;` -> READ-COMMITTED                                         | `SELECT @@transaction_isolation;` -> READ-COMMITTED                                                                                                             |
| 3    | `START TRANSACTION;`                                                                        | `START TRANSACTION;`                                                                                                                                            |
| 4    | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 2 rows (ids 6, 10)          |                                                                                                                                                                 |
| 5    |                                                                                             | `INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 1, 1, 75.00, '2026-11-01 22:34:00');` (not committed)                |
| 6    | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 2 rows (ids 6, 10), the uncommitted row is not visible |                                                                                                                                              |
| 7    |                                                                                             | `COMMIT;`                                                                                                                                                       |
| 8    | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 3 rows (ids 6, 10, **11**), phantom row appears |                                                                                                                                                    |
| 9    | `COMMIT;`                                                                                   |                                                                                                                                                                 |

## Result

- What T1 saw: From time 4-6 only 2 rows exist. At time 8 an additional row appears in the table, namely `payment_id = 11`.
- What T2 saw: Nothing special. Transaction was committed.
- Anomaly occurred? (yes / no): Yes
- Matched prediction? (yes / no, and why): Yes, the phantom read occurred after T2 committed. Time 6 shows that it was not visible yet because T2 hasn't committed.

## Screenshots

![Phantom read occurs after T2 commits](../screenshots/phantom-read_read-committed_01.png)
