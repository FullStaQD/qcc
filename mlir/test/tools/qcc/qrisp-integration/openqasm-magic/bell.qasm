// RUN: qcc %s --target=none --compile-to=mlir | FileCheck %s --check-prefix=CHECK-MLIR
// RUN: qcc %s --quantum-device=magic --device-description=%S/../magic/Inputs/device-2x3.mlir \
// RUN:   --compile-to=custom-magic -o %t.txt
// RUN: magic-runner --file %t.txt --device %S/../magic/Inputs/device-2x3.mlir --probabilities \
// RUN:   | FileCheck %s --check-prefix=CHECK-MAGIC-SIM

// GENERATED FROM QRISP VERSION 0.9.6

OPENQASM 3.0;
include "stdgates.inc";
bit[1] cb_9;
bit[1] cb_10;
qubit[1] _qv_0;
qubit[1] _qv_1;
h _qv_0[0];
cx _qv_0[0], _qv_1[0];
cb_9[0] = measure _qv_0[0];
cb_10[0] = measure _qv_1[0];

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

// CHECK-MAGIC-SIM:      PROBABILITY INT 0 0.5
// CHECK-MAGIC-SIM-NEXT: PROBABILITY INT 3 0.5
