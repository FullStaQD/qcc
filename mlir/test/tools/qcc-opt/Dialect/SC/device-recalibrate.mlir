// Replacing the calibration of a device: a device has one calibration, and a new calibration run gives a new device
// with the same architecture. That device shares the architecture, and everything computed from it (couplers,
// distances), with the old one instead of computing it again.
//
// `test.calibration` is not part of the device: it carries the new calibration for `--test-sc-device`, which prints
// the device, then the device with the new calibration in place of the old one.
// RUN: qcc-opt %s --split-input-file --verify-diagnostics --test-sc-device -o /dev/null | FileCheck %s

#arch = #sc.architecture<num_qubits = 2, time_unit_ns = 1.0,
  pair = [#sc.pair<cz, duration = 60, pairs = [[0, 1], [1, 0]]>]>
#monday = #sc.calibration<id = "monday", timestamp = "2026-12-07T06:00:00Z",
  pair = [#sc.pair_cal<cz, [0, 1], fidelity = 0.99, duration = 56>]>
#tuesday = #sc.calibration<id = "tuesday", timestamp = "2026-12-08T06:00:00Z",
  pair = [#sc.pair_cal<cz, [0, 1], fidelity = 0.97>, #sc.pair_cal<cz, [1, 0], fidelity = 0.97>]>
module attributes {qcc.device = #sc.device<name = "pair", architecture = #arch, calibration = #monday>,
                   test.calibration = #tuesday} {
}

// The device as given: Monday's calibration.
// CHECK-LABEL: device "pair"
// CHECK:       calibration: "monday" at "2026-12-07T06:00:00Z"
// CHECK:       cz on [0, 1]: duration = 56, fidelity = 0.99{{$}}
// CHECK-NEXT:  cz on [1, 0]: duration = 60, fidelity = none{{$}}

// The device with Tuesday's calibration: Monday's figures are gone, including its calibrated duration.
// CHECK:       recalibrated, shares architecture: yes
// CHECK-NEXT:  device "pair"
// CHECK:       couplers: 1
// CHECK:       calibration: "tuesday" at "2026-12-08T06:00:00Z"
// CHECK:       cz on [0, 1]: duration = 60, fidelity = 0.97{{$}}
// CHECK-NEXT:  cz on [1, 0]: duration = 60, fidelity = 0.97{{$}}

// -----

// A new calibration that does not fit the architecture is rejected.

#arch = #sc.architecture<num_qubits = 2, pair = [#sc.pair<cz, pairs = [[0, 1], [1, 0]]>]>
#wrong = #sc.calibration<id = "wrong", timestamp = "2026-12-08T06:00:00Z", pair = [#sc.pair_cal<cx, [0, 1]>]>
// expected-error @+1 {{calibration for two-qubit gate 'cx', which the architecture does not have}}
module attributes {qcc.device = #sc.device<name = "pair", architecture = #arch>, test.calibration = #wrong} {
}
