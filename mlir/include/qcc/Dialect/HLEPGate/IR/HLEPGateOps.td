// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#ifndef INCLUDE_QCC_DIALECT_HLEPGATE_IR_HLEPGATEOPS_TD_
#define INCLUDE_QCC_DIALECT_HLEPGATE_IR_HLEPGATEOPS_TD_

include "qcc/Dialect/HLEPGate/IR/HLEPGateAttrs.td"
include "qcc/Dialect/HLEPGate/IR/HLEPGateDialect.td"
include "qcc/Dialect/HLEPGate/IR/HLEPGateInterfaces.td"
include "qcc/Dialect/HLEP/IR/HLEPInterfaces.td"
include "qcc/Dialect/Qcc/IR/QccAttrs.td"
include "qcc/Dialect/Qcc/IR/QccInterfaces.td"

include "mlir/IR/OpBase.td"
include "mlir/Interfaces/InferTypeOpInterface.td"
include "mlir/Interfaces/SideEffectInterfaces.td"

//===----------------------------------------------------------------------===//
// Type constraints
//===----------------------------------------------------------------------===//

def HLEPGate_Qubit : Type<CPred<"::qcc::hlepgate::isQubitType($_self)">, "single qubit ('!hlep.lin<i1>')",
                          "::qcc::hlep::LinType"> {
  let builderCall = "::qcc::hlepgate::getQubitType($_builder.getContext())";
}

def HLEPGate_Register : Type<CPred<"::qcc::hlepgate::getRegisterWidth($_self).has_value()">,
                             "qubit register ('!hlep.lin<i<n>>')", "::qcc::hlep::LinType">;

//===----------------------------------------------------------------------===//
// HLEPGate operations
//===----------------------------------------------------------------------===//

// Every op handles `!hlep.lin<...>` values, so it is linearity-aware: the
// halo linearity checker of HLEP verifies that each of its qubit operands and
// results is used exactly once. Like the HLEP ops it denotes, it must be nested
// within a `hlep.halo`-attributed function.
class HLEPGateOp<string mnemonic, list<Trait> traits = []>
    : Op<HLEPGateDialect, mnemonic,
         !listconcat(traits, [HLEP_LinearityAwareOpInterface, HLEP_InHaloedFunction])>;

def AllocOp : HLEPGateOp<"alloc"> {
  let summary = "Allocates a fresh qubit in the |0> state.";
  let description = [{
      Denotes `hlep.lin () -> (!hlep.lin<i1>)` outputting the
      constant `false`.

      Example:
      ```mlir
      %q = hlepgate.alloc
      ```
  }];

  let results = (outs Res<HLEPGate_Qubit, "", [MemAlloc<Qcc_QubitResource>]>:$result);
  let assemblyFormat = "attr-dict";
}

// A (multi-)controlled gate: the angles, the controls and the targets as
// operands, the controls and the targets as results. The verifier checks the
// number of angles against the gate kind.
class HLEPGateGateOp<string mnemonic, list<Trait> traits = []>
    : HLEPGateOp<mnemonic, !listconcat(traits, [
          Pure, AttrSizedOperandSegments, InferTypeOpAdaptor,
          DeclareOpInterfaceMethods<HLEPGate_GateOpInterface, ["getNumTargets", "cloneWith"]>])> {
  let hasVerifier = 1;
}

def SingleOp : HLEPGateGateOp<"single"> {
  let summary = "A (multi-)controlled single-qubit gate of the qcc gate set.";
  let description = [{
      Applies the gate `kind` of the qcc gate set (see `SingleGateKind`) to `target` if all `controls` are |1⟩. A
      parametrized kind takes its angles as operands. The results are the controls, in order, followed by the
      target.

      Unlike in the dialects of the qcc gate set, the gate is exact, global phase included: it is the unitary of
      the usual circuit model, e.g. `rz(a) = exp(-i a Z / 2)`, `sx = sqrt(x)` and `u_zxz(z1, x, z2) = rz(z2) rx(x)
      rz(z1)`. That is what makes controlling it meaningful. The op denotes a `hlep.lin` op per control, each
      applying the gate on the remaining controls and the target in an `scf.if` on its bit, around the gate itself
      (see `--hlepgate-to-hlep`).

      Example:
      ```mlir
      %t1 = hlepgate.single h %t0
      %t2 = hlepgate.single rz(%angle) %t1
      %c0, %c1, %t3 = hlepgate.single x %t2 ctrl(%a, %b)
      ```
  }];

  let arguments = (ins Qcc_SingleGateKindAttr:$kind,
                       Variadic<F64>:$params,
                       Variadic<HLEPGate_Qubit>:$controls,
                       HLEPGate_Qubit:$target);
  let results = (outs Variadic<HLEPGate_Qubit>:$controlsOut,
                      HLEPGate_Qubit:$targetOut);

  let assemblyFormat = [{
      $kind (`(` $params^ `)`)? $target (`ctrl` `(` $controls^ `)`)? attr-dict
  }];

  let hasFolder = 1;
}

def PairOp : HLEPGateGateOp<"pair"> {
  let summary = "A (multi-)controlled two-qubit gate of the qcc gate set.";
  let description = [{
      Applies the gate `kind` of the qcc gate set (see `PairGateKind`) to `lhs` and `rhs` if all `controls` are |1⟩.
      For the controlled kinds (`cx`, `cp`, ...), `lhs` is the control. A parametrized kind takes its angles as
      operands. The results are the controls, in order, followed by `lhs` and `rhs`.

      Like `hlepgate.single`, the gate is exact, global phase included, e.g. `rzz(a) = exp(-i a Z⊗Z / 2)`.

      Example:
      ```mlir
      %c1, %t1 = hlepgate.pair cx %c0, %t0
      %a1, %b1 = hlepgate.pair rzz(%angle) %a0, %b0
      %c2, %a2, %b2 = hlepgate.pair swap %a1, %b1 ctrl(%c1)
      ```
  }];

  let arguments = (ins Qcc_PairGateKindAttr:$kind,
                       Variadic<F64>:$params,
                       Variadic<HLEPGate_Qubit>:$controls,
                       HLEPGate_Qubit:$lhs,
                       HLEPGate_Qubit:$rhs);
  let results = (outs Variadic<HLEPGate_Qubit>:$controlsOut,
                      HLEPGate_Qubit:$lhsOut,
                      HLEPGate_Qubit:$rhsOut);

  let assemblyFormat = [{
      $kind (`(` $params^ `)`)? $lhs `,` $rhs (`ctrl` `(` $controls^ `)`)? attr-dict
  }];

  let hasFolder = 1;
}

def ExtOp : HLEPGateGateOp<"ext"> {
  let summary = "A (multi-)controlled single-qubit gate beyond the qcc gate set.";
  let description = [{
      Applies the gate `kind` (see `ExtGateKind`) to `target` if all `controls` are |1⟩, like `hlepgate.single`.
      These are gates that equal a gate of the qcc gate set up to a global phase, which only matters once they are
      controlled: `p(a) = diag(1, e^{ia})` is `rz(a)` times `e^{ia/2}`, so a controlled `p` is not a controlled
      `rz`.

      Example:
      ```mlir
      %t1 = hlepgate.ext p(%angle) %t0
      %c1, %t2 = hlepgate.ext p(%angle) %t1 ctrl(%c0)
      ```
  }];

  let arguments = (ins HLEPGate_ExtGateKindAttr:$kind,
                       Variadic<F64>:$params,
                       Variadic<HLEPGate_Qubit>:$controls,
                       HLEPGate_Qubit:$target);
  let results = (outs Variadic<HLEPGate_Qubit>:$controlsOut,
                      HLEPGate_Qubit:$targetOut);

  let assemblyFormat = [{
      $kind (`(` $params^ `)`)? $target (`ctrl` `(` $controls^ `)`)? attr-dict
  }];
}

def MeasureOp : HLEPGateOp<"measure", [MemoryEffects<[MemRead<HLEP_WorldResource>,
                                                    MemWrite<HLEP_WorldResource>]>]> {
  let summary = "Measures a qubit in the computational basis, keeping it.";
  let description = [{
      Denotes `hlep.lin (%b : i1 from %q) -> (!hlep.lin<i1>, i1)
      { hlep.output (%b : i1) carrying (%b : i1) }`: the qubit
      collapses to the basis state of the outcome.

      The outcome is the value of the hidden world index, which the op reads
      and advances: it is not `Pure`, so that two measurements are never
      merged, hoisted out of a loop, or erased.

      Example:
      ```mlir
      %q1, %bit = hlepgate.measure %q0
      ```
  }];

  let arguments = (ins HLEPGate_Qubit:$qubit);
  let results = (outs HLEPGate_Qubit:$qubitOut, I1:$outcome);
  let assemblyFormat = "$qubit attr-dict";
}

def SinkOp : HLEPGateOp<"sink"> {
  let summary = "Discards a measured qubit.";
  let description = [{
      Discards a qubit that has just been measured. Denotes
      `hlep.lin (%b : i1 from %q) -> () { hlep.output () }`, the
      linearization of the classical discard. Together with the measurement,
      this is the same as `hlep.lin (%b : i1 from %q) -> (i1)
      { hlep.output () carrying (%b : i1) }`, i.e. tracing the qubit out.

      Discarding an unmeasured qubit on its own is not a physical operation.
      The verifier therefore requires the operand to be the qubit result of a
      `hlepgate.measure`.

      Example:
      ```mlir
      %q1, %bit = hlepgate.measure %q0
      hlepgate.sink %q1
      ```
  }];

  let arguments = (ins Arg<HLEPGate_Qubit, "", [MemFree<Qcc_QubitResource>]>:$qubit);
  let assemblyFormat = "$qubit attr-dict";
  let hasVerifier = 1;
}

def SplitOp : HLEPGateOp<"split", [Pure, InferTypeOpAdaptor]> {
  let summary = "Splits a qubit register into its qubits.";
  let description = [{
      Pure rewiring: the results are the qubits of `reg`,
      least-significant bit first. Denotes the `hlep.lin` op whose
      output `j` is bit `j` of the input.

      Example:
      ```mlir
      %q:4 = hlepgate.split %reg : !hlep.lin<i4>
      ```
  }];

  let arguments = (ins HLEPGate_Register:$reg);
  let results = (outs Variadic<HLEPGate_Qubit>:$qubits);
  let assemblyFormat = "$reg attr-dict `:` qualified(type($reg))";
  let hasFolder = 1;
}

def JoinOp : HLEPGateOp<"join", [Pure]> {
  let summary = "Joins qubits into a qubit register.";
  let description = [{
      Pure rewiring, the inverse of `hlepgate.split`: qubit `j` becomes bit
      `j` of the register.

      Example:
      ```mlir
      %reg = hlepgate.join %q0, %q1, %q2, %q3 : !hlep.lin<i4>
      ```

      The verifier checks that the register has one bit per qubit.
  }];

  let arguments = (ins Variadic<HLEPGate_Qubit>:$qubits);
  let results = (outs HLEPGate_Register:$reg);
  let assemblyFormat = "$qubits attr-dict `:` qualified(type($reg))";
  let hasVerifier = 1;
  let hasFolder = 1;
}

#endif // INCLUDE_QCC_DIALECT_HLEPGATE_IR_HLEPGATEOPS_TD_
