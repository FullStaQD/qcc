// RUN: qcc-opt %s --hlepgate-to-hlep --split-input-file | FileCheck %s

// Allocation, measurement and discard.
// CHECK-LABEL: func.func @alloc_measure_sink() -> i1
func.func @alloc_measure_sink() -> i1 attributes { hlep.halo } {
  %q = hlepgate.alloc
  %m, %bit = hlepgate.measure %q
  hlepgate.sink %m
  return %bit : i1
}
// CHECK-NEXT:    %[[Q:.*]] = hlep.lin () -> (!hlep.lin<i1>) {
// CHECK-NEXT:      %[[FALSE:.*]] = arith.constant false
// CHECK-NEXT:      hlep.output (%[[FALSE]] : i1)
// CHECK-NEXT:    }
// CHECK-NEXT:    %[[M:.*]]:2 = hlep.lin (%[[B:.*]] : i1 from %[[Q]] : !hlep.lin<i1>) -> (!hlep.lin<i1>, i1) {
// CHECK-NEXT:      hlep.output (%[[B]] : i1) carrying (%[[B]] : i1)
// CHECK-NEXT:    }
// CHECK-NEXT:    hlep.lin (%{{.*}} : i1 from %[[M]]#0 : !hlep.lin<i1>) -> () {
// CHECK-NEXT:      hlep.output ()
// CHECK-NEXT:    }
// CHECK-NEXT:    return %[[M]]#1 : i1
// CHECK-NOT:     hlepgate

// -----

// `x` flips the bit.
// CHECK-LABEL: func.func @x
// CHECK-SAME:  (%[[Q:.*]]: !hlep.lin<i1>)
func.func @x(%q : !hlep.lin<i1>) -> !hlep.lin<i1> attributes { hlep.halo } {
  %r = hlepgate.single x %q
  return %r : !hlep.lin<i1>
}
// CHECK-NEXT:    %[[R:.*]] = hlep.lin (%[[B:.*]] : i1 from %[[Q]] : !hlep.lin<i1>) -> (!hlep.lin<i1>) {
// CHECK-NEXT:      %[[TRUE:.*]] = arith.constant true
// CHECK-NEXT:      %[[NB:.*]] = arith.xori %[[B]], %[[TRUE]] : i1
// CHECK-NEXT:      hlep.output (%[[NB]] : i1)
// CHECK-NEXT:    }
// CHECK-NEXT:    return %[[R]]

// -----

// The diagonal gates multiply the |1> state by a phase.
// CHECK-LABEL: func.func @phases
// CHECK-SAME:  (%[[Q:.*]]: !hlep.lin<i1>, %[[ALPHA:.*]]: f64)
func.func @phases(%q : !hlep.lin<i1>, %alpha : f64) -> !hlep.lin<i1> attributes { hlep.halo } {
  %z = hlepgate.single z %q
  %s = hlepgate.single s %z
  %sdg = hlepgate.single sdg %s
  %t = hlepgate.single t %sdg
  %tdg = hlepgate.single tdg %t
  %p = hlepgate.ext p(%alpha) %tdg
  return %p : !hlep.lin<i1>
}
// CHECK-NEXT:    %[[Z:.*]] = hlep.lin (%[[B:.*]] : i1 from %[[Q]] : !hlep.lin<i1>) -> (!hlep.lin<i1>) {
// CHECK-NEXT:      scf.if %[[B]] {
// CHECK-NEXT:        %[[PI:.*]] = arith.constant 3.1415926535897931 : f64
// CHECK-NEXT:        hlep.add_phase %[[PI]] : f64
// CHECK-NEXT:      }
// CHECK-NEXT:      hlep.output (%[[B]] : i1)
// CHECK-NEXT:    }
// CHECK:         arith.constant 1.5707963267948966 : f64
// CHECK:         arith.constant -1.5707963267948966 : f64
// CHECK:         arith.constant 0.78539816339744828 : f64
// CHECK:         arith.constant -0.78539816339744828 : f64
// CHECK:             hlep.add_phase %[[ALPHA]] : f64
// CHECK-NEXT:      }
// CHECK-NEXT:      hlep.output
// CHECK-NEXT:    }
// CHECK-NEXT:    return

// -----

// `h` maps the bit to an X-basis constant.
// CHECK-LABEL: func.func @h
// CHECK-SAME:  (%[[Q:.*]]: !hlep.lin<i1>)
func.func @h(%q : !hlep.lin<i1>) -> !hlep.lin<i1> attributes { hlep.halo } {
  %r = hlepgate.single h %q
  return %r : !hlep.lin<i1>
}
// CHECK-NEXT:    %[[X:.*]] = hlep.lin (%[[B:.*]] : i1 from %[[Q]] : !hlep.lin<i1>) -> (!hlep.lin<!hlep.x<1>>) {
// CHECK-NEXT:      %[[MINUS:.*]] = hlep.constant "-" : !hlep.x<1>
// CHECK-NEXT:      %[[PLUS:.*]] = hlep.constant "+" : !hlep.x<1>
// CHECK-NEXT:      %[[SEL:.*]] = arith.select %[[B]], %[[MINUS]], %[[PLUS]] : !hlep.x<1>
// CHECK-NEXT:      hlep.output (%[[SEL]] : !hlep.x<1>)
// CHECK-NEXT:    }
// CHECK-NEXT:    %[[R:.*]] = hlep.base_change %[[X]] : !hlep.lin<!hlep.x<1>> -> !hlep.lin<i1>
// CHECK-NEXT:    return %[[R]]

// -----

// `y = i * x * z`.
// CHECK-LABEL: func.func @y
// CHECK-SAME:  (%[[Q:.*]]: !hlep.lin<i1>)
func.func @y(%q : !hlep.lin<i1>) -> !hlep.lin<i1> attributes { hlep.halo } {
  %r = hlepgate.single y %q
  return %r : !hlep.lin<i1>
}
// CHECK-NEXT:    %[[Z:.*]] = hlep.lin (%[[B:.*]] : i1 from %[[Q]] : !hlep.lin<i1>) -> (!hlep.lin<i1>) {
// CHECK-NEXT:      scf.if %[[B]] {
// CHECK-NEXT:        %[[PI:.*]] = arith.constant 3.1415926535897931 : f64
// CHECK-NEXT:        hlep.add_phase %[[PI]] : f64
// CHECK:         %[[X:.*]] = hlep.lin (%{{.*}} : i1 from %[[Z]] : !hlep.lin<i1>) -> (!hlep.lin<i1>) {
// CHECK-NEXT:      arith.constant true
// CHECK-NEXT:      arith.xori
// CHECK:         %[[HALF_PI:.*]] = arith.constant 1.5707963267948966 : f64
// CHECK-NEXT:    hlep.add_phase %[[HALF_PI]] : f64
// CHECK-NEXT:    return %[[X]]

// -----

// Rotations are `hlep.exp` of half the Pauli operator.
// CHECK-LABEL: func.func @rotations
// CHECK-SAME:  (%[[Q:.*]]: !hlep.lin<i1>, %[[THETA:.*]]: f64)
func.func @rotations(%q : !hlep.lin<i1>, %theta : f64) -> !hlep.lin<i1> attributes { hlep.halo } {
  %x = hlepgate.single rx(%theta) %q
  %y = hlepgate.single ry(%theta) %x
  %z = hlepgate.single rz(%theta) %y
  return %z : !hlep.lin<i1>
}
// CHECK-NEXT:    %[[X:.*]] = hlep.exp %[[THETA]] hamiltonian <1, 5.000000e-01 * X[0]> %[[Q]]
// CHECK-NEXT:    %[[Y:.*]] = hlep.exp %[[THETA]] hamiltonian <1, 5.000000e-01 * Y[0]> %[[X]]
// CHECK-NEXT:    %[[Z:.*]] = hlep.exp %[[THETA]] hamiltonian <1, 5.000000e-01 * Z[0]> %[[Y]]
// CHECK-NEXT:    return %[[Z]]

// -----

// `sx` is `rx(pi/2)` and a global phase of pi/4; `u_zyz` is its three rotations.
// CHECK-LABEL: func.func @sx_u
// CHECK-SAME:  (%[[Q:.*]]: !hlep.lin<i1>, %[[A:.*]]: f64, %[[B:.*]]: f64, %[[C:.*]]: f64)
func.func @sx_u(%q : !hlep.lin<i1>, %a : f64, %b : f64, %c : f64) -> !hlep.lin<i1> attributes { hlep.halo } {
  %sx = hlepgate.single sx %q
  %u = hlepgate.single u_zyz(%a, %b, %c) %sx
  return %u : !hlep.lin<i1>
}
// CHECK-NEXT:    %[[HALF_PI:.*]] = arith.constant 1.5707963267948966 : f64
// CHECK-NEXT:    %[[SX:.*]] = hlep.exp %[[HALF_PI]] hamiltonian <1, 5.000000e-01 * X[0]> %[[Q]]
// CHECK-NEXT:    %[[QUARTER_PI:.*]] = arith.constant 0.78539816339744828 : f64
// CHECK-NEXT:    hlep.add_phase %[[QUARTER_PI]] : f64
// CHECK-NEXT:    %[[Z1:.*]] = hlep.exp %[[A]] hamiltonian <1, 5.000000e-01 * Z[0]> %[[SX]]
// CHECK-NEXT:    %[[Y:.*]] = hlep.exp %[[B]] hamiltonian <1, 5.000000e-01 * Y[0]> %[[Z1]]
// CHECK-NEXT:    %[[Z2:.*]] = hlep.exp %[[C]] hamiltonian <1, 5.000000e-01 * Z[0]> %[[Y]]
// CHECK-NEXT:    return %[[Z2]]

// -----

// `iswap` exchanges the bits and multiplies the states where they differ by `i`.
// CHECK-LABEL: func.func @iswap
// CHECK-SAME:  (%[[L:.*]]: !hlep.lin<i1>, %[[R:.*]]: !hlep.lin<i1>)
func.func @iswap(%l : !hlep.lin<i1>, %r : !hlep.lin<i1>) -> (!hlep.lin<i1>, !hlep.lin<i1>) attributes { hlep.halo } {
  %l1, %r1 = hlepgate.pair iswap %l, %r
  return %l1, %r1 : !hlep.lin<i1>, !hlep.lin<i1>
}
// CHECK-NEXT:    %[[S:.*]]:2 = hlep.lin (%[[LB:.*]] : i1 from %[[L]] : !hlep.lin<i1>, %[[RB:.*]] : i1 from %[[R]] : !hlep.lin<i1>)
// CHECK-NEXT:      %[[DIFFER:.*]] = arith.xori %[[LB]], %[[RB]] : i1
// CHECK-NEXT:      scf.if %[[DIFFER]] {
// CHECK-NEXT:        %[[HALF_PI:.*]] = arith.constant 1.5707963267948966 : f64
// CHECK-NEXT:        hlep.add_phase %[[HALF_PI]] : f64
// CHECK-NEXT:      }
// CHECK-NEXT:      hlep.output (%[[RB]] : i1, %[[LB]] : i1)
// CHECK-NEXT:    }
// CHECK-NEXT:    return %[[S]]#0, %[[S]]#1

// -----

// `rxx` is `hlep.exp` of half the Pauli product on the register of both qubits.
// CHECK-LABEL: func.func @rxx
// CHECK-SAME:  (%[[L:.*]]: !hlep.lin<i1>, %[[R:.*]]: !hlep.lin<i1>, %[[THETA:.*]]: f64)
func.func @rxx(%l : !hlep.lin<i1>, %r : !hlep.lin<i1>, %theta : f64) -> (!hlep.lin<i1>, !hlep.lin<i1>) attributes { hlep.halo } {
  %l1, %r1 = hlepgate.pair rxx(%theta) %l, %r
  return %l1, %r1 : !hlep.lin<i1>, !hlep.lin<i1>
}
// CHECK-NEXT:    %[[REG:.*]] = hlep.lin ({{.*}} from %[[L]] : !hlep.lin<i1>, {{.*}} from %[[R]] : !hlep.lin<i1>) -> (!hlep.lin<i2>)
// CHECK:         %[[ROT:.*]] = hlep.exp %[[THETA]] hamiltonian <2, 5.000000e-01 * X[0] * X[1]> %[[REG]]
// CHECK-NEXT:    %[[Q:.*]]:2 = hlep.lin ({{.*}} from %[[ROT]] : !hlep.lin<i2>) -> (!hlep.lin<i1>, !hlep.lin<i1>)
// CHECK:         return %[[Q]]#0, %[[Q]]#1

// -----

// `cp` is a phase controlled by `lhs`.
// CHECK-LABEL: func.func @cp
// CHECK-SAME:  (%[[C:.*]]: !hlep.lin<i1>, %[[T:.*]]: !hlep.lin<i1>, %[[ALPHA:.*]]: f64)
func.func @cp(%c : !hlep.lin<i1>, %t : !hlep.lin<i1>, %alpha : f64) -> (!hlep.lin<i1>, !hlep.lin<i1>) attributes { hlep.halo } {
  %c1, %t1 = hlepgate.pair cp(%alpha) %c, %t
  return %c1, %t1 : !hlep.lin<i1>, !hlep.lin<i1>
}
// CHECK-NEXT:    %[[R:.*]]:2 = hlep.lin (%[[CB:.*]] : i1 from %[[C]] : !hlep.lin<i1>) -> (!hlep.lin<i1>, !hlep.lin<i1>) {
// CHECK-NEXT:      %[[IF:.*]] = scf.if %[[CB]] -> (!hlep.lin<i1>) {
// CHECK-NEXT:        %[[P:.*]] = hlep.lin (%[[TB:.*]] : i1 from %[[T]] : !hlep.lin<i1>) -> (!hlep.lin<i1>) {
// CHECK-NEXT:          scf.if %[[TB]] {
// CHECK-NEXT:            hlep.add_phase %[[ALPHA]] : f64
// CHECK-NEXT:          }
// CHECK-NEXT:          hlep.output (%[[TB]] : i1)
// CHECK-NEXT:        }
// CHECK-NEXT:        scf.yield %[[P]] : !hlep.lin<i1>
// CHECK-NEXT:      } else {
// CHECK-NEXT:        scf.yield %[[T]] : !hlep.lin<i1>
// CHECK-NEXT:      }
// CHECK-NEXT:      hlep.output (%[[CB]] : i1) carrying (%[[IF]] : !hlep.lin<i1>)
// CHECK-NEXT:    }
// CHECK-NEXT:    return %[[R]]#0, %[[R]]#1

// -----

// A controlled gate applies the gate in an `scf.if` on the control's bit.
// CHECK-LABEL: func.func @controlled
// CHECK-SAME:  (%[[C:.*]]: !hlep.lin<i1>, %[[T:.*]]: !hlep.lin<i1>, %[[THETA:.*]]: f64)
func.func @controlled(%c : !hlep.lin<i1>, %t : !hlep.lin<i1>, %theta : f64)
    -> (!hlep.lin<i1>, !hlep.lin<i1>) attributes { hlep.halo } {
  %c1, %t1 = hlepgate.single rz(%theta) %t ctrl(%c)
  return %c1, %t1 : !hlep.lin<i1>, !hlep.lin<i1>
}
// CHECK-NEXT:    %[[R:.*]]:2 = hlep.lin (%[[B:.*]] : i1 from %[[C]] : !hlep.lin<i1>) -> (!hlep.lin<i1>, !hlep.lin<i1>) {
// CHECK-NEXT:      %[[IF:.*]] = scf.if %[[B]] -> (!hlep.lin<i1>) {
// CHECK-NEXT:        %[[RZ:.*]] = hlep.exp %[[THETA]] hamiltonian <1, 5.000000e-01 * Z[0]> %[[T]]
// CHECK-NEXT:        scf.yield %[[RZ]] : !hlep.lin<i1>
// CHECK-NEXT:      } else {
// CHECK-NEXT:        scf.yield %[[T]] : !hlep.lin<i1>
// CHECK-NEXT:      }
// CHECK-NEXT:      hlep.output (%[[B]] : i1) carrying (%[[IF]] : !hlep.lin<i1>)
// CHECK-NEXT:    }
// CHECK-NEXT:    return %[[R]]#0, %[[R]]#1

// -----

// Each further control nests another conditional, which passes the remaining controls through.
// CHECK-LABEL: func.func @toffoli
// CHECK-SAME:  (%[[A:.*]]: !hlep.lin<i1>, %[[B:.*]]: !hlep.lin<i1>, %[[T:.*]]: !hlep.lin<i1>)
func.func @toffoli(%a : !hlep.lin<i1>, %b : !hlep.lin<i1>, %t : !hlep.lin<i1>)
    -> (!hlep.lin<i1>, !hlep.lin<i1>, !hlep.lin<i1>) attributes { hlep.halo } {
  %c:2, %t1 = hlepgate.single x %t ctrl(%a, %b)
  return %c#0, %c#1, %t1 : !hlep.lin<i1>, !hlep.lin<i1>, !hlep.lin<i1>
}
// CHECK-NEXT:    %[[R:.*]]:3 = hlep.lin (%[[AB:.*]] : i1 from %[[A]] : !hlep.lin<i1>)
// CHECK-SAME:        -> (!hlep.lin<i1>, !hlep.lin<i1>, !hlep.lin<i1>) {
// CHECK-NEXT:      %[[OUTER:.*]]:2 = scf.if %[[AB]] -> (!hlep.lin<i1>, !hlep.lin<i1>) {
// CHECK-NEXT:        %[[INNER:.*]]:2 = hlep.lin (%[[BB:.*]] : i1 from %[[B]] : !hlep.lin<i1>)
// CHECK-SAME:            -> (!hlep.lin<i1>, !hlep.lin<i1>) {
// CHECK-NEXT:          %[[IF:.*]] = scf.if %[[BB]] -> (!hlep.lin<i1>) {
// CHECK-NEXT:            %[[X:.*]] = hlep.lin (%{{.*}} : i1 from %[[T]] : !hlep.lin<i1>)
// CHECK:                 scf.yield %[[X]] : !hlep.lin<i1>
// CHECK-NEXT:          } else {
// CHECK-NEXT:            scf.yield %[[T]] : !hlep.lin<i1>
// CHECK-NEXT:          }
// CHECK-NEXT:          hlep.output (%[[BB]] : i1) carrying (%[[IF]] : !hlep.lin<i1>)
// CHECK-NEXT:        }
// CHECK-NEXT:        scf.yield %[[INNER]]#0, %[[INNER]]#1 : !hlep.lin<i1>, !hlep.lin<i1>
// CHECK-NEXT:      } else {
// CHECK-NEXT:        scf.yield %[[B]], %[[T]] : !hlep.lin<i1>, !hlep.lin<i1>
// CHECK-NEXT:      }
// CHECK-NEXT:      hlep.output (%[[AB]] : i1) carrying (%[[OUTER]]#0 : !hlep.lin<i1>, %[[OUTER]]#1 : !hlep.lin<i1>)
// CHECK-NEXT:    }
// CHECK-NEXT:    return %[[R]]#0, %[[R]]#1, %[[R]]#2

// -----

// A controlled pair gate puts the gate under the controls; `cx` then controls `x` by `lhs` as the last control.
// CHECK-LABEL: func.func @controlled_cx
// CHECK-SAME:  (%[[C:.*]]: !hlep.lin<i1>, %[[L:.*]]: !hlep.lin<i1>, %[[R:.*]]: !hlep.lin<i1>)
func.func @controlled_cx(%c : !hlep.lin<i1>, %l : !hlep.lin<i1>, %r : !hlep.lin<i1>)
    -> (!hlep.lin<i1>, !hlep.lin<i1>, !hlep.lin<i1>) attributes { hlep.halo } {
  %c1, %l1, %r1 = hlepgate.pair cx %l, %r ctrl(%c)
  return %c1, %l1, %r1 : !hlep.lin<i1>, !hlep.lin<i1>, !hlep.lin<i1>
}
// CHECK-NEXT:    %[[OUT:.*]]:3 = hlep.lin (%[[CB:.*]] : i1 from %[[C]] : !hlep.lin<i1>)
// CHECK-NEXT:      scf.if %[[CB]] -> (!hlep.lin<i1>, !hlep.lin<i1>) {
// CHECK-NEXT:        hlep.lin (%[[LB:.*]] : i1 from %[[L]] : !hlep.lin<i1>)
// CHECK-NEXT:          scf.if %[[LB]] -> (!hlep.lin<i1>) {
// CHECK-NEXT:            hlep.lin (%{{.*}} : i1 from %[[R]] : !hlep.lin<i1>)
// CHECK-NEXT:              arith.constant true
// CHECK-NEXT:              arith.xori
// CHECK:         return %[[OUT]]#0, %[[OUT]]#1, %[[OUT]]#2

// -----

// Registers are taken apart and put together bit by bit, least-significant bit first.
// CHECK-LABEL: func.func @split_join
// CHECK-SAME:  (%[[REG:.*]]: !hlep.lin<i3>)
func.func @split_join(%reg : !hlep.lin<i3>) -> !hlep.lin<i3> attributes { hlep.halo } {
  %q:3 = hlepgate.split %reg : !hlep.lin<i3>
  %r = hlepgate.join %q#2, %q#1, %q#0 : !hlep.lin<i3>
  return %r : !hlep.lin<i3>
}
// CHECK-NEXT:    %[[Q:.*]]:3 = hlep.lin (%[[BITS:.*]] : i3 from %[[REG]] : !hlep.lin<i3>)
// CHECK-SAME:        -> (!hlep.lin<i1>, !hlep.lin<i1>, !hlep.lin<i1>) {
// CHECK-NEXT:      %[[B0:.*]] = arith.trunci %[[BITS]] : i3 to i1
// CHECK-NEXT:      %[[ONE:.*]] = arith.constant 1 : i3
// CHECK-NEXT:      %[[S1:.*]] = arith.shrui %[[BITS]], %[[ONE]] : i3
// CHECK-NEXT:      %[[B1:.*]] = arith.trunci %[[S1]] : i3 to i1
// CHECK-NEXT:      %[[TWO:.*]] = arith.constant 2 : i3
// CHECK-NEXT:      %[[S2:.*]] = arith.shrui %[[BITS]], %[[TWO]] : i3
// CHECK-NEXT:      %[[B2:.*]] = arith.trunci %[[S2]] : i3 to i1
// CHECK-NEXT:      hlep.output (%[[B0]] : i1, %[[B1]] : i1, %[[B2]] : i1)
// CHECK-NEXT:    }
// CHECK-NEXT:    %[[R:.*]] = hlep.lin (%[[A:.*]] : i1 from %[[Q]]#2 : !hlep.lin<i1>, %[[B:.*]] : i1 from %[[Q]]#1 : !hlep.lin<i1>, %[[C:.*]] : i1 from %[[Q]]#0 : !hlep.lin<i1>)
// CHECK-SAME:        -> (!hlep.lin<i3>) {
// CHECK-NEXT:      %[[EA:.*]] = arith.extui %[[A]] : i1 to i3
// CHECK-NEXT:      %[[EB:.*]] = arith.extui %[[B]] : i1 to i3
// CHECK-NEXT:      %[[ONE:.*]] = arith.constant 1 : i3
// CHECK-NEXT:      %[[SB:.*]] = arith.shli %[[EB]], %[[ONE]] : i3
// CHECK-NEXT:      %[[AB:.*]] = arith.ori %[[EA]], %[[SB]] : i3
// CHECK-NEXT:      %[[EC:.*]] = arith.extui %[[C]] : i1 to i3
// CHECK-NEXT:      %[[TWO:.*]] = arith.constant 2 : i3
// CHECK-NEXT:      %[[SC:.*]] = arith.shli %[[EC]], %[[TWO]] : i3
// CHECK-NEXT:      %[[ABC:.*]] = arith.ori %[[AB]], %[[SC]] : i3
// CHECK-NEXT:      hlep.output (%[[ABC]] : i3)
// CHECK-NEXT:    }
// CHECK-NEXT:    return %[[R]]
