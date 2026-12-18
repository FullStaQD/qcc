// RUN: qcc-translate --export-custom-magic %s -o %t.txt
// RUN: FileCheck %s < %t.txt
// RUN: magic-runner --file %t.txt --device %s -s 3 | FileCheck %s --check-prefix=CHECK-SIM
// RUN: magic-runner --file %t.txt --device %s --probabilities --keep-garbage-bits | FileCheck %s --check-prefix=CHECK-ALL-BITS

// A finished program, as the MAGIC pipeline leaves it: the ions are numbered 0..N-1 trap by trap, every ion is measured
// and recorded (ion 1 as garbage), and trap 1 waits as long as trap 0 before the shuttle.

#trap = #magic.trap<capacity = 3, couplings = [
  dense<0.0> : tensor<1x1xf64>,
  dense<[[0.0, 1200.0],
         [1200.0, 0.0]]> : tensor<2x2xf64>,
  dense<[[0.0, 1200.0, 900.0],
         [1200.0, 0.0, 1200.0],
         [900.0, 1200.0, 0.0]]> : tensor<3x3xf64>]>

!a = !magic.ion_chain<0, [0:1, 1:1]>
!b = !magic.ion_chain<1, [2:1]>
!bOff = !magic.ion_chain<1, [2:0]>
!as = !magic.ion_chain<0, [1:1]>
!bs = !magic.ion_chain<1, [0:1, 2:1]>
!c = !magic.ion_chain<2, [3:1, 4:1, 5:1]>
!cOff5 = !magic.ion_chain<2, [3:1, 4:1, 5:0]>
!cOff3 = !magic.ion_chain<2, [3:0, 4:1, 5:1]>

module attributes {qcc.device = #magic.device<name = "three-trap-3x3", time_unit_ns = 500, traps = [#trap, #trap, #trap]>} {
  func.func @main() attributes {qcc.entry_point} {
    %a0, %b0, %c0 = magic.init : !a, !b, !c
    %a1 = magic.sym_zxz %a0 ions [0, 1] {z = [0.0, -0.25], x = [3.141592653589793, 0.5]} : !a
    %a2 = magic.delay %a1 {ticks = 2491} : !a
    %b1 = magic.transcode %b0 : !b -> !bOff
    %b2 = magic.delay %b1 {ticks = 2491} : !bOff
    %b3 = magic.transcode %b2 : !bOff -> !b
    %a3, %b4 = magic.shuttle %a2, %b3 : !a, !b -> !as, !bs
    %b5 = magic.sym_zxz %b4 ions [2] {z = [1.0], x = [3.141592653589793]} : !bs
    %c1 = magic.transcode %c0 : !c -> !cOff5
    %c2 = magic.delay %c1 {ticks = 1000} : !cOff5
    %c3 = magic.transcode %c2 : !cOff5 -> !cOff3
    %c4 = magic.delay %c3 {ticks = 1000} : !cOff3
    %c5 = magic.transcode %c4 : !cOff3 -> !c
    %m0, %m2 = magic.mzd %b5 : !bs -> i1, i1
    %m1 = magic.mzd %a3 : !as -> i1
    %m3, %m4, %m5 = magic.mzd %c5 : !c -> i1, i1, i1
    qcc.record_int %m2 : i1
    qcc.record_int %m0 : i1
    qcc.record_int %m3 : i1
    qcc.record_int %m4 : i1
    qcc.record_int %m5 : i1
    qcc.record_int %m1 {magic.garbage_result} : i1
    return
  }

  func.func @unused() {
    %b0 = magic.init : !b
    %m2 = magic.mzd %b0 : !b -> i1
    qcc.record_int %m2 : i1
    return
  }
}

// The header: the traps of the device, the ions each trap holds initially, and for every ion the bit it is measured
// into. The garbage bits come last.
// CHECK:      OPENQASM 3.0;
// CHECK-NEXT: include "{{.+}}";
// CHECK-EMPTY:
// CHECK-NEXT: // The program is compiled for 3 ion traps with the following configuration:
// CHECK-NEXT: //     capacities (3, 3, 3),
// CHECK-NEXT: //     occupancies (2, 1, 3),
// CHECK-NEXT: //     ion-bit map [1, 5, 0, 2, 3, 4],
// CHECK-NEXT: //     unused_qubits ().
// CHECK-NEXT: // qcc: result_bits = 5
// CHECK-NEXT: // qcc: can_transcode = true
// CHECK-EMPTY:
// CHECK-NEXT: creg c[6];
// CHECK-NEXT: qreg q[6];

// A symmetric rotation is always three lines, ion by ion. Numbers are plain decimals.
// CHECK-NEXT: rz(0) q[0];
// CHECK-NEXT: rx(3.141592653589793) q[0];
// CHECK-NEXT: rz(0) q[0];
// CHECK-NEXT: rz(-0.25) q[1];
// CHECK-NEXT: rx(0.5) q[1];
// CHECK-NEXT: rz(0.25) q[1];

// 2491 ticks of 0.5 us. A delay names all ions of its trap.
// CHECK-NEXT: delay[1245.5us] q[0],q[1];
// CHECK-NEXT: recode q[2];
// CHECK-NEXT: delay[1245.5us] q[2];
// CHECK-NEXT: decode q[2];
// CHECK-NEXT: shuttle(0,1) q[0];
// CHECK-NEXT: rz(1) q[2];
// CHECK-NEXT: rx(3.141592653589793) q[2];
// CHECK-NEXT: rz(-1) q[2];

// Trap 2 couples ions 3-4 and then 4-5. Between the pairs, ion 3 goes off and ion 5 back on in one transcode, which
// writes one line per activation change.
// CHECK-NEXT: recode q[5];
// CHECK-NEXT: delay[500us] q[3],q[4],q[5];
// CHECK-NEXT: recode q[3];
// CHECK-NEXT: decode q[5];
// CHECK-NEXT: delay[500us] q[3],q[4],q[5];
// CHECK-NEXT: decode q[3];

// Every ion is measured, in ion order.
// CHECK-NEXT: c[1] = measure q[0];
// CHECK-NEXT: c[5] = measure q[1];
// CHECK-NEXT: c[0] = measure q[2];
// CHECK-NEXT: c[2] = measure q[3];
// CHECK-NEXT: c[3] = measure q[4];
// CHECK-NEXT: c[4] = measure q[5];

// The output ends here: only the entry point is exported, `@unused` is ignored.
// CHECK-EMPTY:
// CHECK-NOT: {{.}}

// Ions 0 and 2 are flipped to |1>, ions 3, 4 and 5 stay |0>. The garbage bit is dropped by default.
// CHECK-SIM:      START
// CHECK-SIM-NEXT: METADATA required_num_qubits 6
// CHECK-SIM-NEXT: METADATA required_num_results 5
// CHECK-SIM-NEXT: OUTPUT INT 3
// CHECK-SIM-NEXT: END 0
// CHECK-SIM:      OUTPUT INT 3
// CHECK-SIM:      OUTPUT INT 3

// The garbage bit is the ion rotated by rx(0.5): it is |1> with probability sin^2(0.25).
// CHECK-ALL-BITS:      START
// CHECK-ALL-BITS-NEXT: METADATA required_num_qubits 6
// CHECK-ALL-BITS-NEXT: METADATA required_num_results 6
// CHECK-ALL-BITS-NEXT: PROBABILITY INT 3 0.938791
// CHECK-ALL-BITS-NEXT: PROBABILITY INT 35 0.061209
// CHECK-ALL-BITS-NEXT: END 0
