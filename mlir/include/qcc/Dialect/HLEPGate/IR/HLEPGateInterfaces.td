// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#ifndef INCLUDE_QCC_DIALECT_HLEPGATE_IR_HLEPGATEINTERFACES_TD_
#define INCLUDE_QCC_DIALECT_HLEPGATE_IR_HLEPGATEINTERFACES_TD_

include "mlir/IR/OpBase.td"

//===----------------------------------------------------------------------===//
// GateOpInterface
//===----------------------------------------------------------------------===//

def HLEPGate_GateOpInterface : OpInterface<"GateOpInterface"> {
  let description = [{
      A (multi-)controlled unitary gate. Its operands are its angles, its controls and its targets, in this order; its
      results are the controls and the targets, in the same order. The gate acts on the targets if all controls are
      |1⟩.
  }];
  let cppNamespace = "::qcc::hlepgate";

  let methods = [
    InterfaceMethod<"Returns the `f64` angles of the gate.", "::mlir::OperandRange", "getParams">,
    InterfaceMethod<"Returns the control qubits.", "::mlir::OperandRange", "getControls">,
    InterfaceMethod<"Returns the controls after the gate.", "::mlir::ResultRange", "getControlsOut">,
    StaticInterfaceMethod<"Returns the number of target qubits.", "unsigned", "getNumTargets">,
    InterfaceMethod<
      /*desc=*/"Returns the target qubits.",
      /*retTy=*/"::mlir::OperandRange",
      /*methodName=*/"getTargets",
      /*args=*/(ins),
      /*methodBody=*/"",
      /*defaultImplementation=*/[{
        return $_op->getOperands().take_back($_op.getNumTargets());
      }]
    >,
    InterfaceMethod<
      /*desc=*/"Returns the targets after the gate.",
      /*retTy=*/"::mlir::ResultRange",
      /*methodName=*/"getTargetsOut",
      /*args=*/(ins),
      /*methodBody=*/"",
      /*defaultImplementation=*/[{
        return $_op->getResults().take_back($_op.getNumTargets());
      }]
    >,
    InterfaceMethod<
      /*desc=*/[{
        Builds the same gate, at the same location, on `params`, `controls` and `targets` instead. There must be as
        many `params` and `targets` as the gate has; `controls` may differ in number.
      }],
      /*retTy=*/"::qcc::hlepgate::GateOpInterface",
      /*methodName=*/"cloneWith",
      /*args=*/(ins "::mlir::OpBuilder&":$builder, "::mlir::ValueRange":$params, "::mlir::ValueRange":$controls,
                    "::mlir::ValueRange":$targets)
    >,
  ];
}

#endif // INCLUDE_QCC_DIALECT_HLEPGATE_IR_HLEPGATEINTERFACES_TD_
