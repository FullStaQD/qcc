// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Dialect/SC/Device/SCDevice.h"

#include "qcc/Dialect/Qcc/IR/Qcc.h"
#include "qcc/Dialect/SC/IR/SC.h"

#include "mlir/IR/Attributes.h"
#include "mlir/IR/BuiltinAttributes.h"
#include "mlir/IR/BuiltinOps.h"
#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/Location.h"
#include "mlir/IR/MLIRContext.h"
#include "mlir/IR/Operation.h"
#include "mlir/Support/LLVM.h"

#include "llvm/ADT/BitVector.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/DenseSet.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringRef.h"

#include <algorithm>
#include <cassert>
#include <cstddef>
#include <cstdint>
#include <iterator>
#include <memory>
#include <optional>
#include <tuple>
#include <utility>

using namespace mlir;
using namespace qcc;
using namespace qcc::sc;

//===----------------------------------------------------------------------===//
// Storage
//===----------------------------------------------------------------------===//

struct SCDevice::Architecture {
  /// A native two-qubit gate.
  struct PairGate {
    std::optional<double> durationNs;
    llvm::DenseSet<QubitPair> listed; // as the architecture lists them, inactive qubits included
    SmallVector<QubitPair> usable;    // the listed pairs that touch no inactive qubit
  };

  /// Marks an unreachable entry of `distances`.
  static constexpr int64_t unreachable = -1;

  int64_t numQubits = 0;
  llvm::BitVector usable;
  SmallVector<int64_t> usableQubits;

  SmallVector<SingleGateKind> singleGates;
  llvm::DenseMap<SingleGateKind, std::optional<double>> singleDurationsNs;
  SmallVector<PairGateKind> pairGates;
  SmallVector<PairGate> pairGateData; // parallel to `pairGates`

  std::optional<double> measureNs;
  std::optional<double> resetNs;

  SmallVector<SmallVector<int64_t>> neighbors; // per qubit, ascending
  SmallVector<QubitPair> couplers;             // [a, b] with a < b, ascending
  SmallVector<int64_t> distances;              // row-major numQubits x numQubits

  explicit Architecture(ArchitectureAttr attr);

  /// The data of `kind`, if native.
  [[nodiscard]] const PairGate* find(PairGateKind kind) const {
    const auto* it = llvm::find(pairGates, kind);
    return it == pairGates.end() ? nullptr : &pairGateData[std::distance(pairGates.begin(), it)];
  }

  [[nodiscard]] bool exists(int64_t qubit) const { return qubit >= 0 && qubit < numQubits; }

private:
  /// Fills `distances` by a breadth-first search from every usable qubit.
  void computeDistances();
};

SCDevice::Architecture::Architecture(ArchitectureAttr attr)
    : numQubits(attr.getNumQubits()), usable(attr.getNumQubits(), true), measureNs(attr.getMeasureNs()),
      resetNs(attr.getResetNs()), neighbors(attr.getNumQubits()) {
  for (const int64_t qubit : attr.getInactive()) {
    usable.reset(qubit);
  }
  for (const unsigned qubit : usable.set_bits()) {
    usableQubits.push_back(qubit);
  }

  for (const SingleAttr gate : attr.getSingle()) {
    singleGates.push_back(gate.getKind());
    singleDurationsNs[gate.getKind()] = gate.getDurationNs();
  }

  llvm::DenseSet<QubitPair> coupled;
  for (const PairAttr gate : attr.getPair()) {
    pairGates.push_back(gate.getKind());
    PairGate& data = pairGateData.emplace_back();
    data.durationNs = gate.getDurationNs();
    for (const QubitPair pair : gate.getPairs()) {
      data.listed.insert(pair);
      if (!usable.test(pair.first) || !usable.test(pair.second)) {
        continue;
      }
      data.usable.push_back(pair);
      coupled.insert({std::min(pair.first, pair.second), std::max(pair.first, pair.second)});
    }
  }

  couplers.assign(coupled.begin(), coupled.end());
  llvm::sort(couplers);
  for (const QubitPair coupler : couplers) {
    neighbors[coupler.first].push_back(coupler.second);
    neighbors[coupler.second].push_back(coupler.first);
  }
  for (SmallVector<int64_t>& adjacent : neighbors) {
    llvm::sort(adjacent);
  }

  computeDistances();
}

void SCDevice::Architecture::computeDistances() {
  distances.assign(numQubits * numQubits, unreachable);
  SmallVector<int64_t> queue;
  for (const int64_t source : usableQubits) {
    const MutableArrayRef<int64_t> row = MutableArrayRef(distances).slice(source * numQubits, numQubits);
    row[source] = 0;
    queue.assign({source});
    // `queue` grows while it is walked: the qubits found so far, in the order they were found.
    for (size_t i = 0; i < queue.size(); ++i) {
      const int64_t qubit = queue[i];
      for (const int64_t next : neighbors[qubit]) {
        if (row[next] == unreachable) {
          row[next] = row[qubit] + 1;
          queue.push_back(next);
        }
      }
    }
  }
}

struct SCDevice::Calibration {
  CalibrationAttr attr;
  llvm::DenseMap<int64_t, QubitCalAttr> qubits;
  llvm::DenseMap<std::pair<SingleGateKind, int64_t>, SingleCalAttr> single;
  llvm::DenseMap<std::tuple<PairGateKind, int64_t, int64_t>, PairCalAttr> pair;

  explicit Calibration(CalibrationAttr calibration) : attr(calibration) {
    for (const QubitCalAttr entry : calibration.getQubits()) {
      qubits.try_emplace(entry.getQubit(), entry);
    }
    for (const SingleCalAttr entry : calibration.getSingle()) {
      single.try_emplace({entry.getKind(), entry.getQubit()}, entry);
    }
    for (const PairCalAttr entry : calibration.getPair()) {
      pair.try_emplace({entry.getKind(), entry.getPair().first, entry.getPair().second}, entry);
    }
  }
};

SCDevice::SCDevice(DeviceAttr attr, std::shared_ptr<const Architecture> architecture,
                   std::shared_ptr<const Calibration> calibration)
    : attr(attr), architecture(std::move(architecture)), calibration(std::move(calibration)) {}

//===----------------------------------------------------------------------===//
// Construction
//===----------------------------------------------------------------------===//

SCDevice SCDevice::fromAttr(DeviceAttr attr) {
  auto architecture = std::make_shared<const Architecture>(attr.getArchitecture());
  std::shared_ptr<const Calibration> calibration;
  if (CalibrationAttr calibrationAttr = attr.getCalibration()) {
    calibration = std::make_shared<const Calibration>(calibrationAttr);
  }
  return {attr, std::move(architecture), std::move(calibration)};
}

/// The device that `module` carries. `emitError` starts the diagnostic of a failure: it picks the op to report on and
/// may add context, which then ends in ": ".
static FailureOr<SCDevice> lookUpDevice(ModuleOp module, function_ref<InFlightDiagnostic()> emitError) {
  const StringRef attrName = QccDialect::DeviceAttrHelper::getNameStr();
  Attribute attr = QccDialect::DeviceAttrHelper(module.getContext()).getAttr(module);
  if (!attr) {
    return emitError() << "module carries no '" << attrName << "' attribute";
  }
  auto scAttr = dyn_cast<DeviceAttr>(attr);
  if (!scAttr) {
    return emitError() << "module carries " << attr << " as '" << attrName << "', not an #sc.device";
  }
  return SCDevice::fromAttr(scAttr);
}

FailureOr<SCDevice> SCDevice::fromModule(ModuleOp module) {
  return lookUpDevice(module, [&] { return module.emitError(); });
}

FailureOr<SCDevice> SCDevice::fromParentModule(Operation* op, StringRef passName) {
  auto module = op->getParentOfType<ModuleOp>();
  if (!module) {
    return op->emitOpError() << "is not inside a module, which would carry the device";
  }
  return lookUpDevice(module, [&] { return op->emitOpError() << "needs a device for " << passName << ": "; });
}

FailureOr<SCDevice> SCDevice::fromFile(StringRef path, MLIRContext& ctx) {
  const FailureOr<Attribute> attr = parseDeviceFile(path, ctx);
  if (failed(attr)) {
    return failure();
  }
  auto scAttr = dyn_cast<DeviceAttr>(*attr);
  if (!scAttr) {
    return emitError(UnknownLoc::get(&ctx))
           << "expected device file '" << path << "' to describe an #sc.device, got " << *attr;
  }
  return fromAttr(scAttr);
}

FailureOr<SCDevice> SCDevice::withCalibration(CalibrationAttr calibrationAttr,
                                              function_ref<InFlightDiagnostic()> emitError) const {
  if (failed(verifyCalibration(emitError, attr.getArchitecture(), calibrationAttr))) {
    return failure();
  }
  auto newAttr = DeviceAttr::get(attr.getContext(), attr.getName(), attr.getArchitecture(), calibrationAttr);
  return SCDevice(newAttr, architecture, std::make_shared<const Calibration>(calibrationAttr));
}

StringRef SCDevice::name() const { return attr.getName(); }

//===----------------------------------------------------------------------===//
// Qubits and couplers
//===----------------------------------------------------------------------===//

int64_t SCDevice::numQubits() const { return architecture->numQubits; }

bool SCDevice::isUsable(int64_t qubit) const { return architecture->exists(qubit) && architecture->usable.test(qubit); }

ArrayRef<int64_t> SCDevice::usableQubits() const { return architecture->usableQubits; }

bool SCDevice::areCoupled(int64_t a, int64_t b) const {
  return isUsable(a) && isUsable(b) && llvm::binary_search(architecture->neighbors[a], b);
}

ArrayRef<int64_t> SCDevice::neighbors(int64_t qubit) const {
  assert(architecture->exists(qubit) && "no such qubit");
  return architecture->neighbors[qubit];
}

ArrayRef<QubitPair> SCDevice::couplers() const { return architecture->couplers; }

std::optional<int64_t> SCDevice::distance(int64_t a, int64_t b) const {
  if (!isUsable(a) || !isUsable(b)) {
    return std::nullopt;
  }
  const int64_t hops = architecture->distances[(a * numQubits()) + b];
  if (hops == Architecture::unreachable) {
    return std::nullopt;
  }
  return hops;
}

//===----------------------------------------------------------------------===//
// Native gates
//===----------------------------------------------------------------------===//

ArrayRef<SingleGateKind> SCDevice::singleGates() const { return architecture->singleGates; }

ArrayRef<PairGateKind> SCDevice::pairGates() const { return architecture->pairGates; }

bool SCDevice::isNative(SingleGateKind kind) const { return llvm::is_contained(architecture->singleGates, kind); }

bool SCDevice::isNative(PairGateKind kind) const { return architecture->find(kind) != nullptr; }

bool SCDevice::isAvailable(SingleGateKind kind, int64_t qubit) const { return isNative(kind) && isUsable(qubit); }

bool SCDevice::isAvailable(PairGateKind kind, int64_t a, int64_t b) const {
  const Architecture::PairGate* gate = architecture->find(kind);
  return gate != nullptr && isUsable(a) && isUsable(b) && gate->listed.contains({a, b});
}

ArrayRef<QubitPair> SCDevice::locations(PairGateKind kind) const {
  const Architecture::PairGate* gate = architecture->find(kind);
  return gate != nullptr ? ArrayRef<QubitPair>(gate->usable) : ArrayRef<QubitPair>();
}

//===----------------------------------------------------------------------===//
// Durations
//===----------------------------------------------------------------------===//

std::optional<double> SCDevice::durationNs(SingleGateKind kind, int64_t qubit) const {
  assert(isAvailable(kind, qubit) && "gate not available on this qubit");
  if (SingleCalAttr entry = singleCal(kind, qubit); entry && entry.getDurationNs()) {
    return entry.getDurationNs();
  }
  return architecture->singleDurationsNs.lookup(kind);
}

std::optional<double> SCDevice::durationNs(PairGateKind kind, int64_t a, int64_t b) const {
  assert(isAvailable(kind, a, b) && "gate not available on this pair");
  if (PairCalAttr entry = pairCal(kind, a, b); entry && entry.getDurationNs()) {
    return entry.getDurationNs();
  }
  return architecture->find(kind)->durationNs;
}

std::optional<double> SCDevice::measureNs() const { return architecture->measureNs; }

std::optional<double> SCDevice::resetNs() const { return architecture->resetNs; }

//===----------------------------------------------------------------------===//
// Calibration
//===----------------------------------------------------------------------===//

QubitCalAttr SCDevice::qubitCal(int64_t qubit) const {
  assert(architecture->exists(qubit) && "no such qubit");
  return calibration ? calibration->qubits.lookup(qubit) : QubitCalAttr();
}

SingleCalAttr SCDevice::singleCal(SingleGateKind kind, int64_t qubit) const {
  return calibration ? calibration->single.lookup({kind, qubit}) : SingleCalAttr();
}

PairCalAttr SCDevice::pairCal(PairGateKind kind, int64_t a, int64_t b) const {
  return calibration ? calibration->pair.lookup({kind, a, b}) : PairCalAttr();
}

/// The free figure `name` among `metrics`, which may be null.
static std::optional<double> lookUpMetric(DictionaryAttr metrics, StringRef name) {
  if (!metrics) {
    return std::nullopt;
  }
  if (auto value = dyn_cast_if_present<FloatAttr>(metrics.get(name))) {
    return value.getValueAsDouble();
  }
  return std::nullopt;
}

StringRef SCDevice::calibrationId() const { return calibration ? calibration->attr.getId() : StringRef(); }

StringRef SCDevice::calibrationTimestamp() const {
  return calibration ? calibration->attr.getTimestamp() : StringRef();
}

std::optional<double> SCDevice::t1Ns(int64_t qubit) const {
  const QubitCalAttr entry = qubitCal(qubit);
  return entry ? entry.getT1Ns() : std::nullopt;
}

std::optional<double> SCDevice::t2StarNs(int64_t qubit) const {
  const QubitCalAttr entry = qubitCal(qubit);
  return entry ? entry.getT2StarNs() : std::nullopt;
}

std::optional<double> SCDevice::t2EchoNs(int64_t qubit) const {
  const QubitCalAttr entry = qubitCal(qubit);
  return entry ? entry.getT2EchoNs() : std::nullopt;
}

std::optional<double> SCDevice::readoutFidelity(int64_t qubit) const {
  const QubitCalAttr entry = qubitCal(qubit);
  return entry ? entry.getReadoutFidelity() : std::nullopt;
}

std::optional<double> SCDevice::idlingT2Ns(int64_t qubit) const {
  if (const std::optional<double> echo = t2EchoNs(qubit)) {
    return echo;
  }
  return t2StarNs(qubit);
}

std::optional<double> SCDevice::fidelity(SingleGateKind kind, int64_t qubit) const {
  assert(isAvailable(kind, qubit) && "gate not available on this qubit");
  const SingleCalAttr entry = singleCal(kind, qubit);
  return entry ? entry.getFidelity() : std::nullopt;
}

std::optional<double> SCDevice::fidelity(PairGateKind kind, int64_t a, int64_t b) const {
  assert(isAvailable(kind, a, b) && "gate not available on this pair");
  const PairCalAttr entry = pairCal(kind, a, b);
  return entry ? entry.getFidelity() : std::nullopt;
}

std::optional<double> SCDevice::metric(int64_t qubit, StringRef name) const {
  const QubitCalAttr entry = qubitCal(qubit);
  return entry ? lookUpMetric(entry.getMetrics(), name) : std::nullopt;
}

std::optional<double> SCDevice::metric(SingleGateKind kind, int64_t qubit, StringRef name) const {
  assert(isAvailable(kind, qubit) && "gate not available on this qubit");
  const SingleCalAttr entry = singleCal(kind, qubit);
  return entry ? lookUpMetric(entry.getMetrics(), name) : std::nullopt;
}

std::optional<double> SCDevice::metric(PairGateKind kind, int64_t a, int64_t b, StringRef name) const {
  assert(isAvailable(kind, a, b) && "gate not available on this pair");
  const PairCalAttr entry = pairCal(kind, a, b);
  return entry ? lookUpMetric(entry.getMetrics(), name) : std::nullopt;
}
