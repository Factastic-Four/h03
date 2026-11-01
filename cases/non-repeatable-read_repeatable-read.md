# Case: non-repeatable-read-repeatable-read

## Owner

Karl Deejay Q. Omandac

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

## Prediction before running

`REPEATABLE READ` will enforce T2 to keep reading the first instance of its result until it commits too, eliminating the non-repeatable read anomaly.

## Setup

- Isolation level T1: REPEATABLE READ
- Isolation level T2: REPEATABLE READ
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirm in both sessions with `SELECT @@transaction_isolation;`, which should give `REPEATABLE READ`.

## Interleaving

| Time | T1 | T2 |
|------|----|----|
| 1    | `SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;` | `SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;` |
| 2 | `SELECT @@transaction_isolation;` | `SELECT @@transaction_isolation;` |
| 3    | `START TRANSACTION;` | `START TRANSACTION;` |
| 4    |    | `SELECT amount FROM payment WHERE payment_id = 1;` |
| 5 | `UPDATE payment SET amount = 90.0 WHERE payment_id = 1;` |  |
| 6    |    | `SELECT amount FROM payment WHERE payment_id = 1;` |
| 7    | `COMMIT;` |  |
| 8    |    | `SELECT amount FROM payment WHERE payment_id = 1;` |
| 9    |    | `COMMIT;` |

## Result

- What T1 saw: From times 3 to 8, `amount = 100.00`.
- What T2 saw: At time 5, `amount = 100.00` was changed to `amount = 90.00`.
- Anomaly occurred? (yes / no): No
- Matched prediction? (yes / no, and why): Yes, because `REPEATABLE READ` enforces T2 to finish its transaction first before it can read the update.

## Screenshots

![T1 step 2](../screenshots/non-repeatable-read_repeatable-read.png)