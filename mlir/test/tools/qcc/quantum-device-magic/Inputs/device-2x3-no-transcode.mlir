// `device-2x3-500ns.mlir` with `can_transcode = false`: the device cannot switch ions off and on.
#trap = #magic.trap<capacity = 3, couplings = [
  dense<0.0> : tensor<1x1xf64>,
  dense<[[0.0, 1200.0],
         [1200.0, 0.0]]> : tensor<2x2xf64>,
  dense<[[0.0, 1200.0, 900.0],
         [1200.0, 0.0, 1200.0],
         [900.0, 1200.0, 0.0]]> : tensor<3x3xf64>]>

module attributes {qcc.device = #magic.device<name = "two-trap-2x3", time_unit_ns = 500, traps = [#trap, #trap], can_transcode = false>} {}
