// RUN: qcc %s --quantum-device=magic --device-description=%S/Inputs/device-1x5-no-transcode.mlir --compile-to=custom-magic -o %t.txt
// RUN: FileCheck %s --check-prefix=CHECK-TXT < %t.txt
// RUN: magic-runner --file %t.txt --device %S/Inputs/device-1x5-no-transcode.mlir --probabilities | FileCheck %s --check-prefix=CHECK-SIM

// All five ions are in trap 0. During each CNOT, the three ions that take no part are inactive. The simulation checks
// that `magic-legalize-transcodes` cancels their couplings to the active ions and to each other.
//
// The H gates put q2, q3 and q4 into superposition; on basis states, a coupling that is not cancelled would only be a
// global phase. The CNOTs among q2, q3 and q4 do nothing on |+++>: they only keep the H gates from merging.

func.func @main() {
  %q0, %q1, %q2, %q3, %q4 = qcc.static_ref [0, 1, 2, 3, 4] : !qcc.qubit_ref
  qref.single x %q0 : !qcc.qubit_ref
  qref.single h %q2 : !qcc.qubit_ref
  qref.single h %q3 : !qcc.qubit_ref
  qref.single h %q4 : !qcc.qubit_ref
  qref.pair cx %q0, %q1 : !qcc.qubit_ref
  qref.pair cx %q2, %q3 : !qcc.qubit_ref
  qref.pair cx %q3, %q4 : !qcc.qubit_ref
  qref.single h %q2 : !qcc.qubit_ref
  qref.single h %q3 : !qcc.qubit_ref
  qref.single h %q4 : !qcc.qubit_ref
  %m0 = qref.measure z %q0 : !qcc.qubit_ref -> i1
  %m1 = qref.measure z %q1 : !qcc.qubit_ref -> i1
  %m2 = qref.measure z %q2 : !qcc.qubit_ref -> i1
  %m3 = qref.measure z %q3 : !qcc.qubit_ref -> i1
  %m4 = qref.measure z %q4 : !qcc.qubit_ref -> i1
  qcc.record_int %m0 : i1
  qcc.record_int %m1 : i1
  qcc.record_int %m2 : i1
  qcc.record_int %m3 : i1
  qcc.record_int %m4 : i1
  return
}

// The first CNOT's delay of 2618 ticks (500 ns) is not a multiple of four, so its first two pieces are one tick longer.
// CHECK-TXT:      // qcc: can_transcode = false
// CHECK-TXT:      delay[327.5us] q[0],q[1],q[2],q[3],q[4];
// CHECK-TXT-NEXT: rz(0) q[2];
// CHECK-TXT-NEXT: rx(3.141592653589793) q[2];
// CHECK-TXT-NEXT: rz(0) q[2];
// CHECK-TXT-NEXT: rz(0) q[4];
// CHECK-TXT-NEXT: rx(3.141592653589793) q[4];
// CHECK-TXT-NEXT: rz(0) q[4];
// CHECK-TXT-NEXT: delay[327.5us] q[0],q[1],q[2],q[3],q[4];
// CHECK-TXT-NEXT: rz(0) q[3];
// CHECK-TXT-NEXT: rx(3.141592653589793) q[3];
// CHECK-TXT-NEXT: rz(0) q[3];
// CHECK-TXT-NEXT: rz(0) q[4];
// CHECK-TXT-NEXT: rx(3.141592653589793) q[4];
// CHECK-TXT-NEXT: rz(0) q[4];
// CHECK-TXT-NEXT: delay[327us] q[0],q[1],q[2],q[3],q[4];
// CHECK-TXT-NEXT: rz(0) q[2];
// CHECK-TXT-NEXT: rx(3.141592653589793) q[2];
// CHECK-TXT-NEXT: rz(0) q[2];
// CHECK-TXT-NEXT: rz(0) q[4];
// CHECK-TXT-NEXT: rx(3.141592653589793) q[4];
// CHECK-TXT-NEXT: rz(0) q[4];
// CHECK-TXT-NEXT: delay[327us] q[0],q[1],q[2],q[3],q[4];
// CHECK-TXT-NEXT: rz(0) q[3];
// CHECK-TXT-NEXT: rx(3.141592653589793) q[3];
// CHECK-TXT-NEXT: rz(0) q[3];
// CHECK-TXT-NEXT: rz(0) q[4];
// CHECK-TXT-NEXT: rx(3.141592653589793) q[4];
// CHECK-TXT-NEXT: rz(0) q[4];

// q0 = 1, q1 = 1, q2 = 0, q3 = 0 and q4 = 0 (q0 is the least significant bit), so the value is 3. Its probability is
// not quite 1: the delays are not multiples of four ticks, so a small part of the couplings remains (see
// `magic-legalize-transcodes`). Hence the check only requires at least 0.9999.
// CHECK-SIM:      START
// CHECK-SIM-NEXT: METADATA required_num_qubits 5
// CHECK-SIM-NEXT: METADATA required_num_results 5
// CHECK-SIM:      PROBABILITY INT 3 {{0\.9999|1\.0000}}
// CHECK-SIM:      END 0
