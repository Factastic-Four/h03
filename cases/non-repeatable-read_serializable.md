# Case: non-repeatable-read-serializable

## Owner

Karl Deejay Q. Omandac

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

## Prediction before running

`SERIALIZABLE` level forces all users' transactions to be ran one by one, so if T2 starts its transaction and did its 1st operation first, then T1 will be forced to wait first for T2 to finish its transaction before running. This eliminates the non-repeatable read anomaly.

## Setup

- Isolation level T1: SERIALIZABLE
- Isolation level T2: SERIALIZABLE
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirm in both sessions with `SELECT @@transaction_isolation;`, which should give `SERIALIZABLE`.

## Interleaving

| Time | T1 | T2 |
|------|----|----|
| 1    | `SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;` | `SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;` |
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
- Matched prediction? (yes / no, and why): Yes, since T2 ran its operation first, T1 was forced to wait for T2 to finish before running.

## Screenshots

![T1 step 2](../screenshots/non-repeatable-read_serializable.png)