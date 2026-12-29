// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#ifndef INCLUDE_QCC_DIALECT_HLEPGATE_IR_HLEPGATEATTRS_TD_
#define INCLUDE_QCC_DIALECT_HLEPGATE_IR_HLEPGATEATTRS_TD_

include "qcc/Dialect/HLEPGate/IR/HLEPGateDialect.td"

include "mlir/IR/EnumAttr.td"

//===----------------------------------------------------------------------===//
// Extension gate kinds
//
// `hlepgate.single` and `hlepgate.pair` use the gate kinds of the qcc standard
// gate set (`Qcc_SingleGateKind`, `Qcc_PairGateKind`). The dialects of that
// gate set do not model a global phase, so it has no need for gates that differ
// from one of its gates by a global phase only. The `hlepgate` gates are exact,
// global phase included, and they can be controlled, which turns a global
// phase into a relative one: `p(a)` and `rz(a)` differ by `e^{ia/2}`, so their
// controlled versions differ. The kinds below are such gates, for
// `hlepgate.ext`.
//===----------------------------------------------------------------------===//

class HLEPGate_GateCase<string sym, int val, string str, int numParamsVal> : I32EnumCase<sym, val, str> {
  int numParams = numParamsVal;
}

def HLEPGate_ExtGateKind : I32Enum<"ExtGateKind", "single-qubit gate kind beyond the qcc gate set", [
    // C++ name, id, IR name, num params
    HLEPGate_GateCase<"P", 0, "p", 1>, // p(theta) = diag(1, e^{i * theta})
]> {
  let cppNamespace = "::qcc::hlepgate";
}

def HLEPGate_ExtGateKindAttr : EnumAttr<HLEPGateDialect, HLEPGate_ExtGateKind, "ext_gate"> {
  let assemblyFormat = "$value";
  let extraClassDeclaration = [{
    /// Number of angle parameters a gate of `kind` takes.
    static unsigned getNumParams(::qcc::hlepgate::ExtGateKind kind) {
      switch (kind) {
}] # !interleave(!foreach(c, HLEPGate_ExtGateKind.enumerants,
      "    case ::qcc::hlepgate::ExtGateKind::" # c.symbol # ": return "
        # !cast<string>(!cast<HLEPGate_GateCase>(c).numParams) # ";"), "\n") # [{
      }
      llvm_unreachable("unknown extension gate kind");
    }
  }];
}

#endif // INCLUDE_QCC_DIALECT_HLEPGATE_IR_HLEPGATEATTRS_TD_
