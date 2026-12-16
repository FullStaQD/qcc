// RUN: qcc-opt %s --magic-legalize-transcodes --split-input-file | FileCheck %s

// `--split-input-file`, because we need different devices and `--qcc-attach-device` would fail on a module that already has one.

#trap = #magic.trap<capacity = 3, couplings = [
  dense<0.0> : tensor<1x1xf64>,
  dense<[[0.0, 1.0], [1.0, 0.0]]> : tensor<2x2xf64>,
  dense<[[0.0, 1.0, 0.5], [1.0, 0.0, 1.0], [0.5, 1.0, 0.0]]> : tensor<3x3xf64>]>
!c = !magic.ion_chain<0, [0:1, 1:1, 2:1]>
!ci = !magic.ion_chain<0, [0:1, 1:0, 2:0]>

// The device can transcode: nothing changes.
module attributes {qcc.device = #magic.device<name = "can-transcode", time_unit_ns = 1000, traps = [#trap]>} {
  // CHECK-LABEL: func.func @can_transcode
  func.func @can_transcode() {
    %c0 = magic.init : !c
    %c1 = magic.transcode %c0 : !c -> !ci
    %c2 = magic.delay %c1 {ticks = 8} : !ci
    %c3 = magic.transcode %c2 : !ci -> !c
    %m0, %m1, %m2 = magic.mzd %c3 : !c -> i1, i1, i1
    return
  }
}

// CHECK:      %[[C0:.*]] = magic.init : !chain
// CHECK-NEXT: %[[C1:.*]] = magic.transcode %[[C0]] : !chain -> !chain1
// CHECK-NEXT: %[[C2:.*]] = magic.delay %[[C1]] {ticks = 8 : i64} : !chain1
// CHECK-NEXT: %[[C3:.*]] = magic.transcode %[[C2]] : !chain1 -> !chain
// CHECK-NEXT: magic.mzd %[[C3]] : !chain

// -----

!c = !magic.ion_chain<0, [0:1, 1:1]>

// No transcode: nothing changes, and no device is needed.
// CHECK-LABEL: func.func @no_transcode_no_device
func.func @no_transcode_no_device() {
  %c0 = magic.init : !c
  %c1 = magic.delay %c0 {ticks = 8} : !c
  %m0, %m1 = magic.mzd %c1 : !c -> i1, i1
  return
}

// CHECK:      %[[C0:.*]] = magic.init : !chain
// CHECK-NEXT: %[[C1:.*]] = magic.delay %[[C0]] {ticks = 8 : i64} : !chain
// CHECK-NEXT: magic.mzd %[[C1]] : !chain
