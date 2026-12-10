// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Dialect/QCirc/IR/QCirc.h"
#include "qcc/Dialect/QCirc/Transforms/Angles.h"
#include "qcc/Dialect/QCirc/Transforms/Passes.h" // IWYU pragma: keep
#include "qcc/Dialect/Utils/RotationUtils.h"

#include "mlir/Dialect/Arith/IR/Arith.h"  // IWYU pragma: keep
#include "mlir/Dialect/Func/IR/FuncOps.h" // IWYU pragma: keep
#include "mlir/IR/Location.h"
#include "mlir/IR/PatternMatch.h"
#include "mlir/IR/ValueRange.h"
#include "mlir/Pass/Pass.h" // IWYU pragma: keep
#include "mlir/Support/LLVM.h"
#include "mlir/Transforms/GreedyPatternRewriteDriver.h"

#include "llvm/ADT/STLExtras.h"

#include <optional>
#include <utility>
#include <variant>

using namespace mlir;
using namespace qcc::qcirc;

namespace {

/// A rotation that `qcirc-fuse-zxz` can fuse: the angle of an `rz` or the angles of a `u_zxz`.
using Rotation = std::variant<double, qcc::ZXZAngles>;

} // namespace

/// The rotation `op` applies if it is an `rz` or a `u_zxz` with constant angles, nullopt otherwise.
static std::optional<Rotation> getConstantRotation(SingleOp op) {
  ValueRange params = op.getParams();
  switch (op.getGateKind()) {
  case qcc::SingleGateKind::RZ:
    return getConstantAngle(params.front());
  case qcc::SingleGateKind::UZXZ: {
    std::optional<double> z1 = getConstantAngle(params[qcc::zxz::z1]);
    std::optional<double> x = getConstantAngle(params[qcc::zxz::x]);
    std::optional<double> z2 = getConstantAngle(params[qcc::zxz::z2]);
    if (!z1 || !x || !z2) {
      return std::nullopt;
    }
    return qcc::ZXZAngles{.z1 = *z1, .x = *x, .z2 = *z2};
  }
  default:
    return std::nullopt;
  }
}

/// The rotation that applies `first` and then `second`. Fusing with an `rz` is exact (see `fuseZXZ`).
static Rotation fuse(const Rotation& first, const Rotation& second) {
  return std::visit(llvm::makeVisitor([](double a, double b) -> Rotation { return qcc::normalizeAngle(a + b); },
                                      [](const auto& a, const auto& b) -> Rotation { return qcc::fuseZXZ(a, b); }),
                    first, second);
}

namespace {

/// Fuses a `u_zxz` / `rz` into the `u_zxz` / `rz` that feeds it, if both have constant angles. As a qubit has at most
/// one use, the fused gate is the only user of the gate that feeds it.
struct FuseIntoProducer final : OpRewritePattern<SingleOp> {
  using OpRewritePattern::OpRewritePattern;

  LogicalResult matchAndRewrite(SingleOp second, PatternRewriter& rewriter) const override {
    auto first = second.getQubitIn().getDefiningOp<SingleOp>();
    if (!first) {
      return failure();
    }
    std::optional<Rotation> firstRotation = getConstantRotation(first);
    std::optional<Rotation> secondRotation = getConstantRotation(second);
    if (!firstRotation || !secondRotation) {
      return failure();
    }

    Location loc = second.getLoc();
    auto angle = [&](double value) { return buildAngle(rewriter, loc, value); };
    const Rotation fused = fuse(*firstRotation, *secondRotation);
    if (const auto* theta = std::get_if<double>(&fused)) {
      rewriter.replaceOpWithNewOp<SingleOp>(second, qcc::SingleGateKind::RZ, first.getQubitIn(),
                                            ValueRange{angle(*theta)});
    } else {
      const auto& zxz = std::get<qcc::ZXZAngles>(fused);
      rewriter.replaceOpWithNewOp<SingleOp>(second, qcc::SingleGateKind::UZXZ, first.getQubitIn(),
                                            ValueRange{angle(zxz.z1), angle(zxz.x), angle(zxz.z2)});
    }
    rewriter.eraseOp(first);
    return success();
  }
};

} // namespace

namespace qcc {

#define GEN_PASS_DEF_QCIRCFUSEZXZ
#include "qcc/Dialect/QCirc/Transforms/Passes.h.inc"

namespace {

struct QCircFuseZXZ final : impl::QCircFuseZXZBase<QCircFuseZXZ> {
  using QCircFuseZXZBase::QCircFuseZXZBase;

protected:
  void runOnOperation() override {
    RewritePatternSet patterns(&getContext());
    patterns.add<FuseIntoProducer>(&getContext());
    if (failed(applyPatternsGreedily(getOperation(), std::move(patterns)))) {
      signalPassFailure();
    }
  }
};

} // namespace
} // namespace qcc
