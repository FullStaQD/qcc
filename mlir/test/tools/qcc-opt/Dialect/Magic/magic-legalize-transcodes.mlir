// RUN: qcc-opt %s --magic-legalize-transcodes --split-input-file | FileCheck %s

// `--split-input-file`, because we need different devices and `--qcc-attach-device` would fail on a module that
// already has one.

#trap = #magic.trap<capacity = 3, couplings = [
  dense<0.0> : tensor<1x1xf64>,
  dense<[[0.0, 1.0], [1.0, 0.0]]> : tensor<2x2xf64>,
  dense<[[0.0, 1.0, 0.5], [1.0, 0.0, 1.0], [0.5, 1.0, 0.0]]> : tensor<3x3xf64>]>
!c = !magic.ion_chain<0, [0:1, 1:1, 2:1]>
!ci = !magic.ion_chain<0, [0:1, 1:0, 2:0]>

// Ion 0 is active, ions 1 and 2 are not: the numbers are 0, 1 and 2, so the echo has N = 4 pieces.
module attributes {qcc.device = #magic.device<name = "no-transcode", time_unit_ns = 1000, traps = [#trap], can_transcode = false>} {
  func.func @one_active_two_inactive() {
    %c0 = magic.init : !c
    %c1 = magic.transcode %c0 : !c -> !ci
    %c2 = magic.delay %c1 {ticks = 8} : !ci
    %c3 = magic.transcode %c2 : !ci -> !c
    %m0, %m1, %m2 = magic.mzd %c3 : !c -> i1, i1, i1
    return
  }
}

// CHECK:      !chain = !magic.ion_chain<0, [0:1, 1:1, 2:1]>
// CHECK-NOT:  !magic.ion_chain
// CHECK-LABEL: func.func @one_active_two_inactive
// CHECK:      %[[C0:.*]] = magic.init : !chain
// CHECK-NOT:  magic.transcode
// CHECK:      %[[C1:.*]] = magic.delay %[[C0]] {ticks = 2 : i64} : !chain
// CHECK-NEXT: %[[C2:.*]] = magic.sym_zxz %[[C1]] ions [1] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
// CHECK-NEXT: %[[C3:.*]] = magic.delay %[[C2]] {ticks = 2 : i64} : !chain
// CHECK-NEXT: %[[C4:.*]] = magic.sym_zxz %[[C3]] ions [2] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
// CHECK-NEXT: %[[C5:.*]] = magic.delay %[[C4]] {ticks = 2 : i64} : !chain
// CHECK-NEXT: %[[C6:.*]] = magic.sym_zxz %[[C5]] ions [1] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
// CHECK-NEXT: %[[C7:.*]] = magic.delay %[[C6]] {ticks = 2 : i64} : !chain
// CHECK-NEXT: %[[C8:.*]] = magic.sym_zxz %[[C7]] ions [2] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
// CHECK-NOT:  magic.transcode
// CHECK:      magic.mzd %[[C8]] : !chain

// -----

#trap = #magic.trap<capacity = 3, couplings = [
  dense<0.0> : tensor<1x1xf64>,
  dense<[[0.0, 1.0], [1.0, 0.0]]> : tensor<2x2xf64>,
  dense<[[0.0, 1.0, 0.5], [1.0, 0.0, 1.0], [0.5, 1.0, 0.0]]> : tensor<3x3xf64>]>
!c = !magic.ion_chain<0, [0:1, 1:1, 2:1]>
!ci = !magic.ion_chain<0, [0:1, 1:0, 2:0]>

// The same with 10 ticks, which is not a multiple of N = 4: the first two pieces are one tick longer.
module attributes {qcc.device = #magic.device<name = "no-transcode", time_unit_ns = 1000, traps = [#trap], can_transcode = false>} {
  func.func @ticks_not_a_multiple_of_n() {
    %c0 = magic.init : !c
    %c1 = magic.transcode %c0 : !c -> !ci
    %c2 = magic.delay %c1 {ticks = 10} : !ci
    %c3 = magic.transcode %c2 : !ci -> !c
    %m0, %m1, %m2 = magic.mzd %c3 : !c -> i1, i1, i1
    return
  }
}

// CHECK:      !chain = !magic.ion_chain<0, [0:1, 1:1, 2:1]>
// CHECK-NOT:  !magic.ion_chain
// CHECK-LABEL: func.func @ticks_not_a_multiple_of_n
// CHECK:      %[[C0:.*]] = magic.init : !chain
// CHECK-NOT:  magic.transcode
// CHECK:      %[[C1:.*]] = magic.delay %[[C0]] {ticks = 3 : i64} : !chain
// CHECK-NEXT: %[[C2:.*]] = magic.sym_zxz %[[C1]] ions [1] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
// CHECK-NEXT: %[[C3:.*]] = magic.delay %[[C2]] {ticks = 3 : i64} : !chain
// CHECK-NEXT: %[[C4:.*]] = magic.sym_zxz %[[C3]] ions [2] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
// CHECK-NEXT: %[[C5:.*]] = magic.delay %[[C4]] {ticks = 2 : i64} : !chain
// CHECK-NEXT: %[[C6:.*]] = magic.sym_zxz %[[C5]] ions [1] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
// CHECK-NEXT: %[[C7:.*]] = magic.delay %[[C6]] {ticks = 2 : i64} : !chain
// CHECK-NEXT: %[[C8:.*]] = magic.sym_zxz %[[C7]] ions [2] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
// CHECK-NOT:  magic.transcode
// CHECK:      magic.mzd %[[C8]] : !chain

// -----

#trap = #magic.trap<capacity = 3, couplings = [
  dense<0.0> : tensor<1x1xf64>,
  dense<[[0.0, 1.0], [1.0, 0.0]]> : tensor<2x2xf64>,
  dense<[[0.0, 1.0, 0.5], [1.0, 0.0, 1.0], [0.5, 1.0, 0.0]]> : tensor<3x3xf64>]>
!c = !magic.ion_chain<0, [0:1, 1:1]>
!ci = !magic.ion_chain<0, [0:0, 1:0]>

// No ion is active, as `magic-pad-timing` pads: the numbers are 0 and 1, so the echo has N = 2 pieces.
module attributes {qcc.device = #magic.device<name = "no-transcode", time_unit_ns = 1000, traps = [#trap], can_transcode = false>} {
  func.func @no_active_ion() {
    %c0 = magic.init : !c
    %c1 = magic.transcode %c0 : !c -> !ci
    %c2 = magic.delay %c1 {ticks = 6} : !ci
    %c3 = magic.transcode %c2 : !ci -> !c
    %m0, %m1 = magic.mzd %c3 : !c -> i1, i1
    return
  }
}

// CHECK:      !chain = !magic.ion_chain<0, [0:1, 1:1]>
// CHECK-NOT:  !magic.ion_chain
// CHECK-LABEL: func.func @no_active_ion
// CHECK:      %[[C0:.*]] = magic.init : !chain
// CHECK-NOT:  magic.transcode
// CHECK:      %[[C1:.*]] = magic.delay %[[C0]] {ticks = 3 : i64} : !chain
// CHECK-NEXT: %[[C2:.*]] = magic.sym_zxz %[[C1]] ions [1] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
// CHECK-NEXT: %[[C3:.*]] = magic.delay %[[C2]] {ticks = 3 : i64} : !chain
// CHECK-NEXT: %[[C4:.*]] = magic.sym_zxz %[[C3]] ions [1] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
// CHECK-NOT:  magic.transcode
// CHECK:      magic.mzd %[[C4]] : !chain

// -----

#trap = #magic.trap<capacity = 3, couplings = [
  dense<0.0> : tensor<1x1xf64>,
  dense<[[0.0, 1.0], [1.0, 0.0]]> : tensor<2x2xf64>,
  dense<[[0.0, 1.0, 0.5], [1.0, 0.0, 1.0], [0.5, 1.0, 0.0]]> : tensor<3x3xf64>]>
!c = !magic.ion_chain<0, [0:1, 1:1, 2:1]>
!off2 = !magic.ion_chain<0, [0:1, 1:1, 2:0]>
!off1 = !magic.ion_chain<0, [0:1, 1:0, 2:1]>

// One transcode switches ion 2 on and ion 1 off. The echo follows the activation after it (numbers 0, 1, 0; N = 2):
// it flips ion 1, not ion 2.
module attributes {qcc.device = #magic.device<name = "no-transcode", time_unit_ns = 1000, traps = [#trap], can_transcode = false>} {
  func.func @merged_transcode() {
    %c0 = magic.init : !c
    %c1 = magic.transcode %c0 : !c -> !off2
    %c2 = magic.transcode %c1 : !off2 -> !off1
    %c3 = magic.delay %c2 {ticks = 8} : !off1
    %c4 = magic.transcode %c3 : !off1 -> !c
    %m0, %m1, %m2 = magic.mzd %c4 : !c -> i1, i1, i1
    return
  }
}

// CHECK:      !chain = !magic.ion_chain<0, [0:1, 1:1, 2:1]>
// CHECK-NOT:  !magic.ion_chain
// CHECK-LABEL: func.func @merged_transcode
// CHECK:      %[[C0:.*]] = magic.init : !chain
// CHECK-NOT:  magic.transcode
// CHECK:      %[[C1:.*]] = magic.delay %[[C0]] {ticks = 4 : i64} : !chain
// CHECK-NEXT: %[[C2:.*]] = magic.sym_zxz %[[C1]] ions [1] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
// CHECK-NEXT: %[[C3:.*]] = magic.delay %[[C2]] {ticks = 4 : i64} : !chain
// CHECK-NEXT: %[[C4:.*]] = magic.sym_zxz %[[C3]] ions [1] {x = [3.1415926535897931], z = [0.000000e+00]} : !chain
// CHECK-NOT:  magic.transcode
// CHECK:      magic.mzd %[[C4]] : !chain

// -----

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
