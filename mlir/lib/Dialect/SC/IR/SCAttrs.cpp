// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Dialect/Qcc/IR/Qcc.h"
#include "qcc/Dialect/SC/IR/SC.h"

#include "mlir/IR/Attributes.h"
#include "mlir/IR/BuiltinAttributes.h"
#include "mlir/IR/BuiltinTypes.h"
#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/DialectImplementation.h" // IWYU pragma: keep
#include "mlir/IR/OpImplementation.h"

#include "llvm/ADT/DenseSet.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/ADT/StringSet.h"
#include "llvm/ADT/TypeSwitch.h" // IWYU pragma: keep
#include "llvm/Support/SMLoc.h"

#include <array>
#include <cassert>
#include <charconv>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <iterator>
#include <optional>
#include <string>
#include <system_error>
#include <tuple>

using namespace mlir;
using namespace qcc;
using namespace qcc::sc;

//===----------------------------------------------------------------------===//
// Parameter parsers and printers, for the generated code
//===----------------------------------------------------------------------===//

std::string qcc::sc::formatNumber(double value) {
  if (std::isnan(value)) {
    return "nan";
  }
  if (std::isinf(value)) {
    return value < 0 ? "-inf" : "inf";
  }

  // The shortest digits that read back as `value`. The longest such string of a double (sign, 17 digits, point,
  // exponent) fits easily.
  std::array<char, 32> buffer{};
  const std::to_chars_result result = std::to_chars(buffer.data(), std::next(buffer.data(), buffer.size()), value);
  assert(result.ec == std::errc() && "buffer too small for a double");
  std::string text(buffer.data(), result.ptr);

  // MLIR reads a number without a decimal point as an integer: `40` -> `40.0`, `1e-05` -> `1.0e-05`.
  if (text.find('.') == std::string::npos) {
    const size_t exponent = text.find('e');
    text.insert(exponent == std::string::npos ? text.size() : exponent, ".0");
  }
  return text;
}

/// Parses a real number, written as a decimal (`40.0`, `1.0e-5`) or an integer literal (`40`, read as `40.0`).
static FailureOr<double> parseNumber(AsmParser& parser) {
  // `parseFloat` would reject `40`, and read a hexadecimal literal as the bits of a double.
  const SMLoc loc = parser.getCurrentLocation();
  Attribute attr;
  if (parser.parseAttribute(attr)) {
    return failure();
  }
  if (auto value = dyn_cast<FloatAttr>(attr); value && value.getType().isF64()) {
    return value.getValueAsDouble();
  }
  if (auto value = dyn_cast<IntegerAttr>(attr); value && value.getType().isSignlessInteger(64)) {
    return static_cast<double>(value.getInt());
  }
  return parser.emitError(loc) << "expected a number, got " << attr;
}

/// Parses figures by name, `{name = 0.5, other = 1}`, into a dictionary of `f64` float attributes.
static FailureOr<DictionaryAttr> parseMetrics(AsmParser& parser) {
  Builder builder(parser.getContext());
  SmallVector<NamedAttribute> metrics;
  llvm::StringSet<> names;

  auto parseMetric = [&]() -> ParseResult {
    const SMLoc loc = parser.getCurrentLocation();
    std::string name;
    if (parser.parseKeywordOrString(&name) || parser.parseEqual()) {
      return failure();
    }
    const FailureOr<double> value = parseNumber(parser);
    if (failed(value)) {
      return failure();
    }
    if (!names.insert(name).second) {
      return parser.emitError(loc) << "metric '" << name << "' is given twice";
    }
    metrics.push_back(builder.getNamedAttr(name, builder.getF64FloatAttr(*value)));
    return success();
  };

  if (parser.parseCommaSeparatedList(AsmParser::Delimiter::Braces, parseMetric)) {
    return failure();
  }
  return builder.getDictionaryAttr(metrics);
}

/// Prints figures by name as `parseMetrics` reads them.
static void printMetrics(AsmPrinter& printer, DictionaryAttr metrics) {
  printer << "{";
  llvm::interleaveComma(metrics, printer, [&](NamedAttribute metric) {
    printer.printKeywordOrString(metric.getName().getValue());
    printer << " = ";
    // The verifier guarantees f64 float attributes; print anything else as it is rather than crash.
    if (auto value = dyn_cast<FloatAttr>(metric.getValue())) {
      printer << formatNumber(value.getValueAsDouble());
    } else {
      printer.printAttribute(metric.getValue());
    }
  });
  printer << "}";
}

/// Parses a directed pair, `[a, b]`.
static FailureOr<QubitPair> parseQubitPair(AsmParser& parser) {
  QubitPair pair;
  if (parser.parseLSquare() || parser.parseInteger(pair.first) || parser.parseComma() ||
      parser.parseInteger(pair.second) || parser.parseRSquare()) {
    return failure();
  }
  return pair;
}

/// Prints a directed pair, `[a, b]`.
static void printQubitPair(AsmPrinter& printer, QubitPair pair) {
  printer << "[" << pair.first << ", " << pair.second << "]";
}

/// Parses directed pairs, `[[a, b], [c, d]]`.
static FailureOr<SmallVector<QubitPair>> parseQubitPairs(AsmParser& parser) {
  SmallVector<QubitPair> pairs;
  auto parsePair = [&]() -> ParseResult {
    const FailureOr<QubitPair> pair = parseQubitPair(parser);
    if (failed(pair)) {
      return failure();
    }
    pairs.push_back(*pair);
    return success();
  };
  if (parser.parseCommaSeparatedList(AsmParser::Delimiter::Square, parsePair)) {
    return failure();
  }
  return pairs;
}

/// Prints directed pairs, `[[a, b], [c, d]]`.
static void printQubitPairs(AsmPrinter& printer, ArrayRef<QubitPair> pairs) {
  printer << "[";
  llvm::interleaveComma(pairs, printer, [&](QubitPair pair) { printQubitPair(printer, pair); });
  printer << "]";
}

//===----------------------------------------------------------------------===//
// Generated code and registration
//===----------------------------------------------------------------------===//

#define GET_ATTRDEF_CLASSES
#include "qcc/Dialect/SC/IR/SCAttrs.cpp.inc"

// Lives here, next to the storage classes the attribute definitions bring along.
void SCDialect::registerAttributes() {
  addAttributes<
#define GET_ATTRDEF_LIST
#include "qcc/Dialect/SC/IR/SCAttrs.cpp.inc"
      >();
}

//===----------------------------------------------------------------------===//
// Verification helpers
//===----------------------------------------------------------------------===//

/// Writes `pair` as the IR does, `[a, b]`.
static std::string formatPair(QubitPair pair) {
  return "[" + std::to_string(pair.first) + ", " + std::to_string(pair.second) + "]";
}

/// A time in ns, if given, must be a finite non-negative number.
static LogicalResult verifyTime(function_ref<InFlightDiagnostic()> emitError, StringRef field,
                                std::optional<double> value) {
  if (value && (!std::isfinite(*value) || *value < 0.0)) {
    return emitError() << field << " must be a non-negative number of ns, got " << qcc::sc::formatNumber(*value);
  }
  return success();
}

/// A duration in ticks, if given, must be non-negative.
static LogicalResult verifyDuration(function_ref<InFlightDiagnostic()> emitError, StringRef field,
                                    std::optional<Ticks> value) {
  if (value && *value < 0) {
    return emitError() << field << " must be a non-negative number of ticks, got " << *value;
  }
  return success();
}

/// A fidelity, if given, must lie in [0, 1].
static LogicalResult verifyFidelity(function_ref<InFlightDiagnostic()> emitError, StringRef field,
                                    std::optional<double> value) {
  if (value && (std::isnan(*value) || *value < 0.0 || *value > 1.0)) {
    return emitError() << field << " must lie in [0, 1], got " << qcc::sc::formatNumber(*value);
  }
  return success();
}

/// Free figures must be finite `f64` numbers, so that they print and read back.
static LogicalResult verifyMetrics(function_ref<InFlightDiagnostic()> emitError, DictionaryAttr metrics) {
  if (!metrics) {
    return success();
  }
  for (const NamedAttribute metric : metrics) {
    auto value = dyn_cast<FloatAttr>(metric.getValue());
    if (!value || !value.getType().isF64() || !std::isfinite(value.getValueAsDouble())) {
      return emitError() << "metric '" << metric.getName().getValue() << "' must be a finite f64 number, got "
                         << metric.getValue();
    }
  }
  return success();
}

/// `qubit` must name one of the `numQubits` qubits; `where` says where it was found, e.g. "in 'inactive'".
static LogicalResult verifyQubit(function_ref<InFlightDiagnostic()> emitError, int64_t qubit, int64_t numQubits,
                                 StringRef where) {
  if (qubit < 0 || qubit >= numQubits) {
    return emitError() << "qubit " << qubit << " " << where << " is out of range: the device has " << numQubits
                       << " qubits";
  }
  return success();
}

//===----------------------------------------------------------------------===//
// Architecture
//===----------------------------------------------------------------------===//

LogicalResult SingleAttr::verify(function_ref<InFlightDiagnostic()> emitError, SingleGateKind kind,
                                 std::optional<Ticks> duration) {
  return verifyDuration(emitError, "duration of '" + stringifySingleGateKind(kind).str() + "'", duration);
}

LogicalResult PairAttr::verify(function_ref<InFlightDiagnostic()> emitError, PairGateKind kind,
                               std::optional<Ticks> duration, ArrayRef<QubitPair> pairs) {
  const StringRef name = stringifyPairGateKind(kind);
  if (failed(verifyDuration(emitError, "duration of '" + name.str() + "'", duration))) {
    return failure();
  }

  llvm::DenseSet<QubitPair> seen;
  for (const QubitPair& pair : pairs) {
    if (pair.first == pair.second) {
      return emitError() << "pair " << formatPair(pair) << " of '" << name << "' names qubit " << pair.first
                         << " twice";
    }
    if (!seen.insert(pair).second) {
      return emitError() << "pair " << formatPair(pair) << " of '" << name << "' is listed twice";
    }
  }
  return success();
}

LogicalResult ArchitectureAttr::verify(function_ref<InFlightDiagnostic()> emitError, int64_t numQubits,
                                       ArrayRef<int64_t> inactive, OptionalNumber timeUnitNs,
                                       ArrayRef<SingleAttr> single, ArrayRef<PairAttr> pair,
                                       std::optional<Ticks> measureDuration, std::optional<Ticks> resetDuration) {
  if (numQubits < 1) {
    return emitError() << "num_qubits must be positive, got " << numQubits;
  }

  llvm::DenseSet<int64_t> inactiveSeen;
  for (const int64_t qubit : inactive) {
    if (failed(verifyQubit(emitError, qubit, numQubits, "in 'inactive'"))) {
      return failure();
    }
    if (!inactiveSeen.insert(qubit).second) {
      return emitError() << "qubit " << qubit << " is listed twice in 'inactive'";
    }
  }

  llvm::DenseSet<SingleGateKind> singleSeen;
  for (const SingleAttr gate : single) {
    if (!singleSeen.insert(gate.getKind()).second) {
      return emitError() << "single-qubit gate '" << stringifyEnum(gate.getKind()) << "' is listed twice";
    }
  }

  llvm::DenseSet<PairGateKind> pairSeen;
  for (const PairAttr gate : pair) {
    if (!pairSeen.insert(gate.getKind()).second) {
      return emitError() << "two-qubit gate '" << stringifyEnum(gate.getKind()) << "' is listed twice";
    }
    const std::string where = "in a pair of '" + stringifyPairGateKind(gate.getKind()).str() + "'";
    for (const QubitPair& qubits : gate.getPairs()) {
      if (failed(verifyQubit(emitError, qubits.first, numQubits, where)) ||
          failed(verifyQubit(emitError, qubits.second, numQubits, where))) {
        return failure();
      }
    }
  }

  if (failed(verifyDuration(emitError, "measure_duration", measureDuration)) ||
      failed(verifyDuration(emitError, "reset_duration", resetDuration))) {
    return failure();
  }

  if (timeUnitNs && (!std::isfinite(*timeUnitNs) || *timeUnitNs <= 0.0)) {
    return emitError() << "time_unit_ns must be a positive number of ns, got " << formatNumber(*timeUnitNs);
  }
  const bool hasDuration = measureDuration || resetDuration ||
                           llvm::any_of(single, [](SingleAttr gate) { return gate.getDuration().has_value(); }) ||
                           llvm::any_of(pair, [](PairAttr gate) { return gate.getDuration().has_value(); });
  if (hasDuration && !timeUnitNs) {
    return emitError() << "durations are given in ticks, but time_unit_ns is missing";
  }
  return success();
}

//===----------------------------------------------------------------------===//
// Calibration
//===----------------------------------------------------------------------===//

LogicalResult QubitCalAttr::verify(function_ref<InFlightDiagnostic()> emitError, int64_t qubit, OptionalNumber t1Ns,
                                   OptionalNumber t2StarNs, OptionalNumber t2EchoNs, OptionalNumber readoutFidelity,
                                   DictionaryAttr metrics) {
  const std::string of = " of qubit " + std::to_string(qubit);
  if (failed(verifyTime(emitError, "t1_ns" + of, t1Ns)) || failed(verifyTime(emitError, "t2_star_ns" + of, t2StarNs)) ||
      failed(verifyTime(emitError, "t2_echo_ns" + of, t2EchoNs)) ||
      failed(verifyFidelity(emitError, "readout_fidelity" + of, readoutFidelity))) {
    return failure();
  }
  return verifyMetrics(emitError, metrics);
}

LogicalResult SingleCalAttr::verify(function_ref<InFlightDiagnostic()> emitError, SingleGateKind kind, int64_t qubit,
                                    OptionalNumber fidelity, std::optional<Ticks> duration, DictionaryAttr metrics) {
  const std::string of = " of '" + stringifySingleGateKind(kind).str() + "' on qubit " + std::to_string(qubit);
  if (failed(verifyFidelity(emitError, "fidelity" + of, fidelity)) ||
      failed(verifyDuration(emitError, "duration" + of, duration))) {
    return failure();
  }
  return verifyMetrics(emitError, metrics);
}

LogicalResult PairCalAttr::verify(function_ref<InFlightDiagnostic()> emitError, PairGateKind kind, QubitPair pair,
                                  OptionalNumber fidelity, std::optional<Ticks> duration, DictionaryAttr metrics) {
  const std::string of = " of '" + stringifyPairGateKind(kind).str() + "' on " + formatPair(pair);
  if (failed(verifyFidelity(emitError, "fidelity" + of, fidelity)) ||
      failed(verifyDuration(emitError, "duration" + of, duration))) {
    return failure();
  }
  return verifyMetrics(emitError, metrics);
}

LogicalResult CalibrationAttr::verify(function_ref<InFlightDiagnostic()> emitError, StringRef /*id*/,
                                      StringRef /*timestamp*/, ArrayRef<QubitCalAttr> qubits,
                                      ArrayRef<SingleCalAttr> single, ArrayRef<PairCalAttr> pair) {
  llvm::DenseSet<int64_t> qubitsSeen;
  for (const QubitCalAttr entry : qubits) {
    if (!qubitsSeen.insert(entry.getQubit()).second) {
      return emitError() << "qubit " << entry.getQubit() << " is calibrated twice";
    }
  }

  llvm::DenseSet<std::pair<SingleGateKind, int64_t>> singleSeen;
  for (const SingleCalAttr entry : single) {
    if (!singleSeen.insert({entry.getKind(), entry.getQubit()}).second) {
      return emitError() << "'" << stringifyEnum(entry.getKind()) << "' on qubit " << entry.getQubit()
                         << " is calibrated twice";
    }
  }

  llvm::DenseSet<std::tuple<PairGateKind, int64_t, int64_t>> pairSeen;
  for (const PairCalAttr entry : pair) {
    if (!pairSeen.insert({entry.getKind(), entry.getPair().first, entry.getPair().second}).second) {
      return emitError() << "'" << stringifyEnum(entry.getKind()) << "' on " << formatPair(entry.getPair())
                         << " is calibrated twice";
    }
  }

  return success();
}

/// Verifies that `calibration` fits `architecture`: every qubit it names exists, every gate it calibrates is native,
/// every pair it calibrates is listed for its gate, and the architecture gives a time unit if the calibration gives
/// durations.
static LogicalResult verifyCalibration(function_ref<InFlightDiagnostic()> emitError, ArchitectureAttr architecture,
                                       CalibrationAttr calibration) {
  const int64_t numQubits = architecture.getNumQubits();

  for (const QubitCalAttr entry : calibration.getQubits()) {
    if (failed(verifyQubit(emitError, entry.getQubit(), numQubits, "of a qubit calibration"))) {
      return failure();
    }
  }

  for (const SingleCalAttr entry : calibration.getSingle()) {
    const std::string where = "of a '" + stringifySingleGateKind(entry.getKind()).str() + "' calibration";
    if (failed(verifyQubit(emitError, entry.getQubit(), numQubits, where))) {
      return failure();
    }
    if (!llvm::any_of(architecture.getSingle(), [&](SingleAttr gate) { return gate.getKind() == entry.getKind(); })) {
      return emitError() << "calibration for single-qubit gate '" << entry.getKind()
                         << "', which the architecture does not have";
    }
  }

  for (const PairCalAttr entry : calibration.getPair()) {
    const QubitPair qubits = entry.getPair();
    const std::string where = "of a '" + stringifyPairGateKind(entry.getKind()).str() + "' calibration";
    if (failed(verifyQubit(emitError, qubits.first, numQubits, where)) ||
        failed(verifyQubit(emitError, qubits.second, numQubits, where))) {
      return failure();
    }
    const auto* gate = llvm::find_if(architecture.getPair(),
                                     [&](PairAttr candidate) { return candidate.getKind() == entry.getKind(); });
    if (gate == architecture.getPair().end()) {
      return emitError() << "calibration for two-qubit gate '" << entry.getKind()
                         << "', which the architecture does not have";
    }
    if (!llvm::is_contained(gate->getPairs(), qubits)) {
      return emitError() << "calibration for '" << stringifyEnum(entry.getKind()) << "' on " << formatPair(qubits)
                         << ", a pair the architecture does not list for it";
    }
  }

  const bool hasDuration =
      llvm::any_of(calibration.getSingle(), [](SingleCalAttr entry) { return entry.getDuration().has_value(); }) ||
      llvm::any_of(calibration.getPair(), [](PairCalAttr entry) { return entry.getDuration().has_value(); });
  if (hasDuration && !architecture.getTimeUnitNs()) {
    return emitError() << "the calibration gives durations in ticks, but the architecture has no time_unit_ns";
  }
  return success();
}

//===----------------------------------------------------------------------===//
// Device
//===----------------------------------------------------------------------===//

LogicalResult DeviceAttr::verify(function_ref<InFlightDiagnostic()> emitError, StringRef name,
                                 ArchitectureAttr architecture, CalibrationAttr calibration) {
  if (name.empty()) {
    return emitError() << "name must not be empty";
  }
  if (calibration) {
    return verifyCalibration(emitError, architecture, calibration);
  }
  return success();
}
