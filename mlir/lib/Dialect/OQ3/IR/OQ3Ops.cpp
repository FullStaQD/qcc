// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Dialect/OQ3/IR/OQ3.h"

#include "mlir/Dialect/Func/IR/FuncOps.h"
#include "mlir/IR/Builders.h"
#include "mlir/IR/BuiltinAttributes.h"
#include "mlir/IR/BuiltinOps.h" // IWYU pragma: keep
#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/OpImplementation.h"
#include "mlir/IR/Operation.h"
#include "mlir/IR/SymbolTable.h"
#include "mlir/IR/Types.h"
#include "mlir/IR/Value.h"

#include "llvm/ADT/DenseSet.h"
#include "llvm/ADT/STLExtras.h" // IWYU pragma: keep
#include "llvm/ADT/StringSwitch.h"
#include "llvm/Support/InterleavedRange.h"

#include <cstdint>
#include <optional>

using namespace mlir;
using namespace qcc;
using namespace qcc::oq3;

//===----------------------------------------------------------------------===//
// Custom directives
//===----------------------------------------------------------------------===//

/// Parses the types of an `oq3.binary`: `T` if both operands and the result have type `T`, else `(L, R) -> T`.
static ParseResult parseBinaryTypes(OpAsmParser& parser, Type& lhsType, Type& rhsType, Type& resultType) {
  if (failed(parser.parseOptionalLParen())) {
    if (parser.parseType(resultType)) {
      return failure();
    }
    lhsType = rhsType = resultType;
    return success();
  }
  return failure(parser.parseType(lhsType) || parser.parseComma() || parser.parseType(rhsType) ||
                 parser.parseRParen() || parser.parseArrow() || parser.parseType(resultType));
}

/// Prints the types of an `oq3.binary`, see `parseBinaryTypes`.
static void printBinaryTypes(OpAsmPrinter& printer, Operation* /*op*/, Type lhsType, Type rhsType, Type resultType) {
  if (lhsType == resultType && rhsType == resultType) {
    printer << resultType;
    return;
  }
  printer << "(" << lhsType << ", " << rhsType << ") -> " << resultType;
}

#define GET_OP_CLASSES
#include "qcc/Dialect/OQ3/IR/OQ3Ops.cpp.inc"

//===----------------------------------------------------------------------===//
// Shared verification
//===----------------------------------------------------------------------===//

/// Fails unless `op` is a statement of the entry body.
static LogicalResult verifyInEntryBody(Operation* op) {
  if (!isEntryPoint(op->getParentOp())) {
    return op->emitOpError() << "is only valid directly in the entry function ('"
                             << QccDialect::EntryPointAttrHelper::getNameStr() << "')";
  }
  return success();
}

/// Verifies the designator of a declaration against `size`, the size that the declared type holds.
static LogicalResult verifyDesignator(Operation* op, Value designator, int64_t size) {
  if (!isConstExpression(designator)) {
    return op->emitOpError() << "designator must be a constant expression";
  }
  const FailureOr<int64_t> value = evaluateConstantInt(
      designator, [&](Operation*) { return op->emitOpError() << "cannot evaluate the designator: "; });
  if (failed(value)) {
    return failure();
  }
  if (*value != size) {
    return op->emitOpError() << "designator evaluates to " << *value << ", but the type has size " << size;
  }
  return success();
}

/// Verifies a constant `index` into something of `size` elements: `-size <= index < size`.
static LogicalResult verifyIndex(Operation* op, Value index, int64_t size) {
  if (!isIntLike(index.getType())) {
    return op->emitOpError() << "index must be an integer, got " << index.getType();
  }
  const FailureOr<int64_t> value = evaluateConstantInt(index);
  if (succeeded(value) && (*value < -size || *value >= size)) {
    return op->emitOpError() << "index " << *value << " is out of range for size " << size;
  }
  return success();
}

/// Returns the size of the quantum register type `type`, or nullopt if it is no register.
static std::optional<int64_t> getRegisterSize(Type type) {
  if (auto reg = dyn_cast<QRegType>(type)) {
    return reg.getSize();
  }
  return std::nullopt;
}

//===----------------------------------------------------------------------===//
// Program structure and directives
//===----------------------------------------------------------------------===//

LogicalResult DefinedOp::verify() { return verifyInEntryBody(*this); }

LogicalResult IncludeOp::verify() {
  if (failed(verifyInEntryBody(*this))) {
    return failure();
  }
  const StringRef path = getPath();
  if (path.empty() || path.find_first_of("\r\n\t") != StringRef::npos || (path.contains('"') && path.contains('\''))) {
    return emitOpError() << "path must be non-empty, a single line, and not contain both kinds of quotes";
  }
  return success();
}

LogicalResult PragmaOp::verify() {
  const StringRef text = getText();
  if (text.empty() || text.find_first_of("\r\n") != StringRef::npos || text.front() == ' ' || text.front() == '\t') {
    return emitOpError() << "text must be a non-empty single line without leading whitespace";
  }
  return verifyInEntryBody(*this);
}

//===----------------------------------------------------------------------===//
// Declarations and storage
//===----------------------------------------------------------------------===//

LogicalResult QubitDeclOp::verify() {
  if (failed(verifyInEntryBody(*this))) {
    return failure();
  }
  const std::optional<int64_t> size = getRegisterSize(getType());
  if (!getDesignator()) {
    return success();
  }
  if (!size) {
    return emitOpError() << "declares a single qubit, so it takes no designator";
  }
  return verifyDesignator(*this, getDesignator(), *size);
}

/// Verifies the type of `value[index]`, where `value` has type `valueType`. Returns the type of the selected part: a
/// `!oq3.bit` for an integer index, a `!oq3.bits<m>` for a range or a set. If `distinct`, a set must not select a bit
/// twice, as for a reference that is stored through.
static FailureOr<Type> verifyBitSelection(Operation* op, Type valueType, Value index, bool distinct) {
  std::optional<int64_t> size;
  if (auto bits = dyn_cast<BitsType>(valueType)) {
    size = bits.getSize();
  } else if (isIntLike(valueType) || isAngleLike(valueType)) {
    size = getTypeSize(valueType);
    if (!size) {
      return op->emitOpError() << "cannot index the bits of " << valueType << ", which has no specified width";
    }
  } else {
    return op->emitOpError() << "cannot index a value of type " << valueType
                             << ", only a bit register, a sized integer, and a sized angle";
  }

  MLIRContext* context = op->getContext();
  if (!isa<RangeType, SetType>(index.getType())) {
    if (failed(verifyIndex(op, index, *size))) {
      return failure();
    }
    return Type(BitType::get(context));
  }
  if (!isConstExpression(index)) {
    return op->emitOpError() << "the range or set of a slice must be a constant expression";
  }
  auto emitSliceError = [&](Operation*) { return op->emitOpError() << "cannot evaluate the slice: "; };
  // Only a set can select a bit twice, and only it needs its positions listed.
  if (distinct && isa<SetType>(index.getType())) {
    const FailureOr<SmallVector<int64_t>> positions = evaluateSelection(index, *size, emitSliceError);
    if (failed(positions)) {
      return failure();
    }
    llvm::SmallDenseSet<int64_t> seen;
    for (const int64_t position : *positions) {
      if (!seen.insert(position).second) {
        return op->emitOpError() << "selects bit " << position << " twice";
      }
    }
    return Type(BitsType::get(context, static_cast<int64_t>(positions->size())));
  }
  const FailureOr<int64_t> count = evaluateSelectionSize(index, *size, emitSliceError);
  if (failed(count)) {
    return failure();
  }
  return Type(BitsType::get(context, *count));
}

LogicalResult DeclareOp::verify() {
  const Type elementType = getType().getElementType();
  if (!isScalarType(elementType)) {
    return emitOpError() << "declares a variable of type " << elementType
                         << ", which is not a classical scalar type of OpenQASM";
  }
  if (getInit() && getInit().getType() != elementType) {
    return emitOpError() << "initial value of type " << getInit().getType() << " does not match the variable type "
                         << elementType;
  }
  if (getInput() && getOutput()) {
    return emitOpError() << "cannot be both an input and an output";
  }
  if (getInput() || getOutput()) {
    if (!isEntryPoint((*this)->getParentOp())) {
      return emitOpError() << "an input or output is only valid directly in the entry function ('"
                           << QccDialect::EntryPointAttrHelper::getNameStr() << "')";
    }
    if (getInit()) {
      return emitOpError() << "an input or output has no initial value";
    }
  }
  if (!getDesignator()) {
    return success();
  }
  const std::optional<int64_t> size = getTypeSize(elementType);
  if (!size) {
    return emitOpError() << "declares a variable of type " << elementType << ", so it takes no designator";
  }
  return verifyDesignator(*this, getDesignator(), *size);
}

LogicalResult SubrefOp::verify() {
  const FailureOr<Type> selected =
      verifyBitSelection(*this, getRef().getType().getElementType(), getIndex(), /*distinct=*/true);
  if (failed(selected)) {
    return failure();
  }
  const Type expected = RefType::get(*selected);
  if (getType() != expected) {
    return emitOpError() << "the selection has type " << expected << ", got " << getType();
  }
  return success();
}

LogicalResult IndexOp::verify() {
  const FailureOr<Type> selected = verifyBitSelection(*this, getValue().getType(), getIndex(), /*distinct=*/false);
  if (failed(selected)) {
    return failure();
  }
  if (getType() != *selected) {
    return emitOpError() << "the selection has type " << *selected << ", got " << getType();
  }
  return success();
}

LogicalResult SetOp::verify() {
  if (getElements().empty()) {
    return emitOpError() << "a set has at least one element";
  }
  return success();
}

// TODO: Allow expression statements in the bodies of `def` and `gate` once those exist (PR 4).
LogicalResult DiscardOp::verify() { return verifyInEntryBody(*this); }

//===----------------------------------------------------------------------===//
// Constants
//===----------------------------------------------------------------------===//

LogicalResult ConstOp::verify() {
  if (!isScalarType(getType())) {
    return emitOpError() << "has the type " << getType() << ", which is not a classical scalar type of OpenQASM";
  }
  return success();
}

LogicalResult ConstOp::verifyRegions() {
  // The block ends in a terminator (checked by the generic verifier), and `oq3.yield` is the only one allowed here.
  for (Operation& op : getBody().front()) {
    if (!isa<ConstantOp, MathConstantOp, GetConstOp, UnaryOp, BinaryOp, CastOp, BuiltinCallOp, IndexOp, RangeOp, SetOp,
             YieldOp>(op)) {
      return op.emitOpError() << "is not allowed in the initializer of a constant";
    }
  }
  auto yield = cast<YieldOp>(getBody().front().getTerminator());
  if (yield.getValue().getType() != getType()) {
    return emitOpError() << "yields a value of type " << yield.getValue().getType() << ", but has the type "
                         << getType();
  }
  return success();
}

LogicalResult GetConstOp::verifySymbolUses(SymbolTableCollection& symbolTable) {
  auto constant = symbolTable.lookupNearestSymbolFrom<ConstOp>(*this, getConstantAttr());
  if (!constant) {
    return emitOpError() << "refers to '@" << getConstant() << "', which is not a global constant";
  }
  if (constant.getType() != getType()) {
    return emitOpError() << "has the type " << getType() << ", but '@" << getConstant() << "' has the type "
                         << constant.getType();
  }
  return success();
}

LogicalResult CompoundAssignOp::verify() {
  switch (getKind()) {
  case BinaryKind::Add:
  case BinaryKind::Sub:
  case BinaryKind::Mul:
  case BinaryKind::Div:
  case BinaryKind::Mod:
  case BinaryKind::Pow:
  case BinaryKind::And:
  case BinaryKind::Or:
  case BinaryKind::Xor:
  case BinaryKind::Shl:
  case BinaryKind::Shr:
    break;
  case BinaryKind::LAnd:
  case BinaryKind::LOr:
  case BinaryKind::Eq:
  case BinaryKind::Ne:
  case BinaryKind::Lt:
  case BinaryKind::Le:
  case BinaryKind::Gt:
  case BinaryKind::Ge:
    return emitOpError() << "'" << stringifyBinaryKind(getKind()) << "' is not a compound assignment operator";
  }
  const Type elementType = getRef().getType().getElementType();
  const Type valueType = getValue().getType();
  if (inferBinaryResultType(getKind(), elementType, valueType) != elementType) {
    return emitOpError() << "cannot apply '" << stringifyBinaryKind(getKind()) << "' to a variable of type "
                         << elementType << " and a value of type " << valueType << " and store the result";
  }
  return success();
}

//===----------------------------------------------------------------------===//
// Qubit aliasing
//===----------------------------------------------------------------------===//

LogicalResult QubitIndexOp::verify() { return verifyIndex(*this, getIndex(), getReg().getType().getSize()); }

//===----------------------------------------------------------------------===//
// Expressions
//===----------------------------------------------------------------------===//

LogicalResult ConstantOp::verify() {
  TypedAttr value = getValue();
  if (isa<IntLiteralAttr, FloatLiteralAttr, BitstringAttr, AngleAttr>(value)) {
    return success();
  }
  if (auto integer = dyn_cast<IntegerAttr>(value)) {
    if (!isBoolType(integer.getType()) && !isIntLike(integer.getType())) {
      return emitOpError() << "an integer constant has type 'i1' (bool), 'siN' or 'uiN', got " << integer.getType();
    }
    return success();
  }
  if (auto real = dyn_cast<FloatAttr>(value)) {
    if (!isFloatLike(real.getType())) {
      return emitOpError() << "a floating-point constant has type 'f16', 'f32', 'f64' or 'f128', got "
                           << real.getType();
    }
    return success();
  }
  return emitOpError() << "unsupported literal " << value;
}

LogicalResult UnaryOp::verify() {
  if (!isUnaryOperandSupported(getKind(), getType())) {
    return emitOpError() << "cannot apply '" << stringifyUnaryKind(getKind()) << "' to " << getType();
  }
  return success();
}

LogicalResult BinaryOp::verify() {
  const Type lhsType = getLhs().getType();
  const Type rhsType = getRhs().getType();
  const BinaryKind kind = getKind();
  const Type expected = inferBinaryResultType(kind, lhsType, rhsType);
  if (!expected) {
    return emitOpError() << "cannot apply '" << stringifyBinaryKind(kind) << "' to " << lhsType << " and " << rhsType;
  }
  if (expected != getType()) {
    return emitOpError() << "'" << stringifyBinaryKind(kind) << "' of " << lhsType << " and " << rhsType << " has type "
                         << expected << ", got " << getType();
  }
  return success();
}

LogicalResult CastOp::verify() {
  const Type from = getInput().getType();
  const Type to = getType();
  if (!isCastSupported(from, to)) {
    return emitOpError() << "unsupported cast from " << from << " to " << to;
  }
  // An implicit cast is one step of an implicit promotion, or turns one of the integer constants 0 and 1 into a
  // `bit` or `bool`. The value is checked when it can be evaluated; otherwise the producer of the cast is trusted.
  if (!getImplicit() || isImplicitCastSupported(from, to)) {
    return success();
  }
  if (!isIntLike(from) || (!isa<BitType>(to) && !isBoolType(to))) {
    return emitOpError() << "the cast from " << from << " to " << to << " is not implicit";
  }
  const FailureOr<int64_t> value = evaluateConstantInt(getInput());
  if (succeeded(value) && *value != 0 && *value != 1) {
    return emitOpError() << "only the integers 0 and 1 convert implicitly to " << to << ", got " << *value;
  }
  return success();
}

/// The OpenQASM version of the program that contains `op`, or null if it is in none.
static VersionAttr getProgramVersion(Operation* op) {
  auto module = op->getParentOfType<ModuleOp>();
  if (module == nullptr) {
    return {};
  }
  return module->getAttrOfType<VersionAttr>(OQ3Dialect::VersionAttrHelper::getNameStr());
}

LogicalResult BuiltinCallOp::verify() {
  const TypeRange argTypes = getArgs().getTypes();
  const Type expected = inferBuiltinResultType(getFunction(), argTypes);
  if (!expected) {
    return emitOpError() << "'" << stringifyBuiltinFunction(getFunction()) << "' cannot be applied to ("
                         << llvm::interleaved(argTypes) << ")";
  }
  if (expected != getType()) {
    return emitOpError() << "'" << stringifyBuiltinFunction(getFunction()) << "' has the result type " << expected
                         << ", got " << getType();
  }
  // 3.2 drops the function `pow` in favor of the operator `**`: the live spec's release note
  // `remove-pow-arithmetic-built-in` says it was listed by mistake, and types.rst has a note on it.
  if (getFunction() == BuiltinFunction::Pow) {
    const VersionAttr version = getProgramVersion(*this);
    if (version != nullptr && (version.getMajor() > 3 || (version.getMajor() == 3 && version.getMinor() >= 2))) {
      return emitOpError() << "'pow' is not a built-in function from OpenQASM 3.2 on; use 'oq3.binary pow'";
    }
  }
  return success();
}

LogicalResult MeasureOp::verify() {
  const Type qubitsType = getQubits().getType();
  const Type resultType = getType();
  const bool matches = TypeSwitch<Type, bool>(qubitsType)
                           .Case([&](QubitRefType) { return isa<BitType>(resultType); })
                           .Case([&](QRegType reg) {
                             auto bits = dyn_cast<BitsType>(resultType);
                             return bits && bits.getSize() == reg.getSize();
                           })
                           .Default(false);
  if (!matches) {
    return emitOpError() << "measuring " << qubitsType << " cannot yield " << resultType
                         << " (a qubit yields a bit, n qubits yield n bits)";
  }
  return success();
}

//===----------------------------------------------------------------------===//
// Quantum instructions
//===----------------------------------------------------------------------===//

std::optional<GateSignature> qcc::oq3::lookupBuiltinGate(StringRef name) {
  return llvm::StringSwitch<std::optional<GateSignature>>(name)
      .Case("U", GateSignature{.numParams = 3, .numQubits = 1})
      .Case("gphase", GateSignature{.numParams = 1, .numQubits = 0})
      .Default(std::nullopt);
}

std::optional<GateSignature> qcc::oq3::lookupStandardGate(StringRef name) {
  using Sig = GateSignature;
  return llvm::StringSwitch<std::optional<GateSignature>>(name)
      .Case("p", Sig{.numParams = 1, .numQubits = 1})
      .Cases({"x", "y", "z", "h", "s", "sdg", "t", "tdg", "sx", "id"}, Sig{.numParams = 0, .numQubits = 1})
      .Cases({"rx", "ry", "rz", "phase", "u1"}, Sig{.numParams = 1, .numQubits = 1})
      .Case("u2", Sig{.numParams = 2, .numQubits = 1})
      .Case("u3", Sig{.numParams = 3, .numQubits = 1})
      .Cases({"cx", "cy", "cz", "ch", "swap", "CX"}, Sig{.numParams = 0, .numQubits = 2})
      .Cases({"cp", "crx", "cry", "crz", "cphase"}, Sig{.numParams = 1, .numQubits = 2})
      .Case("cu", Sig{.numParams = 4, .numQubits = 2})
      .Cases({"ccx", "cswap"}, Sig{.numParams = 0, .numQubits = 3})
      .Default(std::nullopt);
}

LogicalResult GateCallOp::verify() {
  // Registers broadcast, so they must agree in size.
  std::optional<int64_t> broadcastSize;
  for (Value qubits : getQubits()) {
    const std::optional<int64_t> size = getRegisterSize(qubits.getType());
    if (!size) {
      continue;
    }
    if (broadcastSize && *broadcastSize != *size) {
      return emitOpError() << "registers of sizes " << *broadcastSize << " and " << *size
                           << " cannot be broadcast together";
    }
    broadcastSize = size;
  }
  return success();
}

/// Checks:
/// - The gate is known (builtin or standard).
/// - The gate's signature matches its definition.
/// That a standard gate is only called after `include "stdgates.inc";` is checked by the program verifier, which sees
/// all statements in one walk.
LogicalResult GateCallOp::verifySymbolUses(SymbolTableCollection& symbolTable) {
  const StringRef name = getCallee();
  auto checkSignature = [&](GateSignature signature) -> LogicalResult {
    if (getParams().size() != signature.numParams || getQubits().size() != signature.numQubits) {
      return emitOpError() << "gate '" << name << "' takes " << signature.numParams << " parameter(s) and "
                           << signature.numQubits << " qubit(s), got " << getParams().size() << " and "
                           << getQubits().size();
    }
    return success();
  };

  if (Operation* symbol = symbolTable.lookupNearestSymbolFrom(*this, getCalleeAttr())) {
    InFlightDiagnostic diag = emitOpError() << "calls '@" << name << "', which is not a gate";
    diag.attachNote(symbol->getLoc()) << "'@" << name << "' is defined here";
    return diag;
  }

  if (const std::optional<GateSignature> signature = lookupBuiltinGate(name)) {
    return checkSignature(*signature);
  }

  if (const std::optional<GateSignature> signature = lookupStandardGate(name)) {
    return checkSignature(*signature);
  }
  return emitOpError() << "calls the unknown gate '" << name << "'";
}
