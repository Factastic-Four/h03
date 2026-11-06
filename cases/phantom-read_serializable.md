# Case: phantom-read-read-serialized

## Owner

Stephen

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. It holds 10 rows
(`payment_id` 1 to 10). The rows that matter are those with `amount < 100`:
`payment_id = 6` (75.00) and `payment_id = 10` (50.00). That is 2 rows
before the run. `payment_id = 11` does not exist yet.


## Prediction before running

T1 will block T2's insertion operation because SERIALIZABLE will allow T1 to lock the selected range for `amount < 100`. So when T2 tries to execute, it is physically blocked until T1 commits or rolls back its transaction.

## Setup

- Isolation level T1: SERIALIZABLE (connection 8)
- Isolation level T2: SERIALIZABLE (connection 9)
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirmed in both sessions with `SELECT @@transaction_isolation;` -> SERIALIZABLE.

## Interleaving

| Time | T1                                                                                   | T2                                                                                                                                                                 |
| ---- | ------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1    | `SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;`                              | `SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;`                                                                                                            |
| 2    | `SELECT @@transaction_isolation;` -> SERIALIZABLE                                    | `SELECT @@transaction_isolation;` -> SERIALIZABLE                                                                                                                  |
| 3    | `START TRANSACTION;`                                                                 | `START TRANSACTION;`                                                                                                                                               |
| 4    | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 2 rows (ids 6, 10), range is now locked |                                                                                                                                                 |
| 5    |                                                                                      | `INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 1, 1, 75.00, '2026-11-01 23:06:00');` -> **blocked**, waiting on T1's lock |
| 6    | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 2 rows (ids 6, 10), T2 is still blocked |                                                                                                                                                 |
| 7    | `COMMIT;` (releases the range lock)                                                  |                                                                                                                                                                    |
| 8    |                                                                                      | The blocked `INSERT` from step 5 now completes -> Query OK, 1 row affected                                                                                         |
| 9    |                                                                                      | `COMMIT;`                                                                                                                                                          |


## Result

- What T1 saw: Nothing special. No phantom read occurred. When T1 did the initial query at time 4, it locked the table from T2 to edit.
- What T2 saw: When T2 attempted to insert the row at time 5, it got locked and ended up waiting for T1 to commit or abort its transaction so it would unlock the table.
- Anomaly occurred? (yes / no): No
- Matched prediction? (yes / no, and why): Yes, T2 got locked after T1 did its query and only proceeded with its transaction after T1 committed. It was able to emulate a serializable schedule.

## Screenshots

![T2 got locked for 17.48s until T1 committed; blocking a phantom read](../screenshots/phantom-read_serializable_01.png)
