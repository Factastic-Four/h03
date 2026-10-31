#let case(anomaly, level, prediction, rows, result) = [
  === #anomaly at #level

  *Prediction:* #prediction

  #table(
    columns: (auto, 1fr, 1fr),
    inset: 6pt,
    stroke: 0.5pt + gray,
    table.header[*Time*][*T1*][*T2*],
    ..rows.flatten(),
  )

  *Result:* #result
]
