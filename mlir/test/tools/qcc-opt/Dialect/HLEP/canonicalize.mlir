// RUN: qcc-opt %s --canonicalize | FileCheck %s

// An unused coin flip is not dead code.
// TODO: It should be.

// CHECK-LABEL: func.func @unused_coin_flip
// CHECK:         hlep.lin () -> (i1)
func.func @unused_coin_flip() attributes { hlep.halo } {
    %r = hlep.lin () -> (i1) {
        %p = hlep.lin () -> (!hlep.lin<!hlep.x<1>>) {
            %c = hlep.constant "+" : !hlep.x<1>
            hlep.output (%c : !hlep.x<1>)
        }
        %z = hlep.base_change %p : !hlep.lin<!hlep.x<1>> -> !hlep.lin<i1>
        %b = hlep.lin (%zb : i1 from %z : !hlep.lin<i1>) -> (i1) {
            hlep.output () carrying (%zb : i1)
        }
        hlep.output () carrying (%b : i1)
    }
    return
}

// CHECK-LABEL: func.func @unused_pure_lin
// CHECK-NOT:     hlep.lin
// CHECK:         return
func.func @unused_pure_lin(%a : i1) attributes { hlep.halo } {
    %r = hlep.lin () -> (i1) {
        %x = arith.xori %a, %a : i1
        hlep.output () carrying (%x : i1)
    }
    return
}

// A phase acts on the quantum state: it is not dead, neither as a global
// phase nor as a phase controlled on a delinearized value.

// CHECK-LABEL: func.func @global_phase
// CHECK:         hlep.add_phase
func.func @global_phase() attributes { hlep.halo } {
    %pi = arith.constant 3.141592653589793 : f64
    hlep.add_phase %pi : f64
    return
}

// CHECK-LABEL: func.func @controlled_phase
// CHECK:         scf.if
// CHECK-NEXT:      hlep.add_phase
func.func @controlled_phase(%s : !hlep.lin<i1>) -> !hlep.lin<i1> attributes { hlep.halo } {
    %o = hlep.lin (%b : i1 from %s : !hlep.lin<i1>) -> (!hlep.lin<i1>) {
        scf.if %b {
            %pi = arith.constant 3.141592653589793 : f64
            hlep.add_phase %pi : f64
        }
        hlep.output (%b : i1)
    }
    return %o : !hlep.lin<i1>
}
