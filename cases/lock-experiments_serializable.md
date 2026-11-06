# Case: lock-experiments-serializable

## Owner

Nathan P. Trinidad

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before Run 1 only (Run 2 was not reset, see below). It holds 10 rows
(`payment_id` 1 to 10). The rows with `amount < 100` are `payment_id = 6` (75.00) and
`payment_id = 10` (50.00). `payment_id = 8` (customer 4, `amount = 200.00`) is an unrelated row
outside that range. `payment_id = 11` does not exist yet.

## Prediction before running

- Run 1 (`LOCK TABLES payment WRITE`): T2's `INSERT` blocks until T1 runs `UNLOCK TABLES`, and T1's
  re-read returns the same 2 rows. No phantom occurs.
- Run 2 (cost): under `WRITE`, T2 cannot even read an unrelated row (`payment_id = 8`); its plain
  `SELECT` blocks until T1 unlocks. The baseline SERIALIZABLE case only blocked inserts into the
  range, so the explicit table lock is much coarser.

## Setup

- Isolation level T1: SERIALIZABLE
- Isolation level T2: SERIALIZABLE
- Set the level BEFORE `START TRANSACTION` in both sessions.
- T1 does NOT run `START TRANSACTION`: `LOCK TABLES` implicitly commits any open transaction, so
  T1 runs `LOCK TABLES` directly.

## Run 1: Phantom prevented by LOCK TABLES WRITE

### Interleaving

| Time | T1 | T2 |
|------|----|----|
| 1 | `SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;` | `SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;` |
| 2 | `LOCK TABLES payment WRITE;` | `START TRANSACTION;` |
| 3 | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 2 rows (ids 6, 10) | |
| 4 | | `INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 1, 1, 75.00, '2026-11-04 21:40:00');` -> blocked, waiting for T1's table lock |
| 5 | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 2 rows (ids 6, 10), no phantom | |
| 6 | `UNLOCK TABLES;` (lock released) | |
| 7 | | the `INSERT` from time 4 completes -> 1 row affected (after 18.52 sec) |
| 8 | | `COMMIT;` |

### Result

- What T1 saw: 2 rows at time 3 and the same 2 rows at time 5.
- What T2 saw: its `INSERT` did not return until T1 unlocked the table (18.52 sec), then added 1 row.
- Anomaly occurred? (yes / no): No. T1 held a write lock on the whole table, so nothing could be inserted between its two reads.
- Matched prediction? (yes / no, and why): Yes. `LOCK TABLES ... WRITE` takes a table-level lock that T2's `INSERT` must wait on before InnoDB's row and gap locks even come into play, so it blocks T2 regardless of isolation level.

### Screenshots

![T1 holds LOCK TABLES payment WRITE and T2's INSERT is blocked](../screenshots/lock-experiments_serializable_01.png)

![After UNLOCK TABLES, T2's INSERT completes (18.52 sec)](../screenshots/lock-experiments_serializable_02.png)

## Run 2: Cost of the table lock on an unrelated read

`sql/reset.sql` was NOT run before this run. `payment_id = 11` (75.00), inserted in Run 1, is still in the table, so 3 rows have `amount < 100` (ids 6, 10, 11).

### Interleaving

| Time | T1 | T2 |
|------|----|----|
| 1 | `SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;` | `SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;` |
| 2 | `LOCK TABLES payment WRITE;` | `START TRANSACTION;` |
| 3 | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 3 rows (ids 6, 10, 11) | |
| 4 | | `SELECT amount FROM payment WHERE payment_id = 8;` -> blocked, waiting for T1's table lock |
| 5 | `UNLOCK TABLES;` | |
| 6 | | the `SELECT` from time 4 completes -> 200.00 (after 25.08 sec) |
| 7 | | `COMMIT;` |

### Result

- What T1 saw: 3 rows at time 3 (ids 6, 10, 11; row 11 is left over from Run 1).
- What T2 saw: a plain read of a row that has nothing to do with T1's range waited 25.08 sec for the unlock.
- Anomaly occurred? (yes / no): No, but the table lock blocked work that caused no anomaly.
- Matched prediction? (yes / no, and why): Yes. In the baseline `phantom-read_serializable` case, T1's range lock only made T2's insert into the range wait; reads of other rows were not blocked. `LOCK TABLES ... WRITE` blocks every reader and writer, so it serializes the whole table.
- Note: T2 was waiting on a table metadata lock, governed by `lock_wait_timeout` (default 1 year), not InnoDB's 50 sec row lock timeout. T2 would have waited indefinitely if T1 never unlocked.

### Screenshots

![T2's SELECT of payment 8 is blocked while T1 holds LOCK TABLES payment WRITE](../screenshots/lock-experiments_serializable_03.png)

![After UNLOCK TABLES, T2's SELECT returns 200.00 (25.08 sec)](../screenshots/lock-experiments_serializable_04.png)