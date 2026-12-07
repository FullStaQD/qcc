// A new calibration gives a new device that shares the architecture, and everything computed from it, with the old one.
// RUN: qcc-opt %s --split-input-file --verify-diagnostics --test-sc-device -o /dev/null | FileCheck %s

// CHECK-LABEL: device "pair"
// CHECK:       calibration: "monday" at "2026-12-07T06:00:00Z"
// CHECK:       cz on [0, 1]: duration_ns = 56.0, fidelity = 0.99{{$}}
// CHECK-NEXT:  cz on [1, 0]: duration_ns = 60.0, fidelity = none{{$}}

// CHECK:       recalibrated, shares architecture: yes
// CHECK-NEXT:  device "pair"
// CHECK:       couplers: 1
// CHECK:       calibration: "tuesday" at "2026-12-08T06:00:00Z"
// CHECK:       cz on [0, 1]: duration_ns = 60.0, fidelity = 0.97{{$}}
// CHECK-NEXT:  cz on [1, 0]: duration_ns = 60.0, fidelity = 0.97{{$}}

#arch = #sc.architecture<num_qubits = 2, pair = [#sc.pair<cz, duration_ns = 60.0, pairs = [[0, 1], [1, 0]]>]>
#monday = #sc.calibration<id = "monday", timestamp = "2026-12-07T06:00:00Z",
  pair = [#sc.pair_cal<cz, [0, 1], fidelity = 0.99, duration_ns = 56.0>]>
#tuesday = #sc.calibration<id = "tuesday", timestamp = "2026-12-08T06:00:00Z",
  pair = [#sc.pair_cal<cz, [0, 1], fidelity = 0.97>, #sc.pair_cal<cz, [1, 0], fidelity = 0.97>]>
module attributes {qcc.device = #sc.device<name = "pair", architecture = #arch, calibration = #monday>,
                   test.calibration = #tuesday} {
}

// -----

// A calibration that does not fit the architecture is rejected.

#arch = #sc.architecture<num_qubits = 2, pair = [#sc.pair<cz, pairs = [[0, 1], [1, 0]]>]>
#wrong = #sc.calibration<id = "wrong", timestamp = "2026-12-08T06:00:00Z", pair = [#sc.pair_cal<cx, [0, 1]>]>
// expected-error @+1 {{calibration for two-qubit gate 'cx', which the architecture does not have}}
module attributes {qcc.device = #sc.device<name = "pair", architecture = #arch>, test.calibration = #wrong} {
}
