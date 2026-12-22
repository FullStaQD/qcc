// RUN: qcc %s --quantum-device=magic --device-description=%S/Inputs/device-2x3-500ns.mlir --compile-to=mlir | FileCheck %s --check-prefix=CHECK-MLIR
// RUN: qcc %s --quantum-device=magic --device-description=%S/Inputs/device-2x3-500ns.mlir --compile-to=custom-magic -o %t.txt
// RUN: FileCheck %s --check-prefix=CHECK-TXT < %t.txt
// RUN: magic-runner --file %t.txt --device %S/Inputs/device-2x3-500ns.mlir -s 5 | FileCheck %s --check-prefix=CHECK-SIM
// RUN: magic-runner --file %t.txt --device %S/Inputs/device-2x3-500ns.mlir -s 5 --keep-garbage-bits | FileCheck %s --check-prefix=CHECK-ALL-BITS

// A program that formally uses 4 qubits, of which only 2 are relevant for the program, and only one is measured.
//
// QCC should compile it down to two qubits, add a measure to the unmeasured qubit but mark its result as garbage.

func.func @main() {
  %q0, %q1, %q2, %q3 = qcc.static_ref [0, 1, 2, 3] : !qcc.qubit_ref
  qref.single h %q0 : !qcc.qubit_ref  // qubit never used later (dead)
  qref.single h %q3 : !qcc.qubit_ref
  qref.pair cx %q3, %q2 : !qcc.qubit_ref
  %m2 = qref.measure z %q2 : !qcc.qubit_ref -> i1
  qcc.record_int %m2 : i1
  return
}

// CHECK-MLIR:      !chain = !magic.ion_chain<0, [0:1, 1:1]>
// CHECK-MLIR:      func.func @main()
// CHECK-MLIR-NEXT:   magic.init : !chain
// CHECK-MLIR:        %[[M:.*]]:2 = magic.mzd %{{.*}} : !chain -> i1, i1
// CHECK-MLIR-NEXT:   qcc.record_int %[[M]]#0 : i1
// CHECK-MLIR-NEXT:   qcc.record_int %[[M]]#1 {magic.garbage_result} : i1
// CHECK-MLIR-NEXT:   return

// CHECK-TXT:      //     capacities (3, 3),
// CHECK-TXT-NEXT: //     occupancies (2, 0),
// CHECK-TXT-NEXT: //     ion-bit map [0, 1],
// CHECK-TXT-NEXT: //     unused_qubits ().
// CHECK-TXT-NEXT: // qcc: result_bits = 1
// CHECK-TXT-NEXT: // qcc: can_transcode = true
// CHECK-TXT-EMPTY:
// CHECK-TXT-NEXT: creg c[2];
// CHECK-TXT-NEXT: qreg q[2];
// CHECK-TXT:      delay[{{[0-9.]+}}us] q[0],q[1];
// CHECK-TXT:      c[0] = measure q[0];
// CHECK-TXT-NEXT: c[1] = measure q[1];

// One result bit, 0 or 1.
// CHECK-SIM:      METADATA required_num_results 1
// CHECK-SIM-NEXT: OUTPUT INT {{[01]}}
// CHECK-SIM-NOT:  OUTPUT INT {{[^01]}}

// Garbage bits have no defined value, as the compiler drops what no record needs: here the tail of the cx on q3. With
// q3 as the control of the cx, that tail is a mere rz, so the garbage bit still shows the correlation of the pair:
// 0 (|00>) or 3 (|11>).
// CHECK-ALL-BITS:      METADATA required_num_results 2
// CHECK-ALL-BITS-NEXT: OUTPUT INT {{[03]}}
// CHECK-ALL-BITS-NOT:  OUTPUT INT {{[^03]}}
