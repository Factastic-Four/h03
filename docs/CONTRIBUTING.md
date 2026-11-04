# Contributing

This file explains how each person does their part.
To get the database running first, see [README.md](README.md).

## 1. Overview

We run 12 baseline cases (3 anomalies x 4 isolation levels) and 4 lock experiments.
All of them use the `payment` table in MySQL 8.0 (InnoDB).
Then we write a report and slides together.

## 2. Workflow for every case

1. Pull the latest changes before you start.
2. Reset the data. See [Reset between runs](README.md#reset-between-runs).
3. Copy `cases/TEMPLATE.md` to `cases/<anomaly>_<level>.md`.
4. Write your prediction BEFORE you run anything.
5. Open two sessions (T1 and T2). In BOTH, set the isolation level before `START TRANSACTION`.
6. Record each step in the Time | T1 | T2 table.
7. Take screenshots into `screenshots/`. Name them `<anomaly>_<level>_<n>.png`.
8. Fill in the Result section. Note whether it matched your prediction.
9. Commit only your own files with a clear message, then push.

## 3. Roles

Each role has an owner. Write your name next to your role.

### Dirty read owner (4 levels)

Owner: ____

- **What you run:** the same scenario at each of the 4 isolation levels.
- **Scenario:** T2 updates the amount of payment 1 but does not commit. T1 reads payment 1. Then T2 rolls back.
- **Record:** what T1 saw, and whether it matches what is finally committed.
- **Watch out for:** setting the level in BOTH sessions, and doing the rollback last.

### Non-repeatable read owner (4 levels)

Owner: ____

- **What you run:** the same scenario at each of the 4 isolation levels.
- **Scenario:** T1 reads payment 1 twice in one transaction. In between, T2 updates it and commits.
- **Record:** whether the two reads in T1 differ.
- **Watch out for:** T1 must stay inside one transaction for both reads.

### Phantom read owner (4 levels)

Owner: ____

- **What you run:** the same scenario at each of the 4 isolation levels.
- **Scenario:** T1 runs the same range query on `customer_id = 1` twice. In between, T2 inserts a new row for customer 1 and commits.
- **Record:** whether the second query returns an extra row.
- **Watch out for:**
  - `payment_id` is not AUTO_INCREMENT, so your insert needs an explicit id (11 or higher).
  - InnoDB at REPEATABLE READ may behave differently from the textbook. Record exactly what happens and explain it.

### Lock experiments owner (4 experiments, one per isolation level)

Owner: Nathan P. Trinidad

- **What you run:** use `SELECT ... FOR UPDATE`, `FOR SHARE` and `LOCK TABLES` to prevent an anomaly.
- **Record:** what blocks, for how long, and any lock wait timeout. If you can, cause a deliberate deadlock and record it.
- **Also write:** the performance trade-off of each experiment.
- **Watch out for:** a blocked session just looks stuck. Note the wait time before it errors out.

### Report and slides owner

Owner: ____

- **Report:** assemble the PDF in Typst.
- **Summary matrix:** keep the anomaly x level table up to date.
- **You write:** Intro, Insights, References, the AI declaration, and the 5-column contribution table.
- **Slides:** merge everyone's slides into one deck and one script.
- **Watch out for:** chase the others early, since you depend on their results.

## 4. Report writing

Each owner writes the report section for their own cases.
The plan is one `.typ` file per owner in a `report/` folder.
Create your file when you start your section.
Put the screenshots for each case right under that case's timeline.

## 5. Cross-review

Everyone must be able to explain someone else's cases.
Pair up and explain your cases to each other for about 10 minutes before Nov 8.
Anyone can be called on during the presentation.

## 6. Rules

- Only edit your own files.
- Do not change `sql/init/` files or `sql/reset.sql` without telling the group. It changes everyone's results.
- Commit small and often.
- Record every use of AI as you go, so the declaration in the report is accurate. Everyone must be able to explain what they submit.

## 7. Deadlines

- Cases done: Nov 4.
- Report drafted: Nov 7.
- Report due: Mon Nov 9, 7:30am, on Canvas.
- Presentation: the week of Nov 9-14.

## 8. File naming

- Lowercase, no spaces. Use `_` between parts and `-` inside a part (e.g. `read-committed`). No `final` or `v2` suffixes, use git.
- Cases: `cases/<anomaly>_<level>.md`, e.g. `dirty-read_read-committed.md`.
- Screenshots: `screenshots/<anomaly>_<level>_<n>.png`, with `n` as a two-digit step order (`01`, `02`, ...) matching the step in the case's timeline.
- Report files: `report/<owner-or-section>.typ`. Images used only by the report go in `images/`, logos in `images/logos/`.
- Use the same anomaly and level names everywhere: `dirty-read`, `non-repeatable-read`, `phantom-read`; `read-uncommitted`, `read-committed`, `repeatable-read`, `serializable`.
