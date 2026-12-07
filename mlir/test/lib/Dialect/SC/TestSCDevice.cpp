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
#include "qcc/Dialect/SC/IR/SC.h"

#include "mlir/IR/BuiltinOps.h"
#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/DialectRegistry.h"
#include "mlir/Pass/Pass.h"
#include "mlir/Pass/PassRegistry.h"
#include "mlir/Support/LLVM.h"
#include "mlir/Support/TypeID.h"

#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/Support/CommandLine.h"
#include "llvm/Support/raw_ostream.h"

#include <cstdint>
#include <optional>
#include <string>

using namespace mlir;
using namespace qcc;
using namespace qcc::sc;

namespace {

/// Prints what `SCDevice` answers for the device of the module, so that lit tests can check it. If the module also
/// carries a `#sc.calibration` as `test.calibration`, prints the device with that calibration in place of its own as
/// well, and whether the two share the architecture.
struct TestSCDevice final : PassWrapper<TestSCDevice, OperationPass<ModuleOp>> {
  MLIR_DEFINE_EXPLICIT_INTERNAL_INLINE_TYPE_ID(TestSCDevice)

  TestSCDevice() = default;
  TestSCDevice(const TestSCDevice& other) : PassWrapper(other) {}

  [[nodiscard]] StringRef getArgument() const final { return "test-sc-device"; }
  [[nodiscard]] StringRef getDescription() const final { return "Print what SCDevice answers for the module's device"; }

  void getDependentDialects(DialectRegistry& registry) const final {
    // A device file parsed during the pass holds `qcc.device` and `sc` attributes.
    registry.insert<QccDialect, SCDialect>();
  }

  Option<std::string> file{*this, "file",
                           llvm::cl::desc("Read the device from this device file instead of the module")};
  ListOption<std::string> metrics{*this, "metrics", llvm::cl::desc("Names of free figures to print where present")};

protected:
  void runOnOperation() final {
    ModuleOp module = getOperation();
    FailureOr<SCDevice> device =
        file.empty() ? SCDevice::fromModule(module) : SCDevice::fromFile(file, *module.getContext());
    if (failed(device)) {
      return signalPassFailure();
    }
    print(*device);

    auto calibration = dyn_cast_if_present<CalibrationAttr>(module->getAttr("test.calibration"));
    if (!calibration) {
      return;
    }
    FailureOr<SCDevice> recalibrated = device->withCalibration(calibration, [&] { return module.emitError(); });
    if (failed(recalibrated)) {
      return signalPassFailure();
    }
    llvm::outs() << "\nrecalibrated, shares architecture: "
                 << (recalibrated->sharesArchitectureWith(*device) ? "yes" : "no") << "\n";
    print(*recalibrated);
  }

private:
  static std::string format(std::optional<double> value) { return value ? formatNumber(*value) : std::string("none"); }

  static std::string format(std::optional<int64_t> value) { return value ? std::to_string(*value) : "-"; }

  /// Prints the free figures among `metrics` that `lookUp` finds.
  void printMetrics(llvm::function_ref<std::optional<double>(StringRef)> lookUp) {
    for (const std::string& name : metrics) {
      if (const std::optional<double> value = lookUp(name)) {
        llvm::outs() << ", " << name << " = " << formatNumber(*value);
      }
    }
  }

  void print(const SCDevice& device) {
    llvm::raw_ostream& os = llvm::outs();
    const int64_t numQubits = device.numQubits();

    os << "device \"" << device.name() << "\"\n";
    os << "qubits: " << numQubits << "\n";
    os << "usable:";
    for (const int64_t qubit : device.usableQubits()) {
      os << " " << qubit;
    }
    os << "\n";

    os << "couplers: " << device.couplers().size() << "\n ";
    for (const QubitPair coupler : device.couplers()) {
      os << " [" << coupler.first << ", " << coupler.second << "]";
    }
    os << "\n";

    os << "distances:\n";
    for (int64_t a = 0; a < numQubits; ++a) {
      os << "  " << a << ":";
      for (int64_t b = 0; b < numQubits; ++b) {
        os << " " << format(device.distance(a, b));
      }
      os << "\n";
    }

    os << "measure_ns: " << format(device.measureNs()) << "\n";
    os << "reset_ns: " << format(device.resetNs()) << "\n";
    if (device.hasCalibration()) {
      os << "calibration: \"" << device.calibrationId() << "\" at \"" << device.calibrationTimestamp() << "\"\n";
    } else {
      os << "calibration: none\n";
    }

    for (int64_t qubit = 0; qubit < numQubits; ++qubit) {
      os << "qubit " << qubit << ": t1_ns = " << format(device.t1Ns(qubit))
         << ", t2_star_ns = " << format(device.t2StarNs(qubit)) << ", t2_echo_ns = " << format(device.t2EchoNs(qubit))
         << ", idling_t2_ns = " << format(device.idlingT2Ns(qubit))
         << ", readout_fidelity = " << format(device.readoutFidelity(qubit));
      printMetrics([&](StringRef name) { return device.metric(qubit, name); });
      os << "\n";
    }

    os << "single:";
    for (const SingleGateKind kind : device.singleGates()) {
      os << " " << stringifyEnum(kind);
    }
    os << "\n";
    for (const SingleGateKind kind : device.singleGates()) {
      for (int64_t qubit = 0; qubit < numQubits; ++qubit) {
        os << "  " << stringifyEnum(kind) << " on " << qubit << ": ";
        if (!device.isAvailable(kind, qubit)) {
          os << "not available\n";
          continue;
        }
        os << "duration_ns = " << format(device.durationNs(kind, qubit))
           << ", fidelity = " << format(device.fidelity(kind, qubit));
        printMetrics([&](StringRef name) { return device.metric(kind, qubit, name); });
        os << "\n";
      }
    }

    os << "pair:";
    for (const PairGateKind kind : device.pairGates()) {
      os << " " << stringifyEnum(kind);
    }
    os << "\n";
    for (const PairGateKind kind : device.pairGates()) {
      // Where the gate is available, first operand by row: `x` if it is, `.` if not.
      os << "  " << stringifyEnum(kind) << " available:\n";
      for (int64_t a = 0; a < numQubits; ++a) {
        os << "    " << a << ":";
        for (int64_t b = 0; b < numQubits; ++b) {
          os << " " << (device.isAvailable(kind, a, b) ? "x" : ".");
        }
        os << "\n";
      }
      for (const QubitPair pair : device.locations(kind)) {
        const auto [a, b] = pair;
        os << "  " << stringifyEnum(kind) << " on [" << a << ", " << b
           << "]: duration_ns = " << format(device.durationNs(kind, a, b))
           << ", fidelity = " << format(device.fidelity(kind, a, b));
        printMetrics([&](StringRef name) { return device.metric(kind, a, b, name); });
        os << "\n";
      }
    }
  }
};

} // namespace

namespace qcc::test {
// Declared where it is called, in `qcc-opt.cpp`, as upstream MLIR does for its test passes.
void registerTestSCDevicePass() { PassRegistration<TestSCDevice>(); } // NOLINT(misc-use-internal-linkage)
} // namespace qcc::test
