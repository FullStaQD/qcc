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

namespace {

/// One piece of an echo: a `magic.delay` of `ticks`, then one `magic.sym_zxz` (z = 0, x = π) on the ions `flips`
/// (ids), or none if `flips` is empty.
struct EchoPiece {
  Ticks ticks = 0;
  SmallVector<int64_t> flips;
};

} // namespace

/// The number of each ion of `chain`, by position: 0 for the active ions, 1, 2, … for the inactive ions front to back;
/// with no active ion the front ion gets 0.
static SmallVector<int64_t> echoNumbers(IonChainType chain) {
  int64_t next = chain.getNumActiveIons() > 0 ? 1 : 0;
  return llvm::map_to_vector(chain.getSlots(), [&](IonSlot slot) { return slot.active ? int64_t{0} : next++; });
}

/// The echo of a delay of `ticks` on `chain` (its activation before the pass), which holds inactive ions: N pieces in
/// Gray-code order, N = PowerOf2Ceil(largest number + 1). The first `ticks % N` pieces are one tick longer.
///
/// In piece `k` an ion with number `a` is flipped if `popcount(a & k)` is odd. Two ions with different numbers then
/// have opposite signs in half of the pieces, so their coupling cancels; ions with the same number (the active ones)
/// couple throughout. This is the decoupling scheme with Hadamard matrices of D. W. Leung et al., "Efficient
/// implementation of coupled logic gates for quantum computation", Phys. Rev. A 61, 042310 (2000),
/// https://doi.org/10.1103/PhysRevA.61.042310.
static SmallVector<EchoPiece> planEcho(IonChainType chain, Ticks ticks) {
  const SmallVector<int64_t> numbers = echoNumbers(chain);
  const auto numPieces = static_cast<int64_t>(llvm::PowerOf2Ceil(*llvm::max_element(numbers) + 1));
  auto gray = [](int64_t i) { return i ^ (i >> 1); };

  SmallVector<EchoPiece> pieces;
  for (int64_t i = 0; i < numPieces; ++i) {
    EchoPiece& piece = pieces.emplace_back();
    piece.ticks = (ticks / numPieces) + (i < ticks % numPieces ? 1 : 0);
    // Piece `i` is the piece `k = gray(i)`. From one piece to the next exactly one bit of `k` changes, and after the
    // last piece `k` returns to 0, so that no ion stays flipped.
    const int64_t bit = gray(i) ^ (i + 1 < numPieces ? gray(i + 1) : 0);
    for (auto [slot, number] : llvm::zip_equal(chain.getSlots(), numbers)) {
      if ((number & bit) != 0) {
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

/// Replaces `delay` by the ops of `pieces`, built on its operand.
static void replaceByEcho(DelayOp delay, ArrayRef<EchoPiece> pieces) {
  OpBuilder builder(delay);
  const Location loc = delay.getLoc();
  Value chain = delay.getChainIn();
  for (const EchoPiece& piece : pieces) {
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

    // The echoes are planned first: making every ion active loses the activation they depend on.
    SmallVector<std::pair<DelayOp, SmallVector<EchoPiece>>> echoes;
    SmallVector<TranscodeOp> transcodes;
    function.walk([&](Operation* op) {
      if (auto delay = dyn_cast<DelayOp>(op)) {
        const IonChainType chain = delay.getChainIn().getType();
        if (chain.getNumActiveIons() < chain.getNumIons()) {
          echoes.emplace_back(delay, planEcho(chain, static_cast<Ticks>(delay.getTicks())));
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

    for (const auto& [delay, pieces] : echoes) {
      replaceByEcho(delay, pieces);
    }
  }
};

} // namespace
} // namespace qcc::magic
