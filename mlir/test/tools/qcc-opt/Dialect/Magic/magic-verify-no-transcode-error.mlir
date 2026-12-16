// RUN: qcc-opt %s --qcc-attach-device=file=%S/Inputs/device-2x3-no-transcode.mlir --magic-verify --verify-diagnostics

// The device cannot switch ions on and off (`can_transcode = false`).

!c = !magic.ion_chain<0, [0:1, 1:1]>
!ci = !magic.ion_chain<0, [0:1, 1:0]>

func.func @main() attributes {qcc.entry_point} {
  %c0 = magic.init : !c
  // expected-error @+1 {{is not supported by the device}}
  %c1 = magic.transcode %c0 : !c -> !ci
  %c2 = magic.delay %c1 {ticks = 10} : !ci
  %m0, %m1 = magic.mzd %c2 : !ci -> i1, i1
  qcc.record_int %m0 : i1
  qcc.record_int %m1 : i1
  return
}
