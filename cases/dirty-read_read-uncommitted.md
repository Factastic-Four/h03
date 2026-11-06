# Case: dirty-read-read-uncommitted

## Owner

Carlos

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row
that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

## Prediction before running

T1 will see T2's uncommitted `999.00`, because READ UNCOMMITTED lets a transaction read changes
that other transactions have not committed. After T2 rolls back, T1 will see `100.00` again.
A dirty read will occur.

## Setup

- Isolation level T1: READ UNCOMMITTED (connection 9)
- Isolation level T2: READ UNCOMMITTED (connection 8)
- Set the level BEFORE `START TRANSACTION` in both sessions.

## Interleaving

| Time | T1                                                           | T2                                                                         |
| ---- | ------------------------------------------------------------ | -------------------------------------------------------------------------- |
| 1    | `SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;`  | `SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;`                |
| 2    | `START TRANSACTION;`                                         | `START TRANSACTION;`                                                       |
| 3    |                                                              | `UPDATE payment SET amount = 999.00 WHERE payment_id = 1;` (not committed) |
| 4    | `SELECT amount FROM payment WHERE payment_id = 1;` -> 999.00 |                                                                            |
| 5    |                                                              | `ROLLBACK;`                                                                |
| 6    | `SELECT amount FROM payment WHERE payment_id = 1;` -> 100.00 |                                                                            |
| 7    | `COMMIT;`                                                    |                                                                            |

## Result

- What T1 saw: `999.00` at time 4, then `100.00` at time 6
- What T2 saw: its `UPDATE` succeeded (1 row changed), then it rolled back, so 999.00 was never
  committed
- Anomaly occurred? (yes / no): yes. T1 read a value that was never committed and later disappeared
- Matched prediction? (yes / no, and why): yes. READ UNCOMMITTED is the least strict level. Reads
  do not wait for locks and do not ignore uncommitted changes, so T1 sees the newest version of the
  row even though T2 has not committed it. When T2 rolled back, that value stopped existing, so T1
  had acted on data that was never part of the committed database. This is why READ UNCOMMITTED is
  the only level that allows a dirty read.

## Screenshots

![T1 reads 999.00 at READ UNCOMMITTED, then 100.00 after T2 rolls back](../screenshots/dirty-read_read-uncommitted_01.png)
