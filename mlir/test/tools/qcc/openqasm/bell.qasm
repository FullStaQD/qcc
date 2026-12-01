// RUN: qcc %s --target=none --compile-to=mlir | FileCheck %s --check-prefix=CHECK-MLIR
// RUN: qcc %s | FileCheck %s --check-prefix=CHECK-QIR

// TODO: The measured bits are not recorded as outputs yet, so the simulator has nothing to check.

OPENQASM 3.0;
include "stdgates.inc";
bit[2] c;
h $0;
cx $0, $1;
c[0] = measure $0;
c[1] = measure $1;

// CHECK-MLIR-LABEL: func.func @main() attributes {qcc.entry_point}
// CHECK-MLIR-NEXT:    %[[Q0:.*]] = qcc.static_ref [0] : !qcc.qubit_ref
// CHECK-MLIR-NEXT:    qref.single h %[[Q0]] : !qcc.qubit_ref
// CHECK-MLIR-NEXT:    %[[Q1:.*]] = qcc.static_ref [1] : !qcc.qubit_ref
// CHECK-MLIR-NEXT:    qref.pair cx %[[Q0]], %[[Q1]] : !qcc.qubit_ref
// CHECK-MLIR-NEXT:    qref.measure z %[[Q0]] : !qcc.qubit_ref -> i1
// CHECK-MLIR-NEXT:    qref.measure z %[[Q1]] : !qcc.qubit_ref -> i1
// CHECK-MLIR-NEXT:    return
// CHECK-MLIR-NOT:   memref

// CHECK-QIR-LABEL: define void @main()
// CHECK-QIR-NEXT:    call void @__quantum__rt__initialize(ptr null)
// CHECK-QIR-NEXT:    call void @__quantum__qis__h__body(ptr null)
// CHECK-QIR-NEXT:    call void @__quantum__qis__cx__body(ptr null, ptr inttoptr (i64 1 to ptr))
// CHECK-QIR-NEXT:    call void @__quantum__qis__mz__body(ptr null, ptr null)
// CHECK-QIR:         call void @__quantum__qis__mz__body(ptr inttoptr (i64 1 to ptr), ptr inttoptr (i64 1 to ptr))
// CHECK-QIR:         ret void
