// RUN: qcc --target=hisepq --compile-to=native --binary %s -o %t.o
// RUN: llvm-objdump -d %t.o | FileCheck %s

func.func @main() attributes { qcc.entry_point } {
    %0 = qcc.static_ref [0] : !qcc.qubit_ref
    qref.single h %0 : !qcc.qubit_ref
    qref.single x %0 : !qcc.qubit_ref
    %m = qref.measure z %0 : !qcc.qubit_ref -> i1
    qcc.record_int %m : i1
    return
}

// Check that our stuff survives the roundtrip and does not degraded to
// `<unknown>` or re-interpreted as other instructions.
// CHECK: qv.h
// CHECK: qv.x
