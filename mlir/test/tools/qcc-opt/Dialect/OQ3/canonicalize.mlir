// RUN: qcc-opt %s --split-input-file --canonicalize | FileCheck %s

// Unused expressions are removed, including chains where each is only used by
// the next unused one. The declaration they read from stays.
module attributes {oq3.version = #oq3.version<3, 1>} {
  // CHECK-LABEL: func.func @main
  func.func @main() attributes {qcc.entry_point} {
    // CHECK:       oq3.declare "a"
    %a = oq3.declare "a" : !qcc.ref<si32>
    // CHECK-NOT:   qcc.ref.load
    // CHECK-NOT:   oq3.binary
    // CHECK-NOT:   oq3.cast
    // CHECK-NOT:   oq3.builtin_call
    // CHECK-NOT:   oq3.constant
    // CHECK-NOT:   oq3.math_constant
    %x = qcc.ref.load %a : !qcc.ref<si32>
    %pow = oq3.binary pow %x, %x : si32
    %float = oq3.cast %x : si32 -> !oq3.float
    %sin = oq3.builtin_call sin(%float : !oq3.float) : !oq3.float
    %two = oq3.constant #oq3.int<2> : !oq3.int
    %pi = oq3.math_constant pi : !oq3.float
    // CHECK:       return
    return
  }
}

// -----

// Statements survive, and so do the expressions they use.
module attributes {oq3.version = #oq3.version<3, 1>} {
  // CHECK-LABEL: func.func @main
  func.func @main() attributes {qcc.entry_point} {
    oq3.pragma "ns.name text"
    oq3.include "stdgates.inc" id 0
    %two = oq3.constant #oq3.int<2> : !oq3.int
    %q = oq3.qubit_decl "q" [%two : !oq3.int] : !oq3.qreg<2>
    %a = oq3.declare "a" : !qcc.ref<si32>
    %x = qcc.ref.load %a : !qcc.ref<si32>
    %sum = oq3.binary add %x, %x : si32
    oq3.discard %sum : si32
    %one = oq3.constant #oq3.int<1> : !oq3.int
    oq3.compound_assign shl %a, %one : !qcc.ref<si32>, !oq3.int
    %pi = oq3.math_constant pi : !oq3.float
    %theta = oq3.cast %pi implicit : !oq3.float -> !qcc.angle
    oq3.gate_call @rx(%theta : !qcc.angle) [%q : !oq3.qreg<2>]
    oq3.barrier [%q : !oq3.qreg<2>]
    return
  }
}
// CHECK:       oq3.pragma "ns.name text"
// CHECK-NEXT:  oq3.include "stdgates.inc" id 0
// CHECK:       oq3.qubit_decl "q"
// CHECK:       %[[A:.*]] = oq3.declare "a"
// CHECK:       %[[X:.*]] = qcc.ref.load %[[A]]
// CHECK:       %[[SUM:.*]] = oq3.binary add %[[X]], %[[X]]
// CHECK:       oq3.discard %[[SUM]]
// CHECK:       %[[ONE:.*]] = oq3.constant #oq3.int<1>
// CHECK:       oq3.compound_assign shl %[[A]], %[[ONE]]
// CHECK:       oq3.math_constant pi
// CHECK:       oq3.cast
// CHECK:       oq3.gate_call @rx
// CHECK:       oq3.barrier
