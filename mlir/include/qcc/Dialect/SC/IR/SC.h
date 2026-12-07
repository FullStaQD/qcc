// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#pragma once

#include "qcc/Dialect/Qcc/IR/Qcc.h" // IWYU pragma: keep

#include "mlir/IR/Attributes.h"
#include "mlir/IR/BuiltinAttributes.h"
#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/Dialect.h"               // IWYU pragma: keep
#include "mlir/IR/DialectImplementation.h" // IWYU pragma: keep
#include "mlir/IR/OpImplementation.h"
#include "mlir/Support/LLVM.h"

#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/Hashing.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/STLFunctionalExtras.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/bit.h"
#include "llvm/Support/LogicalResult.h"

#include <cstdint>
#include <optional>
#include <string>
#include <type_traits>
#include <utility>

//===----------------------------------------------------------------------===//
// SC Dialect
//===----------------------------------------------------------------------===//

#include "qcc/Dialect/SC/IR/SCDialect.h.inc"

//===----------------------------------------------------------------------===//
// SC Attributes
//===----------------------------------------------------------------------===//

namespace qcc::sc {

/// A directed qubit pair `[a, b]`: a two-qubit gate with `a` as its first operand and `b` as its second.
using QubitPair = std::pair<int64_t, int64_t>;

/// An optional real number as an attribute parameter: a `std::optional<double>` that attribute storage can hash
/// (LLVM hashes no `double`). The attributes' getters return a plain `std::optional<double>`.
class OptionalNumber : public std::optional<double> {
public:
  OptionalNumber() = default;
  // Implicit, like the constructors of `std::optional`: builders and verifiers take an `OptionalNumber` where callers
  // hold a `std::optional<double>`, a `double` or `std::nullopt`.
  // NOLINTBEGIN(google-explicit-constructor)
  OptionalNumber(std::nullopt_t /*none*/) {}
  OptionalNumber(double value) : std::optional<double>(value) {}
  OptionalNumber(std::optional<double> value) : std::optional<double>(value) {}
  // NOLINTEND(google-explicit-constructor)

  /// Compares the bits of the numbers, as `hash_value` hashes them: `0.0` and `-0.0` differ, as they print
  /// differently. Spelled out also because the implicit conversions make `std::optional`'s own comparisons ambiguous.
  friend bool operator==(const OptionalNumber& lhs, const OptionalNumber& rhs) {
    return lhs.has_value() == rhs.has_value() &&
           (!lhs || llvm::bit_cast<uint64_t>(*lhs) == llvm::bit_cast<uint64_t>(*rhs));
  }
};

/// Hashes the bits of the number. LLVM finds this by ADL, so it keeps LLVM's snake_case name (see `Hashing.h`).
// NOLINTNEXTLINE(readability-identifier-naming)
inline llvm::hash_code hash_value(const OptionalNumber& number) {
  return number ? llvm::hash_combine(true, llvm::bit_cast<uint64_t>(*number)) : llvm::hash_value(false);
}

/// `value` in its shortest form that reads back exactly, always with a decimal point: `40.0`, `0.9912`, `1.5e-05`.
std::string formatNumber(double value);

} // namespace qcc::sc

namespace qcc::sc::detail {

/// Parses a real number (an integer literal is read as a real too).
mlir::FailureOr<double> parseNumber(mlir::AsmParser& parser);

/// Prints `value` as `formatNumber` writes it.
void printNumber(mlir::AsmPrinter& printer, double value);

/// Parses free figures, `{name = 0.5, other = 1.0}`, into a dictionary of `f64` float attributes.
mlir::FailureOr<mlir::DictionaryAttr> parseMetrics(mlir::AsmParser& parser);

/// Prints free figures as `parseMetrics` reads them.
void printMetrics(mlir::AsmPrinter& printer, mlir::DictionaryAttr metrics);

/// Parses a directed pair, `[a, b]`.
mlir::FailureOr<QubitPair> parseQubitPair(mlir::AsmParser& parser);

/// Prints a directed pair, `[a, b]`.
void printQubitPair(mlir::AsmPrinter& printer, QubitPair pair);

/// Parses directed pairs, `[[a, b], [c, d]]`.
mlir::FailureOr<llvm::SmallVector<QubitPair>> parseQubitPairs(mlir::AsmParser& parser);

/// Prints directed pairs, `[[a, b], [c, d]]`.
void printQubitPairs(mlir::AsmPrinter& printer, llvm::ArrayRef<QubitPair> pairs);

/// Prints `[a, b, c]` for an `SC_ArrayParameter`: integers as such, attributes in full (`#sc.single<...>`) or as an
/// alias.
template <typename T> void printArray(mlir::AsmPrinter& printer, llvm::ArrayRef<T> elements) {
  printer << "[";
  llvm::interleaveComma(elements, printer, [&](const T& element) {
    if constexpr (std::is_base_of_v<mlir::Attribute, T>) {
      printer.printAttribute(element);
    } else {
      printer << element;
    }
  });
  printer << "]";
}

} // namespace qcc::sc::detail

#define GET_ATTRDEF_CLASSES
#include "qcc/Dialect/SC/IR/SCAttrs.h.inc"

namespace qcc::sc {

/// Verifies that `calibration` fits `architecture`: every qubit it names exists, every gate it calibrates is native,
/// every pair it calibrates is listed for its gate, and no entry is given twice. `#sc.device` calls this from its
/// verifier, and `SCDevice` when it swaps in a new calibration.
llvm::LogicalResult verifyCalibration(llvm::function_ref<mlir::InFlightDiagnostic()> emitError,
                                      ArchitectureAttr architecture, CalibrationAttr calibration);

} // namespace qcc::sc
