// What `SCDevice` answers for the device of the MS 1 plan (`Inputs/toy-grid-3x3.mlir`), read from the device file and
// from the module.
// RUN: qcc-opt %s --test-sc-device="file=%S/Inputs/toy-grid-3x3.mlir metrics=leakage" -o /dev/null | FileCheck %s
// RUN: qcc-opt %s --qcc-attach-device=file=%S/Inputs/toy-grid-3x3.mlir --test-sc-device=metrics=leakage -o /dev/null \
// RUN:   | FileCheck %s

// Without the calibration, every calibration answer is none and every duration is nominal.
// RUN: qcc-opt %S/Inputs/toy-grid-3x3-uncalibrated.mlir --test-sc-device=metrics=leakage -o /dev/null \
// RUN:   | FileCheck %s --check-prefix=NOCAL

module {
}

// CHECK-LABEL: device "toy-grid-3x3"

// Usable qubits: 0 to 7, qubit 8 is inactive.
// CHECK:      usable: 0 1 2 3 4 5 6 7{{$}}

// Number of couplers: 10, the 12 coupled pairs of the grid minus the two touching qubit 8.
// CHECK-NEXT: couplers: 10
// CHECK-NEXT: [0, 1] [0, 3] [1, 2] [1, 4] [2, 5] [3, 4] [3, 6] [4, 5] [4, 7] [6, 7]{{$}}

// Hops from 0 to 7: 3, e.g. 0 -> 3 -> 4 -> 7. Hops from 0 to 8: none, qubit 8 is inactive.
// CHECK:      distances:
// CHECK-NEXT:   0: 0 1 2 1 2 3 2 3 -{{$}}

// CHECK:      measure_ns: 1500.0
// CHECK-NEXT: reset_ns: none
// CHECK-NEXT: calibration: "8f2c0d6e-3b1a-4c55-9d7e-2a6f1e0b9c41" at "2026-11-10T05:42:17Z"

// T2* and T2 echo of qubit 0: both published. Idling errors are estimated with T2 echo.
// CHECK-NEXT: qubit 0: t1_ns = 41200.0, t2_star_ns = 23100.0, t2_echo_ns = 38800.0, idling_t2_ns = 38800.0, readout_fidelity = 0.962{{$}}
// T2 of qubit 2: none, not published.
// CHECK:      qubit 2: t1_ns = 52300.0, t2_star_ns = none, t2_echo_ns = none, idling_t2_ns = none, readout_fidelity = 0.971{{$}}
// T2* and T2 echo of qubit 3: echo only.
// CHECK-NEXT: qubit 3: t1_ns = 38000.0, t2_star_ns = none, t2_echo_ns = 35200.0, idling_t2_ns = 35200.0, readout_fidelity = 0.955{{$}}
// Qubit 4: no entry.
// CHECK-NEXT: qubit 4: t1_ns = none, t2_star_ns = none, t2_echo_ns = none, idling_t2_ns = none, readout_fidelity = none{{$}}
// T2* and T2 echo of qubit 7: T2* only, which then estimates idling errors.
// CHECK:      qubit 7: t1_ns = 33100.0, t2_star_ns = 19800.0, t2_echo_ns = none, idling_t2_ns = 19800.0, readout_fidelity = 0.941{{$}}

// CHECK:      single: sx{{$}}
// CHECK-NEXT:   sx on 0: duration_ns = 40.0, fidelity = 0.9991{{$}}
// The single-qubit fidelity on qubit 5: none, no entry.
// CHECK:        sx on 5: duration_ns = 40.0, fidelity = none{{$}}
// CHECK:        sx on 8: not available

// Native two-qubit gates: cz.
// CHECK:      pair: cz{{$}}

// cz on 4 -> 1: yes, listed in that direction. cz on 0 -> 4: no, no coupler. Nothing on the inactive qubit 8.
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

// cz duration on 0 -> 1: 56 ns, calibrated. cz fidelity on 1 -> 0: 0.9912, calibrated.
// CHECK-NEXT:   cz on [0, 1]: duration_ns = 56.0, fidelity = 0.9912{{$}}
// CHECK-NEXT:   cz on [1, 0]: duration_ns = 56.0, fidelity = 0.9912{{$}}
// cz duration on 4 -> 5: 60 ns, nominal. cz fidelity on 4 -> 5: none, no entry.
// CHECK:        cz on [4, 5]: duration_ns = 60.0, fidelity = none{{$}}
// CHECK-NEXT:   cz on [5, 4]: duration_ns = 60.0, fidelity = none{{$}}
// cz fidelity on 7 -> 6: none, only [6, 7] has an entry.
// CHECK-NEXT:   cz on [6, 7]: duration_ns = 60.0, fidelity = 0.9856{{$}}
// CHECK-NEXT:   cz on [7, 6]: duration_ns = 60.0, fidelity = none{{$}}
// Leakage of cz on 1 -> 4: 0.0021, a free figure.
// CHECK:        cz on [1, 4]: duration_ns = 60.0, fidelity = 0.993, leakage = 0.0021{{$}}
// Pairs touching qubit 8 are listed but ignored.
// CHECK-NOT:    cz on [{{.*}}8{{.*}}]

// NOCAL-LABEL:   device "toy-grid-3x3"
// NOCAL:         couplers: 10
// NOCAL:         calibration: none
// NOCAL-COUNT-9: qubit {{[0-8]}}: t1_ns = none, t2_star_ns = none, t2_echo_ns = none, idling_t2_ns = none, readout_fidelity = none{{$}}
// NOCAL-NEXT:    single: sx
// NOCAL-COUNT-8: sx on {{[0-7]}}: duration_ns = 40.0, fidelity = none{{$}}
// NOCAL-NEXT:    sx on 8: not available
// NOCAL:         cz available:
// NOCAL-COUNT-20: cz on [{{[0-7]}}, {{[0-7]}}]: duration_ns = 60.0, fidelity = none{{$}}
// NOCAL-NOT:     cz on
