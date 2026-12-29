// RUN: qcc-opt %s --allow-unregistered-dialect | FileCheck %s
// RUN: qcc-opt %s --allow-unregistered-dialect --mlir-print-op-generic | qcc-opt --allow-unregistered-dialect | FileCheck %s

// Round trip of various attributes.

// qcc-opt introduces an alias for the devices and traps.
// CHECK: #magic_trap = #magic.trap<capacity = 1, couplings = [dense<0.000000e+00> : tensor<1x1xf64>]>
// CHECK: #magic_device = #magic.device<name = "single-trap", time_unit_ns = 500, traps = [#magic_trap]>

// CHECK: module attributes {qcc.device = #magic_device}
module attributes {qcc.device = #magic.device<name = "single-trap", time_unit_ns = 500, traps = [#magic.trap<capacity = 1, couplings = [dense<0.0> : tensor<1x1xf64>]>]>} {
  // CHECK: func.func @main() attributes {qcc.entry_point}
  func.func @main() attributes {qcc.entry_point} {
    return
  }

  // The entry point marker is also fine on an `llvm.func`.
  // CHECK: llvm.func @kernel() attributes {qcc.entry_point}
  llvm.func @kernel() attributes {qcc.entry_point} {
    llvm.return
  }

  // Reusable gate kinds and basis attributes.
  // CHECK: "foreign.attrs"() {basis = #qcc<basis x>, pair_gate = #qcc<pair_gate cx>, single_gate = #qcc<single_gate rz>} : () -> ()
  "foreign.attrs"() {basis = #qcc<basis x>, pair_gate = #qcc<pair_gate cx>, single_gate = #qcc<single_gate rz>} : () -> ()

  // The constants of sized angles: an n-bit value, a fraction of 2π. The type is `!qcc.angle<n>`.
  // CHECK: "foreign.angles"() {full = #qcc.angle<8, 255> : !qcc.angle<8>, half = #qcc.angle<8, 128> : !qcc.angle<8>, one_bit = #qcc.angle<1, 1> : !qcc.angle<1>} : () -> ()
  "foreign.angles"() {full = #qcc.angle<8, 255>, half = #qcc.angle<8, 128>, one_bit = #qcc.angle<1, 1>} : () -> ()
  // CHECK: "foreign.types"() : () -> (!qcc.angle, !qcc.angle<1>, !qcc.angle<128>)
  "foreign.types"() : () -> (!qcc.angle, !qcc.angle<1>, !qcc.angle<128>)
}
