# Case: phantom-read-read-uncommitted

## Owner

Stephen

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. It holds 10 rows
(`payment_id` 1 to 10). The rows that matter are those with `amount < 100`:
`payment_id = 6` (75.00) and `payment_id = 10` (50.00). That is 2 rows
before the run. `payment_id = 11` does not exist yet.


## Prediction before running

T1 will see T2's insertion of the row `payment_id = 11` regardless if it is uncommitted or not because of the nature of READ UNCOMMITTED allowing T1 to read uncommitted records. Phantom Read can occur.

## Setup

- Isolation level T1: READ UNCOMMITTED (connection 8)
- Isolation level T2: READ UNCOMMITTED (connection 9)
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirmed in both sessions with `SELECT @@transaction_isolation;` -> READ-UNCOMMITTED.

## Interleaving

| Time | T1                                                                                                  | T2                                                                                                                                               |
| ---- | --------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1    | `SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;`                                         | `SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;`                                                                                      |
| 2    | `SELECT @@transaction_isolation;` -> READ-UNCOMMITTED                                               | `SELECT @@transaction_isolation;` -> READ-UNCOMMITTED                                                                                            |
| 3    | `START TRANSACTION;`                                                                                | `START TRANSACTION;`                                                                                                                             |
| 4    | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 2 rows (ids 6, 10)                  |                                                                                                                                                  |
| 5    |                                                                                                     | `INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 1, 1, 75.00, '2026-11-01 22:55:00');` (not committed) |
| 6    | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 3 rows (ids 6, 10, **11**), phantom row is visible even though T2 has not committed |                                                                                                               |
| 7    |                                                                                                     | `COMMIT;`                                                                                                                                        |
| 8    | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 3 rows (ids 6, 10, **11**)          |                                                                                                                                                  |
| 9    | `COMMIT;`                                                                                           |                                                                                                                                                  |


## Result

- What T1 saw: T1 saw 2 rows at time 4, then 3 rows from time 6 onward, because T2 had inserted row 11 but not yet committed.
- What T2 saw: Nothing special. Transaction was committed, but table was affected even before that.
- Anomaly occurred? (yes / no): Yes
- Matched prediction? (yes / no, and why): Yes. READ UNCOMMITTED lets a transaction see rows that other transactions have not committed, so T1 saw the new row 11 before T2 committed, as predicted.

## Screenshots

![T1 got the phantom read immediately after T2 performed the transaction before committing.](../screenshots/phantom-read_read-uncommitted_01.png)
