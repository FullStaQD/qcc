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

/// One piece of a split delay: a `magic.delay` of `ticks`, then a flip of the ions `flips` (by id, not position): one
/// `magic.sym_zxz` with z = 0, x = pi. No flip if `flips` is empty.
struct DelayPiece {
  Ticks ticks = 0;
  SmallVector<int64_t> flips;
};

} // namespace

/// Per ion of `chain`, by position, the index of the row of the Hadamard matrix that it follows in a split delay (see
/// `planSplit`): row 0 for the active ions, rows 1, 2, ... for the inactive ions. The matrix is N x N, with N the
/// smallest power of two above the largest row, and the delay is split into N pieces. With no active ion, row 0 is
/// free, so the inactive ions take rows 0, 1, 2, ...; that can halve N.
///
/// Example 1: ions 0 to 4 (active, inactive, active, inactive, inactive) get the rows 0, 1, 0, 2, 3, so N = 4.
/// Example 2: ions 0, 1 (inactive, inactive) get the rows 0, 1, so N = 2 (rows 1, 2 would need N = 4).
static SmallVector<int64_t> hadamardRows(IonChainType chain) {
  int64_t next = chain.getNumActiveIons() > 0 ? 1 : 0;
  return llvm::map_to_vector(chain.getSlots(), [&](IonSlot slot) { return slot.active ? int64_t{0} : next++; });
}

/// Plans the split of a delay of `ticks` on `chain`, which holds inactive ions: N pieces in Gray-code order, with N
/// as defined in `hadamardRows`. If N does not divide `ticks`, the first `ticks % N` pieces are one tick longer.
///
/// In every piece each ion has a sign: + normally, - while it is flipped. A flip reverses the sign of the coupling of
/// that ion to every other ion, so the coupling of two ions counts positive in the pieces where their signs agree and
/// negative where they differ. It cancels if the two signs agree in exactly half of the pieces; if the pieces differ by
/// a tick, a little of it may be left.
///
/// The rows of the N x N Hadamard matrix H[r][k] = (-1)^popcount(r & k) (Sylvester's construction, which needs N to be
/// a power of two) have that property: any two different rows agree in exactly half of their entries. So each ion
/// follows one row r (see `hadamardRows`): in piece k its sign is H[r][k]. The active ions share row 0, which is all +:
/// they are never flipped and couple throughout, as without the split. Each inactive ion has a row of its own, so its
/// coupling to every other ion cancels.
///
/// The order of the pieces does not matter for the cancellation; it only decides how many ions are flipped after each
/// piece. Here the pieces run in Gray-code order of k, in which consecutive k differ in one bit, and after the last
/// piece k returns to 0, so that no ion stays flipped. Then the flip after a piece acts on exactly the ions whose row r
/// has the changing bit set. In another order, k could change in several bits, and an ion would be flipped if its row
/// has an odd number of them set; that could mean more flips.
///
/// This is the scheme with Hadamard matrices of D. W. Leung et al., "Efficient implementation of coupled logic gates
/// for quantum computation", Phys. Rev. A 61, 042310 (2000), https://doi.org/10.1103/PhysRevA.61.042310.
static SmallVector<DelayPiece> planSplit(IonChainType chain, Ticks ticks) {
  const SmallVector<int64_t> rows = hadamardRows(chain);
  const auto numPieces = static_cast<int64_t>(llvm::PowerOf2Ceil(*llvm::max_element(rows) + 1));
  auto gray = [](int64_t i) { return i ^ (i >> 1); };

  SmallVector<DelayPiece> pieces;
  for (int64_t i = 0; i < numPieces; ++i) {
    DelayPiece& piece = pieces.emplace_back();
    piece.ticks = (ticks / numPieces) + (i < ticks % numPieces ? 1 : 0);
    // The `i`-th piece in time is the piece `k = gray(i)`. `changingBit` is the one bit in which `k` and the next k
    // differ (XOR; the next k is 0 after the last piece). The ions whose row has that bit set are flipped.
    const int64_t changingBit = gray(i) ^ (i + 1 < numPieces ? gray(i + 1) : 0);
    for (auto [slot, row] : llvm::zip_equal(chain.getSlots(), rows)) {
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
          splits.emplace_back(delay, planSplit(chain, static_cast<Ticks>(delay.getTicks())));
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
