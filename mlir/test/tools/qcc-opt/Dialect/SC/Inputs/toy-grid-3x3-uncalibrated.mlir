// The device of `toy-grid-3x3.mlir` without its calibration: nine qubits on a 3x3 square lattice; qubit 8 is inactive.
//
//   0 ── 1 ── 2
//   │    │    │
//   3 ── 4 ── 5
//   │    │    │
//   6 ── 7 ── 8

#arch = #sc.architecture<
  num_qubits = 9,
  inactive = [8],
  // Durations are in ticks of 1 ns.
  time_unit_ns = 1.0,
  single = [#sc.single<sx, duration = 40>],
  // cz works in both directions, so every pair is listed both ways.
  pair = [#sc.pair<cz, duration = 60,
                   pairs = [[0, 1], [1, 0], [1, 2], [2, 1], [3, 4], [4, 3], [4, 5], [5, 4],
                            [6, 7], [7, 6], [7, 8], [8, 7], [0, 3], [3, 0], [1, 4], [4, 1],
                            [2, 5], [5, 2], [3, 6], [6, 3], [4, 7], [7, 4], [5, 8], [8, 5]]>],
  measure_duration = 1500>

module attributes {qcc.device = #sc.device<name = "toy-grid-3x3", architecture = #arch>} {}
