// RUN: qcc %s --quantum-device=magic --device-description=%S/Inputs/device-1x5-no-transcode.mlir --compile-to=custom-magic -o %t.txt
// RUN: FileCheck %s --check-prefix=CHECK-TXT < %t.txt
// RUN: magic-runner --file %t.txt --device %S/Inputs/device-1x5-no-transcode.mlir --probabilities | FileCheck %s --check-prefix=CHECK-SIM

// All five ions are in trap 0. During each CNOT, the three ions that take no part are inactive.
// `magic-legalize-transcodes` splits each delay into four pieces and flips the inactive ions in different patterns. The
// simulation checks that this cancels their couplings to the active ions and to each other.
//
// A coupling that is not cancelled changes the result only if one of its two ions is in a superposition; on basis
// states it is only a global phase. Hence the H gates on q2, q3 and q4. The CNOTs among q2, q3 and q4 do nothing on
// |+++>: they only keep the H gates from merging into the identity.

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

// The first split delay belongs to the CNOT on q0 and q1. It has 2618 ticks of 500 ns, and 2618 is not a multiple of
// four, so the first two pieces get one tick more: 655 ticks (327.5 us) instead of 654 (327 us). After each piece,
// rx(pi) flips q2 or q3, alternately, and q4 every time.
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
