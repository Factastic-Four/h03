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
- Confirm in both sessions with `SELECT @@transaction_isolation;`, which should give `REPEATABLE-READ`.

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

- What T1 saw: its `UPDATE` at time 5 changed `amount` from `100.00` to `90.00` (1 row changed), and it committed at time 7.
- What T2 saw: `100.00` at times 4, 6 and 8, even though T1 had committed at time 7.
- Anomaly occurred? (yes / no): No
- Matched prediction? (yes / no, and why): Yes. T2 reads `100.00` at time 4, and that first read sets its snapshot. T1 updates to `90.0` and commits at time 7 without waiting (nothing blocked), but T2 keeps reading `100.00` at times 6 and 8 from the same snapshot until T2 itself commits. So the non-repeatable read does not happen.

## Screenshots

![T1 updates amount to 90.0 and commits; T2 reads 100.00 three times, even after T1 commits](../screenshots/non-repeatable-read_repeatable-read_01.png)