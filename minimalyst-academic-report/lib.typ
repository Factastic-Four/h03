#let house-style(doc) = {
  show highlight: it => it.body
  set figure(numbering: "1")
  doc
}

#let no-indent(body) = par(first-line-indent: 0pt, body)

#let sec(t) = block(sticky: true, above: 1em, below: 0.5em, text(weight: "bold", t))

#let labeled(title, body) = block(breakable: false)[#sec(title) #body]

#let todo(body) = text(fill: rgb("b00020"), weight: "bold")[TODO: #body]

#let sql-source(path) = {
  let lines = read(path).split("\n").filter(l => not l.trim().starts-with("--"))
  lines.join("\n").replace(regex("\n{3,}"), "\n\n").trim()
}

#let compact-table(columns: (), inset: 6pt, align: auto, ..args) = {
  set par(justify: false, first-line-indent: 0pt)
  set text(hyphenate: false, size: 9pt)
  table(columns: columns, inset: inset, align: align, stroke: 0.5pt + gray, ..args)
}

#let interleaving(sessions, ..cells) = {
  show raw: set text(size: 8.5pt)
  compact-table(
    columns: (auto,) + (1fr,) * sessions.len(),
    inset: 5pt,
    align: left + top,
    table.header([*Time*], ..sessions.map(s => [*#s*])),
    ..cells.pos().map(c => if c == [] { c } else { block(breakable: false, c) }),
  )
}

#let summary-table(rows) = compact-table(
  columns: (auto, 1fr, 1fr, 1fr, 1fr),
  align: (x, y) => if x == 0 { left + horizon } else { center + horizon },
  table.header[][*READ \ UNCOMMITTED*][*READ \ COMMITTED*][*REPEATABLE \ READ*][*SERIALIZABLE*],
  ..rows,
)

#let shot(name, caption, width: 100%, dir: "images/shots/") = figure(
  image(dir + name, width: width),
  caption: caption,
)

#let screenshot-figures(name, caption, widths, panes) = {
  if name.ends-with(".png") {
    (shot(name, caption, width: widths.at("T1", default: 100%)),)
  } else {
    panes.map(pane => shot(
      name + "_" + pane + ".png",
      [#caption (#pane pane)],
      width: widths.at(pane, default: 100%),
    ))
  }
}

#let screenshots(..items) = {
  let figs = items.pos().map(i => screenshot-figures(i.at(0), i.at(1), i.at(2, default: (:)), i.at(3, default: ("T1", "T2")))).flatten()
  labeled([Screenshots], figs.first())
  figs.slice(1).join()
}

#let case-group(body) = {
  set par(first-line-indent: 0pt)
  body
}
