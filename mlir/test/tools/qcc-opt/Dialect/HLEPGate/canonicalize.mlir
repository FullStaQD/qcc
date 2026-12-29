// RUN: qcc-opt %s --canonicalize --split-input-file | FileCheck %s

// A gate cancels against its inverse on the same controls and target.
// CHECK-LABEL: func.func @cancel(
// CHECK-SAME:      [[C:%.+]]: !hlep.lin<i1>, [[T:%.+]]: !hlep.lin<i1>)
func.func @cancel(%c : !hlep.lin<i1>, %t : !hlep.lin<i1>) -> (!hlep.lin<i1>, !hlep.lin<i1>) attributes { hlep.halo } {
    %s = hlepgate.single s %t
    %sdg = hlepgate.single sdg %s
    %c1, %x1 = hlepgate.single x %sdg ctrl(%c)
    %c2, %x2 = hlepgate.single x %x1 ctrl(%c1)
    return %c2, %x2 : !hlep.lin<i1>, !hlep.lin<i1>
}
// CHECK-NEXT:    return [[C]], [[T]]

// -----

// A self-inverse pair gate cancels against itself on the same controls and qubits, in the same order.
// CHECK-LABEL: func.func @cancel_pair(
// CHECK-SAME:      [[C:%.+]]: !hlep.lin<i1>, [[A:%.+]]: !hlep.lin<i1>, [[B:%.+]]: !hlep.lin<i1>)
func.func @cancel_pair(%c : !hlep.lin<i1>, %a : !hlep.lin<i1>, %b : !hlep.lin<i1>)
    -> (!hlep.lin<i1>, !hlep.lin<i1>, !hlep.lin<i1>) attributes { hlep.halo } {
    %sx = hlepgate.single sx %a
    %sxdg = hlepgate.single sxdg %sx
    %c1, %a1, %b1 = hlepgate.pair swap %sxdg, %b ctrl(%c)
    %c2, %a2, %b2 = hlepgate.pair swap %a1, %b1 ctrl(%c1)
    %a3, %b3 = hlepgate.pair cx %a2, %b2
    %b4, %a4 = hlepgate.pair cx %b3, %a3
    return %c2, %a4, %b4 : !hlep.lin<i1>, !hlep.lin<i1>, !hlep.lin<i1>
}
// CHECK-NEXT:    [[A3:%.+]], [[B3:%.+]] = hlepgate.pair cx [[A]], [[B]]
// CHECK-NEXT:    [[B4:%.+]], [[A4:%.+]] = hlepgate.pair cx [[B3]], [[A3]]
// CHECK-NEXT:    return [[C]], [[A4]], [[B4]]

// -----

// Gates on different controls do not cancel.
// CHECK-LABEL: func.func @no_cancel(
func.func @no_cancel(%c : !hlep.lin<i1>, %t : !hlep.lin<i1>) -> (!hlep.lin<i1>, !hlep.lin<i1>) attributes { hlep.halo } {
    %x1 = hlepgate.single x %t
    %c2, %x2 = hlepgate.single x %x1 ctrl(%c)
    return %c2, %x2 : !hlep.lin<i1>, !hlep.lin<i1>
}
// CHECK-NEXT:    hlepgate.single x
// CHECK-NEXT:    hlepgate.single x
// CHECK-NEXT:    return

// -----

// Splitting and joining a register undo each other.
// CHECK-LABEL: func.func @rewire(
// CHECK-SAME:      [[REG:%.+]]: !hlep.lin<i2>)
func.func @rewire(%reg : !hlep.lin<i2>) -> !hlep.lin<i2> attributes { hlep.halo } {
    %q:2 = hlepgate.split %reg : !hlep.lin<i2>
    %joined = hlepgate.join %q#0, %q#1 : !hlep.lin<i2>
    %r:2 = hlepgate.split %joined : !hlep.lin<i2>
    %out = hlepgate.join %r#1, %r#0 : !hlep.lin<i2>
    return %out : !hlep.lin<i2>
}
// CHECK-NEXT:    [[Q:%.+]]:2 = hlepgate.split [[REG]]
// CHECK-NEXT:    [[OUT:%.+]] = hlepgate.join [[Q]]#1, [[Q]]#0
// CHECK-NEXT:    return [[OUT]]
