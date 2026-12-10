// What `SCDevice` answers for the device in `Inputs/toy-grid-3x3.mlir`, after attaching it to an empty module.
// RUN: qcc-opt %s --qcc-attach-device=file=%S/Inputs/toy-grid-3x3.mlir --test-sc-device=metrics=leakage -o /dev/null \
// RUN:   | FileCheck %s

// Without the calibration, every calibration answer is none and every duration is nominal.
// RUN: qcc-opt %s --qcc-attach-device=file=%S/Inputs/toy-grid-3x3-uncalibrated.mlir --test-sc-device=metrics=leakage \
// RUN:   -o /dev/null | FileCheck %s --check-prefix=CHECK-NOCAL

// `{{$}}` matches the end of the line: nothing follows the checked text.

module {
}

// CHECK-LABEL: device "toy-grid-3x3"

// Qubit 8 is inactive, so 0 to 7 are usable.
// CHECK:      usable: 0 1 2 3 4 5 6 7{{$}}

// 10 couplers: the 12 coupled pairs of the grid minus the two touching qubit 8.
// CHECK-NEXT: couplers: 10
// CHECK-NEXT: [0, 1] [0, 3] [1, 2] [1, 4] [2, 5] [3, 4] [3, 6] [4, 5] [4, 7] [6, 7]{{$}}

// The shortest distance between any two qubits, in couplers: 3 from 0 to 7 (e.g. 0 -> 3 -> 4 -> 7); none (`-`) to
// and from the inactive qubit 8.
// CHECK-NEXT: distances:
// CHECK-NEXT:   0: 0 1 2 1 2 3 2 3 -{{$}}
// CHECK-NEXT:   1: 1 0 1 2 1 2 3 2 -{{$}}
// CHECK-NEXT:   2: 2 1 0 3 2 1 4 3 -{{$}}
// CHECK-NEXT:   3: 1 2 3 0 1 2 1 2 -{{$}}
// CHECK-NEXT:   4: 2 1 2 1 0 1 2 1 -{{$}}
// CHECK-NEXT:   5: 3 2 1 2 1 0 3 2 -{{$}}
// CHECK-NEXT:   6: 2 3 4 1 2 3 0 1 -{{$}}
// CHECK-NEXT:   7: 3 2 3 2 1 2 1 0 -{{$}}
// CHECK-NEXT:   8: - - - - - - - - -{{$}}

// CHECK-NEXT: time_unit_ns: 1.0
// CHECK-NEXT: measure_duration: 1500
// CHECK-NEXT: reset_duration: none
// CHECK-NEXT: calibration: "8f2c0d6e-3b1a-4c55-9d7e-2a6f1e0b9c41" at "2026-11-10T05:42:17Z"

// Qubits 0 and 1: T2* and T2 echo both published; idling errors are estimated with T2 echo.
// CHECK-NEXT: qubit 0: t1_ns = 41200.0, t2_star_ns = 23100.0, t2_echo_ns = 38800.0, idling_t2_ns = 38800.0, readout_fidelity = 0.962{{$}}
// CHECK-NEXT: qubit 1: t1_ns = 35600.0, t2_star_ns = 17400.0, t2_echo_ns = 31000.0, idling_t2_ns = 31000.0, readout_fidelity = 0.948{{$}}
// Qubit 2: no T2 published.
// CHECK-NEXT: qubit 2: t1_ns = 52300.0, t2_star_ns = none, t2_echo_ns = none, idling_t2_ns = none, readout_fidelity = 0.971{{$}}
// Qubit 3: T2 echo only.
// CHECK-NEXT: qubit 3: t1_ns = 38000.0, t2_star_ns = none, t2_echo_ns = 35200.0, idling_t2_ns = 35200.0, readout_fidelity = 0.955{{$}}
// Qubits 4 to 6: no entry.
// CHECK-NEXT: qubit 4: t1_ns = none, t2_star_ns = none, t2_echo_ns = none, idling_t2_ns = none, readout_fidelity = none{{$}}
// CHECK-NEXT: qubit 5: t1_ns = none, t2_star_ns = none, t2_echo_ns = none, idling_t2_ns = none, readout_fidelity = none{{$}}
// CHECK-NEXT: qubit 6: t1_ns = none, t2_star_ns = none, t2_echo_ns = none, idling_t2_ns = none, readout_fidelity = none{{$}}
// Qubit 7: T2* only, which then estimates idling errors.
// CHECK-NEXT: qubit 7: t1_ns = 33100.0, t2_star_ns = 19800.0, t2_echo_ns = none, idling_t2_ns = 19800.0, readout_fidelity = 0.941{{$}}
// Qubit 8: inactive, no entry.
// CHECK-NEXT: qubit 8: t1_ns = none, t2_star_ns = none, t2_echo_ns = none, idling_t2_ns = none, readout_fidelity = none{{$}}

// sx is calibrated on qubits 0 and 1 only.
// CHECK-NEXT: single: sx{{$}}
// CHECK-NEXT:   sx on 0: duration = 40, fidelity = 0.9991{{$}}
// CHECK-NEXT:   sx on 1: duration = 40, fidelity = 0.9987{{$}}
// CHECK-NEXT:   sx on 2: duration = 40, fidelity = none{{$}}
// CHECK-NEXT:   sx on 3: duration = 40, fidelity = none{{$}}
// CHECK-NEXT:   sx on 4: duration = 40, fidelity = none{{$}}
// CHECK-NEXT:   sx on 5: duration = 40, fidelity = none{{$}}
// CHECK-NEXT:   sx on 6: duration = 40, fidelity = none{{$}}
// CHECK-NEXT:   sx on 7: duration = 40, fidelity = none{{$}}
// CHECK-NEXT:   sx on 8: not available

// Where cz is available, first operand by row: on 4 -> 1, as listed in that direction; not on 0 -> 4, which have no
// coupler; nowhere on the inactive qubit 8.
// CHECK-NEXT: pair: cz{{$}}
// CHECK-NEXT:   cz available:
// CHECK-NEXT:     0: . x . x . . . . .{{$}}
// CHECK-NEXT:     1: x . x . x . . . .{{$}}
// CHECK-NEXT:     2: . x . . . x . . .{{$}}
// CHECK-NEXT:     3: x . . . x . x . .{{$}}
// CHECK-NEXT:     4: . x . x . x . x .{{$}}
// CHECK-NEXT:     5: . . x . x . . . .{{$}}
// CHECK-NEXT:     6: . . . x . . . x .{{$}}
// CHECK-NEXT:     7: . . . . x . x . .{{$}}
// CHECK-NEXT:     8: . . . . . . . . .{{$}}

// cz on 0 -> 1 and 1 -> 0: calibrated, with a duration of 56 instead of the nominal 60.
// CHECK-NEXT:   cz on [0, 1]: duration = 56, fidelity = 0.9912{{$}}
// CHECK-NEXT:   cz on [1, 0]: duration = 56, fidelity = 0.9912{{$}}
// cz on 4 -> 5: no entry, so the nominal duration and no fidelity; passes count this gate.
// CHECK:        cz on [4, 5]: duration = 60, fidelity = none{{$}}
// CHECK-NEXT:   cz on [5, 4]: duration = 60, fidelity = none{{$}}
// cz on 7 -> 6: no fidelity, only 6 -> 7 has an entry.
// CHECK-NEXT:   cz on [6, 7]: duration = 60, fidelity = 0.9856{{$}}
// CHECK-NEXT:   cz on [7, 6]: duration = 60, fidelity = none{{$}}
// cz on 1 -> 4: the leakage metric.
// CHECK:        cz on [1, 4]: duration = 60, fidelity = 0.993, leakage = 0.0021{{$}}
// The pairs touching qubit 8 are listed but ignored.
// CHECK-NOT:    cz on [{{.*}}8{{.*}}]

// CHECK-NOCAL-LABEL:    device "toy-grid-3x3"
// CHECK-NOCAL:          couplers: 10
// CHECK-NOCAL:          calibration: none
// CHECK-NOCAL-COUNT-9:  qubit {{[0-8]}}: t1_ns = none, t2_star_ns = none, t2_echo_ns = none, idling_t2_ns = none, readout_fidelity = none{{$}}
// CHECK-NOCAL-NEXT:     single: sx
// CHECK-NOCAL-COUNT-8:  sx on {{[0-7]}}: duration = 40, fidelity = none{{$}}
// CHECK-NOCAL-NEXT:     sx on 8: not available
// CHECK-NOCAL:          cz available:
// CHECK-NOCAL-COUNT-20: cz on [{{[0-7]}}, {{[0-7]}}]: duration = 60, fidelity = none{{$}}
// CHECK-NOCAL-NOT:      cz on
