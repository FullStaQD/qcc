// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#pragma once

#include "qcc/Dialect/Magic/Device/MagicDevice.h"
#include "qcc/Dialect/Magic/IR/Magic.h"

#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/SmallVector.h"

#include <cstdint>

namespace qcc::magic {

/// One piece of a split delay: a `magic.delay` of `ticks`, then a flip of the ions `flips` (by id, not position): one
/// `magic.sym_zxz` with z = 0, x = pi. No flip if `flips` is empty.
struct DelayPiece {
  Ticks ticks = 0;
  llvm::SmallVector<int64_t> flips;
};

/// Plans the split of a delay of `ticks` on a chain with the slots `slots`, some of them inactive: N pieces in
/// Gray-code order, with N the smallest power of two above the largest row (see below). If N does not divide `ticks`,
/// the first `ticks % N` pieces are one tick longer.
///
/// In every piece each ion has a sign: + normally, - while it is flipped. A flip reverses the sign of the coupling of
/// that ion to every other ion, so the coupling of two ions counts positive in the pieces where their signs agree and
/// negative where they differ. It cancels if the two signs agree in exactly half of the pieces; if the pieces differ by
/// a tick, a little of it may be left.
///
/// The rows of the N x N Hadamard matrix H[r][k] = (-1)^popcount(r & k) (Sylvester's construction, which needs N to be
/// a power of two) have that property: any two different rows agree in exactly half of their entries. So each ion
/// follows one row r: in piece k its sign is H[r][k]. The active ions share row 0, which is all +: they are never
/// flipped and couple throughout, as without the split. Each inactive ion has a row of its own, so its coupling to
/// every other ion cancels.
///
/// The order of the pieces does not matter for the cancellation; it only decides how many ions are flipped after each
/// piece. Here the pieces run in Gray-code order of k, in which consecutive k differ in one bit, and after the last
/// piece k returns to 0, so that no ion stays flipped. Then the flip after a piece acts on exactly the ions whose row r
/// has the changing bit set. In another order, k could change in several bits, and an ion would be flipped if its row
/// has an odd number of them set; that could mean more flips.
///
/// This is the scheme with Hadamard matrices of D. W. Leung et al., "Efficient implementation of coupled logic gates
/// for quantum computation", Phys. Rev. A 61, 042310 (2000), https://doi.org/10.1103/PhysRevA.61.042310.
llvm::SmallVector<DelayPiece> planSplit(llvm::ArrayRef<IonSlot> slots, Ticks ticks);

} // namespace qcc::magic
