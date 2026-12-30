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
  let summary = "Converts `hlepgate` to `hlep`.";

  let description = [{
      Each gate is replaced by a `hlep.lin` op, types remain unchanged.

      Example:

      ```mlir
      %c1, %t1 = hlepgate.single x %t ctrl(%c)
      ```

      becomes

      FIXME: Use a controlled-hadamard here instead of x.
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
