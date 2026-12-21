// One trap for five ions, with `can_transcode = false`.
#trap = #magic.trap<capacity = 5, couplings = [
  dense<0.0> : tensor<1x1xf64>,
  dense<[[0.0, 1200.0],
         [1200.0, 0.0]]> : tensor<2x2xf64>,
  dense<[[0.0, 1200.0, 900.0],
         [1200.0, 0.0, 1200.0],
         [900.0, 1200.0, 0.0]]> : tensor<3x3xf64>,
  dense<[[0.0, 1200.0, 900.0, 700.0],
         [1200.0, 0.0, 1200.0, 900.0],
         [900.0, 1200.0, 0.0, 1200.0],
         [700.0, 900.0, 1200.0, 0.0]]> : tensor<4x4xf64>,
  dense<[[0.0, 1200.0, 900.0, 700.0, 600.0],
         [1200.0, 0.0, 1200.0, 900.0, 700.0],
         [900.0, 1200.0, 0.0, 1200.0, 900.0],
         [700.0, 900.0, 1200.0, 0.0, 1200.0],
         [600.0, 700.0, 900.0, 1200.0, 0.0]]> : tensor<5x5xf64>]>

module attributes {qcc.device = #magic.device<name = "one-trap-5", time_unit_ns = 500, traps = [#trap], can_transcode = false>} {}
