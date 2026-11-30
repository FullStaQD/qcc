// RUN: qcc --target=hisepq -mattr=+zvl64b,+xqvel16b -mqcl=300 --compile-to=mlir %s | FileCheck %s


func.func @main() attributes { qcc.entry_point } {
    %q0, %q1, %q2, %q3, %q4, %q5, %q6, %q7, %q8, %q9,
        %q10, %q11, %q12, %q13, %q14, %q15, %q16, %q17, %q18, %q19,
        %q20, %q21, %q22, %q23, %q24, %q25, %q26, %q27, %q28, %q29,
        %q30, %q31, %q32, %q33, %q34, %q35, %q36, %q37, %q38, %q39
        = qcc.static_ref [0, 1, 2, 3, 4, 5, 6, 7, 8, 9,
                          10, 11, 12, 13, 14, 15, 16, 17, 18, 19,
                          20, 21, 22, 23, 24, 25, 26, 27, 28, 29,
                          30, 31, 32, 33, 34, 35, 36, 37, 38, 39] : !qcc.qubit_ref

    qref.single h %q0 : !qcc.qubit_ref
    qref.single h %q1 : !qcc.qubit_ref
    qref.single h %q2 : !qcc.qubit_ref
    qref.single h %q3 : !qcc.qubit_ref
    qref.single h %q4 : !qcc.qubit_ref
    qref.single h %q5 : !qcc.qubit_ref
    qref.single h %q6 : !qcc.qubit_ref
    qref.single h %q7 : !qcc.qubit_ref
    qref.single h %q8 : !qcc.qubit_ref
    qref.single h %q9 : !qcc.qubit_ref
    qref.single h %q10 : !qcc.qubit_ref
    qref.single h %q11 : !qcc.qubit_ref
    qref.single h %q12 : !qcc.qubit_ref
    qref.single h %q13 : !qcc.qubit_ref
    qref.single h %q14 : !qcc.qubit_ref
    qref.single h %q15 : !qcc.qubit_ref
    qref.single h %q16 : !qcc.qubit_ref
    qref.single h %q17 : !qcc.qubit_ref
    qref.single h %q18 : !qcc.qubit_ref
    qref.single h %q19 : !qcc.qubit_ref
    qref.single h %q20 : !qcc.qubit_ref
    qref.single h %q21 : !qcc.qubit_ref
    qref.single h %q22 : !qcc.qubit_ref
    qref.single h %q23 : !qcc.qubit_ref
    qref.single h %q24 : !qcc.qubit_ref
    qref.single h %q25 : !qcc.qubit_ref
    qref.single h %q26 : !qcc.qubit_ref
    qref.single h %q27 : !qcc.qubit_ref
    qref.single h %q28 : !qcc.qubit_ref
    qref.single h %q29 : !qcc.qubit_ref
    qref.single h %q30 : !qcc.qubit_ref
    qref.single h %q31 : !qcc.qubit_ref
    qref.single h %q32 : !qcc.qubit_ref
    qref.single h %q33 : !qcc.qubit_ref
    qref.single h %q34 : !qcc.qubit_ref
    qref.single h %q35 : !qcc.qubit_ref
    qref.single h %q36 : !qcc.qubit_ref
    qref.single h %q37 : !qcc.qubit_ref
    qref.single h %q38 : !qcc.qubit_ref
    qref.single h %q39 : !qcc.qubit_ref

    %m0 = qref.measure z %q0 : !qcc.qubit_ref -> i1
    %m1 = qref.measure z %q1 : !qcc.qubit_ref -> i1
    %m2 = qref.measure z %q2 : !qcc.qubit_ref -> i1
    %m3 = qref.measure z %q3 : !qcc.qubit_ref -> i1
    %m4 = qref.measure z %q4 : !qcc.qubit_ref -> i1
    %m5 = qref.measure z %q5 : !qcc.qubit_ref -> i1
    %m6 = qref.measure z %q6 : !qcc.qubit_ref -> i1
    %m7 = qref.measure z %q7 : !qcc.qubit_ref -> i1
    %m8 = qref.measure z %q8 : !qcc.qubit_ref -> i1
    %m9 = qref.measure z %q9 : !qcc.qubit_ref -> i1
    %m10 = qref.measure z %q10 : !qcc.qubit_ref -> i1
    %m11 = qref.measure z %q11 : !qcc.qubit_ref -> i1
    %m12 = qref.measure z %q12 : !qcc.qubit_ref -> i1
    %m13 = qref.measure z %q13 : !qcc.qubit_ref -> i1
    %m14 = qref.measure z %q14 : !qcc.qubit_ref -> i1
    %m15 = qref.measure z %q15 : !qcc.qubit_ref -> i1
    %m16 = qref.measure z %q16 : !qcc.qubit_ref -> i1
    %m17 = qref.measure z %q17 : !qcc.qubit_ref -> i1
    %m18 = qref.measure z %q18 : !qcc.qubit_ref -> i1
    %m19 = qref.measure z %q19 : !qcc.qubit_ref -> i1
    %m20 = qref.measure z %q20 : !qcc.qubit_ref -> i1
    %m21 = qref.measure z %q21 : !qcc.qubit_ref -> i1
    %m22 = qref.measure z %q22 : !qcc.qubit_ref -> i1
    %m23 = qref.measure z %q23 : !qcc.qubit_ref -> i1
    %m24 = qref.measure z %q24 : !qcc.qubit_ref -> i1
    %m25 = qref.measure z %q25 : !qcc.qubit_ref -> i1
    %m26 = qref.measure z %q26 : !qcc.qubit_ref -> i1
    %m27 = qref.measure z %q27 : !qcc.qubit_ref -> i1
    %m28 = qref.measure z %q28 : !qcc.qubit_ref -> i1
    %m29 = qref.measure z %q29 : !qcc.qubit_ref -> i1
    %m30 = qref.measure z %q30 : !qcc.qubit_ref -> i1
    %m31 = qref.measure z %q31 : !qcc.qubit_ref -> i1
    %m32 = qref.measure z %q32 : !qcc.qubit_ref -> i1
    %m33 = qref.measure z %q33 : !qcc.qubit_ref -> i1
    %m34 = qref.measure z %q34 : !qcc.qubit_ref -> i1
    %m35 = qref.measure z %q35 : !qcc.qubit_ref -> i1
    %m36 = qref.measure z %q36 : !qcc.qubit_ref -> i1
    %m37 = qref.measure z %q37 : !qcc.qubit_ref -> i1
    %m38 = qref.measure z %q38 : !qcc.qubit_ref -> i1
    %m39 = qref.measure z %q39 : !qcc.qubit_ref -> i1

    qcc.record_int %m0 : i1
    qcc.record_int %m1 : i1
    qcc.record_int %m2 : i1
    qcc.record_int %m3 : i1
    qcc.record_int %m4 : i1
    qcc.record_int %m5 : i1
    qcc.record_int %m6 : i1
    qcc.record_int %m7 : i1
    qcc.record_int %m8 : i1
    qcc.record_int %m9 : i1
    qcc.record_int %m10 : i1
    qcc.record_int %m11 : i1
    qcc.record_int %m12 : i1
    qcc.record_int %m13 : i1
    qcc.record_int %m14 : i1
    qcc.record_int %m15 : i1
    qcc.record_int %m16 : i1
    qcc.record_int %m17 : i1
    qcc.record_int %m18 : i1
    qcc.record_int %m19 : i1
    qcc.record_int %m20 : i1
    qcc.record_int %m21 : i1
    qcc.record_int %m22 : i1
    qcc.record_int %m23 : i1
    qcc.record_int %m24 : i1
    qcc.record_int %m25 : i1
    qcc.record_int %m26 : i1
    qcc.record_int %m27 : i1
    qcc.record_int %m28 : i1
    qcc.record_int %m29 : i1
    qcc.record_int %m30 : i1
    qcc.record_int %m31 : i1
    qcc.record_int %m32 : i1
    qcc.record_int %m33 : i1
    qcc.record_int %m34 : i1
    qcc.record_int %m35 : i1
    qcc.record_int %m36 : i1
    qcc.record_int %m37 : i1
    qcc.record_int %m38 : i1
    qcc.record_int %m39 : i1

    return
}

// Two instructions instead: a full one and the remainder.
// CHECK:      llvm.call_intrinsic "llvm.riscv.qv.h"(%{{.*}}) : (vector<[32]xi16>, i32, i32, i32) -> ()
// CHECK:      llvm.call_intrinsic "llvm.riscv.qv.h"(%{{.*}}) : (vector<[8]xi16>, i32, i32, i32) -> ()
// CHECK-NOT:  llvm.call_intrinsic "llvm.riscv.qv.h"
