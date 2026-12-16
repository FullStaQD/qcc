// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#pragma once

#include "qcc/Dialect/Magic/IR/Magic.h"

#include "mlir/IR/BuiltinAttributes.h"
#include "mlir/IR/BuiltinOps.h"
#include "mlir/IR/MLIRContext.h"
#include "mlir/Support/LLVM.h"

#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringRef.h"

#include <cstdint>
#include <memory>

namespace qcc::magic {

using TrapId = int64_t;
using IonCount = int64_t;
/// Integer multiples of the device's base time unit, the unit of `magic.delay`.
using Ticks = int64_t;

/// Coupling strengths of one chain of `n` ions: symmetric, zero diagonal, indexed by chain position (front = 0).
///
/// Unit: rad/s, see `magic.delay` for how the coupling acts (TODO: both to be confirmed by eleQtron).
class CouplingMatrix {
public:
  CouplingMatrix() = default;

  /// From an `n x n` `f64` matrix attribute as carried by `#magic.trap`.
  explicit CouplingMatrix(mlir::DenseElementsAttr matrix);

  /// The number of ions this matrix is for.
  [[nodiscard]] IonCount size() const { return numIons; }

  /// The coupling between the ions at chain positions `i` and `j`.
  [[nodiscard]] double operator()(int64_t i, int64_t j) const;

  /// An `n x n` `f64` tensor.
  [[nodiscard]] mlir::DenseElementsAttr toAttr(mlir::MLIRContext& ctx) const;

private:
  IonCount numIons = 0;
  llvm::SmallVector<double> data; // row-major n x n
};

/// Corresponds to `#magic.device` in IR.
///
/// A value type over shared immutable storage. Copies are cheap. The data is validated once, on construction, and never
/// changes after.
///
/// TODO: construct from QDMI.
class MagicDevice {
public:
  /// From the `#magic.device` attr. Cannot fail: the attribute verifier already enforces a positive time unit and a
  /// complete coupling table.
  static MagicDevice fromAttr(DeviceAttr attr);

  /// Looks up `qcc.device` on the module and checks that it is a `#magic.device`.
  ///
  /// Reports a failure on the module, so passes on a nested op *must* use `fromParentModule` instead: the diagnostic
  /// prints the module (`--mlir-print-op-on-diagnostic`, on by default), which *inspects* the siblings of the op, and a
  /// pass must not do that (https://mlir.llvm.org/docs/PassManagement/#operation-pass).
  static mlir::FailureOr<MagicDevice> fromModule(mlir::ModuleOp module);

  /// Like `fromModule`, for the module that encloses `op`, but reports a failure on `op`, naming `passName` as the pass
  /// that needs the device.
  static mlir::FailureOr<MagicDevice> fromParentModule(mlir::Operation* op, llvm::StringRef passName);

  /// Like `fromParentModule`, for a program `op` that already holds magic ops. Additionally checks that the program
  /// fits the device: every chain belongs to one of its traps and holds at most as many ions as the trap's capacity.
  static mlir::FailureOr<MagicDevice> fromParentModuleChecked(mlir::Operation* op, llvm::StringRef passName);

  /// Parses a device file (see `qcc::parseDeviceFile`) that carries a `#magic.device`.
  static mlir::FailureOr<MagicDevice> fromFile(llvm::StringRef path, mlir::MLIRContext& ctx);

  /// To `#magic.device`.
  [[nodiscard]] DeviceAttr toAttr(mlir::MLIRContext& ctx) const;

  //===--------------------------------------------------------------------===//
  // Device data (read-only)
  //===--------------------------------------------------------------------===//

  [[nodiscard]] llvm::StringRef name() const;
  [[nodiscard]] int64_t numTraps() const;
  [[nodiscard]] IonCount capacity(TrapId trap) const;

  /// The base unit of `magic.delay` in nanoseconds.
  [[nodiscard]] int64_t timeUnitNs() const;
  /// Exact conversion, for the exporter (`delay[<t>us]`).
  [[nodiscard]] double ticksToMicroseconds(Ticks ticks) const;
  /// Rounds to the nearest tick.
  [[nodiscard]] Ticks microsecondsToTicks(double microseconds) const;

  /// The coupling matrix of `trap` with `n` ions present (active and inactive), `1 <= n <= capacity(trap)`. Callers
  /// restrict it to the active positions themselves.
  [[nodiscard]] const CouplingMatrix& coupling(TrapId trap, IonCount n) const;

  /// Whether the device can switch ions off and on (`magic.transcode`, exported as `recode` / `decode`).
  [[nodiscard]] bool canTranscode() const;

private:
  /// The device data and everything derived from it, shared by all copies.
  struct Storage;

  explicit MagicDevice(std::shared_ptr<const Storage> data);

  std::shared_ptr<const Storage> storage;
};

} // namespace qcc::magic
