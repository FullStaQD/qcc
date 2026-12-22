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

#include "gtest/gtest.h"

#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/Support/raw_ostream.h"

#include <cstddef>
#include <cstdint>
#include <string>
#include <tuple>
#include <vector>

using namespace qcc::magic;

//===----------------------------------------------------------------------===//
// Test helpers
//===----------------------------------------------------------------------===//

/// Create a vector of slots from a string of '0' and '1'. '1' creates an active ion, '0' creates an inactive ion.
/// The ion ids are equal to the positions.
static llvm::SmallVector<IonSlot> makeSlots(llvm::StringRef activation) {
  llvm::SmallVector<IonSlot> slots;
  for (size_t i = 0; i < activation.size(); ++i) {
    EXPECT_TRUE(activation[i] == '0' || activation[i] == '1') << "'" << activation[i] << "' is neither '0' nor '1'";
    slots.push_back({.ion = static_cast<int64_t>(i), .active = activation[i] == '1'});
  }
  return slots;
}

/// Format the pieces as text, e.g. `{{.ticks = 4, .flips = {2, 5}}, {.ticks = 4, .flips = {3, 5}}}` will produce
/// "4:[2,5] 4:[3,5]".
static std::string formatSplit(llvm::ArrayRef<DelayPiece> pieces) {
  std::string text;
  llvm::raw_string_ostream os(text);
  llvm::interleave(
      pieces, os,
      [&](const DelayPiece& piece) {
        os << piece.ticks << ":[";
        llvm::interleave(piece.flips, os, ",");
        os << "]";
      },
      " ");
  return text;
}

//===----------------------------------------------------------------------===//
// Tests
//===----------------------------------------------------------------------===//

TEST(PlanSplitTest, Activations) {
  const std::vector<std::tuple<std::string, Ticks, std::string>> cases{
      // A single ion: one piece, no flip.
      {"0", 16, "16:[]"},
      // One active and one inactive ion: two pieces, each followed by a flip of the inactive ion.
      {"10", 16, "8:[1] 8:[1]"},
      // No active ion: the first ion is never flipped, as if it were active.
      {"00", 16, "8:[1] 8:[1]"},
      // Active ions between inactive ones: only the inactive ions 0, 2 and 5 are flipped.
      {"010110", 16, "4:[0,5] 4:[2,5] 4:[0,5] 4:[2,5]"},
      // Six ions need N = 8; 10 ticks are not a multiple of N: the first two pieces are one tick longer.
      {"000000", 10, "2:[1,3,5] 2:[2,3] 1:[1,3,5] 1:[4,5] 1:[1,3,5] 1:[2,3] 1:[1,3,5] 1:[4,5]"},
  };
  for (const auto& [activation, ticks, expected] : cases) {
    SCOPED_TRACE(activation);
    const llvm::SmallVector<IonSlot> slots = makeSlots(activation);
    EXPECT_EQ(formatSplit(planSplit(slots, ticks)), expected);
  }
}

TEST(PlanSplitTest, FlipsUseIonIds) {
  // No ion is at the position of its id, so that a mix-up of the two fails: the flips are by id. Ions 3 and 4 are
  // active: they share row 0 and are never flipped. Ions 0, 1 and 2 follow the rows 1, 2 and 3, so N = 4. The pieces
  // run in the Gray-code order k = 0, 1, 3, 2, back to 0, so the changing bits are 1, 2, 1, 2: bit 1 flips ions 0 and 2
  // (rows 1 and 3), bit 2 flips ions 1 and 2 (rows 2 and 3).
  const llvm::SmallVector<IonSlot> slots{
      {.ion = 3, .active = true},  {.ion = 4, .active = true},  {.ion = 0, .active = false},
      {.ion = 1, .active = false}, {.ion = 2, .active = false},
  };
  EXPECT_EQ(formatSplit(planSplit(slots, 8)), "2:[0,2] 2:[1,2] 2:[0,2] 2:[1,2]");
}
