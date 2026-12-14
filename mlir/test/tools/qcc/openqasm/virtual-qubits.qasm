// RUN: qcc %s --oq3-auto-output --target=none --compile-to=mlir | FileCheck %s --check-prefix=CHECK-MLIR
// RUN: qcc %s --oq3-auto-output -o %t.ll
// RUN: qir-runner --file %t.ll -s 5 | FileCheck %s --check-prefix=CHECK-QIR-SIM

// TODO: Declare `output bit[2] c;` and drop `--oq3-auto-output` once the importer parses outputs.

OPENQASM 3.0;
include "stdgates.inc";
qubit[2] q;
bit[2] c;
h q[0];
cx q[0], q[1];
c[0] = measure q[0];
c[1] = measure q[1];

// The virtual qubits become static qubits.
// CHECK-MLIR-LABEL: func.func @main() attributes {qcc.entry_point}
// CHECK-MLIR-NEXT:    %[[Q0:.*]] = qcc.static_ref [0] : !qcc.qubit_ref
// CHECK-MLIR-NEXT:    %[[Q1:.*]] = qcc.static_ref [1] : !qcc.qubit_ref
// CHECK-MLIR-NEXT:    qref.single h %[[Q0]] : !qcc.qubit_ref
// CHECK-MLIR-NEXT:    qref.pair cx %[[Q0]], %[[Q1]] : !qcc.qubit_ref
// CHECK-MLIR-NEXT:    %[[M0:.*]] = qref.measure z %[[Q0]] : !qcc.qubit_ref -> i1
// CHECK-MLIR-NEXT:    %[[M1:.*]] = qref.measure z %[[Q1]] : !qcc.qubit_ref -> i1
// CHECK-MLIR-NEXT:    qcc.record_int %[[M0]] : i1
// CHECK-MLIR-NEXT:    qcc.record_int %[[M1]] : i1
// CHECK-MLIR-NEXT:    return

// Both bits are always equal.
// CHECK-QIR-SIM-COUNT-5: OUTPUT TUPLE 2 dummy_label{{[[:space:]]+}}OUTPUT BOOL [[B:true|false]] dummy_label{{[[:space:]]+}}OUTPUT BOOL [[B]] dummy_label
