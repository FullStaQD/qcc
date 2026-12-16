// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Dialect/SC/Device/SCDeviceQDMI.h"

#include "qcc/Dialect/Qcc/IR/Qcc.h"
#include "qcc/Dialect/SC/Device/SCDevice.h"
#include "qcc/Dialect/SC/IR/SC.h"

#include "mlir/IR/BuiltinAttributes.h"
#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/Location.h"
#include "mlir/IR/MLIRContext.h"
#include "mlir/Support/LLVM.h"

#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/DenseSet.h"
#include "llvm/ADT/STLFunctionalExtras.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/ADT/StringSwitch.h"
#include "llvm/ADT/Twine.h"

#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <limits>
#include <map>
#include <optional>
#include <qdmi/client.h>
#include <set>
#include <string>
#include <utility>

using namespace mlir;
using namespace qcc;
using namespace qcc::sc;

/// Nanoseconds in one QDMI duration unit, or `std::nullopt` if `unit` is not a unit of time QDMI names.
static std::optional<double> unitInNs(StringRef unit) {
  return llvm::StringSwitch<std::optional<double>>(unit)
      .Case("s", 1e9)
      .Case("ms", 1e6)
      .Case("us", 1e3)
      .Case("ns", 1.0)
      .Case("ps", 1e-3)
      .Default(std::nullopt);
}

/// Whether a gate of `kind` on `[a, b]` is the same as on `[b, a]`. Local to the import until symmetry is a property of
/// the gate kinds.
static bool isSymmetric(PairGateKind kind) {
  switch (kind) {
  case PairGateKind::CZ:
  case PairGateKind::SWAP:
  case PairGateKind::iSWAP:
  case PairGateKind::CP:
  case PairGateKind::RXX:
  case PairGateKind::RYY:
  case PairGateKind::RZZ:
    return true;
  case PairGateKind::CX:
  case PairGateKind::CY:
  case PairGateKind::CRZ:
    return false;
  }
  llvm_unreachable("unknown two-qubit gate kind");
}

/// The pair `{a, b}` without direction, as `[min, max]`.
static QubitPair unordered(int64_t a, int64_t b) { return {std::min(a, b), std::max(a, b)}; }

namespace {

/// One QDMI query with its device, element and property bound: the contract of QDMI's query functions.
using Query = llvm::function_ref<int(size_t size, void* value, size_t* sizeRet)>;

/// What a calibration may hold for one location.
struct Figures {
  std::optional<double> fidelity;
  std::optional<Ticks> duration;
};

/// What a calibration may hold for one qubit. QDMI reports one T2, which we store as T2*.
struct QubitFigures {
  std::optional<double> t1Ns;
  std::optional<double> t2StarNs;
  std::optional<double> readoutFidelity;
};

struct SingleGate {
  SingleGateKind kind;
  std::optional<Ticks> duration;
  /// Per qubit, in ascending order.
  std::map<int64_t, Figures> figures;
};

struct PairGate {
  PairGateKind kind;
  std::optional<Ticks> duration;
  /// Per directed pair, in ascending order; the keys are the pairs the gate acts on.
  std::map<QubitPair, Figures> figures;
};

/// Reads one QDMI device. The steps run in order; each reports its own errors.
class Importer {
public:
  Importer(MLIRContext* context, QDMI_Device device, StringRef timestamp, Location loc)
      : context(context), device(device), timestamp(timestamp), loc(loc) {}

  FailureOr<SCDevice> run() {
    if (failed(importIdentity()) || failed(importTimeUnit()) || failed(importSites()) || failed(importOperations()) ||
        failed(checkCouplingMap())) {
      return failure();
    }
    return build();
  }

private:
  //===--------------------------------------------------------------------===//
  // Diagnostics
  //===--------------------------------------------------------------------===//

  /// Starts an error, naming the device once its name is known.
  InFlightDiagnostic error() {
    InFlightDiagnostic diag = emitError(loc) << "QDMI import";
    if (!name.empty()) {
      diag << " of '" << name << "'";
    }
    diag << ": ";
    return diag;
  }

  LogicalResult queryFailed(const Twine& what, int status) {
    return error() << "cannot query " << what << " (QDMI status " << status << ")";
  }

  //===--------------------------------------------------------------------===//
  // Queries: `std::nullopt` where the device does not report the property
  //===--------------------------------------------------------------------===//

  auto deviceQuery(QDMI_Device_Property prop) {
    return [this, prop](size_t size, void* value, size_t* sizeRet) {
      return QDMI_device_query_device_property(device, prop, size, value, sizeRet);
    };
  }

  auto siteQuery(QDMI_Site site, QDMI_Site_Property prop) {
    return [this, site, prop](size_t size, void* value, size_t* sizeRet) {
      return QDMI_device_query_site_property(device, site, prop, size, value, sizeRet);
    };
  }

  /// A property of `operation` as a whole if `sites` is empty, else at the location `sites`.
  auto operationQuery(QDMI_Operation operation, ArrayRef<QDMI_Site> sites, QDMI_Operation_Property prop) {
    return [this, operation, sites, prop](size_t size, void* value, size_t* sizeRet) {
      return QDMI_device_query_operation_property(device, operation, sites.size(),
                                                  sites.empty() ? nullptr : sites.data(), /*num_params=*/0,
                                                  /*params=*/nullptr, prop, size, value, sizeRet);
    };
  }

  template <typename T> FailureOr<std::optional<T>> queryValue(Query query, const Twine& what) {
    T value{};
    const int status = query(sizeof(T), &value, nullptr);
    if (status == QDMI_ERROR_NOTSUPPORTED) {
      return std::optional<T>();
    }
    if (status != QDMI_SUCCESS) {
      return queryFailed(what, status);
    }
    return std::optional<T>(value);
  }

  FailureOr<std::optional<std::string>> queryString(Query query, const Twine& what) {
    size_t size = 0;
    int status = query(0, nullptr, &size);
    if (status == QDMI_ERROR_NOTSUPPORTED) {
      return std::optional<std::string>();
    }
    if (status != QDMI_SUCCESS) {
      return queryFailed(what, status);
    }
    std::string value(size, '\0');
    status = query(size, value.data(), nullptr);
    if (status != QDMI_SUCCESS) {
      return queryFailed(what, status);
    }
    value.resize(std::strlen(value.c_str())); // QDMI counts the terminating NUL in `size`
    return std::optional<std::string>(std::move(value));
  }

  template <typename T> FailureOr<std::optional<SmallVector<T>>> queryList(Query query, const Twine& what) {
    size_t size = 0;
    int status = query(0, nullptr, &size);
    if (status == QDMI_ERROR_NOTSUPPORTED) {
      return std::optional<SmallVector<T>>();
    }
    if (status != QDMI_SUCCESS) {
      return queryFailed(what, status);
    }
    SmallVector<T> values(size / sizeof(T));
    status = query(values.size() * sizeof(T), values.data(), nullptr);
    if (status != QDMI_SUCCESS) {
      return queryFailed(what, status);
    }
    return std::optional<SmallVector<T>>(std::move(values));
  }

  /// A raw QDMI duration, which is the number of ticks.
  FailureOr<std::optional<Ticks>> queryTicks(Query query, const Twine& what) {
    FailureOr<std::optional<uint64_t>> raw = queryValue<uint64_t>(query, what);
    if (failed(raw)) {
      return failure();
    }
    if (!*raw) {
      return std::optional<Ticks>();
    }
    if (!timeUnitNs) {
      return error() << "the device reports " << what << " but no duration unit";
    }
    if (**raw > static_cast<uint64_t>(std::numeric_limits<Ticks>::max())) {
      return error() << what << " is " << **raw << " ticks, too long to represent";
    }
    return std::optional<Ticks>(static_cast<Ticks>(**raw));
  }

  /// A raw QDMI time converted to nanoseconds.
  FailureOr<std::optional<double>> queryNs(Query query, const Twine& what) {
    FailureOr<std::optional<Ticks>> ticks = queryTicks(query, what);
    if (failed(ticks)) {
      return failure();
    }
    if (!*ticks) {
      return std::optional<double>();
    }
    return std::optional<double>(static_cast<double>(**ticks) * *timeUnitNs);
  }

  /// The qubit at `site`, which must be one of the device's sites.
  FailureOr<int64_t> qubitAt(QDMI_Site site, const Twine& where) {
    const auto it = qubitOfSite.find(site);
    if (it == qubitOfSite.end()) {
      return error() << where << " names a site that is not among the device's sites";
    }
    return it->second;
  }

  /// The sites `operation` acts on, flattened, or every site if the device does not say.
  FailureOr<SmallVector<QDMI_Site>> sitesOrAll(QDMI_Operation operation, StringRef opName) {
    FailureOr<std::optional<SmallVector<QDMI_Site>>> sites = queryList<QDMI_Site>(
        operationQuery(operation, {}, QDMI_OPERATION_PROPERTY_SITES), "the sites of '" + opName + "'");
    if (failed(sites)) {
      return failure();
    }
    if (*sites) {
      return std::move(**sites);
    }
    SmallVector<QDMI_Site> all;
    for (const auto& [qubit, site] : siteOfQubit) {
      all.push_back(site);
    }
    return all;
  }

  /// The fidelity and duration of `operation` at `sites`. A fidelity reported only for the operation as a whole holds
  /// at every location; a duration equal to the nominal one is left out.
  FailureOr<Figures> queryFigures(QDMI_Operation operation, ArrayRef<QDMI_Site> sites, StringRef opName,
                                  const Figures& nominal) {
    FailureOr<std::optional<double>> fidelity = queryValue<double>(
        operationQuery(operation, sites, QDMI_OPERATION_PROPERTY_FIDELITY), "the fidelity of '" + opName + "'");
    FailureOr<std::optional<Ticks>> duration;
    if (succeeded(fidelity)) {
      duration = queryTicks(operationQuery(operation, sites, QDMI_OPERATION_PROPERTY_DURATION),
                            "the duration of '" + opName + "'");
    }
    if (failed(fidelity) || failed(duration)) {
      return failure();
    }
    Figures figures{.fidelity = *fidelity ? *fidelity : nominal.fidelity, .duration = *duration};
    if (figures.duration == nominal.duration) {
      figures.duration = std::nullopt;
    }
    return figures;
  }

  /// The fidelity and duration of `operation` as a whole.
  FailureOr<Figures> queryNominalFigures(QDMI_Operation operation, StringRef opName) {
    return queryFigures(operation, {}, opName, Figures{});
  }

  /// Whether the device reports, for `operation`, the number of parameters a gate of the matched kind takes. An
  /// operation that reports none is taken to match.
  FailureOr<bool> takesParams(QDMI_Operation operation, StringRef opName, unsigned expected) {
    FailureOr<std::optional<size_t>> num =
        queryValue<size_t>(operationQuery(operation, {}, QDMI_OPERATION_PROPERTY_PARAMETERSNUM),
                           "the parameter count of '" + opName + "'");
    if (failed(num)) {
      return failure();
    }
    return !*num || **num == expected;
  }

  //===--------------------------------------------------------------------===//
  // Steps
  //===--------------------------------------------------------------------===//

  /// Name, and the calibration's identifier: the device ID, else its name, with its version.
  LogicalResult importIdentity() {
    FailureOr<std::optional<std::string>> deviceName =
        queryString(deviceQuery(QDMI_DEVICE_PROPERTY_NAME), "the device name");
    if (failed(deviceName)) {
      return failure();
    }
    if (!*deviceName || (*deviceName)->empty()) {
      return error() << "the device reports no name";
    }
    name = **deviceName;

    FailureOr<std::optional<std::string>> deviceId = queryString(deviceQuery(QDMI_DEVICE_PROPERTY_ID), "the device ID");
    FailureOr<std::optional<std::string>> version;
    if (succeeded(deviceId)) {
      version = queryString(deviceQuery(QDMI_DEVICE_PROPERTY_VERSION), "the device version");
    }
    if (failed(deviceId) || failed(version)) {
      return failure();
    }
    id = *deviceId && !(*deviceId)->empty() ? **deviceId : name;
    if (*version && !(*version)->empty()) {
      id += "@" + **version;
    }
    return success();
  }

  /// `time_unit_ns`: the duration unit in nanoseconds times the scale factor. A device without a unit has no time unit,
  /// and reporting a time is then an error.
  LogicalResult importTimeUnit() {
    FailureOr<std::optional<std::string>> unit =
        queryString(deviceQuery(QDMI_DEVICE_PROPERTY_DURATIONUNIT), "the duration unit");
    if (failed(unit)) {
      return failure();
    }
    if (!*unit) {
      return success();
    }
    const std::optional<double> unitNs = unitInNs(**unit);
    if (!unitNs) {
      return error() << "duration unit '" << **unit << "' is not a unit of time (s, ms, us, ns, ps)";
    }
    FailureOr<std::optional<double>> scale =
        queryValue<double>(deviceQuery(QDMI_DEVICE_PROPERTY_DURATIONSCALEFACTOR), "the duration scale factor");
    if (failed(scale)) {
      return failure();
    }
    timeUnitNs = scale->value_or(1.0) * *unitNs;
    return success();
  }

  /// Qubits are the sites' indices; indices no site has are inactive. Then T1 and T2 of each site.
  LogicalResult importSites() {
    FailureOr<std::optional<SmallVector<QDMI_Site>>> sites =
        queryList<QDMI_Site>(deviceQuery(QDMI_DEVICE_PROPERTY_SITES), "the sites");
    if (failed(sites)) {
      return failure();
    }
    if (!*sites || (*sites)->empty()) {
      return error() << "the device reports no sites";
    }

    for (QDMI_Site site : **sites) {
      FailureOr<std::optional<bool>> isZone =
          queryValue<bool>(siteQuery(site, QDMI_SITE_PROPERTY_ISZONE), "whether a site is a zone");
      if (failed(isZone)) {
        return failure();
      }
      if (isZone->value_or(false)) {
        return error() << "the device has zone sites, as neutral-atom devices do; only superconducting devices can be "
                          "imported";
      }
      FailureOr<std::optional<size_t>> index =
          queryValue<size_t>(siteQuery(site, QDMI_SITE_PROPERTY_INDEX), "the index of a site");
      if (failed(index)) {
        return failure();
      }
      if (!*index) {
        return error() << "a site reports no index";
      }
      if (**index >= static_cast<size_t>(std::numeric_limits<int64_t>::max())) {
        return error() << "site index " << **index << " is too large";
      }
      const auto qubit = static_cast<int64_t>(**index);
      if (!siteOfQubit.try_emplace(qubit, site).second) {
        return error() << "two sites have index " << qubit;
      }
      qubitOfSite[site] = qubit;
    }

    FailureOr<std::optional<size_t>> numSites =
        queryValue<size_t>(deviceQuery(QDMI_DEVICE_PROPERTY_QUBITSNUM), "the number of qubits");
    if (failed(numSites)) {
      return failure();
    }
    if (*numSites && **numSites != siteOfQubit.size()) {
      return error() << "the device reports " << **numSites << " qubits but " << siteOfQubit.size() << " sites";
    }

    numQubits = siteOfQubit.rbegin()->first + 1;
    for (int64_t qubit = 0; qubit < numQubits; ++qubit) {
      if (!siteOfQubit.contains(qubit)) {
        inactive.push_back(qubit);
      }
    }

    for (const auto& [qubit, site] : siteOfQubit) {
      const std::string where = "of qubit " + std::to_string(qubit);
      FailureOr<std::optional<double>> t1 = queryNs(siteQuery(site, QDMI_SITE_PROPERTY_T1), "the T1 " + where);
      FailureOr<std::optional<double>> t2;
      if (succeeded(t1)) {
        t2 = queryNs(siteQuery(site, QDMI_SITE_PROPERTY_T2), "the T2 " + where);
      }
      if (failed(t1) || failed(t2)) {
        return failure();
      }
      qubits[qubit].t1Ns = *t1;
      qubits[qubit].t2StarNs = *t2;
    }
    return success();
  }

  LogicalResult importOperations() {
    FailureOr<std::optional<SmallVector<QDMI_Operation>>> operations =
        queryList<QDMI_Operation>(deviceQuery(QDMI_DEVICE_PROPERTY_OPERATIONS), "the operations");
    if (failed(operations)) {
      return failure();
    }
    if (!*operations) {
      return success();
    }
    for (QDMI_Operation operation : **operations) {
      if (failed(importOperation(operation))) {
        return failure();
      }
    }
    return success();
  }

  /// `measure` and `reset` by name; gates by their IR name and qubit count. Other operations are skipped.
  LogicalResult importOperation(QDMI_Operation operation) {
    FailureOr<std::optional<std::string>> opName =
        queryString(operationQuery(operation, {}, QDMI_OPERATION_PROPERTY_NAME), "the name of an operation");
    if (failed(opName)) {
      return failure();
    }
    if (!*opName) {
      return error() << "an operation reports no name";
    }
    const StringRef nameRef = **opName;

    FailureOr<std::optional<bool>> isZoned = queryValue<bool>(
        operationQuery(operation, {}, QDMI_OPERATION_PROPERTY_ISZONED), "whether '" + nameRef + "' is zoned");
    if (failed(isZoned)) {
      return failure();
    }
    if (isZoned->value_or(false)) {
      return error() << "operation '" << nameRef
                     << "' is zoned, as on neutral-atom devices; only superconducting devices can be imported";
    }

    if (nameRef == "measure") {
      return importMeasure(operation);
    }
    if (nameRef == "reset") {
      FailureOr<std::optional<Ticks>> duration =
          queryTicks(operationQuery(operation, {}, QDMI_OPERATION_PROPERTY_DURATION), "the duration of 'reset'");
      if (failed(duration)) {
        return failure();
      }
      resetDuration = *duration;
      return success();
    }

    FailureOr<std::optional<size_t>> numQubitsOfOp = queryValue<size_t>(
        operationQuery(operation, {}, QDMI_OPERATION_PROPERTY_QUBITSNUM), "the qubit count of '" + nameRef + "'");
    if (failed(numQubitsOfOp)) {
      return failure();
    }
    if (*numQubitsOfOp == 1U) {
      return importSingle(operation, nameRef);
    }
    if (*numQubitsOfOp == 2U) {
      return importPair(operation, nameRef);
    }
    return success();
  }

  /// The measurement duration, and the readout fidelity of every qubit it reports one for.
  LogicalResult importMeasure(QDMI_Operation operation) {
    FailureOr<Figures> nominal = queryNominalFigures(operation, "measure");
    if (failed(nominal)) {
      return failure();
    }
    measureDuration = nominal->duration;

    FailureOr<SmallVector<QDMI_Site>> sites = sitesOrAll(operation, "measure");
    if (failed(sites)) {
      return failure();
    }
    for (QDMI_Site site : *sites) {
      FailureOr<int64_t> qubit = qubitAt(site, "operation 'measure'");
      if (failed(qubit)) {
        return failure();
      }
      FailureOr<Figures> figures = queryFigures(operation, site, "measure", *nominal);
      if (failed(figures)) {
        return failure();
      }
      qubits[*qubit].readoutFidelity = figures->fidelity;
    }
    return success();
  }

  /// A single-qubit gate, which must act on every qubit.
  LogicalResult importSingle(QDMI_Operation operation, StringRef opName) {
    const std::optional<SingleGateKind> kind = symbolizeSingleGateKind(opName);
    if (!kind) {
      return success();
    }
    FailureOr<bool> matches = takesParams(operation, opName, SingleGateKindAttr::getNumParams(*kind));
    if (failed(matches)) {
      return failure();
    }
    if (!*matches) {
      return success(); // another gate of the same name: skipped
    }

    FailureOr<Figures> nominal = queryNominalFigures(operation, opName);
    FailureOr<SmallVector<QDMI_Site>> sites;
    if (succeeded(nominal)) {
      sites = sitesOrAll(operation, opName);
    }
    if (failed(nominal) || failed(sites)) {
      return failure();
    }

    SingleGate gate{.kind = *kind, .duration = nominal->duration, .figures = {}};
    for (QDMI_Site site : *sites) {
      FailureOr<int64_t> qubit = qubitAt(site, "operation '" + opName + "'");
      if (failed(qubit)) {
        return failure();
      }
      FailureOr<Figures> figures = queryFigures(operation, site, opName, *nominal);
      if (failed(figures)) {
        return failure();
      }
      gate.figures[*qubit] = *figures;
    }
    for (const auto& [qubit, site] : siteOfQubit) {
      if (!gate.figures.contains(qubit)) {
        return error() << "single-qubit gate '" << opName << "' is not available on qubit " << qubit
                       << "; a single-qubit gate must be available on every qubit";
      }
    }
    singleGates.push_back(std::move(gate));
    return success();
  }

  /// A two-qubit operation. Its pairs count towards the coupling map even if it matches no gate kind.
  LogicalResult importPair(QDMI_Operation operation, StringRef opName) {
    const std::optional<PairGateKind> kind = symbolizePairGateKind(opName);
    bool isGate = kind.has_value();
    if (isGate) {
      FailureOr<bool> matches = takesParams(operation, opName, PairGateKindAttr::getNumParams(*kind));
      if (failed(matches)) {
        return failure();
      }
      isGate = *matches;
    }

    FailureOr<std::optional<SmallVector<QDMI_Site>>> sites = queryList<QDMI_Site>(
        operationQuery(operation, {}, QDMI_OPERATION_PROPERTY_SITES), "the sites of '" + opName + "'");
    if (failed(sites)) {
      return failure();
    }
    if (!*sites) {
      if (isGate) {
        return error() << "two-qubit gate '" << opName << "' reports no sites, so the pairs it acts on are unknown";
      }
      return success();
    }
    if ((*sites)->size() % 2 != 0) {
      return error() << "two-qubit operation '" << opName << "' reports an odd number of sites";
    }

    // The reported pairs, with their sites to query figures at.
    std::map<QubitPair, std::pair<QDMI_Site, QDMI_Site>> reported;
    for (size_t i = 0; i < (*sites)->size(); i += 2) {
      const QDMI_Site siteA = (**sites)[i];
      const QDMI_Site siteB = (**sites)[i + 1];
      FailureOr<int64_t> a = qubitAt(siteA, "operation '" + opName + "'");
      FailureOr<int64_t> b;
      if (succeeded(a)) {
        b = qubitAt(siteB, "operation '" + opName + "'");
      }
      if (failed(a) || failed(b)) {
        return failure();
      }
      reported.try_emplace({*a, *b}, siteA, siteB);
      coupledByOperations.insert(unordered(*a, *b));
    }
    if (!isGate) {
      return success();
    }

    FailureOr<Figures> nominal = queryNominalFigures(operation, opName);
    if (failed(nominal)) {
      return failure();
    }
    PairGate gate{.kind = *kind, .duration = nominal->duration, .figures = {}};
    for (const auto& [pair, siteAB] : reported) {
      const std::array<QDMI_Site, 2> location{siteAB.first, siteAB.second};
      FailureOr<Figures> figures = queryFigures(operation, location, opName, *nominal);
      if (failed(figures)) {
        return failure();
      }
      gate.figures[pair] = *figures;
    }
    if (isSymmetric(*kind)) {
      // A direction QDMI does not report gets the figures of the one it does.
      for (const auto& [pair, siteAB] : reported) {
        gate.figures.try_emplace({pair.second, pair.first}, gate.figures.at(pair));
      }
    }
    pairGates.push_back(std::move(gate));
    return success();
  }

  /// The coupling map, if reported, must couple exactly the qubits that two-qubit operations act on.
  LogicalResult checkCouplingMap() {
    FailureOr<std::optional<SmallVector<QDMI_Site>>> sites =
        queryList<QDMI_Site>(deviceQuery(QDMI_DEVICE_PROPERTY_COUPLINGMAP), "the coupling map");
    if (failed(sites)) {
      return failure();
    }
    if (!*sites) {
      return success();
    }
    if ((*sites)->size() % 2 != 0) {
      return error() << "the coupling map has an odd number of sites";
    }
    std::set<QubitPair> coupled;
    for (size_t i = 0; i < (*sites)->size(); i += 2) {
      FailureOr<int64_t> a = qubitAt((**sites)[i], "the coupling map");
      FailureOr<int64_t> b;
      if (succeeded(a)) {
        b = qubitAt((**sites)[i + 1], "the coupling map");
      }
      if (failed(a) || failed(b)) {
        return failure();
      }
      coupled.insert(unordered(*a, *b));
    }
    for (const QubitPair& pair : coupled) {
      if (!coupledByOperations.contains(pair)) {
        return error() << "the coupling map couples qubits " << pair.first << " and " << pair.second
                       << ", but no two-qubit operation acts on them";
      }
    }
    for (const QubitPair& pair : coupledByOperations) {
      if (!coupled.contains(pair)) {
        return error() << "two-qubit operations act on qubits " << pair.first << " and " << pair.second
                       << ", which the coupling map does not couple";
      }
    }
    return success();
  }

  /// Builds the attributes, running their verifiers, and the device. It stops at the first attribute a verifier
  /// rejects, which is null and has reported why. Every parameter is passed with its exact type, so that the generated
  /// `getChecked` is chosen over `AttrBase`'s variadic one.
  FailureOr<SCDevice> build() {
    auto reportError = [this] { return error(); };
    const llvm::function_ref<InFlightDiagnostic()> emit = reportError;
    const DictionaryAttr noMetrics;

    SmallVector<SingleAttr> singles;
    SmallVector<SingleCalAttr> singleCals;
    for (const SingleGate& gate : singleGates) {
      singles.push_back(SingleAttr::getChecked(emit, context, gate.kind, gate.duration));
      if (!singles.back()) {
        return failure();
      }
      for (const auto& [qubit, figures] : gate.figures) {
        if (figures.fidelity || figures.duration) {
          singleCals.push_back(SingleCalAttr::getChecked(
              emit, context, gate.kind, qubit, OptionalNumber(figures.fidelity), figures.duration, noMetrics));
          if (!singleCals.back()) {
            return failure();
          }
        }
      }
    }

    SmallVector<PairAttr> pairs;
    SmallVector<PairCalAttr> pairCals;
    for (const PairGate& gate : pairGates) {
      SmallVector<QubitPair> locations;
      for (const auto& [pair, figures] : gate.figures) {
        locations.push_back(pair);
        if (figures.fidelity || figures.duration) {
          pairCals.push_back(PairCalAttr::getChecked(emit, context, gate.kind, pair, OptionalNumber(figures.fidelity),
                                                     figures.duration, noMetrics));
          if (!pairCals.back()) {
            return failure();
          }
        }
      }
      pairs.push_back(PairAttr::getChecked(emit, context, gate.kind, gate.duration, ArrayRef<QubitPair>(locations)));
      if (!pairs.back()) {
        return failure();
      }
    }

    SmallVector<QubitCalAttr> qubitCals;
    for (const auto& [qubit, figures] : qubits) {
      if (figures.t1Ns || figures.t2StarNs || figures.readoutFidelity) {
        qubitCals.push_back(QubitCalAttr::getChecked(emit, context, qubit, OptionalNumber(figures.t1Ns),
                                                     OptionalNumber(figures.t2StarNs), OptionalNumber(std::nullopt),
                                                     OptionalNumber(figures.readoutFidelity), noMetrics));
        if (!qubitCals.back()) {
          return failure();
        }
      }
    }

    const ArchitectureAttr architecture = ArchitectureAttr::getChecked(
        emit, context, numQubits, ArrayRef<int64_t>(inactive), OptionalNumber(timeUnitNs),
        ArrayRef<SingleAttr>(singles), ArrayRef<PairAttr>(pairs), measureDuration, resetDuration);
    const CalibrationAttr calibration =
        CalibrationAttr::getChecked(emit, context, StringRef(id), timestamp, ArrayRef<QubitCalAttr>(qubitCals),
                                    ArrayRef<SingleCalAttr>(singleCals), ArrayRef<PairCalAttr>(pairCals));
    if (!architecture || !calibration) {
      return failure();
    }
    const DeviceAttr deviceAttr = DeviceAttr::getChecked(emit, context, StringRef(name), architecture, calibration);
    if (!deviceAttr) {
      return failure();
    }
    return SCDevice::fromAttr(deviceAttr);
  }

  MLIRContext* context;
  QDMI_Device device;
  StringRef timestamp;
  Location loc;

  std::string name;
  std::string id;
  std::optional<double> timeUnitNs;

  /// The sites, by qubit in ascending order, and back.
  std::map<int64_t, QDMI_Site> siteOfQubit;
  llvm::DenseMap<QDMI_Site, int64_t> qubitOfSite;
  int64_t numQubits = 0;
  SmallVector<int64_t> inactive;

  std::map<int64_t, QubitFigures> qubits;
  SmallVector<SingleGate> singleGates;
  SmallVector<PairGate> pairGates;
  std::optional<Ticks> measureDuration;
  std::optional<Ticks> resetDuration;

  /// The pairs, without direction, that some two-qubit operation acts on, matched to a gate kind or not.
  std::set<QubitPair> coupledByOperations;
};

} // namespace

FailureOr<SCDevice> qcc::sc::importFromQDMI(MLIRContext* context, QDMI_Device device, StringRef timestamp,
                                            Location loc) {
  return Importer(context, device, timestamp, loc).run();
}
