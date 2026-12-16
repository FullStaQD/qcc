// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//
//
// A QDMI driver for tests: it implements QDMI's client query functions over mock devices described by plain tables.
// Sites are named by their QDMI index.
//
// ===----------------------------------------------------------------------===//

#include "MockQDMI.h"

#include "llvm/ADT/StringMap.h"
#include "llvm/ADT/StringRef.h"

#include <cstddef>
#include <cstdint>
#include <cstring>
#include <map>
#include <memory>
#include <optional>
#include <qdmi/client.h>
#include <string>
#include <utility>
#include <vector>

// The QDMI handle types are pointers to these structs, which a driver defines.
// NOLINTBEGIN(readability-identifier-naming)

struct QDMI_Site_impl_d {
  size_t index;
  std::optional<uint64_t> t1;
  std::optional<uint64_t> t2;
  bool isZone = false;
};

struct QDMI_Operation_impl_d {
  /// The duration and fidelity at one location, given as its site indices.
  struct Figures {
    std::optional<uint64_t> duration;
    std::optional<double> fidelity;
  };

  std::string name;
  std::optional<size_t> qubitsNum;
  std::optional<size_t> parametersNum;
  bool isZoned = false;
  /// For the operation as a whole.
  Figures nominal;
  /// The locations, flattened; `std::nullopt` if not reported.
  std::optional<std::vector<size_t>> sites;
  std::map<std::vector<size_t>, Figures> at;
};

struct QDMI_Device_impl_d {
  std::string name;
  std::optional<std::string> id;
  std::optional<std::string> version;
  std::optional<std::string> durationUnit;
  std::optional<double> durationScaleFactor;
  std::optional<size_t> qubitsNum;
  std::vector<QDMI_Site_impl_d> sites;
  std::vector<QDMI_Operation_impl_d> operations;
  /// Coupled pairs, flattened; `std::nullopt` if not reported.
  std::optional<std::vector<size_t>> couplingMap;

  QDMI_Site site(size_t index) {
    for (QDMI_Site_impl_d& site : sites) {
      if (site.index == index) {
        return &site;
      }
    }
    return nullptr;
  }

  std::vector<QDMI_Site> sitesAt(const std::vector<size_t>& indices) {
    std::vector<QDMI_Site> handles;
    for (const size_t index : indices) {
      handles.push_back(site(index));
    }
    return handles;
  }
};

// NOLINTEND(readability-identifier-naming)

namespace {

using Device = QDMI_Device_impl_d;
using Operation = QDMI_Operation_impl_d;
using Site = QDMI_Site_impl_d;

//===----------------------------------------------------------------------===//
// Answering queries
//===----------------------------------------------------------------------===//

template <typename T> int answer(const T& data, size_t size, void* value, size_t* sizeRet) {
  if (sizeRet != nullptr) {
    *sizeRet = sizeof(T);
  }
  if (value != nullptr) {
    if (size < sizeof(T)) {
      return QDMI_ERROR_INVALIDARGUMENT;
    }
    std::memcpy(value, &data, sizeof(T));
  }
  return QDMI_SUCCESS;
}

template <typename T> int answer(const std::optional<T>& data, size_t size, void* value, size_t* sizeRet) {
  return data ? answer(*data, size, value, sizeRet) : QDMI_ERROR_NOTSUPPORTED;
}

int answer(const std::string& data, size_t size, void* value, size_t* sizeRet) {
  if (sizeRet != nullptr) {
    *sizeRet = data.size() + 1;
  }
  if (value != nullptr) {
    if (size < data.size() + 1) {
      return QDMI_ERROR_INVALIDARGUMENT;
    }
    std::memcpy(value, data.c_str(), data.size() + 1);
  }
  return QDMI_SUCCESS;
}

int answer(const std::optional<std::string>& data, size_t size, void* value, size_t* sizeRet) {
  return data ? answer(*data, size, value, sizeRet) : QDMI_ERROR_NOTSUPPORTED;
}

template <typename T> int answer(const std::vector<T>& data, size_t size, void* value, size_t* sizeRet) {
  if (sizeRet != nullptr) {
    *sizeRet = data.size() * sizeof(T);
  }
  if (value != nullptr) {
    if (size < data.size() * sizeof(T)) {
      return QDMI_ERROR_INVALIDARGUMENT;
    }
    std::memcpy(value, data.data(), data.size() * sizeof(T));
  }
  return QDMI_SUCCESS;
}

//===----------------------------------------------------------------------===//
// The mock devices
//===----------------------------------------------------------------------===//

/// The couplers of a 3x3 grid, each once:
///
///   0 ── 1 ── 2
///   │    │    │
///   3 ── 4 ── 5
///   │    │    │
///   6 ── 7 ── 8
const std::vector<size_t> gridCouplers = {0, 1, 1, 2, 3, 4, 4, 5, 6, 7, 7, 8, 0, 3, 3, 6, 1, 4, 4, 7, 2, 5, 5, 8};

std::vector<size_t> everySite(size_t numSites) {
  std::vector<size_t> sites;
  for (size_t index = 0; index < numSites; ++index) {
    sites.push_back(index);
  }
  return sites;
}

/// The 3x3 grid with nominal durations only: `sx`, `rz`, `cz` once per coupler, `measure`, `reset`, and an operation
/// that matches no gate.
Device nominalGrid() {
  Device device{.name = "mock-nominal", .version = "1.0", .durationUnit = "ns", .qubitsNum = 9};
  for (size_t index = 0; index < 9; ++index) {
    device.sites.push_back(Site{.index = index});
  }
  device.operations = {
      Operation{.name = "sx", .qubitsNum = 1, .parametersNum = 0, .nominal = {.duration = 40}},
      Operation{.name = "rz", .qubitsNum = 1, .parametersNum = 1, .nominal = {.duration = 0}},
      Operation{.name = "cz", .qubitsNum = 2, .parametersNum = 0, .nominal = {.duration = 60}, .sites = gridCouplers},
      Operation{.name = "measure", .qubitsNum = 1, .nominal = {.duration = 1500}},
      Operation{.name = "reset", .qubitsNum = 1, .nominal = {.duration = 2000}},
      // Not a QCC gate: skipped.
      Operation{.name = "u_custom", .qubitsNum = 1, .parametersNum = 3, .nominal = {.duration = 40}},
  };
  device.couplingMap = gridCouplers;
  return device;
}

/// The 3x3 grid with figures per location. Its sites are listed in reverse order, which QDMI allows.
Device grid() {
  Device device = nominalGrid();
  device.name = "mock-grid";
  device.id = "grid-0001";
  device.durationScaleFactor = 1.0;
  device.sites.clear();
  for (size_t index = 9; index-- > 0;) {
    device.sites.push_back(Site{.index = index, .t1 = 40000 + (1000 * index), .t2 = 20000 + (500 * index)});
  }

  Operation& sx = device.operations[0];
  sx.sites = everySite(9);
  const double sxFidelities[] = {0.9991, 0.9987, 0.999, 0.9985, 0.9989, 0.9992, 0.9984, 0.9988, 0.9986};
  for (size_t index = 0; index < 9; ++index) {
    sx.at[{index}] = {.fidelity = sxFidelities[index]};
  }

  Operation& cz = device.operations[2];
  for (size_t i = 0; i < gridCouplers.size(); i += 2) {
    cz.at[{gridCouplers[i], gridCouplers[i + 1]}] = {.fidelity = 0.99};
  }
  // A calibrated duration, and the nominal one repeated, which the import leaves out.
  cz.at[{0, 1}] = {.duration = 56, .fidelity = 0.9912};
  cz.at[{1, 4}] = {.duration = 60, .fidelity = 0.993};

  Operation& measure = device.operations[3];
  measure.sites = everySite(9);
  for (size_t index = 0; index < 9; ++index) {
    measure.at[{index}] = {.fidelity = 0.95 + (0.002 * static_cast<double>(index))};
  }
  return device;
}

/// The grid with the same raw values in microseconds, scaled by 0.001: the same ticks.
Device micro() {
  Device device = grid();
  device.name = "mock-micro";
  device.id = "micro-0001";
  device.durationUnit = "us";
  device.durationScaleFactor = 0.001;
  return device;
}

/// Sites 5, 2 and 3 only, no duration unit and no durations, a fidelity for `sx` as a whole, `cx` in one direction,
/// `cz` reported in one direction, and a two-qubit operation that matches no gate.
Device gaps() {
  Device device{.name = "mock-gaps", .version = "2.1"};
  device.sites = {Site{.index = 5}, Site{.index = 2}, Site{.index = 3}};
  device.operations = {
      Operation{.name = "sx", .qubitsNum = 1, .parametersNum = 0, .nominal = {.fidelity = 0.999}},
      Operation{.name = "cx", .qubitsNum = 2, .parametersNum = 0, .sites = std::vector<size_t>{3, 2}},
      Operation{.name = "cz", .qubitsNum = 2, .parametersNum = 0, .sites = std::vector<size_t>{2, 5}},
      Operation{.name = "cr", .qubitsNum = 2, .parametersNum = 1, .sites = std::vector<size_t>{3, 5}},
  };
  device.operations[1].at[{3, 2}] = {.fidelity = 0.98};
  device.operations[2].at[{2, 5}] = {.fidelity = 0.97};
  device.couplingMap = std::vector<size_t>{2, 3, 2, 5, 3, 5};
  return device;
}

/// A small valid device, which the error cases break one way each.
Device pair(std::string name) {
  Device device{.name = std::move(name), .durationUnit = "ns"};
  device.sites = {Site{.index = 0}, Site{.index = 1}};
  device.operations = {
      Operation{.name = "sx", .qubitsNum = 1, .parametersNum = 0, .nominal = {.duration = 40}},
      Operation{.name = "cz", .qubitsNum = 2, .parametersNum = 0, .sites = std::vector<size_t>{0, 1}},
  };
  device.couplingMap = std::vector<size_t>{0, 1};
  return device;
}

/// Every mock device, by name. Built once; the handles point into it.
llvm::StringMap<std::unique_ptr<Device>>& devices() {
  static llvm::StringMap<std::unique_ptr<Device>> devices = [] {
    llvm::StringMap<std::unique_ptr<Device>> all;
    auto add = [&](llvm::StringRef name, Device device) { all[name] = std::make_unique<Device>(std::move(device)); };

    add("grid", grid());
    add("nominal", nominalGrid());
    add("micro", micro());
    add("gaps", gaps());

    // Errors.
    Device zoned = pair("mock-zoned");
    zoned.sites[1].isZone = true;
    add("zoned", std::move(zoned));

    Device zonedOperation = pair("mock-zoned-op");
    zonedOperation.operations[0].isZoned = true;
    add("zoned-op", std::move(zonedOperation));

    Device partial = pair("mock-partial");
    partial.operations[0].sites = std::vector<size_t>{0};
    add("partial", std::move(partial));

    Device mismatch = pair("mock-mismatch");
    mismatch.sites.push_back(Site{.index = 2});
    mismatch.couplingMap = std::vector<size_t>{0, 1, 1, 2};
    add("mismatch", std::move(mismatch));

    Device badUnit = pair("mock-bad-unit");
    badUnit.durationUnit = "m";
    add("bad-unit", std::move(badUnit));

    Device noUnit = pair("mock-no-unit");
    noUnit.durationUnit = std::nullopt;
    add("no-unit", std::move(noUnit));

    Device badFidelity = pair("mock-bad-fidelity");
    badFidelity.operations[1].at[{0, 1}] = {.fidelity = 1.5};
    add("bad-fidelity", std::move(badFidelity));

    return all;
  }();
  return devices;
}

} // namespace

QDMI_Device qcc::test::getMockQDMIDevice(llvm::StringRef name) {
  const auto it = devices().find(name);
  return it == devices().end() ? nullptr : it->second.get();
}

//===----------------------------------------------------------------------===//
// QDMI's client query functions
//===----------------------------------------------------------------------===//

int QDMI_device_query_device_property(QDMI_Device device, QDMI_Device_Property prop, size_t size, void* value,
                                      size_t* sizeRet) {
  if (device == nullptr) {
    return QDMI_ERROR_INVALIDARGUMENT;
  }
  switch (prop) {
  case QDMI_DEVICE_PROPERTY_NAME:
    return answer(device->name, size, value, sizeRet);
  case QDMI_DEVICE_PROPERTY_ID:
    return answer(device->id, size, value, sizeRet);
  case QDMI_DEVICE_PROPERTY_VERSION:
    return answer(device->version, size, value, sizeRet);
  case QDMI_DEVICE_PROPERTY_QUBITSNUM:
    return answer(device->qubitsNum, size, value, sizeRet);
  case QDMI_DEVICE_PROPERTY_DURATIONUNIT:
    return answer(device->durationUnit, size, value, sizeRet);
  case QDMI_DEVICE_PROPERTY_DURATIONSCALEFACTOR:
    return answer(device->durationScaleFactor, size, value, sizeRet);
  case QDMI_DEVICE_PROPERTY_SITES: {
    std::vector<QDMI_Site> handles;
    for (Site& site : device->sites) {
      handles.push_back(&site);
    }
    return answer(handles, size, value, sizeRet);
  }
  case QDMI_DEVICE_PROPERTY_OPERATIONS: {
    std::vector<QDMI_Operation> handles;
    for (Operation& operation : device->operations) {
      handles.push_back(&operation);
    }
    return answer(handles, size, value, sizeRet);
  }
  case QDMI_DEVICE_PROPERTY_COUPLINGMAP:
    if (!device->couplingMap) {
      return QDMI_ERROR_NOTSUPPORTED;
    }
    return answer(device->sitesAt(*device->couplingMap), size, value, sizeRet);
  default:
    return QDMI_ERROR_NOTSUPPORTED;
  }
}

int QDMI_device_query_site_property(QDMI_Device device, QDMI_Site site, QDMI_Site_Property prop, size_t size,
                                    void* value, size_t* sizeRet) {
  if (device == nullptr || site == nullptr) {
    return QDMI_ERROR_INVALIDARGUMENT;
  }
  switch (prop) {
  case QDMI_SITE_PROPERTY_INDEX:
    return answer(site->index, size, value, sizeRet);
  case QDMI_SITE_PROPERTY_T1:
    return answer(site->t1, size, value, sizeRet);
  case QDMI_SITE_PROPERTY_T2:
    return answer(site->t2, size, value, sizeRet);
  case QDMI_SITE_PROPERTY_ISZONE:
    return answer(site->isZone, size, value, sizeRet);
  default:
    return QDMI_ERROR_NOTSUPPORTED;
  }
}

int QDMI_device_query_operation_property(QDMI_Device device, QDMI_Operation operation, size_t numSites,
                                         const QDMI_Site* sites, size_t /*numParams*/, const double* /*params*/,
                                         QDMI_Operation_Property prop, size_t size, void* value, size_t* sizeRet) {
  if (device == nullptr || operation == nullptr || (numSites > 0 && sites == nullptr)) {
    return QDMI_ERROR_INVALIDARGUMENT;
  }
  if (numSites > 0) {
    // The figures at one location.
    std::vector<size_t> location;
    for (size_t i = 0; i < numSites; ++i) {
      location.push_back(sites[i]->index);
    }
    const auto it = operation->at.find(location);
    if (it == operation->at.end()) {
      return QDMI_ERROR_NOTSUPPORTED;
    }
    switch (prop) {
    case QDMI_OPERATION_PROPERTY_DURATION:
      return answer(it->second.duration, size, value, sizeRet);
    case QDMI_OPERATION_PROPERTY_FIDELITY:
      return answer(it->second.fidelity, size, value, sizeRet);
    default:
      return QDMI_ERROR_NOTSUPPORTED;
    }
  }
  switch (prop) {
  case QDMI_OPERATION_PROPERTY_NAME:
    return answer(operation->name, size, value, sizeRet);
  case QDMI_OPERATION_PROPERTY_QUBITSNUM:
    return answer(operation->qubitsNum, size, value, sizeRet);
  case QDMI_OPERATION_PROPERTY_PARAMETERSNUM:
    return answer(operation->parametersNum, size, value, sizeRet);
  case QDMI_OPERATION_PROPERTY_ISZONED:
    return answer(operation->isZoned, size, value, sizeRet);
  case QDMI_OPERATION_PROPERTY_DURATION:
    return answer(operation->nominal.duration, size, value, sizeRet);
  case QDMI_OPERATION_PROPERTY_FIDELITY:
    return answer(operation->nominal.fidelity, size, value, sizeRet);
  case QDMI_OPERATION_PROPERTY_SITES:
    if (!operation->sites) {
      return QDMI_ERROR_NOTSUPPORTED;
    }
    return answer(device->sitesAt(*operation->sites), size, value, sizeRet);
  default:
    return QDMI_ERROR_NOTSUPPORTED;
  }
}
