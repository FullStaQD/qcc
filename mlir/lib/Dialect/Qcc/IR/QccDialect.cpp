// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Dialect/Qcc/IR/Qcc.h"

#include "mlir/Dialect/Tensor/IR/Tensor.h" // IWYU pragma: keep, a dependent dialect.
#include "mlir/IR/BuiltinOps.h"
#include "mlir/IR/BuiltinTypes.h"
#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/DialectImplementation.h" // IWYU pragma: keep
#include "mlir/IR/Operation.h"
#include "mlir/IR/OwningOpRef.h"
#include "mlir/IR/Types.h"
#include "mlir/Interfaces/FunctionInterfaces.h"
#include "mlir/Parser/Parser.h"

#include "llvm/ADT/TypeSwitch.h" // IWYU pragma: keep
#include "llvm/Support/MemoryBuffer.h"
#include "llvm/Support/SourceMgr.h"

#include <memory>
#include <system_error>

using namespace mlir;
using namespace qcc;

#include "qcc/Dialect/Qcc/IR/QccAttrInterfaces.cpp.inc"
#include "qcc/Dialect/Qcc/IR/QccDialect.cpp.inc"
#include "qcc/Dialect/Qcc/IR/QccEnums.cpp.inc"
#include "qcc/Dialect/Qcc/IR/QccTypeInterfaces.cpp.inc"

#define GET_ATTRDEF_CLASSES
#include "qcc/Dialect/Qcc/IR/QccAttrs.cpp.inc"

#define GET_TYPEDEF_CLASSES
#include "qcc/Dialect/Qcc/IR/QccTypes.cpp.inc"

//===----------------------------------------------------------------------===//
// Dialect
//===----------------------------------------------------------------------===//

void QccDialect::initialize() {
  addAttributes<
#define GET_ATTRDEF_LIST
#include "qcc/Dialect/Qcc/IR/QccAttrs.cpp.inc"
      >();

  addTypes<
#define GET_TYPEDEF_LIST
#include "qcc/Dialect/Qcc/IR/QccTypes.cpp.inc"
      >();

  addOperations<
#define GET_OP_LIST
#include "qcc/Dialect/Qcc/IR/QccOps.cpp.inc"
      >();
}

LogicalResult QccDialect::verifyOperationAttribute(Operation* op, NamedAttribute attr) {
  const StringRef name = attr.getName().getValue();

  if (name == DeviceAttrHelper::getNameStr()) {
    if (!isa<ModuleOp>(op)) {
      return op->emitOpError() << "attribute '" << name << "' is only valid on a module";
    }
    if (!isa<DeviceAttrInterface>(attr.getValue())) {
      return op->emitOpError() << "attribute '" << name << "' must be a device description, got " << attr.getValue();
    }
    return success();
  }

  if (name == EntryPointAttrHelper::getNameStr()) {
    if (!isa<FunctionOpInterface>(op)) {
      return op->emitOpError() << "attribute '" << name << "' is only valid on a function";
    }
    if (!isa<UnitAttr>(attr.getValue())) {
      return op->emitOpError() << "attribute '" << name << "' must be a unit attribute, got " << attr.getValue();
    }
    return success();
  }

  return success();
}

// TODO(#189): Use `isEntryPoint` / `getEntryPoints` where the code still checks `entryPointAttrName` by hand:
// `ConvertReturnToOutputRecording`, `FinalizeToQIR`, `EmitHiSEPQStart`, and the Magic exporter.
bool qcc::isEntryPoint(Operation* op) {
  return isa_and_present<FunctionOpInterface>(op) && op->hasAttr(QccDialect::EntryPointAttrHelper::getNameStr());
}

SmallVector<FunctionOpInterface> qcc::getEntryPoints(ModuleOp module) {
  SmallVector<FunctionOpInterface> entryPoints;
  for (Operation& op : *module.getBody()) {
    if (isEntryPoint(&op)) {
      entryPoints.push_back(cast<FunctionOpInterface>(op));
    }
  }
  return entryPoints;
}

//===----------------------------------------------------------------------===//
// Types
//===----------------------------------------------------------------------===//

bool qcc::isQubitOrQubitVector(Type type) {
  auto vectorType = dyn_cast<VectorType>(type);
  return isa<QubitType>(vectorType ? vectorType.getElementType() : type);
}

bool qcc::isQubitVector(Type type) {
  auto vectorType = dyn_cast<VectorType>(type);
  return vectorType && isa<QubitType>(vectorType.getElementType());
}

bool qcc::isQubitRefOrArray(Type type) {
  auto tensorType = dyn_cast<TensorType>(type);
  return isa<QubitRefType>(tensorType ? tensorType.getElementType() : type);
}

bool qcc::isQubitArray(Type type) {
  auto tensorType = dyn_cast<TensorType>(type);
  return tensorType && isa<QubitRefType>(tensorType.getElementType());
}

bool qcc::isClassicalType(Type type) {
  if (isa<TensorType, VectorType>(type)) {
    return isClassicalType(cast<ShapedType>(type).getElementType());
  }
  return isa<ClassicalTypeInterface, IntegerType, FloatType, IndexType, ComplexType>(type);
}

LogicalResult RefType::verify(function_ref<InFlightDiagnostic()> emitError, Type elementType) {
  if (!isClassicalType(elementType)) {
    return emitError() << "'!qcc.ref' holds classical values only, got " << elementType;
  }
  return success();
}

//===----------------------------------------------------------------------===//
// Device files
//===----------------------------------------------------------------------===//

FailureOr<Attribute> qcc::parseDeviceFile(StringRef path, MLIRContext& ctx) {
  // Read the file ourselves so that a missing file is reported at a location the caller can match.
  auto buffer = llvm::MemoryBuffer::getFile(path);
  if (const std::error_code error = buffer.getError()) {
    return emitError(UnknownLoc::get(&ctx)) << "cannot read device file '" << path << "': " << error.message();
  }

  llvm::SourceMgr sourceMgr;
  sourceMgr.AddNewSourceBuffer(std::move(*buffer), llvm::SMLoc());

  // Parsing (with verification) already checks the attribute itself; see `QccDialect::verifyOperationAttribute`.
  const OwningOpRef<ModuleOp> module = parseSourceFile<ModuleOp>(sourceMgr, ParserConfig(&ctx));
  if (!module) {
    return failure();
  }

  Attribute device = QccDialect::DeviceAttrHelper(&ctx).getAttr(module.get());
  if (!device) {
    return module.get().emitError() << "device file '" << path << "' carries no '"
                                    << QccDialect::DeviceAttrHelper::getNameStr() << "' attribute";
  }
  return device;
}
