// RUN: qcc-opt %s | FileCheck %s
// RUN: qcc-opt %s --mlir-print-op-generic | qcc-opt | FileCheck %s

// CHECK-LABEL: module attributes {oq3.version = #oq3.version<3, 1>}
module attributes {oq3.version = #oq3.version<3, 1>} {
  // Global constants.
  // CHECK: oq3.const @n : si32 {
  // CHECK-NEXT: %[[LIT:.*]] = oq3.constant #oq3.int<2> : !oq3.int
  // CHECK-NEXT: %[[TWO:.*]] = oq3.cast %[[LIT]] implicit : !oq3.int -> si32
  // CHECK-NEXT: oq3.yield %[[TWO]] : si32
  oq3.const @n : si32 {
    %lit = oq3.constant #oq3.int<2> : !oq3.int
    %two = oq3.cast %lit implicit : !oq3.int -> si32
    oq3.yield %two : si32
  }
  // CHECK: oq3.const @m : ui8 attributes {oq3.from_include = 0 : i64} {
  oq3.const @m : ui8 attributes {oq3.from_include = 0 : i64} {
    %n = oq3.get_const @n : si32
    %u = oq3.cast %n : si32 -> ui8
    oq3.yield %u : ui8
  }

  func.func private @f()

  // CHECK-LABEL: func.func @main
  func.func @main() attributes {qcc.entry_point} {
    // Pragmas, includes, and global definitions. A global definition is any symbol of the module
    // but the entry function, with its marker in the entry body.
    // CHECK: oq3.pragma "ns.name text"
    oq3.pragma "ns.name text"
    // CHECK: oq3.include "stdgates.inc" id 0
    oq3.include "stdgates.inc" id 0
    // CHECK: oq3.include "other.inc" id 1
    oq3.include "other.inc" id 1
    // CHECK: oq3.defined @f
    oq3.defined @f
    // CHECK: oq3.defined @n
    oq3.defined @n
    // CHECK: oq3.defined @m {oq3.from_include = 0 : i64}
    oq3.defined @m {oq3.from_include = 0 : i64}
    func.call @f() : () -> ()

    // Constants.
    // CHECK: %[[TWO:.*]] = oq3.constant #oq3.int<2> : !oq3.int
    %two = oq3.constant #oq3.int<2> : !oq3.int
    // CHECK: %[[THREE:.*]] = oq3.constant #oq3.int<3> : !oq3.int
    %three = oq3.constant #oq3.int<3> : !oq3.int
    // CHECK: %[[ONE:.*]] = oq3.constant #oq3.int<1> : !oq3.int
    %one = oq3.constant #oq3.int<1> : !oq3.int
    // CHECK: %[[HEX:.*]] = oq3.constant #oq3.int<31> : !oq3.int
    %hex = oq3.constant #oq3.int<31> : !oq3.int
    // CHECK: oq3.constant #oq3.float<"1.5e3"> : !oq3.float
    %float_lit = oq3.constant #oq3.float<"1.5e3"> : !oq3.float
    // CHECK: %[[BITS:.*]] = oq3.constant #oq3.bitstring<"01"> : !oq3.bits<2>
    %bits_lit = oq3.constant #oq3.bitstring<"01"> : !oq3.bits<2>
    // CHECK: oq3.constant true
    %true = oq3.constant true
    // CHECK: %[[FIVE:.*]] = oq3.constant 5 : ui8
    %five = oq3.constant 5 : ui8
    // CHECK: oq3.constant -5 : si8
    %minus_five = oq3.constant -5 : si8
    // CHECK: oq3.constant 1.500000e+00 : f32
    %f32 = oq3.constant 1.5 : f32
    // CHECK: %[[QUARTER:.*]] = oq3.constant #qcc.angle<8, 64> : !qcc.angle<8>
    %quarter = oq3.constant #qcc.angle<8, 64> : !qcc.angle<8>
    // CHECK: %[[PI:.*]] = oq3.math_constant pi : !oq3.float
    %pi = oq3.math_constant pi : !oq3.float
    // CHECK: %[[N:.*]] = oq3.get_const @n : si32
    %n = oq3.get_const @n : si32

    // Classical declarations.
    // CHECK: %[[C:.*]] = oq3.declare "c" [%[[TWO]] : !oq3.int] : !qcc.ref<!oq3.bits<2>>
    %c = oq3.declare "c" [%two : !oq3.int] : !qcc.ref<!oq3.bits<2>>
    // CHECK: %[[D:.*]] = oq3.declare "d" [%[[TWO]] : !oq3.int] = %[[BITS]] : !oq3.bits<2> : !qcc.ref<!oq3.bits<2>>
    %d = oq3.declare "d" [%two : !oq3.int] = %bits_lit : !oq3.bits<2> : !qcc.ref<!oq3.bits<2>>
    // CHECK: oq3.declare input "in" [%[[N]] : si32] : !qcc.ref<!oq3.bits<2>>
    %in = oq3.declare input "in" [%n : si32] : !qcc.ref<!oq3.bits<2>>
    // CHECK: oq3.declare output "out" : !qcc.ref<!oq3.uint>
    %out = oq3.declare output "out" : !qcc.ref<!oq3.uint>
    // CHECK: oq3.declare "s_bool" : !qcc.ref<i1>
    %s_bool = oq3.declare "s_bool" : !qcc.ref<i1>
    // CHECK: oq3.declare "s_angle8" : !qcc.ref<!qcc.angle<8>>
    %s_angle8 = oq3.declare "s_angle8" : !qcc.ref<!qcc.angle<8>>
    // CHECK: oq3.declare "s_angle" : !qcc.ref<!qcc.angle>
    %s_angle = oq3.declare "s_angle" : !qcc.ref<!qcc.angle>
    // CHECK: oq3.declare "s_uint16" : !qcc.ref<ui16>
    %s_uint16 = oq3.declare "s_uint16" : !qcc.ref<ui16>
    // CHECK: oq3.declare "s_f128" : !qcc.ref<f128>
    %s_f128 = oq3.declare "s_f128" : !qcc.ref<f128>
    // CHECK: %[[A:.*]] = oq3.declare "a" : !qcc.ref<si32>
    %a = oq3.declare "a" : !qcc.ref<si32>
    // CHECK: %[[BITS8:.*]] = oq3.declare "bits8" : !qcc.ref<!oq3.bits<8>>
    %bits8 = oq3.declare "bits8" : !qcc.ref<!oq3.bits<8>>

    // Unary and binary operators and casts.
    // CHECK: %[[NEG:.*]] = oq3.unary neg %[[PI]] : !oq3.float
    %neg = oq3.unary neg %pi : !oq3.float
    // CHECK: %[[NEG_TWO:.*]] = oq3.unary neg %[[TWO]] : !oq3.int
    %neg_two = oq3.unary neg %two : !oq3.int
    // CHECK: %[[HEX_F:.*]] = oq3.cast %[[HEX]] implicit : !oq3.int -> !oq3.float
    %hex_f = oq3.cast %hex implicit : !oq3.int -> !oq3.float
    // CHECK: %[[SUM:.*]] = oq3.binary add %[[HEX_F]], %[[NEG]] : !oq3.float
    %sum = oq3.binary add %hex_f, %neg : !oq3.float
    // CHECK: %[[THETA:.*]] = oq3.cast %[[SUM]] implicit : !oq3.float -> !qcc.angle
    %theta = oq3.cast %sum implicit : !oq3.float -> !qcc.angle
    // CHECK: oq3.binary div %[[THETA]], %[[TWO]] : (!qcc.angle, !oq3.int) -> !qcc.angle
    %half = oq3.binary div %theta, %two : (!qcc.angle, !oq3.int) -> !qcc.angle
    // CHECK: %[[X:.*]] = qcc.ref.load %[[A]] : !qcc.ref<si32>
    %x = qcc.ref.load %a : !qcc.ref<si32>
    // CHECK: %[[Y:.*]] = qcc.ref.load %[[A]] : !qcc.ref<si32>
    %y = qcc.ref.load %a : !qcc.ref<si32>
    // CHECK: %[[MOD:.*]] = oq3.binary mod %[[X]], %[[Y]] : si32
    %mod = oq3.binary mod %x, %y : si32
    // CHECK: oq3.binary pow %[[X]], %[[Y]] : si32
    %pow = oq3.binary pow %x, %y : si32
    // CHECK: oq3.binary shl %[[X]], %[[Y]] : si32
    %shl = oq3.binary shl %x, %y : (si32, si32) -> si32
    // CHECK: oq3.binary xor %[[X]], %[[Y]] : si32
    %xor = oq3.binary xor %x, %y : si32
    // CHECK: %[[LESS:.*]] = oq3.binary lt %[[X]], %[[Y]] : (si32, si32) -> i1
    %less = oq3.binary lt %x, %y : (si32, si32) -> i1
    // CHECK: %[[NOT:.*]] = oq3.unary lognot %[[LESS]] : i1
    %not = oq3.unary lognot %less : i1
    // CHECK: oq3.binary land %[[LESS]], %[[NOT]] : i1
    %and = oq3.binary land %less, %not : i1
    // CHECK: oq3.unary bitnot %[[X]] : si32
    %bitnot = oq3.unary bitnot %x : si32
    // CHECK: %[[XF:.*]] = oq3.cast %[[X]] : si32 -> !oq3.float
    %xf = oq3.cast %x : si32 -> !oq3.float
    // CHECK: oq3.builtin_call sin(%[[XF]] : !oq3.float) : !oq3.float
    %sin = oq3.builtin_call sin(%xf : !oq3.float) : !oq3.float
    // CHECK: oq3.builtin_call mod(%[[X]], %[[Y]] : si32, si32) : si32
    %mod_call = oq3.builtin_call mod(%x, %y : si32, si32) : si32
    // CHECK: oq3.builtin_call pow(%[[XF]], %[[XF]] : !oq3.float, !oq3.float) : !oq3.float
    %pow_call = oq3.builtin_call pow(%xf, %xf : !oq3.float, !oq3.float) : !oq3.float
    // A sized angle is scaled by an unsigned integer of its size, and has bitwise operators.
    // CHECK: oq3.binary mul %[[QUARTER]], %[[FIVE]] : (!qcc.angle<8>, ui8) -> !qcc.angle<8>
    %scaled = oq3.binary mul %quarter, %five : (!qcc.angle<8>, ui8) -> !qcc.angle<8>
    // CHECK: oq3.binary shl %[[QUARTER]], %[[ONE]] : (!qcc.angle<8>, !oq3.int) -> !qcc.angle<8>
    %angle_shl = oq3.binary shl %quarter, %one : (!qcc.angle<8>, !oq3.int) -> !qcc.angle<8>
    // CHECK: oq3.unary bitnot %[[QUARTER]] : !qcc.angle<8>
    %angle_bitnot = oq3.unary bitnot %quarter : !qcc.angle<8>

    // Statements on classical values.
    // CHECK: oq3.compound_assign add %[[A]], %[[X]] : !qcc.ref<si32>, si32
    oq3.compound_assign add %a, %x : !qcc.ref<si32>, si32
    // CHECK: oq3.compound_assign shr %[[A]], %[[ONE]] : !qcc.ref<si32>, !oq3.int
    oq3.compound_assign shr %a, %one : !qcc.ref<si32>, !oq3.int
    // CHECK: oq3.discard %[[MOD]] : si32
    oq3.discard %mod : si32

    // Ranges, sets, and classical indexing.
    // CHECK: %[[B8:.*]] = qcc.ref.load %[[BITS8]] : !qcc.ref<!oq3.bits<8>>
    %b8 = qcc.ref.load %bits8 : !qcc.ref<!oq3.bits<8>>
    // CHECK: oq3.index %[[B8]][%[[TWO]]] : !oq3.bits<8>, !oq3.int -> !oq3.bit
    %bit = oq3.index %b8[%two] : !oq3.bits<8>, !oq3.int -> !oq3.bit
    // CHECK: %[[RANGE:.*]] = oq3.range start %[[TWO]] : !oq3.int stop %[[THREE]] : !oq3.int
    %range = oq3.range start %two : !oq3.int stop %three : !oq3.int
    // CHECK: oq3.range start %[[TWO]] : !oq3.int step %[[ONE]] : !oq3.int stop %[[THREE]] : !oq3.int
    %stepped = oq3.range start %two : !oq3.int step %one : !oq3.int stop %three : !oq3.int
    // CHECK: oq3.range stop %[[THREE]] : !oq3.int
    %open = oq3.range stop %three : !oq3.int
    // CHECK: oq3.range{{$}}
    %all = oq3.range
    // CHECK: oq3.index %[[B8]][%[[RANGE]]] : !oq3.bits<8>, !oq3.range -> !oq3.bits<2>
    %slice = oq3.index %b8[%range] : !oq3.bits<8>, !oq3.range -> !oq3.bits<2>
    // CHECK: %[[SET:.*]] = oq3.set %[[TWO]], %[[THREE]] : !oq3.int, !oq3.int
    %set = oq3.set %two, %three : !oq3.int, !oq3.int
    // CHECK: oq3.subref %[[BITS8]][%[[SET]]] : !qcc.ref<!oq3.bits<8>>, !oq3.set -> !qcc.ref<!oq3.bits<2>>
    %part = oq3.subref %bits8[%set] : !qcc.ref<!oq3.bits<8>>, !oq3.set -> !qcc.ref<!oq3.bits<2>>
    // A value may select a bit twice (a reference may not).
    // CHECK: %[[TWICE:.*]] = oq3.set %[[TWO]], %[[TWO]] : !oq3.int, !oq3.int
    %twice = oq3.set %two, %two : !oq3.int, !oq3.int
    // CHECK: oq3.index %[[B8]][%[[TWICE]]] : !oq3.bits<8>, !oq3.set -> !oq3.bits<2>
    %repeated = oq3.index %b8[%twice] : !oq3.bits<8>, !oq3.set -> !oq3.bits<2>
    // The verifier counts the positions of a range without listing them.
    // CHECK: %[[HUGE:.*]] = oq3.declare "huge" : !qcc.ref<!oq3.bits<1000000000>>
    %huge = oq3.declare "huge" : !qcc.ref<!oq3.bits<1000000000>>
    // CHECK: oq3.subref %[[HUGE]][%[[STEPPED_ALL:.*]]] : !qcc.ref<!oq3.bits<1000000000>>, !oq3.range -> !qcc.ref<!oq3.bits<500000000>>
    %every_other = oq3.range step %two : !oq3.int
    %evens = oq3.subref %huge[%every_other] : !qcc.ref<!oq3.bits<1000000000>>, !oq3.range -> !qcc.ref<!oq3.bits<500000000>>
    // The bits of a sized integer.
    // CHECK: oq3.index %[[X]][%[[TWO]]] : si32, !oq3.int -> !oq3.bit
    %int_bit = oq3.index %x[%two] : si32, !oq3.int -> !oq3.bit

    // Qubit declarations. Negative indices count from the end.
    // CHECK: oq3.qubit_decl "o" {oq3.from_include = 1 : i64} : !qcc.qubit_ref
    %o = oq3.qubit_decl "o" {oq3.from_include = 1 : i64} : !qcc.qubit_ref
    // CHECK: %[[Q:.*]] = oq3.qubit_decl "q" [%[[TWO]] : !oq3.int] : !oq3.qreg<2>
    %q = oq3.qubit_decl "q" [%two : !oq3.int] : !oq3.qreg<2>
    // CHECK: %[[R:.*]] = oq3.qubit_decl "r" : !qcc.qubit_ref
    %r = oq3.qubit_decl "r" : !qcc.qubit_ref
    // CHECK: %[[P:.*]] = oq3.physical_qubit 3 : !qcc.qubit_ref
    %p = oq3.physical_qubit 3 : !qcc.qubit_ref
    // CHECK: %[[Q1:.*]] = oq3.qubit_index %[[Q]][%[[NEG_TWO]]] : !oq3.qreg<2>, !oq3.int
    %q1 = oq3.qubit_index %q[%neg_two] : !oq3.qreg<2>, !oq3.int

    // Gates, reset, and barriers.
    // CHECK: oq3.gate_call @rx(%[[THETA]] : !qcc.angle) [%[[Q]] : !oq3.qreg<2>] {oq3.annotations = [#oq3.annotation<"ns.a", "">, #oq3.annotation<"ns.b", "x y">]}
    oq3.gate_call @rx(%theta : !qcc.angle) [%q : !oq3.qreg<2>] {oq3.annotations = [#oq3.annotation<"ns.a", "">, #oq3.annotation<"ns.b", "x y">]}
    // CHECK: oq3.gate_call @cx [%[[R]], %[[P]] : !qcc.qubit_ref, !qcc.qubit_ref]
    oq3.gate_call @cx [%r, %p : !qcc.qubit_ref, !qcc.qubit_ref]
    // CHECK: oq3.gate_call @gphase(%[[THETA]] : !qcc.angle){{$}}
    oq3.gate_call @gphase(%theta : !qcc.angle)
    // CHECK: oq3.reset %[[Q]] : !oq3.qreg<2>
    oq3.reset %q : !oq3.qreg<2>
    // CHECK: oq3.barrier [%[[Q]], %[[R]] : !oq3.qreg<2>, !qcc.qubit_ref]
    oq3.barrier [%q, %r : !oq3.qreg<2>, !qcc.qubit_ref]
    // CHECK: oq3.barrier{{$}}
    oq3.barrier
    // CHECK: oq3.barrier [%[[O:.*]] : !qcc.qubit_ref]
    oq3.barrier [%o : !qcc.qubit_ref]

    // Measurement and stores.
    // CHECK: %[[M:.*]] = oq3.measure %[[Q]] : !oq3.qreg<2> -> !oq3.bits<2>
    %m = oq3.measure %q : !oq3.qreg<2> -> !oq3.bits<2>
    // CHECK: qcc.ref.store %[[M]], %[[C]] : !qcc.ref<!oq3.bits<2>>
    qcc.ref.store %m, %c : !qcc.ref<!oq3.bits<2>>
    // CHECK: %[[C0:.*]] = oq3.subref %[[C]][%[[NEG_TWO]]] : !qcc.ref<!oq3.bits<2>>, !oq3.int -> !qcc.ref<!oq3.bit>
    %c0 = oq3.subref %c[%neg_two] : !qcc.ref<!oq3.bits<2>>, !oq3.int -> !qcc.ref<!oq3.bit>
    // CHECK: %[[M1:.*]] = oq3.measure %[[Q1]] : !qcc.qubit_ref -> !oq3.bit
    %m1 = oq3.measure %q1 : !qcc.qubit_ref -> !oq3.bit
    // CHECK: qcc.ref.store %[[M1]], %[[C0]] : !qcc.ref<!oq3.bit>
    qcc.ref.store %m1, %c0 : !qcc.ref<!oq3.bit>
    // CHECK: %[[LOADED:.*]] = qcc.ref.load %[[D]] : !qcc.ref<!oq3.bits<2>>
    %loaded = qcc.ref.load %d : !qcc.ref<!oq3.bits<2>>
    // CHECK: qcc.ref.store %[[LOADED]], %[[C]] : !qcc.ref<!oq3.bits<2>>
    qcc.ref.store %loaded, %c : !qcc.ref<!oq3.bits<2>>
    return
  }
}
