// RUN: qcc-opt %s --split-input-file --verify-diagnostics

// Device attributes.

// expected-error @+1 {{capacity must be at least 1, got 0}}
#trap = #magic.trap<capacity = 0, couplings = []>

// -----

// expected-error @+1 {{expected one coupling matrix per occupancy 1..2, got 1}}
#trap = #magic.trap<capacity = 2, couplings = [dense<0.0> : tensor<1x1xf64>]>

// -----

// expected-error @+1 {{coupling matrix for 2 ions must have type tensor<2x2xf64>, got 'tensor<2x3xf64>'}}
#trap = #magic.trap<capacity = 2, couplings = [dense<0.0> : tensor<1x1xf64>, dense<0.0> : tensor<2x3xf64>]>

// -----

// expected-error @+1 {{coupling matrix for 1 ions must have type tensor<1x1xf64>, got 'tensor<1x1xf32>'}}
#trap = #magic.trap<capacity = 1, couplings = [dense<0.0> : tensor<1x1xf32>]>

// -----

// expected-error @+1 {{coupling matrix for 2 ions must be symmetric}}
#trap = #magic.trap<capacity = 2, couplings = [dense<0.0> : tensor<1x1xf64>, dense<[[0.0, 1.0], [2.0, 0.0]]> : tensor<2x2xf64>]>

// -----

// expected-error @+1 {{coupling matrix for 2 ions must be positive off the diagonal}}
#trap = #magic.trap<capacity = 2, couplings = [dense<0.0> : tensor<1x1xf64>, dense<[[0.0, -1.0], [-1.0, 0.0]]> : tensor<2x2xf64>]>

// -----

// expected-error @+1 {{coupling matrix for 2 ions must be positive off the diagonal}}
#trap = #magic.trap<capacity = 2, couplings = [dense<0.0> : tensor<1x1xf64>, dense<0.0> : tensor<2x2xf64>]>

// -----

// expected-error @+1 {{coupling matrix for 1 ions must have a zero diagonal}}
#trap = #magic.trap<capacity = 1, couplings = [dense<1.0> : tensor<1x1xf64>]>

// -----

#trap = #magic.trap<capacity = 1, couplings = [dense<0.0> : tensor<1x1xf64>]>
// expected-error @+1 {{name must not be empty}}
#device = #magic.device<name = "", time_unit_ns = 1000, traps = [#trap]>

// -----

#trap = #magic.trap<capacity = 1, couplings = [dense<0.0> : tensor<1x1xf64>]>
// expected-error @+1 {{time_unit_ns must be positive, got 0}}
#device = #magic.device<name = "d", time_unit_ns = 0, traps = [#trap]>

// -----

// expected-error @+1 {{expected at least one trap}}
#device = #magic.device<name = "d", time_unit_ns = 1000, traps = []>

// -----

// Chain types and operations.

// expected-error @+1 {{ion id must be non-negative, got -1}}
func.func @negative_ion(%c: !magic.ion_chain<0, [-1:1]>) {
  return
}

// -----

// expected-error @+1 {{ion 3 appears more than once}}
func.func @duplicate_ion(%c: !magic.ion_chain<0, [3:1, 3:0]>) {
  return
}

// -----

// expected-error @+1 {{expected activation 0 or 1, got 2}}
func.func @bad_activation(%c: !magic.ion_chain<0, [3:2]>) {
  return
}

// -----

func.func @fork() {
  // expected-error @+1 {{'magic.init' op chain result #0 has 2 uses, but chain values are affine}}
  %c0 = magic.init : !magic.ion_chain<0, [0:1]>
  %c1 = magic.rz %c0 ions [0] {angles = [1.0]} : !magic.ion_chain<0, [0:1]>
  %c2 = magic.rz %c0 ions [0] {angles = [2.0]} : !magic.ion_chain<0, [0:1]>
  return
}

// -----

// Double use through a consumer *outside* the dialect.
func.func private @sink(%c: !magic.ion_chain<0, [0:1]>)

func.func @fork_through_call() {
  // expected-error @+1 {{'magic.init' op chain result #0 has 2 uses, but chain values are affine}}
  %c0 = magic.init : !magic.ion_chain<0, [0:1]>
  func.call @sink(%c0) : (!magic.ion_chain<0, [0:1]>) -> ()
  func.call @sink(%c0) : (!magic.ion_chain<0, [0:1]>) -> ()
  return
}

// -----

func.func @chain_as_function_argument(%c: !magic.ion_chain<0, [0:1]>) {
  // expected-error @+1 {{'magic.rz' op chain operand #0 must be produced by a magic op, not a block argument}}
  %c1 = magic.rz %c ions [0] {angles = [1.0]} : !magic.ion_chain<0, [0:1]>
  return
}

// -----

// A magic op sits directly in the function body, not in the region of another op.
func.func @nested_in_loop(%lb: index, %ub: index, %step: index) {
  %c0 = magic.init : !magic.ion_chain<0, [0:1]>
  %r = scf.for %i = %lb to %ub step %step iter_args(%c = %c0) -> (!magic.ion_chain<0, [0:1]>) {
    // expected-error @+1 {{'magic.rz' op must be directly inside a 'func.func': a program is one function}}
    %c1 = magic.rz %c ions [0] {angles = [1.0]} : !magic.ion_chain<0, [0:1]>
    scf.yield %c1 : !magic.ion_chain<0, [0:1]>
  }
  return
}

// -----

module {
  // expected-error @+1 {{'magic.init' op must be directly inside a 'func.func': a program is one function}}
  %c0 = magic.init : !magic.ion_chain<0, [0:1]>
}

// -----

func.func @two_blocks() {
  // expected-error @+1 {{'magic.init' op must be in a single-block region: the dialect has no control flow}}
  %c0 = magic.init : !magic.ion_chain<0, [0:1]>
  cf.br ^bb1
^bb1:
  return
}

// -----

func.func @init_ions_unordered() {
  // expected-error @+1 {{'magic.init' op lists ion 1 after ion 1: the ion ids increase trap by trap}}
  %a, %b = magic.init : !magic.ion_chain<0, [0:1, 1:1]>, !magic.ion_chain<1, [1:1]>
  return
}

// -----

func.func @init_traps_unordered() {
  // expected-error @+1 {{'magic.init' op lists trap 0 after trap 1: the traps come in strictly increasing order}}
  %a, %b = magic.init : !magic.ion_chain<1, [0:1]>, !magic.ion_chain<0, [1:1]>
  return
}

// -----

func.func @init_inactive() {
  // expected-error @+1 {{'magic.init' op ion 0 must be active initially}}
  %a = magic.init : !magic.ion_chain<0, [0:0]>
  return
}

// -----

func.func @ion_not_in_chain() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1, 1:1]>
  // expected-error @+1 {{'magic.sym_zxz' op ion 2 is not in the chain '!magic.ion_chain<0, [0:1, 1:1]>'}}
  %c1 = magic.sym_zxz %c0 ions [2] {z = [0.0], x = [0.0]} : !magic.ion_chain<0, [0:1, 1:1]>
  return
}

// -----

func.func @ion_listed_twice() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1, 1:1]>
  // expected-error @+1 {{'magic.rz' op ion 1 is listed more than once}}
  %c1 = magic.rz %c0 ions [1, 1] {angles = [0.0, 0.0]} : !magic.ion_chain<0, [0:1, 1:1]>
  return
}

// -----

func.func @ions_not_increasing() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1, 1:1]>
  // expected-error @+1 {{'magic.rz' op ions must be listed in increasing order, got ion 0 after ion 1}}
  %c1 = magic.rz %c0 ions [1, 0] {angles = [0.0, 0.0]} : !magic.ion_chain<0, [0:1, 1:1]>
  return
}

// -----

func.func @angle_count() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1, 1:1]>
  // expected-error @+1 {{'magic.zxz' op expected one 'x' angle per ion, got 1 for 2 ions}}
  %c1 = magic.zxz %c0 ions [0, 1] {z1 = [0.0, 0.0], x = [0.0], z2 = [0.0, 0.0]} : !magic.ion_chain<0, [0:1, 1:1]>
  return
}

// -----

func.func @active_zz_size() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1, 1:1, 2:1]>
  %c1 = magic.recode %c0 : !magic.ion_chain<0, [0:1, 1:1, 2:1]> -> !magic.ion_chain<0, [0:1, 1:0, 2:1]>
  // expected-error @+1 {{'magic.active_zz' op expected angles of type tensor<2x2xf64> for 2 active ions, got 'tensor<3x3xf64>'}}
  %c2 = magic.active_zz %c1 {angles = dense<0.0> : tensor<3x3xf64>} : !magic.ion_chain<0, [0:1, 1:0, 2:1]>
  return
}

// -----

func.func @active_zz_asymmetric() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1, 1:1]>
  // expected-error @+1 {{'magic.active_zz' op angles must be symmetric}}
  %c1 = magic.active_zz %c0 {angles = dense<[[0.0, 1.0], [2.0, 0.0]]> : tensor<2x2xf64>} : !magic.ion_chain<0, [0:1, 1:1]>
  return
}

// -----

func.func @active_zz_diagonal() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1, 1:1]>
  // expected-error @+1 {{'magic.active_zz' op angles must have a zero diagonal}}
  %c1 = magic.active_zz %c0 {angles = dense<[[1.0, 0.0], [0.0, 1.0]]> : tensor<2x2xf64>} : !magic.ion_chain<0, [0:1, 1:1]>
  return
}

// -----

func.func @negative_delay() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1]>
  // expected-error @+1 {{'magic.delay' op attribute 'ticks' failed to satisfy constraint: 64-bit signless integer attribute whose value is non-negative}}
  %c1 = magic.delay %c0 {ticks = -1} : !magic.ion_chain<0, [0:1]>
  return
}

// -----

func.func @recode_changes_ions() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1, 1:1]>
  // expected-error @+1 {{'magic.recode' op operand and result must hold the same ions in the same order}}
  %c1 = magic.recode %c0 : !magic.ion_chain<0, [0:1, 1:1]> -> !magic.ion_chain<0, [1:1, 0:0]>
  return
}

// -----

func.func @recode_changes_nothing() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1, 1:1]>
  // expected-error @+1 {{'magic.recode' op expected at least one activation to change}}
  %c1 = magic.recode %c0 : !magic.ion_chain<0, [0:1, 1:1]> -> !magic.ion_chain<0, [0:1, 1:1]>
  return
}

// -----

func.func @recode_changes_trap() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1]>
  // expected-error @+1 {{'magic.recode' op operand and result must belong to the same trap}}
  %c1 = magic.recode %c0 : !magic.ion_chain<0, [0:1]> -> !magic.ion_chain<1, [0:0]>
  return
}

// -----

func.func @recode_switches_on() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1, 1:1]>
  %c1 = magic.recode %c0 : !magic.ion_chain<0, [0:1, 1:1]> -> !magic.ion_chain<0, [0:1, 1:0]>
  // expected-error @+1 {{'magic.recode' op can only switch ions off, but switches ion 1 on}}
  %c2 = magic.recode %c1 : !magic.ion_chain<0, [0:1, 1:0]> -> !magic.ion_chain<0, [0:1, 1:1]>
  return
}

// -----

func.func @decode_switches_off() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1, 1:1]>
  // expected-error @+1 {{'magic.decode' op can only switch ions on, but switches ion 1 off}}
  %c1 = magic.decode %c0 : !magic.ion_chain<0, [0:1, 1:1]> -> !magic.ion_chain<0, [0:1, 1:0]>
  return
}


// -----

func.func @shuttle_two_ions() {
  %a, %b = magic.init : !magic.ion_chain<0, [0:1, 1:1]>, !magic.ion_chain<1, [2:1]>
  // expected-error @+1 {{'magic.shuttle' op expected the destination to receive exactly one ion at its front, got '!magic.ion_chain<1, [2:1]>' -> '!magic.ion_chain<1, [0:1, 1:1, 2:1]>'}}
  %a1, %b1 = magic.shuttle %a, %b : !magic.ion_chain<0, [0:1, 1:1]>, !magic.ion_chain<1, [2:1]> -> !magic.ion_chain<0, []>, !magic.ion_chain<1, [0:1, 1:1, 2:1]>
  return
}

// -----

func.func @shuttle_not_to_front() {
  %a, %b = magic.init : !magic.ion_chain<0, [0:1, 1:1]>, !magic.ion_chain<1, [2:1]>
  // expected-error @+1 {{'magic.shuttle' op expected the destination to receive exactly one ion at its front, got '!magic.ion_chain<1, [2:1]>' -> '!magic.ion_chain<1, [2:1, 0:1]>'}}
  %a1, %b1 = magic.shuttle %a, %b : !magic.ion_chain<0, [0:1, 1:1]>, !magic.ion_chain<1, [2:1]> -> !magic.ion_chain<0, [1:1]>, !magic.ion_chain<1, [2:1, 0:1]>
  return
}

// -----

func.func @shuttle_not_from_front() {
  %a, %b = magic.init : !magic.ion_chain<0, [0:1, 1:1]>, !magic.ion_chain<1, [2:1]>
  // expected-error @+1 {{'magic.shuttle' op can only shuttle the front ion of the source chain, got ion 1 at position 1 of '!magic.ion_chain<0, [0:1, 1:1]>'}}
  %a1, %b1 = magic.shuttle %a, %b : !magic.ion_chain<0, [0:1, 1:1]>, !magic.ion_chain<1, [2:1]> -> !magic.ion_chain<0, [0:1]>, !magic.ion_chain<1, [1:1, 2:1]>
  return
}

// -----

func.func @shuttle_wrong_source_result() {
  %a, %b = magic.init : !magic.ion_chain<0, [0:1, 1:1]>, !magic.ion_chain<1, [2:1]>
  // expected-error @+1 {{'magic.shuttle' op expected the source to lose exactly ion 0, got '!magic.ion_chain<0, [0:1, 1:1]>' -> '!magic.ion_chain<0, [0:1]>'}}
  %a1, %b1 = magic.shuttle %a, %b : !magic.ion_chain<0, [0:1, 1:1]>, !magic.ion_chain<1, [2:1]> -> !magic.ion_chain<0, [0:1]>, !magic.ion_chain<1, [0:1, 2:1]>
  return
}

// -----

func.func @shuttle_changes_activation() {
  %a, %b = magic.init : !magic.ion_chain<0, [0:1, 1:1]>, !magic.ion_chain<1, [2:1]>
  // expected-error @+1 {{'magic.shuttle' op ion 0 must keep its activation}}
  %a1, %b1 = magic.shuttle %a, %b : !magic.ion_chain<0, [0:1, 1:1]>, !magic.ion_chain<1, [2:1]> -> !magic.ion_chain<0, [1:1]>, !magic.ion_chain<1, [0:0, 2:1]>
  return
}

// -----

func.func @mzd_result_count() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1, 1:1]>
  // expected-error @+1 {{'magic.mzd' op expected one result per ion, got 1 for 2 ions}}
  %m = magic.mzd %c0 : !magic.ion_chain<0, [0:1, 1:1]> -> i1
  return
}


// -----

func.func @inter_trap_zz_ion_not_in_chain() {
  %a, %b = magic.init : !magic.ion_chain<0, [0:1]>, !magic.ion_chain<1, [1:1]>
  // expected-error @+1 {{'magic.inter_trap_zz' op ion 1 is not in the first chain '!magic.ion_chain<0, [0:1]>'}}
  %a1, %b1 = magic.inter_trap_zz %a, %b ions [1, 0] {angle = 1.0} : !magic.ion_chain<0, [0:1]>, !magic.ion_chain<1, [1:1]>
  return
}

// -----

func.func @inter_trap_zz_ions_unsorted() {
  %a, %b = magic.init : !magic.ion_chain<0, [0:1]>, !magic.ion_chain<1, [1:1]>
  // expected-error @+1 {{'magic.inter_trap_zz' op ions must be listed in increasing order, got ion 0 after ion 1}}
  %b1, %a1 = magic.inter_trap_zz %b, %a ions [1, 0] {angle = 1.0} : !magic.ion_chain<1, [1:1]>, !magic.ion_chain<0, [0:1]>
  return
}

// -----

func.func @swap_one_ion() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1, 1:1]>
  // expected-error @+1 {{'magic.swap' op expected exactly two ions, got 1}}
  %c1 = magic.swap %c0 ions [0] : !magic.ion_chain<0, [0:1, 1:1]>
  return
}

// -----

func.func @swap_same_ion() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1, 1:1]>
  // expected-error @+1 {{'magic.swap' op ion 0 is listed more than once}}
  %c1 = magic.swap %c0 ions [0, 0] : !magic.ion_chain<0, [0:1, 1:1]>
  return
}

// -----

func.func @swap_not_increasing() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1, 1:1]>
  // expected-error @+1 {{'magic.swap' op ions must be listed in increasing order, got ion 0 after ion 1}}
  %c1 = magic.swap %c0 ions [1, 0] : !magic.ion_chain<0, [0:1, 1:1]>
  return
}

// -----

// The garbage mark.

func.func @garbage_result_on_other_op() {
  // expected-error @+1 {{'magic.init' op attribute 'magic.garbage_result' is only valid on 'qcc.record_int'}}
  %c0 = magic.init {magic.garbage_result} : !magic.ion_chain<0, [0:1]>
  return
}

// -----

func.func @garbage_result_not_a_unit() {
  %c0 = magic.init : !magic.ion_chain<0, [0:1]>
  %m0 = magic.mzd %c0 : !magic.ion_chain<0, [0:1]> -> i1
  // expected-error @+1 {{'qcc.record_int' op attribute 'magic.garbage_result' must be a unit attribute, got true}}
  qcc.record_int %m0 {magic.garbage_result = true} : i1
  return
}
