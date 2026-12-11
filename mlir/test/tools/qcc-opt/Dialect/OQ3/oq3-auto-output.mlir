// RUN: qcc-opt %s --oq3-auto-output --split-input-file --verify-diagnostics | FileCheck %s

// A variable of the entry function becomes an output.

// CHECK-LABEL: func.func @bit
module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @bit() attributes {qcc.entry_point} {
    %c = oq3.declare "c" : !qcc.ref<!oq3.bit>
    return
  }
}
// CHECK:      oq3.declare output "c" : !qcc.ref<!oq3.bit>
// CHECK-NEXT: return

// -----

// A register keeps its designator.

// CHECK-LABEL: func.func @register
module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @register() attributes {qcc.entry_point} {
    %size = oq3.constant #oq3.int<2> : !oq3.int
    %c = oq3.declare "c" [%size : !oq3.int] : !qcc.ref<!oq3.bits<2>>
    return
  }
}
// CHECK:      %[[SIZE:.*]] = oq3.constant #oq3.int<2> : !oq3.int
// CHECK-NEXT: oq3.declare output "c" [%[[SIZE]] : !oq3.int] : !qcc.ref<!oq3.bits<2>>
// CHECK-NEXT: return

// -----

// An initial value becomes a store right after the declaration.

// CHECK-LABEL: func.func @initial_value
module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @initial_value() attributes {qcc.entry_point} {
    %size = oq3.constant #oq3.int<2> : !oq3.int
    %bits = oq3.constant #oq3.bitstring<"01"> : !oq3.bits<2>
    %c = oq3.declare "c" [%size : !oq3.int] = %bits : !oq3.bits<2> : !qcc.ref<!oq3.bits<2>>
    return
  }
}
// CHECK:      %[[SIZE:.*]] = oq3.constant #oq3.int<2> : !oq3.int
// CHECK-NEXT: %[[BITS:.*]] = oq3.constant #oq3.bitstring<"01"> : !oq3.bits<2>
// CHECK-NEXT: %[[C:.*]] = oq3.declare output "c" [%[[SIZE]] : !oq3.int] : !qcc.ref<!oq3.bits<2>>
// CHECK-NEXT: qcc.ref.store %[[BITS]], %[[C]] : !qcc.ref<!oq3.bits<2>>
// CHECK-NEXT: return

// -----

// Declarations stay in their order, so the outputs are recorded in declaration order.

// CHECK-LABEL: func.func @order
module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @order() attributes {qcc.entry_point} {
    %b = oq3.declare "b" : !qcc.ref<!oq3.bit>
    %a = oq3.declare "a" : !qcc.ref<!oq3.bit>
    %c = oq3.declare "c" : !qcc.ref<!oq3.bit>
    return
  }
}
// CHECK:      oq3.declare output "b" : !qcc.ref<!oq3.bit>
// CHECK-NEXT: oq3.declare output "a" : !qcc.ref<!oq3.bit>
// CHECK-NEXT: oq3.declare output "c" : !qcc.ref<!oq3.bit>
// CHECK-NEXT: return

// -----

// Even when the program already declares outputs, every other variable still becomes an output.

// CHECK-LABEL: func.func @mixed
module attributes {oq3.version = #oq3.version<3, 1>} {
  // expected-warning @below {{already declares outputs}}
  func.func @mixed() attributes {qcc.entry_point} {
    %c = oq3.declare "c" : !qcc.ref<!oq3.bit>
    // expected-note @below {{output 'o' is declared here}}
    %o = oq3.declare output "o" : !qcc.ref<!oq3.bit>
    return
  }
}
// CHECK:      oq3.declare output "c" : !qcc.ref<!oq3.bit>
// CHECK-NEXT: oq3.declare output "o" : !qcc.ref<!oq3.bit>
// CHECK-NEXT: return

// -----

// A function other than the entry function is left alone.

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    oq3.defined @helper
    return
  }
  // CHECK-LABEL: func.func @helper
  func.func @helper() {
    %c = oq3.declare "c" : !qcc.ref<!oq3.bit>
    return
  }
  // CHECK: oq3.declare "c" : !qcc.ref<!oq3.bit>
}

// -----

// A variable in a nested scope of the entry function is left alone, since an output must be global.

// CHECK-LABEL: func.func @nested
module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @nested() attributes {qcc.entry_point} {
    %true = arith.constant true
    scf.if %true {
      %c = oq3.declare "c" : !qcc.ref<!oq3.bit>
    }
    return
  }
}
// CHECK: scf.if
// CHECK-NEXT: oq3.declare "c" : !qcc.ref<!oq3.bit>
