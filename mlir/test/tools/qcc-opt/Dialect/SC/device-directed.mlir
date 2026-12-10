// A gate that works in one direction only: `cx` is listed on [0, 1] and [2, 1], so qubit 1 is always its target.
// RUN: qcc-opt %s | FileCheck %s --check-prefix=CHECK-PRINT
// RUN: qcc-opt %s --test-sc-device -o /dev/null | FileCheck %s
//
//   0 ─→ 1 ←─ 2
//
// Ticks of 2/9 ns, as on IBM chips: sx takes 160 ticks (35.6 ns).

#arch = #sc.architecture<num_qubits = 3, time_unit_ns = 0.2222222222222222,
  single = [#sc.single<rz, duration = 0>, #sc.single<sx, duration = 160>],
  pair = [#sc.pair<cx, duration = 1600, pairs = [[0, 1], [2, 1]]>]>
#cal = #sc.calibration<id = "one-way", timestamp = "2026-12-01T00:00:00Z",
  pair = [#sc.pair_cal<cx, [0, 1], fidelity = 0.99>, #sc.pair_cal<cx, [2, 1], fidelity = 0.98, duration = 1700>]>
module attributes {qcc.device = #sc.device<name = "one-way", architecture = #arch, calibration = #cal>} {
}

// Only the listed directions print.
// CHECK-PRINT:      #arch = #sc.architecture<num_qubits = 3, time_unit_ns = 0.2222222222222222,
// CHECK-PRINT-SAME:   single = [#sc.single<rz, duration = 0>, #sc.single<sx, duration = 160>],
// CHECK-PRINT-SAME:   pair = [#sc.pair<cx, duration = 1600, pairs = {{\[\[}}0, 1], [2, 1]]>]>
// CHECK-PRINT:      #cal = #sc.calibration<id = "one-way", timestamp = "2026-12-01T00:00:00Z",
// CHECK-PRINT-SAME:   pair = [#sc.pair_cal<cx, [0, 1], fidelity = 0.99>, #sc.pair_cal<cx, [2, 1], fidelity = 0.98, duration = 1700>]>

// Couplers have no direction: 0 and 1 are coupled although cx cannot act on [1, 0], and the distance from 1 to 0 is 1,
// as from 0 to 1.
// CHECK-LABEL: device "one-way"
// CHECK:       couplers: 2
// CHECK-NEXT:    [0, 1] [1, 2]{{$}}
// CHECK-NEXT:  distances:
// CHECK-NEXT:    0: 0 1 2{{$}}
// CHECK-NEXT:    1: 1 0 1{{$}}
// CHECK-NEXT:    2: 2 1 0{{$}}

// cx is available only in the listed directions (first operand by row).
// CHECK:       pair: cx{{$}}
// CHECK-NEXT:    cx available:
// CHECK-NEXT:      0: . x .{{$}}
// CHECK-NEXT:      1: . . .{{$}}
// CHECK-NEXT:      2: . x .{{$}}
// CHECK-NEXT:    cx on [0, 1]: duration = 1600, fidelity = 0.99{{$}}
// CHECK-NEXT:    cx on [2, 1]: duration = 1700, fidelity = 0.98{{$}}
// CHECK-NOT:     cx on
