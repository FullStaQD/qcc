// Distances on a line and on a heavy-hex patch: the number of couplers on a shortest path between two qubits, or `-` if
// no path joins them.
// RUN: qcc-opt %s --split-input-file --test-sc-device -o /dev/null | FileCheck %s

// A line of five qubits.
//
//   0 ── 1 ── 2 ── 3 ── 4

// CHECK-LABEL: device "line-5"
// CHECK:       couplers: 4
// CHECK:       distances:
// CHECK-NEXT:    0: 0 1 2 3 4{{$}}
// CHECK-NEXT:    1: 1 0 1 2 3{{$}}
// CHECK-NEXT:    2: 2 1 0 1 2{{$}}
// CHECK-NEXT:    3: 3 2 1 0 1{{$}}
// CHECK-NEXT:    4: 4 3 2 1 0{{$}}
module attributes {qcc.device = #sc.device<name = "line-5", architecture = #sc.architecture<num_qubits = 5,
    pair = [#sc.pair<cz, pairs = [[0, 1], [1, 0], [1, 2], [2, 1], [2, 3], [3, 2], [3, 4], [4, 3]]>]>>} {
}

// -----

// The same line with qubit 2 inactive: it splits into two parts that no path joins.

// CHECK-LABEL: device "line-5-broken"
// CHECK:       usable: 0 1 3 4{{$}}
// CHECK-NEXT:  couplers: 2
// CHECK-NEXT:    [0, 1] [3, 4]{{$}}
// CHECK-NEXT:  distances:
// CHECK-NEXT:    0: 0 1 - - -{{$}}
// CHECK-NEXT:    1: 1 0 - - -{{$}}
// CHECK-NEXT:    2: - - - - -{{$}}
// CHECK-NEXT:    3: - - - 0 1{{$}}
// CHECK-NEXT:    4: - - - 1 0{{$}}
module attributes {qcc.device = #sc.device<name = "line-5-broken", architecture = #sc.architecture<num_qubits = 5,
    inactive = [2], pair = [#sc.pair<cz, pairs = [[0, 1], [1, 0], [1, 2], [2, 1], [2, 3], [3, 2], [3, 4], [4, 3]]>]>>} {
}

// -----

// A heavy-hex patch of two cells: every vertex of the hexagons has a qubit, and so has every edge.
//
//    0 ── 1 ── 2 ── 3 ── 4 ── 5 ── 6 ── 7 ── 8
//    │                   │                   │
//    9                  10                  11
//    │                   │                   │
//   12 ──13 ──14 ──15 ──16 ──17 ──18 ──19 ──20
//
// E.g. 0 -> 20 takes 10 hops around either cell, and 2 -> 18 takes 6 through the middle bridge, not 10 around the left
// cell.

// CHECK-LABEL:  device "heavy-hex-2"
// CHECK:        couplers: 22
// CHECK:        distances:
// CHECK-NEXT:     0: 0 1 2 3 4 5 6 7 8 1 5 9 2 3 4 5 6 7 8 9 10{{$}}
// CHECK-NEXT:     1: 1 0 1 2 3 4 5 6 7 2 4 8 3 4 5 6 5 6 7 8 9{{$}}
// CHECK-NEXT:     2: 2 1 0 1 2 3 4 5 6 3 3 7 4 5 6 5 4 5 6 7 8{{$}}
// CHECK-NEXT:     3: 3 2 1 0 1 2 3 4 5 4 2 6 5 6 5 4 3 4 5 6 7{{$}}
// CHECK-NEXT:     4: 4 3 2 1 0 1 2 3 4 5 1 5 6 5 4 3 2 3 4 5 6{{$}}
// CHECK-NEXT:     5: 5 4 3 2 1 0 1 2 3 6 2 4 7 6 5 4 3 4 5 6 5{{$}}
// CHECK-NEXT:     6: 6 5 4 3 2 1 0 1 2 7 3 3 8 7 6 5 4 5 6 5 4{{$}}
// CHECK-NEXT:     7: 7 6 5 4 3 2 1 0 1 8 4 2 9 8 7 6 5 6 5 4 3{{$}}
// CHECK-NEXT:     8: 8 7 6 5 4 3 2 1 0 9 5 1 10 9 8 7 6 5 4 3 2{{$}}
// CHECK-NEXT:     9: 1 2 3 4 5 6 7 8 9 0 6 10 1 2 3 4 5 6 7 8 9{{$}}
// CHECK-NEXT:     10: 5 4 3 2 1 2 3 4 5 6 0 6 5 4 3 2 1 2 3 4 5{{$}}
// CHECK-NEXT:     11: 9 8 7 6 5 4 3 2 1 10 6 0 9 8 7 6 5 4 3 2 1{{$}}
// CHECK-NEXT:     12: 2 3 4 5 6 7 8 9 10 1 5 9 0 1 2 3 4 5 6 7 8{{$}}
// CHECK-NEXT:     13: 3 4 5 6 5 6 7 8 9 2 4 8 1 0 1 2 3 4 5 6 7{{$}}
// CHECK-NEXT:     14: 4 5 6 5 4 5 6 7 8 3 3 7 2 1 0 1 2 3 4 5 6{{$}}
// CHECK-NEXT:     15: 5 6 5 4 3 4 5 6 7 4 2 6 3 2 1 0 1 2 3 4 5{{$}}
// CHECK-NEXT:     16: 6 5 4 3 2 3 4 5 6 5 1 5 4 3 2 1 0 1 2 3 4{{$}}
// CHECK-NEXT:     17: 7 6 5 4 3 4 5 6 5 6 2 4 5 4 3 2 1 0 1 2 3{{$}}
// CHECK-NEXT:     18: 8 7 6 5 4 5 6 5 4 7 3 3 6 5 4 3 2 1 0 1 2{{$}}
// CHECK-NEXT:     19: 9 8 7 6 5 6 5 4 3 8 4 2 7 6 5 4 3 2 1 0 1{{$}}
// CHECK-NEXT:     20: 10 9 8 7 6 5 4 3 2 9 5 1 8 7 6 5 4 3 2 1 0{{$}}
module attributes {qcc.device = #sc.device<name = "heavy-hex-2", architecture = #sc.architecture<num_qubits = 21,
    pair = [#sc.pair<cx, pairs = [[0, 1], [1, 0], [0, 9], [9, 0], [1, 2], [2, 1], [2, 3], [3, 2],
                                   [3, 4], [4, 3], [4, 5], [5, 4], [4, 10], [10, 4], [5, 6], [6, 5],
                                   [6, 7], [7, 6], [7, 8], [8, 7], [8, 11], [11, 8], [9, 12], [12, 9],
                                   [10, 16], [16, 10], [11, 20], [20, 11], [12, 13], [13, 12], [13, 14], [14, 13],
                                   [14, 15], [15, 14], [15, 16], [16, 15], [16, 17], [17, 16], [17, 18], [18, 17],
                                   [18, 19], [19, 18], [19, 20], [20, 19]]>]>>} {
}
