// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Dialect/Magic/Transforms/LegalizeTranscodes.h"

#include "qcc/Dialect/Magic/Device/MagicDevice.h"
#include "qcc/Dialect/Magic/IR/Magic.h"
#include "qcc/Dialect/Magic/Transforms/Passes.h" // IWYU pragma: keep

#include "mlir/Dialect/Func/IR/FuncOps.h"
#include "mlir/IR/Builders.h"
#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/Location.h"
#include "mlir/IR/Value.h"
#include "mlir/IR/Visitors.h"
#include "mlir/Pass/Pass.h" // IWYU pragma: keep
#include "mlir/Support/LLVM.h"
#include "mlir/Support/WalkResult.h"

#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/SmallVectorExtras.h"
#include "llvm/Support/MathExtras.h"

#include <cstdint>
#include <numbers>
#include <utility>

using namespace mlir;

namespace qcc::magic {

#define GEN_PASS_DEF_MAGICLEGALIZETRANSCODES
#include "qcc/Dialect/Magic/Transforms/Passes.h.inc"

/// Per slot of `slots`, the index of the row of the Hadamard matrix that its ion follows in a split delay (see
/// `planSplit`): row 0 for the active ions, rows 1, 2, ... for the inactive ions. The matrix is N x N, with N the
/// smallest power of two above the largest row, and the delay is split into N pieces. With no active ion, row 0 is
/// free, so the inactive ions take rows 0, 1, 2, ...; that can halve N.
///
/// Example 1: ions 0 to 4 (active, inactive, active, inactive, inactive) get the rows 0, 1, 0, 2, 3, so N = 4.
/// Example 2: ions 0, 1 (inactive, inactive) get the rows 0, 1, so N = 2 (rows 1, 2 would need N = 4).
static SmallVector<uint64_t> hadamardRows(ArrayRef<IonSlot> slots) {
  uint64_t next = llvm::any_of(slots, [](IonSlot slot) { return slot.active; }) ? 1 : 0;
  return llvm::map_to_vector(slots, [&](IonSlot slot) { return slot.active ? uint64_t{0} : next++; });
}

SmallVector<DelayPiece> planSplit(ArrayRef<IonSlot> slots, Ticks ticks) {
  const SmallVector<uint64_t> rows = hadamardRows(slots);
  const auto numPieces = static_cast<int64_t>(llvm::PowerOf2Ceil(*llvm::max_element(rows) + 1));
  auto gray = [](uint64_t i) { return i ^ (i >> 1U); };

  SmallVector<DelayPiece> pieces;
  for (int64_t i = 0; i < numPieces; ++i) {
    DelayPiece& piece = pieces.emplace_back();
    piece.ticks = (ticks / numPieces) + (i < ticks % numPieces ? 1 : 0);
    // The `i`-th piece in time is the piece `k = gray(i)`. `changingBit` is the one bit in which `k` and the next k
    // differ (XOR; the next k is 0 after the last piece). The ions whose row has that bit set are flipped.
    const uint64_t changingBit = gray(i) ^ (i + 1 < numPieces ? gray(i + 1) : 0);
    for (auto [slot, row] : llvm::zip_equal(slots, rows)) {
      if ((row & changingBit) != 0) {
        piece.flips.push_back(slot.ion);
      }
    }
  }
  return pieces;
}

/// `chain` with every ion active.
static IonChainType withAllActive(IonChainType chain) {
  SmallVector<IonSlot> slots(chain.getSlots());
  for (IonSlot& slot : slots) {
    slot.active = true;
  }
  return IonChainType::get(chain.getContext(), chain.getTrap(), slots);
}

/// Replaces `delay` by the delays and flips of `pieces`, chained from its input chain.
static void splitDelay(DelayOp delay, ArrayRef<DelayPiece> pieces) {
  OpBuilder builder(delay);
  const Location loc = delay.getLoc();
  Value chain = delay.getChainIn();
  for (const DelayPiece& piece : pieces) {
    chain = DelayOp::create(builder, loc, chain.getType(), chain, builder.getI64IntegerAttr(piece.ticks));
    if (!piece.flips.empty()) {
      const SmallVector<double> z(piece.flips.size(), 0.0);
      const SmallVector<double> x(piece.flips.size(), std::numbers::pi);
      chain = SymZXZOp::create(builder, loc, chain, piece.flips, z, x);
    }
  }
  delay.getChainOut().replaceAllUsesWith(chain);
  delay.erase();
}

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

    // The splits are planned first: making every ion active loses the activation they depend on.
    SmallVector<std::pair<DelayOp, SmallVector<DelayPiece>>> splits;
    SmallVector<TranscodeOp> transcodes;
    function.walk([&](Operation* op) {
      if (auto delay = dyn_cast<DelayOp>(op)) {
        const IonChainType chain = delay.getChainIn().getType();
        if (chain.getNumActiveIons() < chain.getNumIons()) {
          splits.emplace_back(delay, planSplit(chain.getSlots(), static_cast<Ticks>(delay.getTicks())));
        }
      }
      if (auto transcode = dyn_cast<TranscodeOp>(op)) {
        transcodes.push_back(transcode);
      }
    });

    function.walk([](Operation* op) {
      for (Value result : op->getResults()) {
        if (auto chain = dyn_cast<IonChainType>(result.getType())) {
          result.setType(withAllActive(chain));
        }
      }
    });

    // Operand and result of every transcode now have the same type.
    for (TranscodeOp transcode : transcodes) {
      transcode.getChainOut().replaceAllUsesWith(transcode.getChainIn());
      transcode.erase();
    }

    for (const auto& [delay, pieces] : splits) {
      splitDelay(delay, pieces);
    }
  }
};

} // namespace
} // namespace qcc::magic
