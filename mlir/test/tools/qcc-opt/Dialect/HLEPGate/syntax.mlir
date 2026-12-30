// RUN: qcc-opt %s | qcc-opt | FileCheck %s


// CHECK-LABEL: func.func @all_ops(
// CHECK-SAME:      [[REG:%.+]]: !hlep.lin<i2>, [[ANGLE:%.+]]: f64)
func.func @all_ops(%reg : !hlep.lin<i2>, %angle : f64) -> (!hlep.lin<i2>, i1) attributes { hlep.halo } {
    %q:2 = hlepgate.split %reg : !hlep.lin<i2>
    // CHECK-NEXT:    [[Q:%.+]]:2 = hlepgate.split [[REG]] : !hlep.lin<i2>
    %a = hlepgate.alloc
    // CHECK-NEXT:    [[A:%.+]] = hlepgate.alloc
    %h = hlepgate.single h %a
    // CHECK-NEXT:    [[H:%.+]] = hlepgate.single h [[A]]
    %u = hlepgate.single u_zxz(%angle, %angle, %angle) %h
    // CHECK-NEXT:    [[U:%.+]] = hlepgate.single u_zxz([[ANGLE]], [[ANGLE]], [[ANGLE]]) [[H]]
    %p = hlepgate.ext p(%angle) %u
    // CHECK-NEXT:    [[P:%.+]] = hlepgate.ext p([[ANGLE]]) [[U]]
    %c:2, %t = hlepgate.single x %q#1 ctrl(%q#0, %p)
    // CHECK-NEXT:    [[C:%.+]]:2, [[T:%.+]] = hlepgate.single x [[Q]]#1 ctrl([[Q]]#0, [[P]])
    %l, %r = hlepgate.pair rzz(%angle) %c#0, %c#1
    // CHECK-NEXT:    [[L:%.+]], [[R:%.+]] = hlepgate.pair rzz([[ANGLE]]) [[C]]#0, [[C]]#1
    %c2, %l2, %r2 = hlepgate.pair swap %l, %r ctrl(%t)
    // CHECK-NEXT:    [[C2:%.+]], [[L2:%.+]], [[R2:%.+]] = hlepgate.pair swap [[L]], [[R]] ctrl([[T]])
    %c3, %t3 = hlepgate.ext p(%angle) %c2 ctrl(%l2)
    // CHECK-NEXT:    [[C3:%.+]], [[T3:%.+]] = hlepgate.ext p([[ANGLE]]) [[C2]] ctrl([[L2]])
    %m, %bit = hlepgate.measure %r2
    // CHECK-NEXT:    [[M:%.+]], [[BIT:%.+]] = hlepgate.measure [[R2]]
    hlepgate.sink %m
    // CHECK-NEXT:    hlepgate.sink [[M]]
    %out = hlepgate.join %c3, %t3 : !hlep.lin<i2>
    // CHECK-NEXT:    [[OUT:%.+]] = hlepgate.join [[C3]], [[T3]] : !hlep.lin<i2>
    return %out, %bit : !hlep.lin<i2>, i1
    // CHECK-NEXT:    return [[OUT]], [[BIT]]
}
