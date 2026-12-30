// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Dialect/HLEPGate/IR/HLEPGate.h"

#include "mlir/IR/Builders.h"
#include "mlir/IR/DialectImplementation.h" // IWYU pragma: keep
#include "mlir/IR/OpImplementation.h"

#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/TypeSwitch.h" // IWYU pragma: keep

#include <optional>

using namespace mlir;
using namespace qcc::hlepgate;

#include "qcc/Dialect/HLEPGate/IR/HLEPGateDialect.cpp.inc"
#include "qcc/Dialect/HLEPGate/IR/HLEPGateEnums.cpp.inc"
#include "qcc/Dialect/HLEPGate/IR/HLEPGateInterfaces.cpp.inc"

#define GET_ATTRDEF_CLASSES
#include "qcc/Dialect/HLEPGate/IR/HLEPGateAttrs.cpp.inc"

#define GET_OP_CLASSES
#include "qcc/Dialect/HLEPGate/IR/HLEPGateOps.cpp.inc"

void HLEPGateDialect::initialize() {
  addAttributes<
#define GET_ATTRDEF_LIST
#include "qcc/Dialect/HLEPGate/IR/HLEPGateAttrs.cpp.inc"
      >();

  addOperations<
#define GET_OP_LIST
#include "qcc/Dialect/HLEPGate/IR/HLEPGateOps.cpp.inc"
      >();
}

//===----------------------------------------------------------------------===//
// Gates: SingleOp, PairOp, ExtOp
//===----------------------------------------------------------------------===//

/// The results of a gate with `numControls` controls and `numTargets` targets: one qubit each.
static void inferGateTypes(MLIRContext* context, size_t numControls, unsigned numTargets,
                           SmallVectorImpl<Type>& inferredReturnTypes) {
  inferredReturnTypes.assign(numControls + numTargets, getQubitType(context));
}

/// Checks that `op` has the `expected` number of angles for its gate `kind`.
static LogicalResult verifyNumParams(GateOpInterface op, unsigned expected, StringRef kind) {
  if (op.getParams().size() != expected) {
    return op->emitOpError("expected ") << expected << " angle(s) for gate '" << kind << "', got "
                                        << op.getParams().size();
  }
  return success();
}

LogicalResult SingleOp::inferReturnTypes(MLIRContext* context, std::optional<Location> /*location*/, Adaptor adaptor,
                                         SmallVectorImpl<Type>& inferredReturnTypes) {
  inferGateTypes(context, adaptor.getControls().size(), 1, inferredReturnTypes);
  return success();
}

LogicalResult SingleOp::verify() {
  return verifyNumParams(*this, qcc::SingleGateKindAttr::getNumParams(getKind()), stringifySingleGateKind(getKind()));
}

unsigned SingleOp::getNumTargets() { return 1; }

GateOpInterface SingleOp::cloneWith(OpBuilder& builder, ValueRange params, ValueRange controls, ValueRange targets) {
  return SingleOp::create(builder, getLoc(), getKind(), params, controls, targets.front());
}

LogicalResult PairOp::inferReturnTypes(MLIRContext* context, std::optional<Location> /*location*/, Adaptor adaptor,
                                       SmallVectorImpl<Type>& inferredReturnTypes) {
  inferGateTypes(context, adaptor.getControls().size(), 2, inferredReturnTypes);
  return success();
}

LogicalResult PairOp::verify() {
  return verifyNumParams(*this, qcc::PairGateKindAttr::getNumParams(getKind()), stringifyPairGateKind(getKind()));
}

unsigned PairOp::getNumTargets() { return 2; }

GateOpInterface PairOp::cloneWith(OpBuilder& builder, ValueRange params, ValueRange controls, ValueRange targets) {
  return PairOp::create(builder, getLoc(), getKind(), params, controls, targets[0], targets[1]);
}

LogicalResult ExtOp::inferReturnTypes(MLIRContext* context, std::optional<Location> /*location*/, Adaptor adaptor,
                                      SmallVectorImpl<Type>& inferredReturnTypes) {
  inferGateTypes(context, adaptor.getControls().size(), 1, inferredReturnTypes);
  return success();
}

LogicalResult ExtOp::verify() {
  return verifyNumParams(*this, ExtGateKindAttr::getNumParams(getKind()), stringifyExtGateKind(getKind()));
}

unsigned ExtOp::getNumTargets() { return 1; }

GateOpInterface ExtOp::cloneWith(OpBuilder& builder, ValueRange params, ValueRange controls, ValueRange targets) {
  return ExtOp::create(builder, getLoc(), getKind(), params, controls, targets.front());
}

//===----------------------------------------------------------------------===//
// SinkOp
//===----------------------------------------------------------------------===//

LogicalResult SinkOp::verify() {
  auto measure = getQubit().getDefiningOp<MeasureOp>();
  if (!measure || measure.getQubitOut() != getQubit()) {
    return emitOpError("expected the qubit to come from a 'hlepgate.measure'; discarding an unmeasured qubit is not a "
                       "physical operation");
  }
  return success();
}

//===----------------------------------------------------------------------===//
// SplitOp / JoinOp
//===----------------------------------------------------------------------===//

LogicalResult SplitOp::inferReturnTypes(MLIRContext* context, std::optional<Location> location, Adaptor adaptor,
                                        SmallVectorImpl<Type>& inferredReturnTypes) {
  std::optional<unsigned> width = getRegisterWidth(adaptor.getReg().getType());
  if (!width) {
    return emitOptionalError(location, "expected a '!hlep.lin<i<n>>' register");
  }
  inferredReturnTypes.assign(*width, getQubitType(context));
  return success();
}

/// Splitting a register that was just joined yields the joined qubits.
LogicalResult SplitOp::fold(FoldAdaptor /*adaptor*/, SmallVectorImpl<OpFoldResult>& results) {
  auto join = getReg().getDefiningOp<JoinOp>();
  if (!join) {
    return failure();
  }
  results.append(join.getQubits().begin(), join.getQubits().end());
  return success();
}

LogicalResult JoinOp::verify() {
  if (getRegisterWidth(getReg().getType()) != getQubits().size()) {
    return emitOpError("expected a register of ") << getQubits().size() << " qubits, got " << getReg().getType();
  }
  return success();
}

/// Joining all qubits of a register that was just split, in order, yields
/// the register.
OpFoldResult JoinOp::fold(FoldAdaptor /*adaptor*/) {
  auto split = getQubits().empty() ? nullptr : getQubits().front().getDefiningOp<SplitOp>();
  if (!split || !llvm::equal(split.getQubits(), getQubits())) {
    return {};
  }
  return split.getReg();
}
