#import "@preview/minimalyst-academic-report:0.1.0": report
// #import "@local/minimalyst-academic-report:0.1.0": report

#show: doc => report(
  title: "HO3: Isolation Levels",
  subtitle: "STADVDB S40A, Term 1 AY 2026-2027, Group 4",
  authors: (
    (name: "Claro, Stephen Jakobb", number: "12409774"),
    (name: "Ranara, Ramil Carlos", number: "12415758"),
    (name: "Omandac, Karl Deejay", number: "12412449"),
    (name: "Trinidad, Nathan", number: "12415170"),
    (name: "Quilantang, Jann Miro", number: "12479632"),
  ),
  paper: "a4",
  font-size: 11pt,
  table-of-contents: false,
  table-of-figures: false,
  cover-image: image("images/logos/logo-dlsu-id-manual-2019.jpg", width: 20%),
  date: "November 2026",
  doc,
)

= Introduction

// TODO: introduction

= Experiments

== Setup

// TODO: MySQL 8.0.46, InnoDB, the simplified Sakila payment table, seed data

// Group labels (not headings) so owner sections (==) and cases (===) keep
// consistent heading levels under Experiments (=).
#par(first-line-indent: 0pt)[*Baseline Cases*]

#include "dirty_read.typ"
#include "nonrepeatable_read.typ"
#include "phantom_read.typ"

#par(first-line-indent: 0pt)[*Lock Experiments*]

#include "locks.typ"

== Summary

#[
  // no justification or hyphenation inside cells, so level names stay whole
  #set par(justify: false, first-line-indent: 0pt)
  #set text(hyphenate: false, size: 9pt)
  #table(
    columns: (auto, 1fr, 1fr, 1fr, 1fr),
    inset: 6pt,
    align: (x, y) => if x == 0 { left + horizon } else { center + horizon },
    stroke: 0.5pt + gray,
    table.header[][*READ \ UNCOMMITTED*][*READ \ COMMITTED*][*REPEATABLE \ READ*][*SERIALIZABLE*],
    [*Dirty read*], [], [], [], [],
    [*Non-repeatable read*], [], [], [], [],
    [*Phantom read*], [], [], [], [],
  )
]

= Insights

// TODO: insights

= References

// Add entries to references.bib and cite them with @key.
#bibliography("references.bib", title: none, style: "apa", full: true)

= Declaration of Generative AI Use

During the conduct of this hands-on activity, we used [tool] to assist with the following tasks:

- [task]

#par(first-line-indent: 0pt)[*Statement of Accountability*]

// TODO: statement of accountability

= Record of Contribution

#table(
  columns: (auto, 1fr, 1fr, 1fr, 1fr, 1fr),
  inset: 6pt,
  stroke: 0.5pt + gray,
  table.header[*Task*][*Claro*][*Ranara*][*Omandac*][*Trinidad*][*Quilantang*],
  [], [], [], [], [], [],
)
