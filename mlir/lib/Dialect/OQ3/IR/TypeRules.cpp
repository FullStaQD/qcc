// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

// The typing rules of OpenQASM's classical scalars, shared by the verifiers, the importer and the conversions. They
// follow `types.rst` ("Casting specifics") and `classical.rst` of the specification.

#include "qcc/Dialect/OQ3/IR/OQ3.h"

#include "mlir/IR/BuiltinTypes.h"
#include "mlir/IR/Types.h"

#include "llvm/ADT/TypeSwitch.h"
#include "llvm/Support/raw_ostream.h"

#include <cstdint>
#include <optional>
#include <string>
#include <utility>

using namespace mlir;
using namespace qcc;
using namespace qcc::oq3;

bool qcc::oq3::isBoolType(Type type) { return type.isSignlessInteger(1); }

bool qcc::oq3::isIntLike(Type type) {
  if (auto integer = dyn_cast<IntegerType>(type)) {
    return !integer.isSignless();
  }
  return isa<NativeIntType, NativeUIntType>(type);
}

bool qcc::oq3::isSignedIntLike(Type type) {
  if (auto integer = dyn_cast<IntegerType>(type)) {
    return integer.isSigned();
  }
  return isa<NativeIntType>(type);
}

bool qcc::oq3::isFloatLike(Type type) {
  if (auto floatType = dyn_cast<FloatType>(type)) {
    return floatType.isF16() || floatType.isF32() || floatType.isF64() || floatType.isF128();
  }
  return isa<NativeFloatType>(type);
}

bool qcc::oq3::isAngleLike(Type type) { return isa<AngleType>(type); }

bool qcc::oq3::isScalarType(Type type) {
  return isBoolType(type) || isa<BitType, BitsType>(type) || isIntLike(type) || isFloatLike(type) || isAngleLike(type);
}

std::optional<int64_t> qcc::oq3::getTypeSize(Type type) {
  if (auto integer = dyn_cast<IntegerType>(type)) {
    return integer.isSignless() ? std::nullopt : std::optional<int64_t>(integer.getWidth());
  }
  if (auto floatType = dyn_cast<FloatType>(type)) {
    return floatType.getWidth();
  }
  if (auto angle = dyn_cast<AngleType>(type)) {
    if (angle.isUnsized()) {
      return std::nullopt;
    }
    return angle.getWidth();
  }
  if (auto bits = dyn_cast<BitsType>(type)) {
    return bits.getSize();
  }
  if (auto reg = dyn_cast<QRegType>(type)) {
    return reg.getSize();
  }
  return std::nullopt;
}

std::string qcc::oq3::describeType(Type type) {
  auto withSize = [](StringRef base, int64_t size) { return (base + "[" + std::to_string(size) + "]").str(); };
  if (isBoolType(type)) {
    return "bool";
  }
  if (auto integer = dyn_cast<IntegerType>(type); integer && !integer.isSignless()) {
    return withSize(integer.isSigned() ? "int" : "uint", integer.getWidth());
  }
  if (auto floatType = dyn_cast<FloatType>(type); floatType && isFloatLike(type)) {
    return withSize("float", floatType.getWidth());
  }
  return TypeSwitch<Type, std::string>(type)
      .Case([](QubitRefType) { return "qubit"; })
      .Case([&](QRegType reg) { return withSize("qubit", reg.getSize()); })
      .Case([](BitType) { return "bit"; })
      .Case([&](BitsType bits) { return withSize("bit", bits.getSize()); })
      .Case([](NativeIntType) { return "int"; })
      .Case([](NativeUIntType) { return "uint"; })
      .Case([](NativeFloatType) { return "float"; })
      .Case([&](AngleType angle) { return angle.isUnsized() ? "angle" : withSize("angle", angle.getWidth()); })
      .Default([](Type other) {
        std::string result;
        llvm::raw_string_ostream os(result);
        os << other;
        return result;
      });
}

//===----------------------------------------------------------------------===//
// Operators
//===----------------------------------------------------------------------===//

/// The unsigned integer type that `angle / angle` yields for angles of type `angle`.
static Type getAngleQuotientType(AngleType angle) {
  MLIRContext* context = angle.getContext();
  if (angle.isUnsized()) {
    return NativeUIntType::get(context);
  }
  return IntegerType::get(context, angle.getWidth(), IntegerType::Unsigned);
}

/// Whether `factor` can scale `angle`: an unsigned integer of the angle's size (classical.rst, "Angles"), or any
/// native integer, so that literals such as the `2` in `2 * a` can scale any angle.
static bool isAngleFactor(AngleType angle, Type factor) {
  if (!isIntLike(factor)) {
    return false;
  }
  const std::optional<int64_t> size = getTypeSize(factor);
  if (!size) {
    return true;
  }
  return !angle.isUnsized() && !isSignedIntLike(factor) && std::cmp_equal(*size, angle.getWidth());
}

/// Whether `type` has a bit representation that the bitwise operators and shifts act on: `bit`, `bit[n]`, an
/// integer, or a sized angle. Bitwise operators on an unsized angle would depend on a precision that the target
/// chooses (classical.rst: "with registers of the same size").
static bool hasBitwiseOperators(Type type) {
  if (auto angle = dyn_cast<AngleType>(type)) {
    return !angle.isUnsized();
  }
  return isa<BitsType, BitType>(type) || isIntLike(type);
}

/// Whether `kind` is `==` or `!=`.
static bool isEquality(BinaryKind kind) { return kind == BinaryKind::Eq || kind == BinaryKind::Ne; }

/// Whether `kind` is one of `<`, `<=`, `>`, `>=`.
static bool isOrdering(BinaryKind kind) {
  return kind == BinaryKind::Lt || kind == BinaryKind::Le || kind == BinaryKind::Gt || kind == BinaryKind::Ge;
}

Type qcc::oq3::inferBinaryResultType(BinaryKind kind, Type lhs, Type rhs) {
  MLIRContext* context = lhs.getContext();
  auto lhsAngle = dyn_cast<AngleType>(lhs);
  auto rhsAngle = dyn_cast<AngleType>(rhs);
  const bool same = lhs == rhs;

  switch (kind) {
  case BinaryKind::Add:
  case BinaryKind::Sub:
    return same && (isIntLike(lhs) || isFloatLike(lhs) || isAngleLike(lhs)) ? lhs : Type();
  case BinaryKind::Mul:
    if (same && (isIntLike(lhs) || isFloatLike(lhs))) {
      return lhs;
    }
    if (lhsAngle && isAngleFactor(lhsAngle, rhs)) {
      return lhs;
    }
    if (rhsAngle && isAngleFactor(rhsAngle, lhs)) {
      return rhs;
    }
    return {};
  case BinaryKind::Div:
    if (same && (isIntLike(lhs) || isFloatLike(lhs))) {
      return lhs;
    }
    if (same && lhsAngle) {
      return getAngleQuotientType(lhsAngle);
    }
    if (lhsAngle && isAngleFactor(lhsAngle, rhs)) {
      return lhs;
    }
    return {};
  case BinaryKind::Mod:
    return same && isIntLike(lhs) ? lhs : Type();
  case BinaryKind::Pow:
    return same && (isIntLike(lhs) || isFloatLike(lhs)) ? lhs : Type();
  case BinaryKind::Shl:
  case BinaryKind::Shr:
    return hasBitwiseOperators(lhs) && isIntLike(rhs) ? lhs : Type();
  case BinaryKind::And:
  case BinaryKind::Or:
  case BinaryKind::Xor:
    return same && hasBitwiseOperators(lhs) ? lhs : Type();
  case BinaryKind::LAnd:
  case BinaryKind::LOr:
    return same && isBoolType(lhs) ? lhs : Type();
  case BinaryKind::Eq:
  case BinaryKind::Ne:
  case BinaryKind::Lt:
  case BinaryKind::Le:
  case BinaryKind::Gt:
  case BinaryKind::Ge: {
    if (!same) {
      return {};
    }
    const bool comparable = isIntLike(lhs) || isFloatLike(lhs) || isAngleLike(lhs) || isa<BitType, BitsType>(lhs);
    if ((isOrdering(kind) && comparable) || (isEquality(kind) && (comparable || isBoolType(lhs)))) {
      return IntegerType::get(context, 1);
    }
    return {};
  }
  }
  llvm_unreachable("unknown binary operator");
}

bool qcc::oq3::isUnaryOperandSupported(UnaryKind kind, Type type) {
  switch (kind) {
  case UnaryKind::Neg:
    return isIntLike(type) || isFloatLike(type) || isAngleLike(type);
  case UnaryKind::BitNot:
    return hasBitwiseOperators(type);
  case UnaryKind::LogicalNot:
    return isBoolType(type);
  }
  llvm_unreachable("unknown unary operator");
}

Type qcc::oq3::inferBuiltinResultType(BuiltinFunction function, TypeRange args) {
  const size_t numArgs = args.size();
  switch (function) {
  case BuiltinFunction::Arccos:
  case BuiltinFunction::Arcsin:
  case BuiltinFunction::Arctan:
  case BuiltinFunction::Ceiling:
  case BuiltinFunction::Exp:
  case BuiltinFunction::Floor:
  case BuiltinFunction::Log:
  case BuiltinFunction::Sqrt:
    return numArgs == 1 && isFloatLike(args[0]) ? args[0] : Type();
  case BuiltinFunction::Cos:
  case BuiltinFunction::Sin:
  case BuiltinFunction::Tan:
    if (numArgs != 1) {
      return {};
    }
    if (isFloatLike(args[0])) {
      return args[0];
    }
    return isAngleLike(args[0]) ? Type(NativeFloatType::get(args[0].getContext())) : Type();
  case BuiltinFunction::Mod:
  case BuiltinFunction::Pow:
    return numArgs == 2 && args[0] == args[1] && (isIntLike(args[0]) || isFloatLike(args[0])) ? args[0] : Type();
  case BuiltinFunction::Popcount:
    return numArgs == 1 && isa<BitsType>(args[0]) ? Type(NativeUIntType::get(args[0].getContext())) : Type();
  case BuiltinFunction::Rotl:
  case BuiltinFunction::Rotr: {
    if (numArgs != 2 || !isIntLike(args[1])) {
      return {};
    }
    auto integer = dyn_cast<IntegerType>(args[0]);
    return isa<BitsType>(args[0]) || (integer && integer.isUnsigned()) ? args[0] : Type();
  }
  }
  llvm_unreachable("unknown built-in function");
}

//===----------------------------------------------------------------------===//
// Conversions
//===----------------------------------------------------------------------===//

/// Returns the wider of the types `lhs` and `rhs`, which are both sized or both unsized. For the same width, the one
/// that `preferLhs` selects.
static Type pickWider(Type lhs, Type rhs, std::optional<int64_t> lhsSize, std::optional<int64_t> rhsSize,
                      bool preferLhs) {
  if (lhsSize && rhsSize) {
    if (*lhsSize != *rhsSize) {
      return *lhsSize > *rhsSize ? lhs : rhs;
    }
    return preferLhs ? lhs : rhs;
  }
  // A sized type is more specific than an unsized one.
  if (lhsSize) {
    return lhs;
  }
  if (rhsSize) {
    return rhs;
  }
  return preferLhs ? lhs : rhs;
}

Type qcc::oq3::getCommonType(Type lhs, Type rhs) {
  if (lhs == rhs) {
    return lhs;
  }
  // `bool` and `bit` are interchangeable.
  const bool lhsBoolLike = isBoolType(lhs) || isa<BitType>(lhs);
  const bool rhsBoolLike = isBoolType(rhs) || isa<BitType>(rhs);
  if (lhsBoolLike && rhsBoolLike) {
    return IntegerType::get(lhs.getContext(), 1);
  }
  // As in C99, `bool` has the lowest integer rank, so it is promoted to the other integer or float type. A `bit`
  // is promoted like a `bool` to an integer, but has no conversion to a float.
  if ((lhsBoolLike && isIntLike(rhs)) || (isBoolType(lhs) && isFloatLike(rhs))) {
    return rhs;
  }
  if ((rhsBoolLike && isIntLike(lhs)) || (isBoolType(rhs) && isFloatLike(lhs))) {
    return lhs;
  }
  if (isFloatLike(lhs) && isFloatLike(rhs)) {
    return pickWider(lhs, rhs, getTypeSize(lhs), getTypeSize(rhs), /*preferLhs=*/true);
  }
  if (isFloatLike(lhs) && isIntLike(rhs)) {
    return lhs;
  }
  if (isIntLike(lhs) && isFloatLike(rhs)) {
    return rhs;
  }
  if (isIntLike(lhs) && isIntLike(rhs)) {
    // A native integer adapts to a sized one, which is the case for all literals. Otherwise the wider type wins, and
    // for the same width the unsigned one, as in C.
    // The type alone cannot tell a literal from a variable, so this also narrows a native variable: for `int a;
    // int[8] b;`, `a + b` is an `int[8]`. This is deliberate: the spec gives no rule for mixing unsized and sized
    // types, and adapting is what literals need (`uint[8] + 1` is a `uint[8]`). The same holds for floats below.
    // The spec follows the C99 integer conversions (types.rst, "Casting specifics").
    const std::optional<int64_t> lhsSize = getTypeSize(lhs);
    const std::optional<int64_t> rhsSize = getTypeSize(rhs);
    return pickWider(lhs, rhs, lhsSize, rhsSize, /*preferLhs=*/!isSignedIntLike(lhs));
  }
  if (isAngleLike(lhs) && isAngleLike(rhs)) {
    return pickWider(lhs, rhs, getTypeSize(lhs), getTypeSize(rhs), /*preferLhs=*/true);
  }
  return {};
}

bool qcc::oq3::isCastSupported(Type from, Type to) {
  if (from == to) {
    return true;
  }
  const std::optional<int64_t> fromSize = getTypeSize(from);
  const std::optional<int64_t> toSize = getTypeSize(to);
  auto sizesAgree = [&] { return !fromSize || !toSize || *fromSize == *toSize; };

  if (isBoolType(to)) {
    return isIntLike(from) || isFloatLike(from) || isAngleLike(from) || isa<BitType, BitsType>(from);
  }
  if (isa<BitType>(to)) {
    return isBoolType(from) || isIntLike(from);
  }
  if (isa<BitsType>(to)) {
    if (isa<BitsType>(from)) {
      return false;
    }
    if (isBoolType(from)) {
      return true;
    }
    return (isIntLike(from) || isAngleLike(from)) && sizesAgree();
  }
  if (isIntLike(to)) {
    if (isBoolType(from) || isIntLike(from) || isFloatLike(from) || isa<BitType>(from)) {
      return true;
    }
    return isa<BitsType>(from) && sizesAgree();
  }
  if (isFloatLike(to)) {
    return isBoolType(from) || isIntLike(from) || isFloatLike(from);
  }
  if (isAngleLike(to)) {
    if (isFloatLike(from) || isAngleLike(from)) {
      return true;
    }
    return (isa<BitType>(from) && toSize.value_or(1) == 1) || (isa<BitsType>(from) && sizesAgree());
  }
  return false;
}

bool qcc::oq3::isImplicitCastSupported(Type from, Type to) {
  if (from == to) {
    return true;
  }
  const std::optional<int64_t> fromSize = getTypeSize(from);
  const std::optional<int64_t> toSize = getTypeSize(to);
  const bool widening = !fromSize || !toSize || *toSize >= *fromSize;

  if ((isBoolType(from) && isa<BitType>(to)) || (isa<BitType>(from) && isBoolType(to))) {
    return true;
  }
  if (isIntLike(to)) {
    return (isIntLike(from) && widening) || isBoolType(from) || isa<BitType>(from);
  }
  if (isFloatLike(to)) {
    return (isFloatLike(from) && widening) || isIntLike(from) || isBoolType(from);
  }
  if (isAngleLike(to)) {
    return (isAngleLike(from) && widening) || isFloatLike(from) || isIntLike(from);
  }
  return false;
}
