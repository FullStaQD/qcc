// RUN: qcc-opt %s --qcc-record-measurements --split-input-file --verify-diagnostics

func.func @nested(%cond: i1) attributes {qcc.entry_point} {
  %q = qcc.static_ref [0] : !qcc.qubit_ref
  scf.if %cond {
    // expected-error @+1 {{'qref.measure' op in a nested region cannot be recorded as an output yet}}
    %m = qref.measure z %q : !qcc.qubit_ref -> i1
  }
  return
}

// -----

// expected-error @+1 {{'func.func' op must have exactly one block to record its measurements}}
func.func @blocks() attributes {qcc.entry_point} {
  cf.br ^bb1
^bb1:
  return
}
