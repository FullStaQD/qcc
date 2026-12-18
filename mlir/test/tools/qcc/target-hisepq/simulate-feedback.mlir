// REQUIRES: hisepq-sim

// The program branches on a measurement outcome, which the testbench injects via `+MEASURE_RESULT=0|1`. Only outcome
// 1 fires the X. The testbench fails on missing or extra pulses, but doesn't check their order. The file format is
// described in `mlir/lib/Target/HiSEPQ/README.md`.

// sim_hisepq keeps only the last 128 characters of a path, hence the relative paths.
// RUN: rm -rf %t && mkdir %t && cd %t
// RUN: qcc --target=hisepq --compile-to=native --binary %s -o prog.o
// RUN: ld.lld -T %project_source_dir/mlir/lib/Target/HiSEPQ/Scripts/hisepq.ld prog.o -o prog.elf
// RUN: hisepq-elf2mem prog.elf -o prog.mem
// RUN: sed 's/#.*//' %S/Inputs/feedback-outcome-0.expect > outcome-0.expect
// RUN: sed 's/#.*//' %S/Inputs/feedback-outcome-1.expect > outcome-1.expect
// RUN: sim_hisepq +MEM_FILE=prog.mem +MEASURE_RESULT=0 +AWG_EXPECT=outcome-0.expect | FileCheck %s
// RUN: sim_hisepq +MEM_FILE=prog.mem +MEASURE_RESULT=1 +AWG_EXPECT=outcome-1.expect | FileCheck %s

func.func @main() attributes { qcc.entry_point } {
    %0 = qcc.static_ref [0] : !qcc.qubit_ref
    qref.single h %0 : !qcc.qubit_ref
    %m = qref.measure z %0 : !qcc.qubit_ref -> i1
    scf.if %m {
        qref.single x %0 : !qcc.qubit_ref
    }
    // Without a record, the whole program would be erased as dead code.
    %r = qref.measure z %0 : !qcc.qubit_ref -> i1
    qcc.record_int %r : i1
    return
}

// CHECK: [PASS][AWG_EXPECT] all {{[0-9]+}} expected fires matched exactly
// CHECK: RESULT : PASS
