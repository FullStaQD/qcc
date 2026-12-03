// RUN: qcc %s --oq3-auto-output --target=none --compile-to=mlir | FileCheck %s --check-prefix=CHECK-MLIR
// RUN: qcc %s --oq3-auto-output -o %t.ll
// RUN: FileCheck %s --check-prefix=CHECK-QIR < %t.ll
// RUN: qir-runner --file %t.ll -s 5 | FileCheck %s --check-prefix=CHECK-QIR-SIM
// RUN: qcc %s --oq3-auto-output --quantum-device=magic \
// RUN:   --device-description=%S/../qrisp-integration/magic/Inputs/device-2x3.mlir --compile-to=custom-magic -o %t.txt
// RUN: magic-runner --file %t.txt --device %S/../qrisp-integration/magic/Inputs/device-2x3.mlir -s 5 \
// RUN:   | FileCheck %s --check-prefix=CHECK-MAGIC-SIM

// TODO: Declare `output bit[2] c;` and drop `--oq3-auto-output` once the importer parses outputs.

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
// CHECK-MLIR-NEXT:    %[[M0:.*]] = qref.measure z %[[Q0]] : !qcc.qubit_ref -> i1
// CHECK-MLIR-NEXT:    %[[M1:.*]] = qref.measure z %[[Q1]] : !qcc.qubit_ref -> i1
// CHECK-MLIR-NEXT:    qcc.record_int %[[M0]] : i1
// CHECK-MLIR-NEXT:    qcc.record_int %[[M1]] : i1
// CHECK-MLIR-NEXT:    return
// CHECK-MLIR-NOT:   memref

// CHECK-QIR-LABEL: define void @main()
// CHECK-QIR-NEXT:    call void @__quantum__rt__initialize(ptr null)
// CHECK-QIR-NEXT:    call void @__quantum__qis__h__body(ptr null)
// CHECK-QIR-NEXT:    call void @__quantum__qis__cx__body(ptr null, ptr inttoptr (i64 1 to ptr))
// CHECK-QIR-NEXT:    call void @__quantum__qis__mz__body(ptr null, ptr null)
// CHECK-QIR-NEXT:    %[[R0:.*]] = call i1 @__quantum__rt__read_result(ptr null)
// CHECK-QIR-NEXT:    call void @__quantum__qis__mz__body(ptr inttoptr (i64 1 to ptr), ptr inttoptr (i64 1 to ptr))
// CHECK-QIR-NEXT:    %[[R1:.*]] = call i1 @__quantum__rt__read_result(ptr inttoptr (i64 1 to ptr))
// CHECK-QIR-NEXT:    call void @__quantum__rt__tuple_record_output(i64 2, ptr @.qir_dummy_label)
// CHECK-QIR-NEXT:    call void @__quantum__rt__bool_record_output(i1 %[[R0]], ptr @.qir_dummy_label)
// CHECK-QIR-NEXT:    call void @__quantum__rt__bool_record_output(i1 %[[R1]], ptr @.qir_dummy_label)
// CHECK-QIR-NEXT:    ret void

// Both bits are always equal.
// CHECK-QIR-SIM-COUNT-5: OUTPUT TUPLE 2 dummy_label{{[[:space:]]+}}OUTPUT BOOL [[B:true|false]] dummy_label{{[[:space:]]+}}OUTPUT BOOL [[B]] dummy_label

// The MAGIC runner packs the recorded bits into one integer, bit k being record k.
// CHECK-MAGIC-SIM-COUNT-5: OUTPUT INT {{[03]$}}
