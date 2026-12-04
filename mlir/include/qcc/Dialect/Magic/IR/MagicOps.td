// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#ifndef INCLUDE_QCC_DIALECT_MAGIC_IR_MAGICOPS_TD_
#define INCLUDE_QCC_DIALECT_MAGIC_IR_MAGICOPS_TD_

include "qcc/Dialect/Magic/IR/MagicDialect.td"
include "qcc/Dialect/Magic/IR/MagicAttrs.td"
include "qcc/Dialect/Magic/IR/MagicTypes.td"

include "mlir/IR/CommonAttrConstraints.td"
include "mlir/IR/OpBase.td"
include "mlir/Interfaces/SideEffectInterfaces.td"

//===----------------------------------------------------------------------===//
// Magic traits
//===----------------------------------------------------------------------===//

// Chain values are affine: In our case this means at most one use. This works because magic ops are only valid
// directly inside a single-block `func.func` and all chain values originate from magic ops (not e.g. block arguments).
def Magic_AffineChains : NativeOpTrait<"AffineChains"> {
  let cppNamespace = "::qcc::magic";
}

// The op is native to the MAGIC architecture and may reach the exporter; ops without it are intermediate and have to
// be lowered first.
def Magic_Native : NativeOpTrait<"Native"> {
  let cppNamespace = "::qcc::magic";
}

//===----------------------------------------------------------------------===//
// Magic operations
//===----------------------------------------------------------------------===//

// All ops are free of memory effects, but deliberately not `Pure`: the chain values are affine, so folding or
// hoisting must never duplicate them.
class Magic_Op<string mnemonic, list<Trait> traits = []>
    : Op<Magic_Dialect, mnemonic, !listconcat(traits, [NoMemoryEffect, Magic_AffineChains])>;

// An op that transforms one chain in place: the chain type does not change.
class Magic_SameChainOp<string mnemonic, list<Trait> traits = []>
    : Magic_Op<mnemonic, !listconcat(traits, [AllTypesMatch<["chain_in", "chain_out"]>])> {
  let results = (outs Magic_IonChainType:$chain_out);
}

// A single-ion gate: the same gate applied to the ions in `ions` (ids, not positions) of one chain. The ids are
// listed in increasing order.
class Magic_SingleIonGateOp<string mnemonic, list<Trait> traits = []> : Magic_SameChainOp<mnemonic, traits> {
  let assemblyFormat = [{
        $chain_in custom<IonList>($ions) attr-dict `:` type($chain_in)
    }];
  let hasVerifier = 1;
}

def Magic_InitOp : Magic_Op<"init", [Magic_Native]> {
  let summary = "creates the initial chain values";
  let description = [{
        All ions are active. The trap ids increase in result order, and so do the ion ids, trap by trap. Neither needs
        to be dense: a program need not use all traps of the device.

        Each function (program) must hold at most one `magic.init`.

        The op decides how many ions the program loads into each trap. Whether that fits the capacities of the device
        is checked by the `magic-verify` pass, not here.

        Canonicalization drops the traps whose chain is unused. The ion ids of the other traps stay as they are.

        Example:
        ```mlir
        // Creates two traps (ids 0 and 3) with 2 and 1 ions respectively.
        %t0, %t1 = magic.init : !magic.ion_chain<0, [0:1, 1:1]>, !magic.ion_chain<3, [2:1]>
        ```
    }];

  let results = (outs Variadic<Magic_IonChainType>:$chains);

  let assemblyFormat = [{
        attr-dict `:` type($chains)
    }];
  let hasVerifier = 1;
  let hasCanonicalizeMethod = 1;

  let extraClassDeclaration = [{
        /// The trap ids of the chains, in result order.
        ::llvm::SmallVector<int64_t> getTraps();
    }];
}

def Magic_ZXZOp : Magic_SingleIonGateOp<"zxz"> {
  let summary = "general single-ion rotation Rz(z2)·Rx(x)·Rz(z1)";
  let description = [{
        Applies `Rz(z2[k])·Rx(x[k])·Rz(z1[k])` to ion `ions[k]`, `z1` first.

        Example:
        ```mlir
        %c1 = magic.zxz %c0 ions [0, 2] {z1 = [0.0, 1.5708], x = [3.1416, 1.5708], z2 = [0.0, -1.5708]} : !chain
        ```
    }];

  let arguments = (ins Magic_IonChainType:$chain_in,
                       DenseI64ArrayAttr:$ions,
                       F64ArrayAttr:$z1,
                       F64ArrayAttr:$x,
                       F64ArrayAttr:$z2);

  let builders = [
    // The gate with angles `z1[k]`, `x[k]`, `z2[k]` on ion `ions[k]` of `chain`. The ions may come in any order: they
    // are sorted by id, the angles along with them.
    OpBuilder<(ins "::mlir::Value":$chain, "::llvm::ArrayRef<int64_t>":$ions, "::llvm::ArrayRef<double>":$z1,
                   "::llvm::ArrayRef<double>":$x, "::llvm::ArrayRef<double>":$z2)>
  ];
}

def Magic_RZOp : Magic_SingleIonGateOp<"rz", [Magic_Native]> {
  let summary = "Z rotation on single ions";
  let description = [{
        Applies `Rz(angles[k])` to ion `ions[k]`. Zero duration.

        Example:
        ```mlir
        %c1 = magic.rz %c0 ions [1] {angles = [0.7854]} : !chain
        ```
    }];

  let arguments = (ins Magic_IonChainType:$chain_in,
                       DenseI64ArrayAttr:$ions,
                       F64ArrayAttr:$angles);

  // With all angles zero (wrapped into (-pi, pi]) it is a no-op.
  let hasFolder = 1;

  // Merges two consecutive `rz`, drops zero angles.
  let hasCanonicalizeMethod = 1;

  let builders = [
    // `rz(angles[k])` on ion `ions[k]` of `chain`. The ions may come in any order: they are sorted by id, the angles
    // along with them.
    OpBuilder<(ins "::mlir::Value":$chain, "::llvm::ArrayRef<int64_t>":$ions, "::llvm::ArrayRef<double>":$angles)>
  ];
}

def Magic_SymZXZOp : Magic_SingleIonGateOp<"sym_zxz", [Magic_Native]> {
  let summary = "symmetric single-ion rotation Rz(-z)·Rx(x)·Rz(z)";
  let description = [{
        Applies `Rz(-z[k])·Rx(x[k])·Rz(z[k])` to ion `ions[k]`. Zero duration.

        Example:
        ```mlir
        %c1 = magic.sym_zxz %c0 ions [0, 2] {z = [1.5708, 0.0], x = [1.5708, 3.1416]} : !chain
        ```
    }];

  let arguments = (ins Magic_IonChainType:$chain_in,
                       DenseI64ArrayAttr:$ions,
                       F64ArrayAttr:$z,
                       F64ArrayAttr:$x);

  let builders = [
    // The gate with angles `z[k]`, `x[k]` on ion `ions[k]` of `chain`. The ions may come in any order: they are
    // sorted by id, the angles along with them.
    OpBuilder<(ins "::mlir::Value":$chain, "::llvm::ArrayRef<int64_t>":$ions, "::llvm::ArrayRef<double>":$z,
                   "::llvm::ArrayRef<double>":$x)>
  ];
}

def Magic_ActiveZZOp : Magic_SameChainOp<"active_zz"> {
  let summary = "ZZ interaction between the active ions of a chain";
  let description = [{
        Applies `exp(-i/4 Σ_{i≠j} A_ij Z_i Z_j)` over the *active* ions of the chain in position order, where `A` is
        `angles`, a `k x k` matrix for `k` active ions, symmetric with zero diagonal. `rzz(θ)` between the active ions
        at active-positions `i` and `j` is `A_ij = A_ji = θ`.

        Its physical realization through `delay`s depends on the coupling (J) matrix of the device.

        Example (two active ions):
        ```mlir
        %c1 = magic.active_zz %c0 {angles = dense<[[0.0, 1.5708], [1.5708, 0.0]]> : tensor<2x2xf64>} : !chain
        ```
    }];

  let arguments = (ins Magic_IonChainType:$chain_in,
                       F64ElementsAttr:$angles);

  let assemblyFormat = [{
        $chain_in attr-dict `:` type($chain_in)
    }];
  let hasVerifier = 1;

  // With a zero matrix (wrapped into (-pi, pi]) it is a no-op.
  let hasFolder = 1;

  // Merges two consecutive `active_zz`: the angles add up entrywise (wrapped into (-pi, pi]).
  let hasCanonicalizeMethod = 1;

  let builders = [
    // `rzz(angle)` between the ions `ionA` and `ionB` (ids) of `chain`, both active; every other entry is zero.
    OpBuilder<(ins "::mlir::Value":$chain, "int64_t":$ionA, "int64_t":$ionB, "double":$angle)>
  ];
}

def Magic_DelayOp : Magic_SameChainOp<"delay", [Magic_Native]> {
  let summary = "lets the permanent coupling act between the active ions for a while";
  let description = [{
        Waits `ticks` times the device's time unit. During that time the ZZ coupling acts between all active ions of
        the chain: a delay of `t` seconds applies `exp(i t/2 Σ_{i<j} J_ij Z_i Z_j) = exp(i t/4 Σ_{i≠j} J_ij Z_i Z_j)`
        over the active ions, where `J` is the device's coupling matrix for the ions present in the trap (active or
        not), in rad/s. That is `active_zz` with `angles = -t * J` (note the opposite sign).

        Example:
        ```mlir
        %c1 = magic.delay %c0 {ticks = 2491} : !chain
        ```
    }];

  let arguments = (ins Magic_IonChainType:$chain_in,
                       ConfinedAttr<I64Attr, [IntNonNegative]>:$ticks);

  let assemblyFormat = [{
        $chain_in attr-dict `:` type($chain_in)
    }];

  // A delay of zero ticks is a no-op.
  let hasFolder = 1;
}

// Switches ions of one chain off (`recode`) or on (`decode`). Which ions follows from the types.
class Magic_IonActivationOp<string mnemonic> : Magic_Op<mnemonic, [Magic_Native]> {
  let arguments = (ins Magic_IonChainType:$chain_in);
  let results = (outs Magic_IonChainType:$chain_out);

  let assemblyFormat = [{
        $chain_in attr-dict `:` type($chain_in) `->` type($chain_out)
    }];
  let hasVerifier = 1;

  // Merges with a directly preceding recode or decode: the same kind becomes one op, the opposite kind cancels the
  // ions both change.
  let hasCanonicalizeMethod = 1;

  let builders = [
    // Toggles the activation of the ions `ions` (ids) of `chain`. An ion already in the target state fails the
    // verifier.
    OpBuilder<(ins "::mlir::Value":$chain, "::llvm::ArrayRef<int64_t>":$ions)>
  ];
}

def Magic_RecodeOp : Magic_IonActivationOp<"recode"> {
  let summary = "switches ions off";
  let description = [{
        Switches one or more ions of the chain off. Which ions follows from the types: operand and result hold the same
        ions in the same order, and every ion whose activation differs goes from active to inactive. Zero duration.

        Example (ion 0 becomes inactive):
        ```mlir
        %c1 = magic.recode %c0 : !magic.ion_chain<0, [2:1, 3:1, 0:1]> -> !magic.ion_chain<0, [2:1, 3:1, 0:0]>
        ```
    }];
}

def Magic_DecodeOp : Magic_IonActivationOp<"decode"> {
  let summary = "switches ions on";
  let description = [{
        Switches one or more ions of the chain on. Which ions follows from the types: operand and result hold the same
        ions in the same order, and every ion whose activation differs goes from inactive to active. Zero duration.

        Example (ion 0 becomes active):
        ```mlir
        %c1 = magic.decode %c0 : !magic.ion_chain<0, [2:1, 3:1, 0:0]> -> !magic.ion_chain<0, [2:1, 3:1, 0:1]>
        ```
    }];
}

def Magic_ShuttleOp : Magic_Op<"shuttle", [Magic_Native]> {
  let summary = "moves the front ion of one trap to the front of another";
  let description = [{
        Moves the front ion of `from` and inserts it at the front of `to`, activation kept, everything else
        unchanged. The two chains belong to different traps. Zero duration; a sync point for the two traps.

        Which ion moves follows from the types. Shuttling is front to front on both sides: the machine can only move
        the ion at the open end of a chain, and that is an architectural invariant rather than per-device data, so the
        op verifier enforces it instead of the final verification pass.

        Example:
        ```mlir
        %f1, %t1 = magic.shuttle %f0, %t0 : !magic.ion_chain<0, [2:1, 3:1, 0:0]>, !magic.ion_chain<1, [1:1]>
                                         -> !magic.ion_chain<0, [3:1, 0:0]>, !magic.ion_chain<1, [2:1, 1:1]>
        ```
    }];

  let arguments = (ins Magic_IonChainType:$from_in,
                       Magic_IonChainType:$to_in);
  let results = (outs Magic_IonChainType:$from_out,
                      Magic_IonChainType:$to_out);

  let assemblyFormat = [{
        $from_in `,` $to_in attr-dict `:` type($from_in) `,` type($to_in) `->` type($from_out) `,` type($to_out)
    }];
  let hasVerifier = 1;

  let builders = [
    // Moves the front ion of `from` to the front of `to`; the result types follow.
    OpBuilder<(ins "::mlir::Value":$from, "::mlir::Value":$to)>
  ];

  let extraClassDeclaration = [{
        /// The id of the ion that moves.
        int64_t getMovedIon() { return getToOut().getType().getSlots().front().ion; }
    }];
}

def Magic_MZDOp : Magic_Op<"mzd", [Magic_Native]> {
  let summary = "destructively measures every ion of a chain";
  let description = [{
        Measures all ions of the chain in the computational basis and yields one `i1` per ion, in position order.

        Example:
        ```mlir
        %m2, %m3, %m0 = magic.mzd %c : !magic.ion_chain<0, [2:1, 3:1, 0:0]> -> i1, i1, i1
        ```
    }];

  let arguments = (ins Magic_IonChainType:$chain);
  let results = (outs Variadic<I1>:$bits);

  let assemblyFormat = [{
        $chain attr-dict `:` type($chain) `->` type($bits)
    }];
  let hasVerifier = 1;
}

def Magic_InterTrapZZOp : Magic_Op<"inter_trap_zz", [AllTypesMatch<["a_in", "a_out"]>,
                                                     AllTypesMatch<["b_in", "b_out"]>]> {
  let summary = "rzz between two ions in different traps";
  let description = [{
        Applies `rzz(angle) = exp(-i angle/2 Z⊗Z)` between ion `ions[0]` of chain `a` and ion `ions[1]` of chain `b`,
        which belong to different traps. The ions are listed in increasing order. It requires shuttling, so the op is a
        sync point in the making.

        Example:
        ```mlir
        %a1, %b1 = magic.inter_trap_zz %a0, %b0 ions [1, 2] {angle = 1.5708} : !chain_a, !chain_b
        ```
    }];

  let arguments = (ins Magic_IonChainType:$a_in,
                       Magic_IonChainType:$b_in,
                       DenseI64ArrayAttr:$ions,
                       F64Attr:$angle);
  let results = (outs Magic_IonChainType:$a_out,
                      Magic_IonChainType:$b_out);

  let assemblyFormat = [{
        $a_in `,` $b_in custom<IonList>($ions) attr-dict `:` type($a_in) `,` type($b_in)
    }];
  let hasVerifier = 1;

  // A zero angle (wrapped into (-pi, pi]) is a no-op.
  let hasFolder = 1;

  // Merges two consecutive `inter_trap_zz` on the same ions: the angles add up (wrapped into (-pi, pi]).
  let hasCanonicalizeMethod = 1;
}

def Magic_SwapOp : Magic_SameChainOp<"swap"> {
  let summary = "logical swap of two ions of a chain";
  let description = [{
        Swaps the quantum information of the two ions `ions[0]` and `ions[1]` of the chain.

        Example:
        ```mlir
        %c1 = magic.swap %c0 ions [0, 4] : !chain
        ```
    }];

  let arguments = (ins Magic_IonChainType:$chain_in,
                       DenseI64ArrayAttr:$ions);

  let assemblyFormat = [{
        $chain_in custom<IonList>($ions) attr-dict `:` type($chain_in)
    }];
  let hasVerifier = 1;

  let builders = [
    // Swaps the ions `ionA` and `ionB` (ids) of `chain`, given in either order.
    OpBuilder<(ins "::mlir::Value":$chain, "int64_t":$ionA, "int64_t":$ionB)>
  ];
}

#endif // INCLUDE_QCC_DIALECT_MAGIC_IR_MAGICOPS_TD_
