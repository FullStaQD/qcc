// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Dialect/Qcc/IR/Qcc.h"
#include "qcc/Dialect/SC/Device/SCDevice.h"
#include "qcc/Dialect/SC/Device/SCDeviceQDMI.h"
#include "qcc/Dialect/SC/IR/SC.h"

#include "MockQDMI.h"

#include "mlir/IR/BuiltinOps.h"
#include "mlir/IR/DialectRegistry.h"
#include "mlir/Pass/Pass.h"
#include "mlir/Pass/PassRegistry.h"
#include "mlir/Support/LLVM.h"
#include "mlir/Support/TypeID.h"

#include "llvm/ADT/StringRef.h"
#include "llvm/Support/CommandLine.h"

#include <qdmi/client.h>
#include <string>

using namespace mlir;
using namespace qcc;
using namespace qcc::sc;

namespace {

/// Imports a mock QDMI device (see `MockQDMI.cpp`) and sets it as the module's device, so that lit tests read the
/// result of an import as a device file.
struct TestSCDeviceQDMI final : PassWrapper<TestSCDeviceQDMI, OperationPass<ModuleOp>> {
  MLIR_DEFINE_EXPLICIT_INTERNAL_INLINE_TYPE_ID(TestSCDeviceQDMI)

  TestSCDeviceQDMI() = default;
  TestSCDeviceQDMI(const TestSCDeviceQDMI& other) : PassWrapper(other) {}

  [[nodiscard]] StringRef getArgument() const final { return "test-sc-qdmi-import"; }
  [[nodiscard]] StringRef getDescription() const final {
    return "Import a mock QDMI device and set it as the module's device";
  }

  Option<std::string> device{*this, "device", llvm::cl::desc("Name of the mock QDMI device")};

  void getDependentDialects(DialectRegistry& registry) const final { registry.insert<SCDialect>(); }

protected:
  void runOnOperation() final {
    ModuleOp module = getOperation();
    QDMI_Device qdmiDevice = test::getMockQDMIDevice(device);
    if (qdmiDevice == nullptr) {
      module.emitError() << "no mock QDMI device '" << device << "'";
      return signalPassFailure();
    }
    // A fixed import time, so that the output does not change.
    FailureOr<SCDevice> imported = importFromQDMI(&getContext(), qdmiDevice, "2026-12-15T00:00:00Z", module.getLoc());
    if (failed(imported)) {
      return signalPassFailure();
    }
    QccDialect::DeviceAttrHelper(&getContext()).setAttr(module, imported->toAttr());
  }
};

} // namespace

namespace qcc::test {
// Declared where it is called, in `qcc-opt.cpp`, as upstream MLIR does for its test passes.
void registerTestSCDeviceQDMIPass() { PassRegistration<TestSCDeviceQDMI>(); } // NOLINT(misc-use-internal-linkage)
} // namespace qcc::test
