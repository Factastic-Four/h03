# Case: lock-experiments-repeatable-read

## Owner

Nathan P. Trinidad

## Starting data

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before EACH run. It holds 10 rows
(`payment_id` 1 to 10). The rows with `amount < 100` are `payment_id = 6` (75.00) and
`payment_id = 10` (50.00). `payment_id = 11` and `12` do not exist yet. `amount` has no index;
`customer_id` does (`idx_customer_id`).

## Prediction before running

- Run 1 (no lock): T1's plain `SELECT`s keep returning 2 rows because of the snapshot, but a
  `FOR UPDATE` read is a current read and returns 3 rows after T2 commits. A phantom occurs.
- Run 2 (`FOR UPDATE` on `amount < 100`): T2's `INSERT` blocks until T1 commits, and T1's
  re-read returns the same 2 rows. Because `amount` has no index, InnoDB scans the whole
  clustered index and locks every record and gap, so any insert would block.
- Run 3 (`FOR UPDATE` on `customer_id = 1`): T2's insert for customer 1 blocks, but an insert for
  customer 7 goes through immediately, because only the customer 1 index range is locked.

## Setup

- Isolation level T1: REPEATABLE READ
- Isolation level T2: REPEATABLE READ
- Set the level BEFORE `START TRANSACTION` in both sessions.

## Run 1: Phantom without a lock

### Interleaving

| Time | T1 | T2 |
|------|----|----|
| 1 | `SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;` | `SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;` |
| 2 | `START TRANSACTION;` | `START TRANSACTION;` |
| 3 | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 2 rows (ids 6, 10), snapshot taken | |
| 4 | | `INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 1, 1, 75.00, '2026-11-04 20:00:00');` |
| 5 | | `COMMIT;` |
| 6 | `SELECT payment_id, amount FROM payment WHERE amount < 100;` -> 2 rows (ids 6, 10), snapshot still hides row 11 | |
| 7 | `SELECT payment_id, amount FROM payment WHERE amount < 100 FOR UPDATE;` -> 3 rows (ids 6, 10, **11**), phantom | |
| 8 | `COMMIT;` | |

### Result

- What T1 saw: 2 rows at times 3 and 6, then 3 rows at time 7 when it used a locking read.
- What T2 saw: its `INSERT` and `COMMIT` ran without waiting, because T1 held no locks.
- Anomaly occurred? (yes / no): Yes. A snapshot read hides the new row, but a current read inside the same transaction sees it.
- Matched prediction? (yes / no, and why): Yes. T1's plain `SELECT`s read from the snapshot taken at time 3, so row 11 stayed hidden at time 6. `FOR UPDATE` is a current read: it ignores the snapshot and reads the latest committed data, so it returned row 11 at time 7. T1 saw two different result sets for the same range within one transaction, which is a phantom read.

### Screenshots

![T1 reads 2 rows with plain SELECTs, then 3 rows with FOR UPDATE after T2 commits](../screenshots/lock-experiments_repeatable-read_01.png)

## Run 2: Range lock on an unindexed column

Reset with `sql/reset.sql` before this run.

### Interleaving

| Time | T1 | T2 |
|------|----|----|
| 1 | `SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;` | `SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;` |
| 2 | `START TRANSACTION;` | `START TRANSACTION;` |
| 3 | `SELECT payment_id, amount FROM payment WHERE amount < 100 FOR UPDATE;` -> 2 rows (ids 6, 10), holds next-key locks | |
| 4 | | `INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 1, 1, 75.00, '2026-11-04 20:05:00');` -> blocked, waiting for T1's lock |
| 5 | `SELECT payment_id, amount FROM payment WHERE amount < 100 FOR UPDATE;` -> 2 rows (ids 6, 10), no phantom | |
| 6 | `COMMIT;` (locks released) | |
| 7 | | the `INSERT` from time 4 completes -> 1 row affected (after 26.09 sec) |
| 8 | | `COMMIT;` |

### Result

- What T1 saw: 2 rows at time 3 and the same 2 rows at time 5.
- What T2 saw: its `INSERT` did not return until T1 committed (26.09 sec), then added 1 row.
- Anomaly occurred? (yes / no): No. T1's `FOR UPDATE` locked the scanned records and the gaps between them, so no row could be inserted into the range.
- Matched prediction? (yes / no, and why): Yes. T2's row (amount 75) was in the locked range, so its `INSERT` waited for T1's commit. Cost: `amount` is unindexed, so InnoDB scanned the whole clustered index and the lock should cover every record and gap, not just rows under 100. Run 3 shows the narrower, indexed case for contrast.

### Screenshots

![T1 locks the amount < 100 range with FOR UPDATE and T2's INSERT is blocked](../screenshots/lock-experiments_repeatable-read_02.png)

![After T1 commits, T2's INSERT completes (26.09 sec)](../screenshots/lock-experiments_repeatable-read_03.png)

## Run 3: Range lock on an indexed column

Reset with `sql/reset.sql` before this run.

### Interleaving

| Time | T1 | T2 |
|------|----|----|
| 1 | `SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;` | `SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;` |
| 2 | `START TRANSACTION;` | `START TRANSACTION;` |
| 3 | `SELECT payment_id, customer_id FROM payment WHERE customer_id = 1 FOR UPDATE;` -> 3 rows (ids 1, 2, 3), locks only the customer 1 index range | |
| 4 | | `INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (11, 7, 1, 75.00, '2026-11-04 20:10:00');` -> 1 row affected immediately (customer 7 is outside the locked range) |
| 5 | | `INSERT INTO payment (payment_id, customer_id, staff_id, amount, payment_date) VALUES (12, 1, 1, 75.00, '2026-11-04 20:11:00');` -> blocked, waiting for T1's lock |
| 6 | `SELECT payment_id, customer_id FROM payment WHERE customer_id = 1 FOR UPDATE;` -> 3 rows (ids 1, 2, 3), no phantom | |
| 7 | `COMMIT;` (locks released) | |
| 8 | | the `INSERT` from time 5 completes -> 1 row affected (after 29.49 sec) |
| 9 | | `COMMIT;` |

### Result

- What T1 saw: 3 rows at time 3 and the same 3 rows at time 6.
- What T2 saw: the customer 7 insert was not blocked; the customer 1 insert waited 29.49 sec for T1's commit.
- Anomaly occurred? (yes / no): No for customer 1's range.
- Matched prediction? (yes / no, and why): Yes. Compared with Run 2, the index makes the lock narrower, so only inserts into the locked range wait. The lock follows the index used to find the rows, so how well that column is indexed decides how many unrelated writers get blocked.

### Screenshots

![T2's insert for customer 7 succeeds while its insert for customer 1 is blocked by T1's range lock](../screenshots/lock-experiments_repeatable-read_04.png)

![After T1 commits, T2's customer 1 INSERT completes (29.49 sec)](../screenshots/lock-experiments_repeatable-read_05.png)