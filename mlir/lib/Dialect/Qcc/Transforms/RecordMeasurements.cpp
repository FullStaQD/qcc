// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Constants.h"
#include "qcc/Dialect/QRef/IR/QRef.h"
#include "qcc/Dialect/Qcc/IR/Qcc.h"
#include "qcc/Dialect/Qcc/Transforms/Passes.h" // IWYU pragma: keep

#include "mlir/Dialect/Func/IR/FuncOps.h"
#include "mlir/IR/Builders.h"
#include "mlir/IR/BuiltinOps.h"
#include "mlir/Support/LLVM.h"
#include "mlir/Support/WalkResult.h"

#include "llvm/ADT/SmallVector.h"

namespace qcc {

#define GEN_PASS_DEF_QCCRECORDMEASUREMENTS
#include "qcc/Dialect/Qcc/Transforms/Passes.h.inc"

} // namespace qcc

using namespace mlir;

/// Records every measurement result of `entry`, unless the program declares its outputs.
static LogicalResult recordMeasurements(func::FuncOp entry) {
  if (entry.getNumResults() != 0) {
    return success();
  }

  const bool recordsOutputs =
      entry
          .walk([](Operation* op) {
            return isa<qcc::RecordIntOp, qcc::RecordMemRefOp>(op) ? WalkResult::interrupt() : WalkResult::advance();
          })
          .wasInterrupted();
  if (recordsOutputs) {
    return success();
  }

  if (!entry.getBody().hasOneBlock()) {
    return entry.emitOpError("must have exactly one block to record its measurements");
  }
  Block& body = entry.getBody().front();

  SmallVector<qcc::qref::MeasureOp> measurements;
  const WalkResult walkResult = entry.walk([&](qcc::qref::MeasureOp measure) {
    if (measure->getBlock() != &body) {
      measure.emitOpError("in a nested region cannot be recorded as an output yet");
      return WalkResult::interrupt();
    }
    measurements.push_back(measure);
    return WalkResult::advance();
  });
  if (walkResult.wasInterrupted()) {
    return failure();
  }

  OpBuilder builder(body.getTerminator());
  for (qcc::qref::MeasureOp measure : measurements) {
    qcc::RecordIntOp::create(builder, measure.getLoc(), measure.getBit());
  }
  return success();
}

namespace {

struct QccRecordMeasurements final : public qcc::impl::QccRecordMeasurementsBase<QccRecordMeasurements> {
  using QccRecordMeasurementsBase::QccRecordMeasurementsBase;

protected:
  void runOnOperation() override {
    for (auto entry : getOperation().getOps<func::FuncOp>()) {
      if (!entry->hasAttr(qcc::entryPointAttrName)) {
        continue;
      }
      if (failed(recordMeasurements(entry))) {
        signalPassFailure();
        return;
      }
    }
  }
};

} // namespace
