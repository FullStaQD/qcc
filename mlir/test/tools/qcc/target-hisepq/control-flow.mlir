// RUN: qcc --target=hisepq --compile-to=native %s | FileCheck %s

// Exercising control flow constructs
func.func @main() attributes { qcc.entry_point } {
    %1 = qcc.static_ref [1] : !qcc.qubit_ref
    qref.single h %1 : !qcc.qubit_ref

    %m1 = qref.measure z %1 : !qcc.qubit_ref -> i1
    scf.if %m1 {
        qref.single x %1 : !qcc.qubit_ref
    }

    %m2 = qref.measure z %1 : !qcc.qubit_ref -> i1
    qcc.record_int %m2 : i1
    return
}

// CHECK-LABEL: main:
// CHECK:           vsetivli    zero, 1, e8, mf4, ta, ma
// CHECK:           vmv.v.i    [[V1:v[0-9]+]], 1
// CHECK:           qv.h    [[V1]], zero, 0
// The outcome is read from `qv.mres`.
// CHECK-NEXT:      qv.mz   [[V1]], {{.*}}, 0
// CHECK-NEXT:      csrr    [[R:a[0-9]+]], qv.mres
// CHECK-NEXT:      andi    [[R]], [[R]], 1
// CHECK-NEXT:      beqz    [[R]], [[JOIN:\.L[a-zA-Z0-9_]+]]
// CHECK-NEXT:      qv.x    [[V1]], zero, 0
// CHECK-NEXT:  [[JOIN]]:
// CHECK-NEXT:      qv.mz   [[V1]], {{.*}}, 0
// CHECK-NEXT:      csrr    {{[a-z0-9]+}}, qv.mres
// CHECK:           ret
