// RUN: qcc %s --quantum-device=magic --device-description=%S/Inputs/device-2x3-no-transcode.mlir --compile-to=mlir | FileCheck %s --check-prefix=CHECK-MLIR
// RUN: qcc %s --quantum-device=magic --device-description=%S/Inputs/device-2x3-no-transcode.mlir --compile-to=custom-magic -o %t.txt
// RUN: FileCheck %s --check-prefix=CHECK-TXT < %t.txt
// RUN: magic-runner --file %t.txt --device %S/Inputs/device-2x3-no-transcode.mlir -s 5 | FileCheck %s --check-prefix=CHECK-SIM

// The device cannot switch ions off and on. All three ions are in trap 0, so during the delay of the CNOT, ion 2 is
// inactive. On a device that can transcode, the program has `recode q[2]` ... `decode q[2]` around it. Here
// `magic-legalize-transcodes` splits the delay into two pieces and flips ion 2 after each.

func.func @main() {
  %q0, %q1, %q2 = qcc.static_ref [0, 1, 2] : !qcc.qubit_ref
  qref.single x %q0 : !qcc.qubit_ref
  qref.pair cx %q0, %q1 : !qcc.qubit_ref
  %m0 = qref.measure z %q0 : !qcc.qubit_ref -> i1
  %m1 = qref.measure z %q1 : !qcc.qubit_ref -> i1
  %m2 = qref.measure z %q2 : !qcc.qubit_ref -> i1
  qcc.record_int %m0 : i1
  qcc.record_int %m1 : i1
  qcc.record_int %m2 : i1
  return
}

// CHECK-MLIR-NOT: magic.transcode

// CHECK-TXT:     // qcc: can_transcode = false
// CHECK-TXT-NOT: recode
// CHECK-TXT-NOT: decode

// q0 = 1, q1 = 1 and q2 = 0 in every shot. c[0] is the least significant bit, so the value is 3.
// CHECK-SIM: METADATA required_num_results 3
// CHECK-SIM: OUTPUT INT 3{{$}}
// CHECK-SIM: OUTPUT INT 3{{$}}
// CHECK-SIM: OUTPUT INT 3{{$}}
// CHECK-SIM: OUTPUT INT 3{{$}}
// CHECK-SIM: OUTPUT INT 3{{$}}
// CHECK-SIM-NOT: OUTPUT INT
