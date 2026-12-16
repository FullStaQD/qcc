// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#pragma once

#include "llvm/ADT/StringRef.h"

#include <qdmi/client.h>

namespace qcc::test {

/// The mock QDMI device `name`, served by the QDMI client functions in `MockQDMI.cpp`; null if there is none. The
/// devices are listed there.
QDMI_Device getMockQDMIDevice(llvm::StringRef name);

} // namespace qcc::test
