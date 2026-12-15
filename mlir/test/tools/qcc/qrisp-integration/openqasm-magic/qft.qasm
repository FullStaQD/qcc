// RUN: qcc %s --target=none --compile-to=mlir | FileCheck %s --check-prefix=CHECK-MLIR
// RUN: qcc %s --quantum-device=magic --device-description=%S/../magic/Inputs/device-2x3.mlir \
// RUN:   --compile-to=custom-magic -o %t.txt
// RUN: magic-runner --file %t.txt --device %S/../magic/Inputs/device-2x3.mlir --probabilities \
// RUN:   | FileCheck %s --check-prefix=CHECK-MAGIC-SIM

// GENERATED FROM QRISP VERSION 0.9.6

OPENQASM 3.0;
include "stdgates.inc";
bit[1] cb_15;
bit[1] cb_16;
bit[1] cb_17;
bit[1] cb_18;
qubit[1] _qv_0;
qubit[1] _qv_1;
qubit[1] _qv_2;
qubit[1] _qv_3;
h _qv_0[0];
h _qv_1[0];
h _qv_2[0];
h _qv_3[0];
p(-5*pi) _qv_0[0];
p(-9*pi/4) _qv_1[0];
p(-7*pi/8) _qv_2[0];
p(-3*pi/16) _qv_3[0];
h _qv_0[0];
p(pi/4) _qv_0[0];
cx _qv_1[0], _qv_0[0];
p(-pi/4) _qv_0[0];
cx _qv_1[0], _qv_0[0];
p(pi/8) _qv_0[0];
h _qv_1[0];
cx _qv_2[0], _qv_0[0];
p(pi/4) _qv_1[0];
p(-pi/8) _qv_0[0];
cx _qv_2[0], _qv_1[0];
p(-pi/4) _qv_1[0];
cx _qv_2[0], _qv_0[0];
cx _qv_2[0], _qv_1[0];
p(pi/16) _qv_0[0];
p(pi/8) _qv_1[0];
h _qv_2[0];
cx _qv_3[0], _qv_0[0];
p(pi/4) _qv_2[0];
cx _qv_3[0], _qv_1[0];
p(-pi/16) _qv_0[0];
p(-pi/8) _qv_1[0];
cx _qv_3[0], _qv_2[0];
cx _qv_3[0], _qv_1[0];
p(-pi/4) _qv_2[0];
cx _qv_3[0], _qv_2[0];
cx _qv_3[0], _qv_0[0];
h _qv_3[0];
cb_15[0] = measure _qv_0[0];
cb_16[0] = measure _qv_1[0];
cb_17[0] = measure _qv_2[0];
cb_18[0] = measure _qv_3[0];

// CHECK-MLIR-LABEL: func.func @main() attributes {qcc.entry_point}
// CHECK-MLIR-NOT:     qref.measure
// CHECK-MLIR:         qref.single rz
// CHECK-MLIR:         qref.pair cx
// CHECK-MLIR:         %[[M0:.*]] = qref.measure z %{{.*}} : !qcc.qubit_ref -> i1
// CHECK-MLIR-NEXT:    %[[M1:.*]] = qref.measure z %{{.*}} : !qcc.qubit_ref -> i1
// CHECK-MLIR-NEXT:    %[[M2:.*]] = qref.measure z %{{.*}} : !qcc.qubit_ref -> i1
// CHECK-MLIR-NEXT:    %[[M3:.*]] = qref.measure z %{{.*}} : !qcc.qubit_ref -> i1
// CHECK-MLIR-NEXT:    qcc.record_int %[[M0]] : i1
// CHECK-MLIR-NEXT:    qcc.record_int %[[M1]] : i1
// CHECK-MLIR-NEXT:    qcc.record_int %[[M2]] : i1
// CHECK-MLIR-NEXT:    qcc.record_int %[[M3]] : i1
// CHECK-MLIR-NEXT:    return

// The output is k = 5 = 0b0101, bit k being record k.
// CHECK-MAGIC-SIM:     PROBABILITY INT 5 1.0
// CHECK-MAGIC-SIM-NOT: PROBABILITY
