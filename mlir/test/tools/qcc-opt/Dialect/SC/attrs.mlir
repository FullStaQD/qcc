// The device files print back unchanged, also through the generic form; only the layout and the comments are lost.
// RUN: qcc-opt %S/Inputs/toy-grid-3x3.mlir | FileCheck %s --check-prefix=CAL
// RUN: qcc-opt %S/Inputs/toy-grid-3x3.mlir --mlir-print-op-generic | qcc-opt | FileCheck %s --check-prefix=CAL
// RUN: qcc-opt %S/Inputs/toy-grid-3x3-uncalibrated.mlir | FileCheck %s --check-prefix=NOCAL
// RUN: qcc-opt %S/Inputs/toy-grid-3x3-uncalibrated.mlir --mlir-print-op-generic | qcc-opt | FileCheck %s --check-prefix=NOCAL

// The other spellings the parser accepts print in the same canonical form.
// RUN: qcc-opt %s --split-input-file | FileCheck %s

// Numbers print in their shortest exact form, so `0.9930` prints as `0.993`.

// CAL:      #arch = #sc.architecture<num_qubits = 9, inactive = [8], single = [#sc.single<sx, duration_ns = 40.0>], pair = [#sc.pair<cz, duration_ns = 60.0, pairs = {{\[\[}}0, 1], [1, 0], [1, 2], [2, 1], [3, 4], [4, 3], [4, 5], [5, 4], [6, 7], [7, 6], [7, 8], [8, 7], [0, 3], [3, 0], [1, 4], [4, 1], [2, 5], [5, 2], [3, 6], [6, 3], [4, 7], [7, 4], [5, 8], [8, 5]]>], measure_ns = 1500.0>
// CAL-NEXT: #cal = #sc.calibration<id = "8f2c0d6e-3b1a-4c55-9d7e-2a6f1e0b9c41", timestamp = "2026-11-10T05:42:17Z", qubits = [#sc.qubit_cal<0, t1_ns = 41200.0, t2_star_ns = 23100.0, t2_echo_ns = 38800.0, readout_fidelity = 0.962, metrics = {readout_p0_given_1 = 0.051, readout_p1_given_0 = 0.025}>, #sc.qubit_cal<1, t1_ns = 35600.0, t2_star_ns = 17400.0, t2_echo_ns = 31000.0, readout_fidelity = 0.948>, #sc.qubit_cal<2, t1_ns = 52300.0, readout_fidelity = 0.971>, #sc.qubit_cal<3, t1_ns = 38000.0, t2_echo_ns = 35200.0, readout_fidelity = 0.955>, #sc.qubit_cal<7, t1_ns = 33100.0, t2_star_ns = 19800.0, readout_fidelity = 0.941>], single = [#sc.single_cal<sx, 0, fidelity = 0.9991>, #sc.single_cal<sx, 1, fidelity = 0.9987>], pair = [#sc.pair_cal<cz, [0, 1], fidelity = 0.9912, duration_ns = 56.0>, #sc.pair_cal<cz, [1, 0], fidelity = 0.9912, duration_ns = 56.0>, #sc.pair_cal<cz, [1, 4], fidelity = 0.993, metrics = {leakage = 0.0021}>, #sc.pair_cal<cz, [4, 1], fidelity = 0.993, metrics = {leakage = 0.0021}>, #sc.pair_cal<cz, [6, 7], fidelity = 0.9856>]>
// CAL-NEXT: module attributes {qcc.device = #sc.device<name = "toy-grid-3x3", architecture = #arch, calibration = #cal>} {

// NOCAL:      #arch = #sc.architecture<num_qubits = 9, inactive = [8], single = [#sc.single<sx, duration_ns = 40.0>], pair = [#sc.pair<cz, duration_ns = 60.0, pairs = {{\[\[}}0, 1], [1, 0], [1, 2], [2, 1], [3, 4], [4, 3], [4, 5], [5, 4], [6, 7], [7, 6], [7, 8], [8, 7], [0, 3], [3, 0], [1, 4], [4, 1], [2, 5], [5, 2], [3, 6], [6, 3], [4, 7], [7, 4], [5, 8], [8, 5]]>], measure_ns = 1500.0>
// NOCAL-NEXT: module attributes {qcc.device = #sc.device<name = "toy-grid-3x3", architecture = #arch>} {

// Missing optional parts are not printed; keys may come in any order; elements may be stripped (`<sx>`); numbers may
// be written in exponent form and print in the shortest one.

// CHECK:      #arch = #sc.architecture<num_qubits = 2, single = [#sc.single<sx>], pair = [#sc.pair<cz, pairs = {{\[\[}}0, 1]]>], reset_ns = 1.0e-05>
// CHECK-NEXT: #cal = #sc.calibration<id = "", timestamp = "", qubits = [#sc.qubit_cal<1>], single = [#sc.single_cal<sx, 0>], pair = [#sc.pair_cal<cz, [0, 1], fidelity = 1.0, metrics = {"odd name" = -2.5}>]>
// CHECK-NEXT: module attributes {qcc.device = #sc.device<name = "minimal", architecture = #arch, calibration = #cal>}
module attributes {qcc.device = #sc.device<
    calibration = #sc.calibration<timestamp = "", id = "", qubits = [<1>], single = [<sx, 0>],
                                  pair = [<cz, [0, 1], metrics = {"odd name" = -2.5}, fidelity = 1.0>]>,
    name = "minimal",
    architecture = #sc.architecture<reset_ns = 1.0e-5, pair = [<cz, pairs = [[0, 1]]>], single = [<sx>],
                                    inactive = [], num_qubits = 2>>} {
}

// -----

// The smallest device: one qubit, no gates.

// CHECK: module attributes {qcc.device = #sc.device<name = "one", architecture = #arch>}
module attributes {qcc.device = #sc.device<name = "one", architecture = #sc.architecture<num_qubits = 1>>} {
}
