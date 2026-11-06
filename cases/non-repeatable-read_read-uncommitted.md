# Case: non-repeatable-read-read-uncommitted

## Owner

Karl Deejay Q. Omandac

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

## Prediction before running

If T2 were to view the payment amount, and T1 were to update the amount, then T2 will be able to see the change immediately even if T1 was not committed yet and T2 were to query for it again, making it a non-repeatable read.

## Setup

- Isolation level T1: READ UNCOMMITTED
- Isolation level T2: READ UNCOMMITTED
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirm in both sessions with `SELECT @@transaction_isolation;`, which should give `READ-UNCOMMITTED`.

## Interleaving

| Time | T1 | T2 |
|------|----|----|
| 1    | `SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;` | `SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;` |
| 2 | `SELECT @@transaction_isolation;` | `SELECT @@transaction_isolation;` |
| 3    | `START TRANSACTION;` | `START TRANSACTION;` |
| 4    |    | `SELECT amount FROM payment WHERE payment_id = 1;` |
| 5 | `UPDATE payment SET amount = 90.0 WHERE payment_id = 1;` |  |
| 6    |    | `SELECT amount FROM payment WHERE payment_id = 1;` |
| 7    | `COMMIT;` |  |
| 8    |    | `SELECT amount FROM payment WHERE payment_id = 1;` |
| 9    |    | `COMMIT;` |

## Result

- What T1 saw: its `UPDATE` at time 5 changed `amount` from `100.00` to `90.00` (1 row changed), and it committed at time 7.
- What T2 saw: `100.00` at time 4, then `90.00` at time 6 (T1's `UPDATE` was not yet committed), and `90.00` again at time 8.
- Anomaly occurred? (yes / no): Yes
- Matched prediction? (yes / no, and why): Yes, since the level of isolation was `READ-UNCOMMITTED`, then everyone will be able to see the change, even if the one changing it has yet to commit it for everyone to see.

## Screenshots

![T1 updates amount to 90.0 and commits; T2 reads 100.00, then 90.00 before and after T1 commits](../screenshots/non-repeatable-read_read-uncommitted_01.png)