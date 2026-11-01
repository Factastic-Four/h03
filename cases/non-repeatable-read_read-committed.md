# Case: non-repeatable-read-read-committed

## Owner

Karl Deejay Q. Omandac

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

## Prediction before running

If T2 were to view the payment amount, and T1 were to update the amount, then T2 will not be able to see the changes immediately until T1 has committed it. This is still non-repeatable read because the value would change as soon as the commit happens.

## Setup

- Isolation level T1: READ COMMITTED
- Isolation level T2: READ COMMITTED
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirm in both sessions with `SELECT @@transaction_isolation;`, which should give `READ-COMMITTED`.

## Interleaving

| Time | T1 | T2 |
|------|----|----|
| 1    | `SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;` | `SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;` |
| 2 | `SELECT @@transaction_isolation;` | `SELECT @@transaction_isolation;` |
| 3    | `START TRANSACTION;` | `START TRANSACTION;` |
| 4    |    | `SELECT amount FROM payment WHERE payment_id = 1;` |
| 5 | `UPDATE payment SET amount = 90.0 WHERE payment_id = 1;` |  |
| 6    |    | `SELECT amount FROM payment WHERE payment_id = 1;` |
| 7    | `COMMIT;` |  |
| 8    |    | `SELECT amount FROM payment WHERE payment_id = 1;` |
| 9    |    | `COMMIT;` |

## Result

- What T1 saw: At time 4, `amount = 100.00`. At time 6, the amount is still the same since the change was not yet committed. At time 8, `amount = 90.00`.
- What T2 saw: At time 5, `amount = 100.00` was changed to `amount = 90.00`.
- Anomaly occurred? (yes / no): Yes
- Matched prediction? (yes / no, and why): Yes, since the value would change as soon as the commit happens in `READ-COMMITTED` level.

## Screenshots

![T1 step 2](../screenshots/non-repeatable-read_read-commited.png)