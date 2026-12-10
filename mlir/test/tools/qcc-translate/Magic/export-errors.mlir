// RUN: qcc-translate --export-custom-magic --split-input-file --verify-diagnostics %s

// What the exporter rejects although it is valid, verified magic IR.

// expected-error @below {{module holds no program to export: expected a function with 'qcc.entry_point'}}
module {
  func.func @main() {
    return
  }
}

// -----

// expected-error @below {{cannot be exported: the entry point holds no 'magic.init'}}
func.func @main() attributes {qcc.entry_point} {
  return
}

// -----

!a = !magic.ion_chain<0, [0:1]>

// expected-note @below {{the first entry point is here}}
func.func @main() attributes {qcc.entry_point} {
  %a0 = magic.init : !a
  %m0 = magic.mzd %a0 : !a -> i1
  qcc.record_int %m0 : i1
  return
}

// expected-error @below {{is a second entry point: only a module with a single entry point can be exported}}
func.func @other() attributes {qcc.entry_point} {
  %a0 = magic.init : !a
  %m0 = magic.mzd %a0 : !a -> i1
  qcc.record_int %m0 : i1
  return
}

// -----

!a = !magic.ion_chain<0, [1:1]>

module attributes {qcc.device = #magic.device<name = "one-ion", time_unit_ns = 1000, traps = [
    #magic.trap<capacity = 1, couplings = [dense<0.0> : tensor<1x1xf64>]>]>} {
  func.func @main() attributes {qcc.entry_point} {
    // expected-error @below {{cannot be exported: found ion 1 where the format expects ion 0}}
    %a0 = magic.init : !a
    %m0 = magic.mzd %a0 : !a -> i1
    qcc.record_int %m0 : i1
    return
  }
}

// -----

!a = !magic.ion_chain<0, [0:1]>

module attributes {qcc.device = #magic.device<name = "one-ion", time_unit_ns = 1000, traps = [
    #magic.trap<capacity = 1, couplings = [dense<0.0> : tensor<1x1xf64>]>]>} {
  func.func private @classical()

  func.func @main() attributes {qcc.entry_point} {
    %a0 = magic.init : !a
    // expected-error @below {{cannot be exported: the format has native magic ops and records only}}
    call @classical() : () -> ()
    %m0 = magic.mzd %a0 : !a -> i1
    qcc.record_int %m0 : i1
    return
  }
}

// -----

!a = !magic.ion_chain<0, [0:1]>

module attributes {qcc.device = #magic.device<name = "one-ion", time_unit_ns = 1000, traps = [
    #magic.trap<capacity = 1, couplings = [dense<0.0> : tensor<1x1xf64>]>]>} {
  func.func @main() attributes {qcc.entry_point} {
    // expected-error @below {{the chain '!magic.ion_chain<0, [0:1]>' it produces is never measured}}
    %a0 = magic.init : !a
    return
  }
}

// -----

!a = !magic.ion_chain<0, [0:1]>

module attributes {qcc.device = #magic.device<name = "one-ion", time_unit_ns = 1000, traps = [
    #magic.trap<capacity = 1, couplings = [dense<0.0> : tensor<1x1xf64>]>]>} {
  func.func @main() attributes {qcc.entry_point} {
    %a0 = magic.init : !a
    // expected-error @below {{cannot be exported: its result for ion 0 is not recorded}}
    %m0 = magic.mzd %a0 : !a -> i1
    return
  }
}

// -----

!a = !magic.ion_chain<0, [0:1]>

module attributes {qcc.device = #magic.device<name = "one-ion", time_unit_ns = 1000, traps = [
    #magic.trap<capacity = 1, couplings = [dense<0.0> : tensor<1x1xf64>]>]>} {
  func.func @main(%flag: i1) -> i1 attributes {qcc.entry_point} {
    %a0 = magic.init : !a
    %m0 = magic.mzd %a0 : !a -> i1
    qcc.record_int %m0 : i1
    // expected-error @below {{cannot be exported: a program returns nothing, it records its results}}
    return %flag : i1
  }
}
