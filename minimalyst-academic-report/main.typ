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
  <mysql-lock-tables>, <mysql-locking-reads>, <mysql-lock-wait-timeout-mdl>, <mysql-isolation>,
  <sakila-payment>) { cite(k, form: none) }

= Introduction

This report is our submission for Hands-On 3 (Isolation Levels) of STADVDB S40A. Its purpose is to
observe, on a real MySQL server, what each of the four transaction isolation levels (READ
UNCOMMITTED, READ COMMITTED, REPEATABLE READ and SERIALIZABLE) does and does not prevent, and
what that protection costs in waiting.

We look at three concurrency anomalies:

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

*Why the DBMS lets the developer choose.* A stronger isolation level gives fewer anomalies and 
more consistent reads, but it costs concurrency: sessions have to wait on locks, and a wait can 
end in a timeout. Our results show this directly. READ UNCOMMITTED allowed all three anomalies 
and nothing ever waited, while SERIALIZABLE prevented all three but one session waited in every 
baseline case (48.53 sec for the dirty read, 11.49 sec for the non-repeatable read and 17.48 sec 
for the phantom read). These waits depended on when we typed the next command, so they show that 
a wait happens, not how long it lasts in general @mysql-isolation. No single level fits every 
application. A payment or inventory update needs strict reads, because a dirty or stale read 
means wrong money or stock. A dashboard or an approximate count can accept a slightly stale value, 
and waiting would only slow it down. Since only the developer knows what the application can 
tolerate, the DBMS leaves the choice to the developer.

*How this affects application development.* The developer picks the level per session or per 
transaction and must keep transactions short, because locks are held until commit and other writers 
wait. The application must also handle waiting, lock wait timeouts (`ERROR 1205`, default 50 sec 
@mysql-lock-wait-timeout) and deadlocks (`ERROR 1213`). On a timeout or a deadlock, the whole 
transaction should be retried @mysql-deadlock-handling. We saw a deadlock in the READ COMMITTED 
lock experiment (Run 2): both sessions took `FOR SHARE` on the same row and then tried to `UPDATE` 
it, so InnoDB rolled back T2's entire transaction with `ERROR 1213` and T1 then finished 
@mysql-deadlocks. We did not trigger `ERROR 1205` in any run.

*What each level prevented, and snapshot reads versus locking reads.* READ UNCOMMITTED prevented 
nothing, READ COMMITTED prevented only the dirty read, and REPEATABLE READ and SERIALIZABLE 
prevented all three in our runs, the latter by making sessions wait. REPEATABLE READ showed no 
phantom because T1's first read fixed a snapshot and its plain `SELECT`s kept reading from it. 
Row 11 only appeared at time 10, after T1's `COMMIT`, when a new snapshot started. The textbook 
allows phantoms at this level, but InnoDB's plain `SELECT` hides them. The REPEATABLE 
READ lock experiment (Run 1) shows the limit of this: a plain `SELECT` returned 2 rows from the 
snapshot, while `SELECT ... FOR UPDATE` returned 3, because a locking read is a current read and 
sees the latest committed data @mysql-locking-reads. So mixing both kinds of reads in one 
transaction can give two different answers for the same range.

*What locks cost.* In the READ COMMITTED experiment, `FOR UPDATE` kept T1's two reads equal, so 
no non-repeatable read occurred, but T2's `UPDATE` waited 31.67 sec. The index mattered: with a 
range lock on the unindexed `amount` column, T2's insert inside the range was blocked (26.09 sec). 
We think this is because InnoDB had no index to narrow the range, so it locked more than the 
matching rows @mysql-locking, but we only observed that the insert was blocked. With the indexed 
`customer_id`, only the insert for customer 1 was blocked (29.49 sec) and the insert for customer 
7 went through. The explicit table lock in the SERIALIZABLE experiment was too coarse: 
`LOCK TABLES ... WRITE` blocked the insert (18.52 sec) and also an unrelated read of 
`payment_id = 8` (25.08 sec). Finally, locks only protect sessions that ask for them: at READ 
UNCOMMITTED, T1's `FOR SHARE` waited 11.37 sec, but T3's plain `SELECT` took no lock and still 
read the uncommitted 999.00.

*Practical advice from these results.* (1) Use the weakest level the application can tolerate. In 
InnoDB, REPEATABLE READ (the default) already hides phantoms from plain reads @mysql-isolation. 
(2) Use locking reads (`FOR UPDATE` or `FOR SHARE`) only where a transaction must block writers. 
(3) Lock through an index, so that only the rows you need are locked and unrelated writers keep 
working. (4) Avoid `LOCK TABLES` unless it is really needed: it blocked even unrelated reads in our 
run, it implicitly commits the open transaction @mysql-lock-tables, and a session waiting on it can 
wait up to `lock_wait_timeout`, which defaults to one year @mysql-lock-wait-timeout-mdl. (5) Take 
the exclusive lock first and retry after `ERROR 1213`: two sessions that each take `FOR SHARE` and 
then try to `UPDATE` deadlock, and starting with `FOR UPDATE` avoids that.


= References

#bibliography("references.bib", title: none, style: "apa", full: true)

= Declaration of Generative AI Use

During the conduct of this hands-on activity, we used Gemini 4 Argon to assist with the following tasks:

- generating synthetic data that match the schema
- generating a template to better organize our findings during experimentation
- assist in troubleshooting docker setup bug and dependency issues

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
    [Setup (Docker, repository)], [], [Owner], [], [], [],
    [Dirty read cases], [], [Owner], [], [], [],
    [Non-repeatable read cases], [], [], [Owner], [], [],
    [Phantom read cases], [Owner], [], [], [], [],
    [Lock experiments], [], [], [], [Owner], [],
    [Report assembly], [], [Owner], [], [], [],
    [Slides and script], [], [], [], [], [Owner],
    [Proofreading], [Owner], [Owner], [Owner], [Owner], [Owner],
  )
]
