// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Dialect/Magic/Device/MagicDevice.h"
#include "qcc/Dialect/Magic/IR/Magic.h"
#include "qcc/Dialect/Magic/Transforms/Passes.h" // IWYU pragma: keep

#include "mlir/Dialect/Func/IR/FuncOps.h"
#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/Visitors.h"
#include "mlir/Pass/Pass.h" // IWYU pragma: keep
#include "mlir/Support/LLVM.h"
#include "mlir/Support/WalkResult.h"

using namespace mlir;

namespace qcc::magic {

#define GEN_PASS_DEF_MAGICLEGALIZETRANSCODES
#include "qcc/Dialect/Magic/Transforms/Passes.h.inc"

/// Reports every `magic.active_zz` on a chain with inactive ions. Changes nothing.
static LogicalResult checkActiveZZ(func::FuncOp function) {
  bool valid = true;
  function.walk([&](ActiveZZOp op) {
    const IonChainType chain = op.getChainIn().getType();
    if (chain.getNumActiveIons() < chain.getNumIons()) {
      op.emitOpError()
          << "acts on a chain with inactive ions, but the device has can_transcode = false: lower it first";
      valid = false;
    }
  });
  return success(valid);
}

namespace {

struct MagicLegalizeTranscodes final : impl::MagicLegalizeTranscodesBase<MagicLegalizeTranscodes> {
  using MagicLegalizeTranscodesBase::MagicLegalizeTranscodesBase;

protected:
  void runOnOperation() override {
    func::FuncOp function = getOperation();

    // Inactive ions only come from a transcode in the same function: `magic.init` makes every ion active, and chains
    // are never block arguments. Without a transcode there is nothing to do and no device to read.
    const WalkResult result = function.walk([](TranscodeOp) { return WalkResult::interrupt(); });
    if (!result.wasInterrupted()) {
      return;
    }

    const FailureOr<MagicDevice> device = MagicDevice::fromParentModule(function, getArgument());
    if (failed(device)) {
      return signalPassFailure();
    }
    if (device->canTranscode()) {
      return;
    }

    if (failed(checkActiveZZ(function))) {
      return signalPassFailure();
    }
  }
};

} // namespace
} // namespace qcc::magic
