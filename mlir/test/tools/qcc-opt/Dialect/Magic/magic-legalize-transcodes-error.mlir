// RUN: qcc-opt %s --magic-legalize-transcodes --split-input-file --verify-diagnostics

#trap = #magic.trap<capacity = 3, couplings = [
  dense<0.0> : tensor<1x1xf64>,
  dense<[[0.0, 1.0], [1.0, 0.0]]> : tensor<2x2xf64>,
  dense<[[0.0, 1.0, 0.5], [1.0, 0.0, 1.0], [0.5, 1.0, 0.0]]> : tensor<3x3xf64>]>
!c = !magic.ion_chain<0, [0:1, 1:1, 2:1]>
!ci = !magic.ion_chain<0, [0:1, 1:1, 2:0]>

// The matrix of an `active_zz` covers only the active ions, so it has to be lowered before its chain can be made
// fully active.
module attributes {qcc.device = #magic.device<name = "no-transcode", time_unit_ns = 1000, traps = [#trap], can_transcode = false>} {
  func.func @active_zz_on_inactive_ions() {
    %c0 = magic.init : !c
    %c1 = magic.transcode %c0 : !c -> !ci
    // expected-error @+1 {{'magic.active_zz' op acts on a chain with inactive ions, but the device has can_transcode = false: lower it first}}
    %c2 = magic.active_zz %c1 {angles = dense<[[0.0, 1.0], [1.0, 0.0]]> : tensor<2x2xf64>} : !ci
    %m0, %m1, %m2 = magic.mzd %c2 : !ci -> i1, i1, i1
    return
  }
}

// -----

!c = !magic.ion_chain<0, [0:1, 1:1]>
!ci = !magic.ion_chain<0, [0:1, 1:0]>

// expected-error @+1 {{'func.func' op needs a device for magic-legalize-transcodes: module carries no 'qcc.device' attribute}}
func.func @transcode_without_device() {
  %c0 = magic.init : !c
  %c1 = magic.transcode %c0 : !c -> !ci
  %m0, %m1 = magic.mzd %c1 : !ci -> i1, i1
  return
}
