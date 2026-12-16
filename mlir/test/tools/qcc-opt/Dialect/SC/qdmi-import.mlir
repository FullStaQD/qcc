// REQUIRES: qdmi
// Importing superconducting devices from QDMI. Each RUN line imports one mock device (see
// mlir/test/lib/Dialect/SC/MockQDMI.cpp) into the empty module below, which then prints as a device file.
// RUN: qcc-opt %s --test-sc-qdmi-import=device=grid | FileCheck %s --check-prefix=CHECK-GRID
// RUN: qcc-opt %s --test-sc-qdmi-import=device=nominal | FileCheck %s --check-prefix=CHECK-NOMINAL
// RUN: qcc-opt %s --test-sc-qdmi-import=device=micro | FileCheck %s --check-prefix=CHECK-MICRO
// RUN: qcc-opt %s --test-sc-qdmi-import=device=gaps | FileCheck %s --check-prefix=CHECK-GAPS

// An imported device prints in a form that parses back to the same IR.
// RUN: qcc-opt %s --test-sc-qdmi-import=device=grid --verify-roundtrip -o /dev/null

module {}

// The 3x3 grid with figures per location, in nanoseconds:
//
//   0 ── 1 ── 2
//   │    │    │
//   3 ── 4 ── 5
//   │    │    │
//   6 ── 7 ── 8
//
// QDMI reports cz once per coupler; cz works both ways, so every pair is listed in both directions. Raw durations are
// the ticks, and the time unit is the scale factor in ns. u_custom is not a QCC gate and is skipped.
// CHECK-GRID:      #arch = #sc.architecture<num_qubits = 9, time_unit_ns = 1.0,
// CHECK-GRID-SAME:   single = [#sc.single<sx, duration = 40>, #sc.single<rz, duration = 0>],
// CHECK-GRID-SAME:   pair = [#sc.pair<cz, duration = 60, pairs = {{\[\[}}0, 1], [0, 3], [1, 0], [1, 2], [1, 4], [2, 1], [2, 5],
// CHECK-GRID-SAME:     [3, 0], [3, 4], [3, 6], [4, 1], [4, 3], [4, 5], [4, 7], [5, 2], [5, 4], [5, 8], [6, 3], [6, 7],
// CHECK-GRID-SAME:     [7, 4], [7, 6], [7, 8], [8, 5], [8, 7]]>],
// CHECK-GRID-SAME:   measure_duration = 1500, reset_duration = 2000>{{$}}

// QDMI has no calibration identifier: the device ID and version stand in, and the import time is the timestamp.
// QDMI's T2 is stored as T2*, and the readout fidelity is the fidelity of measure on the qubit.
// CHECK-GRID:      #cal = #sc.calibration<id = "grid-0001@1.0", timestamp = "2026-12-15T00:00:00Z",
// CHECK-GRID-SAME:   qubits = [#sc.qubit_cal<0, t1_ns = 40000.0, t2_star_ns = 20000.0, readout_fidelity = 0.95>,
// CHECK-GRID-SAME:     #sc.qubit_cal<1, t1_ns = 41000.0, t2_star_ns = 20500.0, readout_fidelity = 0.952>,
// CHECK-GRID-SAME:     #sc.qubit_cal<8, t1_ns = 48000.0, t2_star_ns = 24000.0, readout_fidelity = 0.966>],
// CHECK-GRID-SAME:   single = [#sc.single_cal<sx, 0, fidelity = 0.9991>, #sc.single_cal<sx, 1, fidelity = 0.9987>,
// CHECK-GRID-SAME:     #sc.single_cal<sx, 8, fidelity = 0.9986>],
// The direction QDMI does not report gets the figures of the one it does, a calibrated duration included. The
// duration of cz on [1, 4] equals the nominal one, so the calibration leaves it out.
// CHECK-GRID-SAME:   pair = [#sc.pair_cal<cz, [0, 1], fidelity = 0.9912, duration = 56>,
// CHECK-GRID-SAME:     #sc.pair_cal<cz, [0, 3], fidelity = 0.99>,
// CHECK-GRID-SAME:     #sc.pair_cal<cz, [1, 0], fidelity = 0.9912, duration = 56>,
// CHECK-GRID-SAME:     #sc.pair_cal<cz, [1, 4], fidelity = 0.993>,
// CHECK-GRID-SAME:     #sc.pair_cal<cz, [4, 1], fidelity = 0.993>,
// CHECK-GRID-SAME:     #sc.pair_cal<cz, [8, 7], fidelity = 0.99>]>{{$}}
// CHECK-GRID:      module attributes {qcc.device = #sc.device<name = "mock-grid", architecture = #arch, calibration = #cal>}

// The same grid with nominal figures only: the calibration has no entries, only its identifier, the name and version
// as the device has no ID.
// CHECK-NOMINAL:      #arch = #sc.architecture<num_qubits = 9, time_unit_ns = 1.0,
// CHECK-NOMINAL-SAME:   single = [#sc.single<sx, duration = 40>, #sc.single<rz, duration = 0>],
// CHECK-NOMINAL-SAME:   measure_duration = 1500, reset_duration = 2000>{{$}}
// CHECK-NOMINAL:      #cal = #sc.calibration<id = "mock-nominal@1.0", timestamp = "2026-12-15T00:00:00Z">{{$}}

// The grid's raw values in microseconds with scale factor 0.001: a tick is still 1 ns, and the ticks and times are
// those of the grid.
// CHECK-MICRO:      #arch = #sc.architecture<num_qubits = 9, time_unit_ns = 1.0,
// CHECK-MICRO-SAME:   single = [#sc.single<sx, duration = 40>, #sc.single<rz, duration = 0>],
// CHECK-MICRO-SAME:   measure_duration = 1500, reset_duration = 2000>{{$}}
// CHECK-MICRO:      #cal = #sc.calibration<id = "micro-0001@1.0",
// CHECK-MICRO-SAME:   qubits = [#sc.qubit_cal<0, t1_ns = 40000.0, t2_star_ns = 20000.0, readout_fidelity = 0.95>,
// CHECK-MICRO-SAME:   #sc.pair_cal<cz, [0, 1], fidelity = 0.9912, duration = 56>,

// Sites 2, 3 and 5 only: the device has 6 qubits, and 0, 1 and 4 are inactive. It reports no duration unit and no
// durations, so there is no time unit. The fidelity of sx as a whole holds on every qubit. cx stays in its one
// direction; cz, reported on [2, 5], is listed both ways. cr is not a QCC gate, so qubits 3 and 5 have no gate,
// although the coupling map couples them.
// CHECK-GAPS:      #arch = #sc.architecture<num_qubits = 6, inactive = [0, 1, 4], single = [#sc.single<sx>],
// CHECK-GAPS-SAME:   pair = [#sc.pair<cx, pairs = {{\[\[}}3, 2]]>, #sc.pair<cz, pairs = {{\[\[}}2, 5], [5, 2]]>]>{{$}}
// CHECK-GAPS:      #cal = #sc.calibration<id = "mock-gaps@2.1", timestamp = "2026-12-15T00:00:00Z",
// CHECK-GAPS-SAME:   single = [#sc.single_cal<sx, 2, fidelity = 0.999>, #sc.single_cal<sx, 3, fidelity = 0.999>,
// CHECK-GAPS-SAME:     #sc.single_cal<sx, 5, fidelity = 0.999>],
// CHECK-GAPS-SAME:   pair = [#sc.pair_cal<cx, [3, 2], fidelity = 0.98>, #sc.pair_cal<cz, [2, 5], fidelity = 0.97>,
// CHECK-GAPS-SAME:     #sc.pair_cal<cz, [5, 2], fidelity = 0.97>]>{{$}}
