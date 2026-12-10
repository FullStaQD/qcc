// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#pragma once

#include "qcc/Dialect/Qcc/IR/Qcc.h"
#include "qcc/Dialect/SC/IR/SC.h"

#include "mlir/IR/BuiltinOps.h"
#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/MLIRContext.h"
#include "mlir/IR/Operation.h"
#include "mlir/Support/LLVM.h"

#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/STLFunctionalExtras.h"
#include "llvm/ADT/StringRef.h"

#include <cstdint>
#include <memory>
#include <optional>

namespace qcc::sc {

/// Corresponds to `#sc.device` in IR: the only way passes read a superconducting device.
///
/// A value type over shared immutable storage. Copies are cheap. The device is validated once, by the attribute
/// verifier, and never changes after. The architecture and the calibration are held apart, so that a device with a new
/// calibration (`withCalibration`) shares the architecture and everything computed from it (couplers, distances).
///
/// Qubits are the hardware's qubit indices, 0 to `numQubits()` - 1. A *location* is where a gate acts: a qubit for a
/// single-qubit gate, a directed pair `[a, b]` for a two-qubit gate (`a` is its first operand). A gate is *available*
/// at a location if it is native there and the location touches no inactive qubit.
///
/// Durations are integer numbers of ticks, `timeUnitNs()` long.
///
/// Calibration answers are `std::nullopt` when the figure is missing: the device has no calibration, the calibration
/// has no entry for the qubit or location, or the entry lacks the figure. Passes then count gates instead of
/// estimating fidelity.
class SCDevice {
public:
  /// From the `#sc.device` attr, which must have passed its verifier (as every attribute in parsed IR has).
  static SCDevice fromAttr(DeviceAttr attr);

  /// Looks up `qcc.device` on the module and checks that it is an `#sc.device`.
  ///
  /// Reports a failure on the module, so passes on a nested op *must* use `fromParentModule` instead (see
  /// `MagicDevice::fromModule` for why).
  static mlir::FailureOr<SCDevice> fromModule(mlir::ModuleOp module);

  /// Like `fromModule`, for the module that encloses `op`, but reports a failure on `op`, naming `passName` as the pass
  /// that needs the device.
  static mlir::FailureOr<SCDevice> fromParentModule(mlir::Operation* op, llvm::StringRef passName);

  /// This device as an `#sc.device` attribute.
  [[nodiscard]] DeviceAttr toAttr() const { return attr; }

  /// The same chip with `calibration` in place of the current one, if any. Shares the architecture with this device.
  /// Fails, reporting through `emitError`, if `calibration` does not fit the architecture.
  [[nodiscard]] mlir::FailureOr<SCDevice>
  withCalibration(CalibrationAttr calibration, llvm::function_ref<mlir::InFlightDiagnostic()> emitError) const;

  /// Whether `other` shares this device's architecture, and with it everything computed from it.
  [[nodiscard]] bool sharesArchitectureWith(const SCDevice& other) const { return architecture == other.architecture; }

  [[nodiscard]] llvm::StringRef name() const;

  //===--------------------------------------------------------------------===//
  // Qubits and couplers
  //===--------------------------------------------------------------------===//

  /// The number of qubits, inactive ones included.
  [[nodiscard]] int64_t numQubits() const;

  /// Whether `qubit` exists and is active, that is, can hold a program qubit.
  [[nodiscard]] bool isUsable(int64_t qubit) const;

  /// The usable qubits, in ascending order.
  [[nodiscard]] llvm::ArrayRef<int64_t> usableQubits() const;

  /// Whether some two-qubit gate is available on `a` and `b`, in either direction.
  [[nodiscard]] bool areCoupled(int64_t a, int64_t b) const;

  /// The qubits coupled to `qubit`, in ascending order; none if `qubit` is inactive.
  [[nodiscard]] llvm::ArrayRef<int64_t> neighbors(int64_t qubit) const;

  /// The couplers as pairs `[a, b]` with `a < b`, in ascending order.
  [[nodiscard]] llvm::ArrayRef<QubitPair> couplers() const;

  /// How many couplers lie on a shortest path from `a` to `b`; `std::nullopt` if either is not usable or no path
  /// joins them.
  [[nodiscard]] std::optional<int64_t> distance(int64_t a, int64_t b) const;

  //===--------------------------------------------------------------------===//
  // Native gates
  //===--------------------------------------------------------------------===//

  /// The native single-qubit gates, in the order the architecture lists them.
  [[nodiscard]] llvm::ArrayRef<SingleGateKind> singleGates() const;

  /// The native two-qubit gates, in the order the architecture lists them.
  [[nodiscard]] llvm::ArrayRef<PairGateKind> pairGates() const;

  [[nodiscard]] bool isNative(SingleGateKind kind) const;
  [[nodiscard]] bool isNative(PairGateKind kind) const;

  /// Whether `kind` is native and `qubit` is usable.
  [[nodiscard]] bool isAvailable(SingleGateKind kind, int64_t qubit) const;

  /// Whether `kind` is listed on `[a, b]`, in this direction, and both qubits are usable.
  [[nodiscard]] bool isAvailable(PairGateKind kind, int64_t a, int64_t b) const;

  /// The directed pairs where `kind` is available, in the order the architecture lists them; none if `kind` is not
  /// native.
  [[nodiscard]] llvm::ArrayRef<QubitPair> locations(PairGateKind kind) const;

  //===--------------------------------------------------------------------===//
  // Durations, in ticks: calibrated, else nominal
  //===--------------------------------------------------------------------===//

  /// The length of a tick in ns. Given whenever some duration is.
  [[nodiscard]] std::optional<double> timeUnitNs() const;

  /// The duration of `kind` on `qubit`. The gate must be available there.
  [[nodiscard]] std::optional<Ticks> duration(SingleGateKind kind, int64_t qubit) const;

  /// The duration of `kind` on `[a, b]`. The gate must be available there.
  [[nodiscard]] std::optional<Ticks> duration(PairGateKind kind, int64_t a, int64_t b) const;

  /// The nominal duration of a measurement.
  [[nodiscard]] std::optional<Ticks> measureDuration() const;

  /// The nominal duration of a reset.
  [[nodiscard]] std::optional<Ticks> resetDuration() const;

  //===--------------------------------------------------------------------===//
  // Calibration
  //===--------------------------------------------------------------------===//

  [[nodiscard]] bool hasCalibration() const { return calibration != nullptr; }

  /// The calibration's identifier; empty without a calibration.
  [[nodiscard]] llvm::StringRef calibrationId() const;

  /// When the calibration was taken (ISO 8601); empty without a calibration.
  [[nodiscard]] llvm::StringRef calibrationTimestamp() const;

  /// Per-qubit figures. `qubit` must exist.
  [[nodiscard]] std::optional<double> t1Ns(int64_t qubit) const;
  [[nodiscard]] std::optional<double> t2StarNs(int64_t qubit) const;
  [[nodiscard]] std::optional<double> t2EchoNs(int64_t qubit) const;
  [[nodiscard]] std::optional<double> readoutFidelity(int64_t qubit) const;

  /// The T2 to estimate idling errors with: T2 echo, or T2* where only that is known.
  [[nodiscard]] std::optional<double> idlingT2Ns(int64_t qubit) const;

  /// The fidelity of `kind` on `qubit`. The gate must be available there.
  [[nodiscard]] std::optional<double> fidelity(SingleGateKind kind, int64_t qubit) const;

  /// The fidelity of `kind` on `[a, b]`. The gate must be available there.
  [[nodiscard]] std::optional<double> fidelity(PairGateKind kind, int64_t a, int64_t b) const;

  // A *metric* is any other figure a vendor publishes, beyond the ones above (a readout error, leakage, ...). The
  // calibration gives metrics by name, in the `metrics` of an entry.

  /// The metric `name` of `qubit`. `qubit` must exist.
  [[nodiscard]] std::optional<double> metric(int64_t qubit, llvm::StringRef name) const;

  /// The metric `name` of `kind` on `qubit`. The gate must be available there.
  [[nodiscard]] std::optional<double> metric(SingleGateKind kind, int64_t qubit, llvm::StringRef name) const;

  /// The metric `name` of `kind` on `[a, b]`. The gate must be available there.
  [[nodiscard]] std::optional<double> metric(PairGateKind kind, int64_t a, int64_t b, llvm::StringRef name) const;

private:
  /// What the architecture says and everything derived from it, shared by all devices with this architecture.
  struct Architecture;
  /// The calibration's entries, indexed by location.
  struct Calibration;

  SCDevice(DeviceAttr attr, std::shared_ptr<const Architecture> architecture,
           std::shared_ptr<const Calibration> calibration);

  [[nodiscard]] QubitCalAttr qubitCal(int64_t qubit) const;
  [[nodiscard]] SingleCalAttr singleCal(SingleGateKind kind, int64_t qubit) const;
  [[nodiscard]] PairCalAttr pairCal(PairGateKind kind, int64_t a, int64_t b) const;

  DeviceAttr attr;
  std::shared_ptr<const Architecture> architecture;
  std::shared_ptr<const Calibration> calibration; // null without a calibration
};

} // namespace qcc::sc
