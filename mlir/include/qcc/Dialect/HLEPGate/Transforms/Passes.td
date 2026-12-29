// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#ifndef INCLUDE_QCC_DIALECT_HLEPGATE_TRANSFORMS_PASSES_TD_
#define INCLUDE_QCC_DIALECT_HLEPGATE_TRANSFORMS_PASSES_TD_

include "mlir/Pass/PassBase.td"

def HLEPGateToHLEP : Pass<"hlepgate-to-hlep"> {
  let summary = "Replaces every `hlepgate` op by the `hlep` ops it denotes.";

  let description = [{
      Spells out each `hlepgate` op in HLEP, mostly as a `hlep.lin` op whose body is the classical action of the gate
      on the basis states. Types are unchanged: a qubit is a `!hlep.lin<i1>` value either way.

      - `alloc` outputs the constant `false`.
      - `measure` outputs and carries the bit; `sink` discards it.
      - `split` takes the bits of the register apart (`arith.shrui`, `arith.trunci`), `join` puts them together
        (`arith.extui`, `arith.shli`, `arith.ori`).
      - The gates without controls:
        - `x` flips the bit (`arith.xori`).
        - `z`, `s`, `sdg`, `t`, `tdg` and `p` multiply the |1⟩ state by a phase: `hlep.add_phase` in an `scf.if` on
          the bit.
        - `h` maps the bit to an X-basis constant (`-` for 1, `+` for 0), followed by `hlep.base_change` back to the
          Z basis.
        - `y` is `i * x * z`: a `z`, an `x` and a global phase of pi/2.
        - `rx`, `ry` and `rz` are `hlep.exp` of half the Pauli operator; `sx` and `sxdg` are `rx(+-pi/2)` and a global
          phase of `+-pi/4`; `u_zxz` and `u_zyz` are their three rotations.
        - `cx`, `cy`, `cz`, `cp` and `crz` are `x`, `y`, `z`, `p` and `rz` controlled by `lhs` (see below).
        - `swap` exchanges the bits; `iswap` also multiplies the states where they differ by `i`.
        - `rxx`, `ryy` and `rzz` are `hlep.exp` of half the Pauli product on the register of both qubits, `lhs` being
          bit 0.
      - A gate with controls delinearizes the first control and applies the gate on the remaining controls in the
        then-branch of an `scf.if` on its bit; the else-branch passes the qubits through. The gates above are exact,
        global phase included, so this is the controlled gate.

      Example:

      ```mlir
      %c1, %t1 = hlepgate.single x %t ctrl(%c)
      ```

      becomes

      ```mlir
      %c1, %t1 = hlep.lin (%b : i1 from %c : !hlep.lin<i1>) -> (!hlep.lin<i1>, !hlep.lin<i1>) {
        %r = scf.if %b -> (!hlep.lin<i1>) {
          %x = hlep.lin (%tb : i1 from %t : !hlep.lin<i1>) -> (!hlep.lin<i1>) {
            %true = arith.constant true
            %ntb = arith.xori %tb, %true : i1
            hlep.output (%ntb : i1)
          }
          scf.yield %x : !hlep.lin<i1>
        } else {
          scf.yield %t : !hlep.lin<i1>
        }
        hlep.output (%b : i1) carrying (%r : !hlep.lin<i1>)
      }
      ```
  }];

  let dependentDialects = [
    "mlir::arith::ArithDialect",
    "mlir::scf::SCFDialect",
    "qcc::hlep::HLEPDialect"
  ];
}

#endif // INCLUDE_QCC_DIALECT_HLEPGATE_TRANSFORMS_PASSES_TD_
