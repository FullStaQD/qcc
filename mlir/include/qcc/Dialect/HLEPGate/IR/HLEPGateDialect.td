// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#ifndef INCLUDE_QCC_DIALECT_HLEPGATE_IR_HLEPGATEDIALECT_TD_
#define INCLUDE_QCC_DIALECT_HLEPGATE_IR_HLEPGATEDIALECT_TD_

include "mlir/IR/DialectBase.td"
include "mlir/IR/AttrTypeBase.td"

//===----------------------------------------------------------------------===//
// HLEPGate dialect
//===----------------------------------------------------------------------===//

def HLEPGateDialect : Dialect {
    let summary = "Quantum Gates for HLEP programs.";
    let description = [{
        The qcc standard gate set, with value semantics and typing
        as appropriate for HLEP programs (i.e. `!hlep.lin<i1>` for a qubit).

        `hlepgate.single` and `hlepgate.pair` mirror the gates of the qcc
        dialects and use the same gate kinds. Unlike there, the gates are
        exact, global phase included, and may be controlled by any number of
        qubits, which is convenient for synthesis. As controls turn a global
        phase into a relative one, `hlepgate.ext` adds gates that equal a qcc
        gate up to a global phase, such as `p`.

        Intended as a translation auxiliary between HLEP and qcirc via
        the `--hlepgate-to-hlep` pass.

        Example:
        ```mlir
        %q0 = hlepgate.alloc
        %q1 = hlepgate.single h %q0
        %c, %t = hlepgate.single x %q2 ctrl(%q1)
        %c1, %t1 = hlepgate.pair cp(%a) %c, %t
        %c2, %t2 = hlepgate.ext p(%a) %t1 ctrl(%c1)
        %q3, %bit = hlepgate.measure %t2
        hlepgate.sink %q3
        ```
    }];

    let name = "hlepgate";
    let cppNamespace = "::qcc::hlepgate";

    // `!hlep.lin<...>` appears in our operations' assembly, and the gate
    // kinds of `hlepgate.single` and `hlepgate.pair` are qcc attributes.
    let dependentDialects = ["::qcc::hlep::HLEPDialect", "::qcc::QccDialect"];

    let useDefaultAttributePrinterParser = 1; // needed by the gate-kind attribute.
}

#endif // INCLUDE_QCC_DIALECT_HLEPGATE_IR_HLEPGATEDIALECT_TD_
