// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#pragma once

#include "qcc/QuantumDevice/QuantumDeviceRegistry.h"
#include "qcc/Target/TargetRegistry.h"

#include "mlir/Pass/PassManager.h"

#include "llvm/ADT/StringRef.h"

#include <cstdint>

namespace qcc {

/// The frontend that produced the input module. It selects the first lowering stage of the pipeline.
enum class Frontend : uint8_t {
  /// Qrisp programs exported as JASP.
  Qrisp,
  /// OpenQASM programs.
  OpenQasm,
};

/// Assembles the whole compilation pipeline for qcc: the lowering for `frontend`, then the lowering for the quantum
/// device and finally the lowering for the target.
///
/// A non-empty `deviceDescription` is the path of a device file. Its device description is attached to the module
/// (`qcc.device`) before anything else runs.
///
/// Fails if `features` and `numQubitControlLines` describe no machine of `target`.
mlir::LogicalResult buildPipeline(mlir::PassManager& pm, Frontend frontend, const Target* target,
                                  llvm::ArrayRef<FeatureFlag> features, unsigned numQubitControlLines,
                                  const QuantumDeviceKind* quantumDevice, llvm::StringRef deviceDescription);

} // namespace qcc
