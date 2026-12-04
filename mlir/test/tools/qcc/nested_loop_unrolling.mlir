// RUN: qcc %s | FileCheck %s

// `qcc.alloc` is one-dimensional, so the loops index a flattened 2x2x2 array.
func.func @main() {
  %qubits = qcc.alloc : tensor<8x!qcc.qubit_ref>
  affine.for %i = 0 to 2 {
    affine.for %j = 0 to 2 {
      affine.for %k = 0 to 2 {
          %index = affine.apply affine_map<(i, j, k) -> (i * 4 + j * 2 + k)>(%i, %j, %k)
          %qubit = tensor.extract %qubits[%index] : tensor<8x!qcc.qubit_ref>
          qref.single h %qubit : !qcc.qubit_ref
      }
    }
  }
  return
}

// CHECK-LABEL: define void @main()
// Each of the 8 qubits once, in loop order:
// CHECK:      call void @__quantum__qis__h__body(ptr null)
// CHECK-NEXT: call void @__quantum__qis__h__body(ptr inttoptr (i64 1 to ptr))
// CHECK-NEXT: call void @__quantum__qis__h__body(ptr inttoptr (i64 2 to ptr))
// CHECK-NEXT: call void @__quantum__qis__h__body(ptr inttoptr (i64 3 to ptr))
// CHECK-NEXT: call void @__quantum__qis__h__body(ptr inttoptr (i64 4 to ptr))
// CHECK-NEXT: call void @__quantum__qis__h__body(ptr inttoptr (i64 5 to ptr))
// CHECK-NEXT: call void @__quantum__qis__h__body(ptr inttoptr (i64 6 to ptr))
// CHECK-NEXT: call void @__quantum__qis__h__body(ptr inttoptr (i64 7 to ptr))
// CHECK-NEXT: ret void
