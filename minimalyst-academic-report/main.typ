#import "@preview/minimalyst-academic-report:0.1.0": report

#show: doc => report(
  title: "HO3: Isolation Levels",
  subtitle: "STADVDB S40A, Term 1 AY 2026-2027",
  authors: (
    (name: "Claro, Stephen Jakobb", number: "12409774"),
    (name: "Ranara, Ramil Carlos", number: "12415758"),
    (name: "Omandac, Karl Deejay", number: "12412449"),
    (name: "Trinidad, Nathan", number: "12415170"),
    (name: "Quilantang, Jann Miro", number: "12479632"),
  ),
  paper: "a4",
  font-size: 11pt,
  sans: false,
  table-of-contents: false,
  table-of-figures: false,
  cover-image: image("images/logos/logo-dlsu-id-manual-2019.jpg", width: 20%),
  date: "November 2026",
  doc,
)

#import "lib.typ": *
#show: house-style
#import "sections/summary.typ": summary-rows, summary-notes
#for k in (<mysql-deadlocks>, <mysql-deadlock-handling>, <mysql-locking>, <mysql-lock-wait-timeout>,
  <mysql-locking-reads>, <mysql-isolation>, <sakila-payment>, <slides-05>, <slides-06>) { cite(k, form: none) }

= Introduction

This report is our submission for Hands-On 3 (Isolation Levels) of STADVDB S40A. Its purpose is to
observe, on a real MySQL server, what each of the four transaction isolation levels (READ
UNCOMMITTED, READ COMMITTED, REPEATABLE READ and SERIALIZABLE) does and does not prevent, and
what that protection costs in waiting.

We look at three concurrency anomalies @slides-05 @slides-06:

- A *dirty read* happens when a transaction reads a change that another transaction has not
  committed and may still roll back.
- A *non-repeatable read* happens when a transaction reads the same row twice and gets different
  values because another transaction committed a change in between.
- A *phantom read* happens when a transaction runs the same range query twice and gets different
  sets of rows because another transaction inserted a row that matches the range in between.

For each anomaly we ran one baseline case per isolation level (12 cases in total). Each case has
a prediction written before the run, a two-session interleaving (T1 and T2), the result, and
screenshots. We then ran four lock experiments, one per isolation level, to see how explicit
locking (locking reads and `LOCK TABLES`) changes the outcome and what it costs. One of them
adds a third session, T3.

All experiments use a single table, `payment`, a simplified version of the Sakila `payment`
table @sakila-payment. We kept five columns: `payment_id` (primary key), `customer_id` (indexed),
`staff_id`, `amount` and `payment_date`, and dropped `rental_id` and `last_update` because the
experiments do not need them.

Our group has five members; the instructor approved this in writing.

= Experiments

== Setup

All runs used MySQL 8.0.46 in Docker with the InnoDB storage engine. Every case uses separate
client sessions (T1, T2 and, once, T3), which we confirmed with `SELECT CONNECTION_ID();` and by
the connection ids listed in each case. In every session the isolation level was set with
`SET SESSION TRANSACTION ISOLATION LEVEL ...` before `START TRANSACTION`, because the setting only
applies to transactions that start after it. The table was restored to the seed data with
`sql/reset.sql` between runs (the one exception is stated in Run 2 of the SERIALIZABLE lock
experiment). The schema and the 10 seed rows are shown below, exactly as in `sql/init/01-schema.sql`
and `sql/init/02-seed.sql` (internal comments removed).

#{
  set par(first-line-indent: 0pt)
  show raw: set text(size: 8.5pt)
  for f in ("01-schema", "02-seed") {
    block(breakable: false, raw(sql-source("/sql/init/" + f + ".sql"), lang: "sql", block: true))
  }
}

#no-indent[*Baseline Cases*]

#include "sections/dirty_read.typ"
#include "sections/nonrepeatable_read.typ"
#include "sections/phantom_read.typ"

#no-indent[*Lock Experiments*]

#include "sections/locks.typ"

== Summary

#summary-table(summary-rows)

The matrix is filled only from the "Anomaly occurred?" line of each baseline case.

#summary-notes

= Insights

*Consistency versus waiting.* The matrix shows the trade-off directly. At READ UNCOMMITTED all
three anomalies occurred. At READ COMMITTED the dirty read was prevented but the non-repeatable
read and the phantom read still occurred. At REPEATABLE READ and SERIALIZABLE none occurred in our
runs, but they got there differently: REPEATABLE READ never made a session wait in the baseline
cases, while at SERIALIZABLE one session waited in every baseline case (48.53 sec for the dirty
read, 11.49 sec for the non-repeatable read and 17.48 sec for the phantom read). In our manual
runs the length of each wait was set by when we typed the next command, so these numbers show that
a wait occurs, not how long a lock takes in general @mysql-isolation.

*Snapshot reads versus locking reads at REPEATABLE READ.* Textbook REPEATABLE READ still allows
phantoms @slides-06, but in InnoDB the phantom baseline case showed none: T1 read the same 2 rows
at times 4, 6 and 8 even after T2 committed, because its plain `SELECT`s used the snapshot taken at
its first read. The third row only appeared at time 10, after T1 had committed and the next read
took a new snapshot. The REPEATABLE READ lock experiment (Run 1) showed the limit of this: inside
one transaction, a plain `SELECT` returned 2 rows while a `SELECT ... FOR UPDATE` returned 3,
because a locking read ignores the snapshot and reads the latest committed data
@mysql-locking-reads @mysql-isolation. So at REPEATABLE READ a transaction can see two different
result sets for the same range if it mixes plain and locking reads.

*What locks cost, and the index effect.* Locks removed anomalies by making the other session wait:
in the READ COMMITTED experiment `FOR UPDATE` kept T1's two reads equal at the price of a 31.67 sec
wait for T2's `UPDATE`. How many sessions get blocked depends on what the lock covers
@mysql-locking. In the REPEATABLE READ experiments, a range lock on the unindexed `amount` column
blocked T2's insert of a row inside the range (26.09 sec), while a range lock on the indexed
`customer_id` let T2's insert for customer 7 through immediately and blocked only the insert for
customer 1 (29.49 sec). The explicit table lock in the SERIALIZABLE experiment was coarser: besides
blocking the insert (18.52 sec), it also blocked a plain read of the unrelated row
`payment_id = 8` for 25.08 sec, which the baseline SERIALIZABLE case did not. Finally, locks only
protect sessions that ask for them: at READ UNCOMMITTED, T1's `FOR SHARE` waited 11.37 sec and never
saw the uncommitted 999.00, but T3's plain `SELECT` read it.

*Deadlocks and lock wait timeouts.* In the READ COMMITTED experiment (Run 2), both sessions took
a shared lock with `FOR SHARE` on the same row and then tried to `UPDATE` it. Neither could get
the exclusive lock, and InnoDB detected the deadlock and rolled back T2 with `ERROR 1213`, after
which T1's `UPDATE` completed @mysql-deadlocks. The 24.40 sec in the case file is the time between the two
`UPDATE` statements in our manual run; InnoDB resolved the deadlock as soon as T2 issued its statement. T2's whole transaction was lost, so the
application would have to retry it @mysql-deadlock-handling. We did not trigger `ERROR 1205`
(lock wait timeout) in any run, but the longest wait we recorded (48.53 sec) is close to the
50 sec default that the case files cite for `innodb_lock_wait_timeout` @mysql-lock-wait-timeout.

*Practical advice from these results.* (1) Choose the weakest level whose guarantees the
application needs: in our runs REPEATABLE READ gave the same "No" as SERIALIZABLE without any
waiting in the baseline cases. (2) Use locking reads only where a transaction really must block
writers, and keep those transactions short, since every other writer to the locked rows waits for
the commit. (3) Lock through an index, so that only the intended range is locked. (4) Avoid
`LOCK TABLES` for this purpose, since it blocked even unrelated reads. (5) Take the exclusive lock
first (for example `FOR UPDATE` instead of `FOR SHARE` followed by `UPDATE`) and be ready to retry
a transaction that fails with `ERROR 1213`.

= References

#bibliography("references.bib", title: none, style: "apa", full: true)

= Declaration of Generative AI Use

During the conduct of this hands-on activity, we used [tool] to assist with the following tasks:

- [task]

#v(1em)
#no-indent[*Statement of Accountability*]

#no-indent[By submitting this report, we explicitly affirm the following:]

- We accept full accountability for the accuracy and integrity of all content in our written and oral reports.
- We have examined and validated all AI-assisted contributions included in our written and oral reports.
- We acknowledge the inherent limitations of GenAI systems, including the potential for technical errors, factual inaccuracies, hallucinations, or biases.
- We fully comprehend the AI-generated outputs used in our written and oral reports. We understand that the inability to explain these concepts in our own words during evaluations will be treated as a violation of academic integrity, and we accept the consequences of any such misuse.

= Record of Contribution

#block(breakable: false)[
  #compact-table(
    columns: (auto, 1fr, 1fr, 1fr, 1fr, 1fr),
    table.header[*Task*][*Claro*][*Ranara*][*Omandac*][*Trinidad*][*Quilantang*],
    [Setup (Docker, repository)], table.cell(colspan: 5, todo[]),
    [Dirty read cases], [], [Owner], [], [], [],
    [Non-repeatable read cases], [], [], [Owner], [], [],
    [Phantom read cases], [Owner], [], [], [], [],
    [Lock experiments], [], [], [], [Owner], [],
    [Report assembly], [], [], [], [], [Owner],
    [Slides and script], table.cell(colspan: 5, todo[]),
    [Proofreading], table.cell(colspan: 5, todo[]),
    [AI used (how)], table.cell(colspan: 5, todo[]),
  )
]
