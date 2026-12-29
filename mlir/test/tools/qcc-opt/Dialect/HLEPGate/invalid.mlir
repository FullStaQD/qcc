// RUN: qcc-opt %s --split-input-file --verify-diagnostics

func.func @missing_angle(%q : !hlep.lin<i1>) -> !hlep.lin<i1> attributes { hlep.halo } {
    // expected-error @below {{expected 1 angle(s) for gate 'rx', got 0}}
    %r = hlepgate.single rx %q
    return %r : !hlep.lin<i1>
}

// -----

func.func @extra_angle(%q : !hlep.lin<i1>, %a : f64) -> !hlep.lin<i1> attributes { hlep.halo } {
    // expected-error @below {{expected 0 angle(s) for gate 'h', got 1}}
    %r = hlepgate.single h(%a) %q
    return %r : !hlep.lin<i1>
}

// -----

func.func @pair_missing_angle(%a : !hlep.lin<i1>, %b : !hlep.lin<i1>) -> (!hlep.lin<i1>, !hlep.lin<i1>) attributes { hlep.halo } {
    // expected-error @below {{expected 1 angle(s) for gate 'cp', got 0}}
    %r:2 = hlepgate.pair cp %a, %b
    return %r#0, %r#1 : !hlep.lin<i1>, !hlep.lin<i1>
}

// -----

func.func @ext_missing_angle(%q : !hlep.lin<i1>) -> !hlep.lin<i1> attributes { hlep.halo } {
    // expected-error @below {{expected 1 angle(s) for gate 'p', got 0}}
    %r = hlepgate.ext p %q
    return %r : !hlep.lin<i1>
}

// -----

// `p` is not a gate of the qcc gate set, but of `hlepgate.ext`.

func.func @p_is_ext(%q : !hlep.lin<i1>, %a : f64) -> !hlep.lin<i1> attributes { hlep.halo } {
    // expected-error @below {{expected one of [x, y, z, h, s, sdg, t, tdg, sx, sxdg, rx, ry, rz, u_zxz, u_zyz] for single-qubit gate kind, got: p}}
    // expected-error @below {{failed to parse Qcc_SingleGateKindAttr parameter 'value'}}
    %r = hlepgate.single p(%a) %q
    return %r : !hlep.lin<i1>
}

// -----

// Discarding an unmeasured qubit is the linearized discard, which is not
// physical.

func.func @sink_unmeasured(%q : !hlep.lin<i1>) attributes { hlep.halo } {
    // expected-error @below {{expected the qubit to come from a 'hlepgate.measure'}}
    hlepgate.sink %q
    return
}

// -----

func.func @join_width(%a : !hlep.lin<i1>, %b : !hlep.lin<i1>) -> !hlep.lin<i3> attributes { hlep.halo } {
    // expected-error @below {{expected a register of 2 qubits, got '!hlep.lin<i3>'}}
    %r = hlepgate.join %a, %b : !hlep.lin<i3>
    return %r : !hlep.lin<i3>
}

// -----

func.func @split_non_register(%x : !hlep.lin<!hlep.x<2>>) -> (!hlep.lin<i1>, !hlep.lin<i1>) attributes { hlep.halo } {
    // expected-error @below {{expected a '!hlep.lin<i<n>>' register}}
    %q:2 = hlepgate.split %x : !hlep.lin<!hlep.x<2>>
    return %q#0, %q#1 : !hlep.lin<i1>, !hlep.lin<i1>
}

// -----

// The ops take part in the halo linearity check.

func.func @gate_result_unused(%q : !hlep.lin<i1>) attributes { hlep.halo } {
    // expected-error @below {{is subject to linearity, but is never used}}
    %r = hlepgate.single h %q
    return
}

// -----

// Like the HLEP ops they denote, the ops live in haloed functions.

func.func @not_haloed() {
    // expected-error @below {{expected to be nested within a 'hlep.halo'-attributed function}}
    %q = hlepgate.alloc
    return
}
