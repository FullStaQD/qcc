// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Dialect/OQ3/IR/OQ3.h"
#include "qcc/Dialect/OQ3/Transforms/Passes.h" // IWYU pragma: keep
#include "qcc/Dialect/Qcc/IR/Qcc.h"

#include "mlir/IR/Builders.h"
#include "mlir/IR/BuiltinOps.h"
#include "mlir/Interfaces/FunctionInterfaces.h"
#include "mlir/Support/LLVM.h"

#include "llvm/ADT/SmallVector.h"

namespace qcc::oq3 {

#define GEN_PASS_DEF_OQ3AUTOOUTPUT
#include "qcc/Dialect/OQ3/Transforms/Passes.h.inc"

} // namespace qcc::oq3

using namespace mlir;
using namespace qcc;
using namespace qcc::oq3;

/// Turns every declaration directly in `entry` into an output. An initial value becomes a store after the declaration.
static void makeOutputs(FunctionOpInterface entry) {
  SmallVector<DeclareOp> declarations;
  SmallVector<DeclareOp> outputs;
  for (Block& block : entry.getFunctionBody()) {
    for (auto declare : block.getOps<DeclareOp>()) {
      (declare.getOutput() ? outputs : declarations).push_back(declare);
    }
  }
  if (!outputs.empty()) {
    InFlightDiagnostic diag = entry.emitWarning()
                              << "automatic output generation is enabled, but the program already declares outputs";
    for (DeclareOp output : outputs) {
      diag.attachNote(output.getLoc()) << "output '" << output.getName() << "' is declared here";
    }
  }

  for (DeclareOp declare : declarations) {
    declare.setOutput(true);
    Value init = declare.getInit();
    if (init == nullptr) {
      continue;
    }
    declare.getInitMutable().clear();
    OpBuilder builder(declare->getContext());
    builder.setInsertionPointAfter(declare);
    RefStoreOp::create(builder, declare.getLoc(), init, declare.getResult());
  }
}

namespace {

struct OQ3AutoOutput final : public qcc::oq3::impl::OQ3AutoOutputBase<OQ3AutoOutput> {
  using OQ3AutoOutputBase::OQ3AutoOutputBase;

protected:
  void runOnOperation() override {
    for (FunctionOpInterface entry : getEntryPoints(getOperation())) {
      makeOutputs(entry);
    }
  }
};

} // namespace
