// RUN: qcc --target=hisepq --compile-to=native %s | FileCheck %s

/// Prepare GHZ state without control flow.
func.func @main() attributes { qcc.entry_point } {
    %0 = qcc.static_ref [0] : !qcc.qubit_ref
    %1 = qcc.static_ref [1] : !qcc.qubit_ref
    %2 = qcc.static_ref [2] : !qcc.qubit_ref

    qref.single h %0 : !qcc.qubit_ref

    qref.pair cx %0, %1 : !qcc.qubit_ref
    qref.pair cx %1, %2 : !qcc.qubit_ref

    %m0 = qref.measure z %0 : !qcc.qubit_ref -> i1
    %m1 = qref.measure z %1 : !qcc.qubit_ref -> i1
    %m2 = qref.measure z %2 : !qcc.qubit_ref -> i1

    %a = arith.constant 42 : i64

    qcc.record_int %a : i64
    qcc.record_int %m0 : i1
    qcc.record_int %m1 : i1
    qcc.record_int %m2 : i1

    return
}

// Record that we need the HiSEP-Q vendor extension (RISC-V).
// CHECK:      .attribute 5, "{{.*}}_xqv0p1"

// CHECK:      main:

// One qubit index per vector; at the default VLEN of 64 they fit the narrowest register group, `vector<[2]xi8>`,
// i.e. LMUL 1/4.
// CHECK:         vsetivli zero, 1, e8, mf4, ta, ma
// CHECK:         vmv.s.x  [[V1:v[0-9]+]], zero
// CHECK:         qv.h     [[V1]], zero, 0
// CHECK:         vmv.v.i  [[V2:v[0-9]+]], 1
// CHECK:         qv.cx    [[V1]], [[V2]], 0
// CHECK:         vmv.v.i  [[V3:v[0-9]+]], 2
// CHECK:         qv.cx    [[V2]], [[V3]], 0
// CHECK:         qv.mz    [[V1]], zero, 0

// CHECK:         vsetivli zero, 2, e8, mf4, ta, ma
// CHECK:         qv.mz    {{v[0-9]+}}, zero, 0
// CHECK:         ret

// Two preconditions that the linker script hisepq.ld depends on silently.
// CHECK:      .section .text._start,"ax",@progbits
// CHECK:      .globl  _start

// CHECK:      _start:
// CHECK-NEXT:    lui     [[R1:a[0-9]+]], %hi(__stack_top)
// CHECK-NEXT:    addi    [[R1]], [[R1]], %lo(__stack_top)
// CHECK-NEXT:    lui     [[R2:a[0-9]+]], %hi(main)
// CHECK-NEXT:    addi    [[R2]], [[R2]], %lo(main)
// CHECK:         mv      sp, [[R1]]
// CHECK:         jalr    [[R2]]
// Infinite loop:
// CHECK:         [[LOOP:\.Ltmp[0-9]+]]:
// CHECK:         j     [[LOOP]]
