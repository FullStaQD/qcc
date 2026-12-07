// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Dialect/SC/IR/SC.h"

#include "mlir/IR/Attributes.h"
#include "mlir/IR/DialectImplementation.h" // IWYU pragma: keep
#include "mlir/IR/OpImplementation.h"

#include "llvm/ADT/TypeSwitch.h"      // IWYU pragma: keep
#include "llvm/Support/raw_ostream.h" // IWYU pragma: keep

using namespace mlir;
using namespace qcc::sc;

#include "qcc/Dialect/SC/IR/SCDialect.cpp.inc"

namespace {

/// Prints the architecture and the calibration as aliases, `#arch` and `#cal`: they are long, and a device file reads
/// best with them on their own lines.
struct SCOpAsmDialectInterface final : OpAsmDialectInterface {
  using OpAsmDialectInterface::OpAsmDialectInterface;

  AliasResult getAlias(Attribute attr, raw_ostream& os) const override {
    if (isa<ArchitectureAttr>(attr)) {
      os << "arch";
      return AliasResult::OverridableAlias;
    }
    if (isa<CalibrationAttr>(attr)) {
      os << "cal";
      return AliasResult::OverridableAlias;
    }
    return AliasResult::NoAlias;
  }
};

} // namespace

void SCDialect::initialize() {
  registerAttributes();
  addInterfaces<SCOpAsmDialectInterface>();
}
