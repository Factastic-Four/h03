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
| 4    |    | `SELECT amount FROM payment WHERE payment_id = 1;` -> 100.00 |
| 5 | `UPDATE payment SET amount = 90.0 WHERE payment_id = 1;` -> blocked, waiting for T2's lock |  |
| 6    |    | `SELECT amount FROM payment WHERE payment_id = 1;` -> 100.00 |
| 7    |    | `SELECT amount FROM payment WHERE payment_id = 1;` -> 100.00 |
| 8    |    | `COMMIT;` (lock released) |
| 9    | the `UPDATE` from time 5 completes -> 1 row affected (after 11.49 sec) |  |
| 10   | `COMMIT;` |  |

## Result

- What T1 saw: it only updates. Its `UPDATE` at time 5 was blocked until T2 committed (11.49 sec), then changed `amount` from `100.00` to `90.00` (1 row affected), and T1 committed at time 10.
- What T2 saw: `100.00` at times 4, 6 and 7. T2 was never blocked.
- Anomaly occurred? (yes / no): No
- Matched prediction? (yes / no, and why): Yes. T2 ran its first operation first, so T1 was forced to wait for T2 to finish before its `UPDATE` could run. The cost is the wait: T1 waited 11.49 sec for T2.

## Screenshots

![T1's UPDATE waits 11.49 sec for T2 to commit; T2 reads 100.00 every time](../screenshots/non-repeatable-read_serializable_01.png)