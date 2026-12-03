// RUN: qcc %s -o %t.ll
// RUN: FileCheck %s --check-prefix=CHECK-QIR < %t.ll
// RUN: qir-runner --file %t.ll -s 3 | FileCheck %s --check-prefix=CHECK-SIM

// GENERATED FROM QRISP VERSION 0.9.6

builtin.module @jasp_module {
  func.func public @main(%arg2: !jasp.QuantumState) -> (tensor<i64>, !jasp.QuantumState) {
    %0 = arith.constant dense<3> : tensor<i64>
    %1, %2 = "jasp.create_qubits"(%0, %arg2) : (tensor<i64>, !jasp.QuantumState) -> (!jasp.QubitArray, !jasp.QuantumState)
    %3 = "jasp.get_size"(%1) : (!jasp.QubitArray) -> tensor<i64>
    %4 = arith.constant dense<1> : tensor<i64>
    %5 = arith.constant 1 : i64
    %6 = tensor.extract %3[] : tensor<i64>
    %7 = arith.subi %6, %5 : i64
    %8 = tensor.from_elements %7 : tensor<i64>
    %9 = arith.subi %7, %7 : i64
    %10 = tensor.from_elements %9 : tensor<i64>
    %11, %12, %13, %14 = scf.while (%arg9 = %1, %arg10 = %8, %arg11 = %10, %arg12 = %2) : (!jasp.QubitArray, tensor<i64>, tensor<i64>, !jasp.QuantumState) -> (!jasp.QubitArray, tensor<i64>, tensor<i64>, !jasp.QuantumState) {
      %15 = tensor.extract %arg11[] : tensor<i64>
      %16 = tensor.extract %arg10[] : tensor<i64>
      %17 = arith.cmpi sle, %15, %16 : i64
      scf.condition(%17) %arg9, %arg10, %arg11, %arg12 : !jasp.QubitArray, tensor<i64>, tensor<i64>, !jasp.QuantumState
    } do {
    ^bb0(%arg3: !jasp.QubitArray, %arg4: tensor<i64>, %arg5: tensor<i64>, %arg6: !jasp.QuantumState):
      %18 = "jasp.get_qubit"(%arg3, %arg5) : (!jasp.QubitArray, tensor<i64>) -> !jasp.Qubit
      %19 = "jasp.quantum_gate"(%18, %arg6) {gate_type = "x"} : (!jasp.Qubit, !jasp.QuantumState) -> !jasp.QuantumState
      %20 = arith.constant 1 : i64
      %21 = tensor.extract %arg5[] : tensor<i64>
      %22 = arith.addi %21, %20 : i64
      %23 = tensor.from_elements %22 : tensor<i64>
      %24 = func.call @_jrange_marker(%23, %arg4) : (tensor<i64>, tensor<i64>) -> tensor<i64>
      scf.yield %arg3, %arg4, %24, %19 : !jasp.QubitArray, tensor<i64>, tensor<i64>, !jasp.QuantumState
    }
    %25 = "jasp.reset"(%1, %14) : (!jasp.QubitArray, !jasp.QuantumState) -> !jasp.QuantumState
    %26 = "jasp.get_qubit"(%1, %4) : (!jasp.QubitArray, tensor<i64>) -> !jasp.Qubit
    %27 = "jasp.quantum_gate"(%26, %25) {gate_type = "x"} : (!jasp.Qubit, !jasp.QuantumState) -> !jasp.QuantumState
    %28, %29 = "jasp.measure"(%1, %27) : (!jasp.QubitArray, !jasp.QuantumState) -> (tensor<i64>, !jasp.QuantumState)
    func.return %28, %29 : tensor<i64>, !jasp.QuantumState
  }
  func.func private @_jrange_marker(%arg0: tensor<i64>, %arg1: tensor<i64>) -> (tensor<i64>) {
    func.return %arg0 : tensor<i64>
  }
}

// The gate on the whole variable and its reset become one op per qubit.
// CHECK-QIR:      call void @__quantum__qis__x__body(ptr null)
// CHECK-QIR-NEXT: call void @__quantum__qis__x__body(ptr inttoptr (i64 1 to ptr))
// CHECK-QIR-NEXT: call void @__quantum__qis__x__body(ptr inttoptr (i64 2 to ptr))
// CHECK-QIR-NEXT: call void @__quantum__qis__reset__body(ptr null)
// CHECK-QIR-NEXT: call void @__quantum__qis__reset__body(ptr inttoptr (i64 1 to ptr))
// CHECK-QIR-NEXT: call void @__quantum__qis__reset__body(ptr inttoptr (i64 2 to ptr))
// CHECK-QIR-NEXT: call void @__quantum__qis__x__body(ptr inttoptr (i64 1 to ptr))

// Only qubit 1 is flipped after the reset: always 2 (|010>).
// CHECK-SIM:  OUTPUT      INT     2
// CHECK-SIM:  OUTPUT      INT     2
// CHECK-SIM:  OUTPUT      INT     2
