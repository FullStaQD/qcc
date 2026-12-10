// The device files print in a form that parses back to the same IR.
// RUN: qcc-opt %S/Inputs/toy-grid-3x3.mlir --verify-roundtrip -o /dev/null
// RUN: qcc-opt %S/Inputs/toy-grid-3x3-uncalibrated.mlir --verify-roundtrip -o /dev/null

// Other spellings print in the canonical form.
// RUN: qcc-opt %s --split-input-file | FileCheck %s

// Numbers may be integer literals. They print in their shortest exact form, always with a decimal point.
module attributes {test.numbers = #sc.qubit_cal<0, t1_ns = 40, t2_star_ns = 4.0e1, t2_echo_ns = 1.0e-5,
                                                readout_fidelity = 0.9930>} {
}
// CHECK: test.numbers = #sc.qubit_cal<0, t1_ns = 40.0, t2_star_ns = 40.0, t2_echo_ns = 1.0e-05, readout_fidelity = 0.993>

// -----

// Metric names are quoted only where needed.
module attributes {test.metrics = #sc.qubit_cal<0, metrics = {"leakage" = 0.0021, "odd name" = -2.5}>} {
}
// CHECK: test.metrics = #sc.qubit_cal<0, metrics = {leakage = 0.0021, "odd name" = -2.5}>

// -----

// Keys may come in any order and array elements may be short (`<sx>`); they print in order, in full, and without
// empty arrays.
module attributes {test.arch = #sc.architecture<single = [<sx, duration = 40>], inactive = [], time_unit_ns = 0.5,
                                                num_qubits = 1>} {
}
// CHECK: #arch = #sc.architecture<num_qubits = 1, time_unit_ns = 0.5, single = [#sc.single<sx, duration = 40>]>
