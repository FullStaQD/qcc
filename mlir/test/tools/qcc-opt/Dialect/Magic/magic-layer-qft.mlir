// RUN: qcc-opt %s --qcc-attach-device=file=%S/Inputs/device-2x5.mlir -convert-qref-to-qcirc \
// RUN:   -qcirc-to-rzz -qcirc-to-u-zxz -qcirc-fuse-zxz -convert-qcirc-to-magic -magic-layer | FileCheck %s

// End to end from qref through the layering: a 4-qubit QFT (without the final swaps) on one trap. Expected structure:
// the Hadamard on q0, then alternating: a ZZ layer coupling the current qubit to all later ones, and the next Hadamard
// (with the cp phases folded in).
// CHECK-LABEL: func.func @main
func.func @main() attributes { qcc.entry_point } {
  %pi2 = arith.constant 1.5707963267948966 : f64
  %pi4 = arith.constant 0.7853981633974483 : f64
  %pi8 = arith.constant 0.39269908169872414 : f64
  %q0 = qcc.static_ref [0] : !qcc.qubit_ref
  %q1 = qcc.static_ref [1] : !qcc.qubit_ref
  %q2 = qcc.static_ref [2] : !qcc.qubit_ref
  %q3 = qcc.static_ref [3] : !qcc.qubit_ref
  qref.single h %q0 : !qcc.qubit_ref
  qref.pair cp(%pi2) %q1, %q0 : f64, !qcc.qubit_ref
  qref.pair cp(%pi4) %q2, %q0 : f64, !qcc.qubit_ref
  qref.pair cp(%pi8) %q3, %q0 : f64, !qcc.qubit_ref
  qref.single h %q1 : !qcc.qubit_ref
  qref.pair cp(%pi2) %q2, %q1 : f64, !qcc.qubit_ref
  qref.pair cp(%pi4) %q3, %q1 : f64, !qcc.qubit_ref
  qref.single h %q2 : !qcc.qubit_ref
  qref.pair cp(%pi2) %q3, %q2 : f64, !qcc.qubit_ref
  qref.single h %q3 : !qcc.qubit_ref
  %m0 = qref.measure z %q0 : !qcc.qubit_ref -> i1
  %m1 = qref.measure z %q1 : !qcc.qubit_ref -> i1
  %m2 = qref.measure z %q2 : !qcc.qubit_ref -> i1
  %m3 = qref.measure z %q3 : !qcc.qubit_ref -> i1
  qcc.record_int %m0 : i1
  qcc.record_int %m1 : i1
  qcc.record_int %m2 : i1
  qcc.record_int %m3 : i1
  return
}

// CHECK:         magic.init : !chain, !chain1
// CHECK-NEXT:    magic.zxz %{{.*}} ions [0]
// cp(t) contributes rzz(-t/2): -pi/4, -pi/8, -pi/16 from q0 to q1, q2, q3.
// CHECK-NEXT:    magic.active_zz %{{.*}} {angles = dense<{{\[\[}}0.000000e+00, -0.78539816339744828, -0.39269908169872414, -0.19634954084936207], [-0.78539816339744828, 0.000000e+00, 0.000000e+00, 0.000000e+00], [-0.39269908169872414, 0.000000e+00, 0.000000e+00, 0.000000e+00], [-0.19634954084936207, 0.000000e+00, 0.000000e+00, 0.000000e+00]]> : tensor<4x4xf64>}
// CHECK-NEXT:    magic.zxz %{{.*}} ions [1]
// CHECK-NEXT:    magic.active_zz
// CHECK-NEXT:    magic.zxz %{{.*}} ions [2]
// CHECK-NEXT:    magic.active_zz
// CHECK-NEXT:    magic.zxz %{{.*}} ions [3]
// CHECK-NEXT:    magic.mzd %{{.*}} : !chain -> i1, i1, i1, i1
// CHECK-COUNT-4: qcc.record_int
// CHECK-NEXT:    return
