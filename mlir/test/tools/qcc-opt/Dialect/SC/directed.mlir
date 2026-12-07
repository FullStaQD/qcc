// A gate that works in one direction only: `cx` is listed on [0, 1] and [2, 1], so qubit 1 is always the target. The
// qubits are still coupled both ways, and distances do not depend on the direction.
// RUN: qcc-opt %s | FileCheck %s --check-prefix=PRINT
// RUN: qcc-opt %s --test-sc-device -o /dev/null | FileCheck %s
//
//   0 ─→ 1 ←─ 2

// PRINT: #arch = #sc.architecture<num_qubits = 3, single = [#sc.single<rz, duration_ns = 0.0>, #sc.single<sx, duration_ns = 35.5>], pair = [#sc.pair<cx, duration_ns = 300.0, pairs = {{\[\[}}0, 1], [2, 1]]>]>
// PRINT: #cal = #sc.calibration<id = "one-way", timestamp = "2026-12-01T00:00:00Z", pair = [#sc.pair_cal<cx, [0, 1], fidelity = 0.99>, #sc.pair_cal<cx, [2, 1], fidelity = 0.98, duration_ns = 320.0>]>

// CHECK-LABEL: device "one-way"
// CHECK:       couplers: 2
// CHECK-NEXT:    [0, 1] [1, 2]{{$}}
// CHECK-NEXT:  distances:
// CHECK-NEXT:    0: 0 1 2{{$}}
// CHECK-NEXT:    1: 1 0 1{{$}}
// CHECK-NEXT:    2: 2 1 0{{$}}
// CHECK:       single: rz sx{{$}}
// CHECK:       pair: cx{{$}}
// CHECK-NEXT:    cx available:
// CHECK-NEXT:      0: . x .{{$}}
// CHECK-NEXT:      1: . . .{{$}}
// CHECK-NEXT:      2: . x .{{$}}
// CHECK-NEXT:    cx on [0, 1]: duration_ns = 300.0, fidelity = 0.99{{$}}
// CHECK-NEXT:    cx on [2, 1]: duration_ns = 320.0, fidelity = 0.98{{$}}
// CHECK-NOT:     cx on

#arch = #sc.architecture<num_qubits = 3,
  single = [#sc.single<rz, duration_ns = 0.0>, #sc.single<sx, duration_ns = 35.5>],
  pair = [#sc.pair<cx, duration_ns = 300.0, pairs = [[0, 1], [2, 1]]>]>
#cal = #sc.calibration<id = "one-way", timestamp = "2026-12-01T00:00:00Z",
  pair = [#sc.pair_cal<cx, [0, 1], fidelity = 0.99>, #sc.pair_cal<cx, [2, 1], fidelity = 0.98, duration_ns = 320.0>]>
module attributes {qcc.device = #sc.device<name = "one-way", architecture = #arch, calibration = #cal>} {
}
