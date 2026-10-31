# Case: <name, e.g. dirty-read-read-uncommitted>

## Owner

<name>

## Starting data

<Which rows/tables matter for this case, and their values before the run.>

## Prediction before running

<Write this BEFORE you run anything: what do you expect each session to see, and why?>

## Setup

- Isolation level T1: <...>
- Isolation level T2: <...>
- Set the level BEFORE `START TRANSACTION` in both sessions.

## Interleaving

| Time | T1 | T2 |
|------|----|----|
| 1    |    |    |
| 2    |    |    |
| 3    |    |    |
| 4    |    |    |

## Result

- What T1 saw:
- What T2 saw:
- Anomaly occurred? (yes / no):
- Matched prediction? (yes / no, and why):

## Screenshots

<Link files from ../screenshots/, e.g. `![T1 step 2](../screenshots/case-name-t1-2.png)`>
