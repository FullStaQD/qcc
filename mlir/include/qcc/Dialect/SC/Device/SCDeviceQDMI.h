// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#pragma once

#include "qcc/Dialect/SC/Device/SCDevice.h"

#include "mlir/IR/Location.h"
#include "mlir/IR/MLIRContext.h"
#include "mlir/Support/LLVM.h"

#include "llvm/ADT/StringRef.h"

#include <qdmi/client.h>

namespace qcc::sc {

/// Reads `device` through QDMI's client interface and builds the superconducting device it describes.
///
/// `timestamp` becomes the calibration's timestamp: QDMI has no calibration run, so the caller passes the import time
/// (tests pass a fixed one). The calibration's identifier is the device's ID, else its name, with its version.
///
/// Fails, reporting at `loc`, if a query fails, if the device is not a superconducting one (zone sites, zoned
/// operations), if what it reports is inconsistent (its coupling map against its two-qubit operations, a single-qubit
/// gate on only some qubits), or if the result does not pass the `#sc.device` verifier.
mlir::FailureOr<SCDevice> importFromQDMI(mlir::MLIRContext* context, QDMI_Device device, llvm::StringRef timestamp,
                                         mlir::Location loc);

} // namespace qcc::sc
