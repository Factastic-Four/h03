#import "../lib.typ": *

== Non-repeatable Read

#show: case-group

=== Non-repeatable read at READ UNCOMMITTED

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

#sec[Prediction before running]

If T2 were to view the payment amount, and T1 were to update the amount, then T2 will be able to see the change immediately even if T1 was not committed yet and T2 were to query for it again, making it a non-repeatable read.

#sec[Setup]

- Isolation level T1: READ UNCOMMITTED
- Isolation level T2: READ UNCOMMITTED
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirm in both sessions with `SELECT @@transaction_isolation;`, which should give `READ-UNCOMMITTED`.

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;`], [`SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;`],
  [2], [`SELECT @@transaction_isolation;`], [`SELECT @@transaction_isolation;`],
  [3], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [4], [], [`SELECT amount FROM payment WHERE payment_id = 1;`],
  [5], [`UPDATE payment SET amount = 90.0 WHERE payment_id = 1;`], [],
  [6], [], [`SELECT amount FROM payment WHERE payment_id = 1;`],
  [7], [`COMMIT;`], [],
  [8], [], [`SELECT amount FROM payment WHERE payment_id = 1;`],
  [9], [], [`COMMIT;`],
)
]

#sec[Result]

- What T1 saw: its `UPDATE` at time 5 changed `amount` from `100.00` to `90.00` (1 row changed), and it committed at time 7.
- What T2 saw: `100.00` at time 4, then `90.00` at time 6 (T1's `UPDATE` was not yet committed), and `90.00` again at time 8.
- Anomaly occurred? (yes \/ no): Yes
- Matched prediction? (yes \/ no, and why): Yes, since the level of isolation was `READ-UNCOMMITTED`, then everyone will be able to see the change, even if the one changing it has yet to commit it for everyone to see.

#screenshots(
  ("non-repeatable-read_read-uncommitted_01", [T1 updates amount to 90.0 and commits; T2 reads 100.00, then 90.00 before and after T1 commits]),
)

=== Non-repeatable read at READ COMMITTED

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

#sec[Prediction before running]

If T2 were to view the payment amount, and T1 were to update the amount, then T2 will not be able to see the changes immediately until T1 has committed it. This is still non-repeatable read because the value would change as soon as the commit happens.

#sec[Setup]

- Isolation level T1: READ COMMITTED
- Isolation level T2: READ COMMITTED
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirm in both sessions with `SELECT @@transaction_isolation;`, which should give `READ-COMMITTED`.

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;`], [`SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;`],
  [2], [`SELECT @@transaction_isolation;`], [`SELECT @@transaction_isolation;`],
  [3], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [4], [], [`SELECT amount FROM payment WHERE payment_id = 1;`],
  [5], [`UPDATE payment SET amount = 90.0 WHERE payment_id = 1;`], [],
  [6], [], [`SELECT amount FROM payment WHERE payment_id = 1;`],
  [7], [`COMMIT;`], [],
  [8], [], [`SELECT amount FROM payment WHERE payment_id = 1;`],
  [9], [], [`COMMIT;`],
)
]

#sec[Result]

- What T1 saw: its `UPDATE` at time 5 changed `amount` from `100.00` to `90.00` (1 row changed), and it committed at time 7.
- What T2 saw: `100.00` at time 4, still `100.00` at time 6 (T1's change was not yet committed), then `90.00` at time 8 after T1 committed.
- Anomaly occurred? (yes \/ no): Yes
- Matched prediction? (yes \/ no, and why): Yes, since the value would change as soon as the commit happens in `READ-COMMITTED` level.

#screenshots(
  ("non-repeatable-read_read-committed_01", [T1 updates amount to 90.0 and commits; T2 reads 100.00, 100.00, then 90.00 after T1 commits]),
)

=== Non-repeatable read at REPEATABLE READ

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

#sec[Prediction before running]

`REPEATABLE READ` will enforce T2 to keep reading the first instance of its result until it commits too, eliminating the non-repeatable read anomaly.

#sec[Setup]

- Isolation level T1: REPEATABLE READ
- Isolation level T2: REPEATABLE READ
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirm in both sessions with `SELECT @@transaction_isolation;`, which should give `REPEATABLE-READ`.

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`], [`SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;`],
  [2], [`SELECT @@transaction_isolation;`], [`SELECT @@transaction_isolation;`],
  [3], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [4], [], [`SELECT amount FROM payment WHERE payment_id = 1;`],
  [5], [`UPDATE payment SET amount = 90.0 WHERE payment_id = 1;`], [],
  [6], [], [`SELECT amount FROM payment WHERE payment_id = 1;`],
  [7], [`COMMIT;`], [],
  [8], [], [`SELECT amount FROM payment WHERE payment_id = 1;`],
  [9], [], [`COMMIT;`],
)
]

#sec[Result]

- What T1 saw: its `UPDATE` at time 5 changed `amount` from `100.00` to `90.00` (1 row changed), and it committed at time 7.
- What T2 saw: `100.00` at times 4, 6 and 8, even though T1 had committed at time 7.
- Anomaly occurred? (yes \/ no): No
- Matched prediction? (yes \/ no, and why): Yes. T2 reads `100.00` at time 4, and that first read sets its snapshot. T1 updates to `90.0` and commits at time 7 without waiting (nothing blocked), but T2 keeps reading `100.00` at times 6 and 8 from the same snapshot until T2 itself commits. So the non-repeatable read does not happen.

#screenshots(
  ("non-repeatable-read_repeatable-read_01", [T1 updates amount to 90.0 and commits; T2 reads 100.00 three times, even after T1 commits]),
)

=== Non-repeatable read at SERIALIZABLE

#sec[Starting data]

`payment` table (MySQL 8.0.46, InnoDB), reset with `sql/reset.sql` before the run. The row that matters is `payment_id = 1` (customer 1, staff 1, `amount = 100.00`, 2026-01-05 10:15:00).

#sec[Prediction before running]

`SERIALIZABLE` level forces all users' transactions to be ran one by one, so if T2 starts its transaction and did its 1st operation first, then T1 will be forced to wait first for T2 to finish its transaction before running. This eliminates the non-repeatable read anomaly.

#sec[Setup]

- Isolation level T1: SERIALIZABLE
- Isolation level T2: SERIALIZABLE
- Set the level BEFORE `START TRANSACTION` in both sessions.
- Confirm in both sessions with `SELECT @@transaction_isolation;`, which should give `SERIALIZABLE`.

#labeled[Interleaving][
#interleaving(("T1", "T2",),
  [1], [`SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;`], [`SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;`],
  [2], [`SELECT @@transaction_isolation;`], [`SELECT @@transaction_isolation;`],
  [3], [`START TRANSACTION;`], [`START TRANSACTION;`],
  [4], [], [`SELECT amount FROM payment WHERE payment_id = 1;` -\> 100.00],
  [5], [`UPDATE payment SET amount = 90.0 WHERE payment_id = 1;` -\> blocked, waiting for T2's lock], [],
  [6], [], [`SELECT amount FROM payment WHERE payment_id = 1;` -\> 100.00],
  [7], [], [`SELECT amount FROM payment WHERE payment_id = 1;` -\> 100.00],
  [8], [], [`COMMIT;` (lock released)],
  [9], [the `UPDATE` from time 5 completes -\> 1 row affected (after 11.49 sec)], [],
  [10], [`COMMIT;`], [],
)
]

#sec[Result]

- What T1 saw: it only updates. Its `UPDATE` at time 5 was blocked until T2 committed (11.49 sec), then changed `amount` from `100.00` to `90.00` (1 row affected), and T1 committed at time 10.
- What T2 saw: `100.00` at times 4, 6 and 7. T2 was never blocked.
- Anomaly occurred? (yes \/ no): No
- Matched prediction? (yes \/ no, and why): Yes. T2 ran its first operation first, so T1 was forced to wait for T2 to finish before its `UPDATE` could run. The cost is the wait: T1 waited 11.49 sec for T2.

#screenshots(
  ("non-repeatable-read_serializable_01", [T1's UPDATE waits 11.49 sec for T2 to commit; T2 reads 100.00 every time]),
)
