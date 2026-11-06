#import "../lib.typ": *

#let summary-rows = (
  [*Dirty read*], [Yes], [No], [No], [No (blocked)],
  [*Non-repeatable read*], [Yes], [Yes], [No], [No (blocked)],
  [*Phantom read*], [Yes], [Yes], [No], [No (blocked)],
)

#let summary-notes = [
#sec[Notes on the matrix]

- *Phantom read at REPEATABLE READ:* the textbook allows a phantom at this level, but InnoDB's snapshot hides new rows from plain `SELECT`s, so the case shows No. A locking read (`FOR UPDATE`) does show the new row (see the REPEATABLE READ lock experiment, Run 1).
- *SERIALIZABLE, Dirty Read:* T1 waited 48.53 sec for T2 to finish its transaction.
- *SERIALIZABLE, Non-repeatable Read:* T1 waited 11.49 sec for T2 to finish its transaction.
- *SERIALIZABLE, Phantom Read:* T2 waited 17.48 sec for T1 to finish its transaction.
- *No (blocked)* means no anomaly occurred because a session had to wait for another one.
]
