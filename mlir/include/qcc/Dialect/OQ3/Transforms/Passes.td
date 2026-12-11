// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#ifndef INCLUDE_QCC_DIALECT_OQ3_TRANSFORMS_PASSES_TD_
#define INCLUDE_QCC_DIALECT_OQ3_TRANSFORMS_PASSES_TD_

include "mlir/Pass/PassBase.td"

def OQ3AutoOutput : Pass<"oq3-auto-output", "mlir::ModuleOp"> {
  let summary = "Turns every classical variable of the program into an output.";
  let description = [{
      Marks every `oq3.declare` of the entry function as `output`, so that the final values of all classical
      variables are recorded, in the order of their declarations. An output has no initial value, so the initial
      value of a variable is stored right after its declaration instead:

      ```mlir
      %c = oq3.declare "c" = %bits : !oq3.bits<2> : !qcc.ref<!oq3.bits<2>>
      ```

      becomes

      ```mlir
      %c = oq3.declare output "c" : !qcc.ref<!oq3.bits<2>>
      qcc.ref.store %bits, %c : !qcc.ref<!oq3.bits<2>>
      ```

      This is meant for programs that declare no outputs, as a best-effort means to capture intent.
      If the program already declares some, the pass warns, and still turns every variable into an output.
  }];

  let dependentDialects = ["qcc::QccDialect"];
}

#endif // INCLUDE_QCC_DIALECT_OQ3_TRANSFORMS_PASSES_TD_
