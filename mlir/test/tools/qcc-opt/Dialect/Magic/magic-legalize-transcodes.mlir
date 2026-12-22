// RUN: qcc-opt %s --magic-legalize-transcodes --split-input-file | FileCheck %s

// `--split-input-file`, because each device needs its own module.

#trap = #magic.trap<capacity = 2, couplings = [
  dense<0.0> : tensor<1x1xf64>,
  dense<[[0.0, 1.0], [1.0, 0.0]]> : tensor<2x2xf64>]>
!c = !magic.ion_chain<0, [0:1, 1:1]>
!ci = !magic.ion_chain<0, [0:0, 1:0]>

// The device can transcode: nothing changes.
module attributes {qcc.device = #magic.device<name = "can-transcode", time_unit_ns = 1000, traps = [#trap]>} {
  // CHECK-LABEL: func.func @can_transcode
  func.func @can_transcode() {
    %c0 = magic.init : !c
    %c1 = magic.transcode %c0 : !c -> !ci
    %c2 = magic.delay %c1 {ticks = 7} : !ci
    %c3 = magic.transcode %c2 : !ci -> !c
    %m0, %m1 = magic.mzd %c3 : !c -> i1, i1
    return
  }

  // CHECK:      %[[C0:.*]] = magic.init : !chain
  // CHECK-NEXT: %[[C1:.*]] = magic.transcode %[[C0]] : !chain -> !chain1
  // CHECK-NEXT: %[[C2:.*]] = magic.delay %[[C1]] {ticks = 7 : i64} : !chain1
  // CHECK-NEXT: %[[C3:.*]] = magic.transcode %[[C2]] : !chain1 -> !chain
  // CHECK-NEXT: magic.mzd %[[C3]] : !chain
}

// -----

#trap = #magic.trap<capacity = 2, couplings = [
  dense<0.0> : tensor<1x1xf64>,
  dense<[[0.0, 1.0], [1.0, 0.0]]> : tensor<2x2xf64>]>
!c = !magic.ion_chain<0, [0:1, 1:1]>
!ci = !magic.ion_chain<0, [0:0, 1:0]>

// The device cannot transcode: the delay is split into N = 2 pieces, each followed by a flip.
// CHECK:       !chain = !magic.ion_chain<0, [0:1, 1:1]>
module attributes {qcc.device = #magic.device<name = "no-transcode", time_unit_ns = 1000, traps = [#trap], can_transcode = false>} {
  // 6 ticks are a multiple of N: the pieces are equally long.
  // CHECK-LABEL: func.func @ticks_multiple_of_n
  func.func @ticks_multiple_of_n() {
    %c0 = magic.init : !c
    %c1 = magic.transcode %c0 : !c -> !ci
    %c2 = magic.delay %c1 {ticks = 6} : !ci
    %c3 = magic.transcode %c2 : !ci -> !c
    %m0, %m1 = magic.mzd %c3 : !c -> i1, i1
    return
  }

  // CHECK:      %[[C0:.*]] = magic.init : !chain
  // CHECK-NEXT: %[[C1:.*]] = magic.delay %[[C0]] {ticks = 3 : i64} : !chain
  // CHECK-NEXT: %[[C2:.*]] = magic.sym_zxz %[[C1]] ions [1] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
  // CHECK-NEXT: %[[C3:.*]] = magic.delay %[[C2]] {ticks = 3 : i64} : !chain
  // CHECK-NEXT: %[[C4:.*]] = magic.sym_zxz %[[C3]] ions [1] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
  // CHECK-NEXT: magic.mzd %[[C4]] : !chain

  // 7 ticks are not a multiple of N: the first piece is one tick longer.
  // CHECK-LABEL: func.func @ticks_not_multiple_of_n
  func.func @ticks_not_multiple_of_n() {
    %c0 = magic.init : !c
    %c1 = magic.transcode %c0 : !c -> !ci
    %c2 = magic.delay %c1 {ticks = 7} : !ci
    %c3 = magic.transcode %c2 : !ci -> !c
    %m0, %m1 = magic.mzd %c3 : !c -> i1, i1
    return
  }

  // CHECK:      %[[C0:.*]] = magic.init : !chain
  // CHECK-NEXT: %[[C1:.*]] = magic.delay %[[C0]] {ticks = 4 : i64} : !chain
  // CHECK-NEXT: %[[C2:.*]] = magic.sym_zxz %[[C1]] ions [1] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
  // CHECK-NEXT: %[[C3:.*]] = magic.delay %[[C2]] {ticks = 3 : i64} : !chain
  // CHECK-NEXT: %[[C4:.*]] = magic.sym_zxz %[[C3]] ions [1] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
  // CHECK-NEXT: magic.mzd %[[C4]] : !chain
}
