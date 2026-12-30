// RUN: qcc-opt %s --canonicalize --split-input-file | FileCheck %s

// Gates do not cancel against their inverse.
// CHECK-LABEL: func.func @keep_inverse_gates(
func.func @keep_inverse_gates(%a : !hlep.lin<i1>, %b : !hlep.lin<i1>) -> (!hlep.lin<i1>, !hlep.lin<i1>) attributes { hlep.halo } {
    %a1 = hlepgate.single s %a
    %a2 = hlepgate.single sdg %a1
    %a3, %b1 = hlepgate.pair cx %a2, %b
    %a4, %b2 = hlepgate.pair cx %a3, %b1
    return %a4, %b2 : !hlep.lin<i1>, !hlep.lin<i1>
}
// CHECK-NEXT:    hlepgate.single s
// CHECK-NEXT:    hlepgate.single sdg
// CHECK-NEXT:    hlepgate.pair cx
// CHECK-NEXT:    hlepgate.pair cx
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
