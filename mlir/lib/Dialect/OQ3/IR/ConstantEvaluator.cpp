// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

// The evaluator of const expressions. This is needed:
//  - by the importer to evaluate `2*3` in the type `int[2*3]`,
//  - by the verifier to check index bounds,
//  - by lowering to targets where indices must be integer attributes.
//
// Values are held as the conversion to `arith` holds them: `bool`, `bit`, `bit[n]` and integers as an `APInt` of the
// width of their type, whose arithmetic wraps, and floats as an `APFloat` of the width of their type. The functions
// that `APFloat` lacks (`**`, `sqrt`, `sin`, ...) are computed in double precision and rounded to the width.
// Angles are not evaluated.

#include "qcc/Dialect/OQ3/IR/OQ3.h"

#include "mlir/IR/BuiltinAttributes.h"
#include "mlir/IR/BuiltinTypes.h"
#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/Operation.h"
#include "mlir/IR/SymbolTable.h"
#include "mlir/IR/Value.h"
#include "mlir/Interfaces/DataLayoutInterfaces.h"

#include "llvm/ADT/APFloat.h"
#include "llvm/ADT/APInt.h"
#include "llvm/ADT/APSInt.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/ScopeExit.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/TypeSwitch.h"
#include "llvm/Support/CheckedArithmetic.h"
#include "llvm/Support/Error.h"

#include <cmath>
#include <cstdint>
#include <numbers>
#include <optional>
#include <variant>

using namespace mlir;
using namespace qcc;
using namespace qcc::oq3;
using llvm::APFloat;
using llvm::APInt;

/// The deepest chain of const expressions that is evaluated.
static constexpr unsigned maxDepth = 256;

/// The rounding of OpenQASM's floats, and of `arith`.
static constexpr llvm::RoundingMode roundingMode = llvm::RoundingMode::NearestTiesToEven;

static APFloat convertFloat(APFloat value, const llvm::fltSemantics& semantics) {
  bool losesInfo = false;
  value.convert(semantics, roundingMode, &losesInfo);
  return value;
}

/// Applies `function` to `x` and `y` in double precision, and rounds the result to the precision of `x`.
static APFloat applyInDouble(function_ref<double(double, double)> function, const APFloat& x, const APFloat& y) {
  const auto toDouble = [](const APFloat& value) {
    return convertFloat(value, APFloat::IEEEdouble()).convertToDouble();
  };
  return convertFloat(APFloat(function(toDouble(x), toDouble(y))), x.getSemantics());
}

static APInt fromBool(bool value) { return APInt(1, value ? 1 : 0); }

/// `base ** exponent`, wrapping. A negative exponent gives the reciprocal truncated toward zero, as `math.ipowi` does.
/// Returns nullopt for zero to a negative power, a division by zero.
static std::optional<APInt> power(const APInt& base, const APInt& exponent, bool isSigned) {
  const unsigned width = base.getBitWidth();
  if (isSigned && exponent.isNegative()) {
    if (base.isZero()) {
      return std::nullopt;
    }
    if (base.isAllOnes() && exponent[0]) {
      return base;
    }
    return base.isOne() || base.isAllOnes() ? APInt(width, 1) : APInt::getZero(width);
  }
  // Square and multiply, from the highest bit of the exponent.
  APInt result(width, 1);
  for (unsigned i = exponent.getActiveBits(); i-- > 0;) {
    result *= result;
    if (exponent[i]) {
      result *= base;
    }
  }
  return result;
}

/// `a kind b` on integers, signed or unsigned. Both have one width, except for the distance of a shift, which shifts
/// the bits off the end. Returns nullopt for a division by zero.
static std::optional<APInt> applyIntBinary(BinaryKind kind, const APInt& a, const APInt& b, bool isSigned) {
  switch (kind) {
  case BinaryKind::Add:
    return a + b;
  case BinaryKind::Sub:
    return a - b;
  case BinaryKind::Mul:
    return a * b;
  case BinaryKind::Div:
  case BinaryKind::Mod:
    if (b.isZero()) {
      return std::nullopt;
    }
    if (kind == BinaryKind::Div) {
      return isSigned ? a.sdiv(b) : a.udiv(b);
    }
    return isSigned ? a.srem(b) : a.urem(b);
  case BinaryKind::Pow:
    return power(a, b, isSigned);
  case BinaryKind::And:
  case BinaryKind::LAnd:
    return a & b;
  case BinaryKind::Or:
  case BinaryKind::LOr:
    return a | b;
  case BinaryKind::Xor:
    return a ^ b;
  case BinaryKind::Shl:
    return a.shl(b);
  case BinaryKind::Shr:
    return isSigned ? a.ashr(b) : a.lshr(b);
  case BinaryKind::Eq:
    return fromBool(a == b);
  case BinaryKind::Ne:
    return fromBool(a != b);
  case BinaryKind::Lt:
    return fromBool(isSigned ? a.slt(b) : a.ult(b));
  case BinaryKind::Le:
    return fromBool(isSigned ? a.sle(b) : a.ule(b));
  case BinaryKind::Gt:
    return fromBool(isSigned ? a.sgt(b) : a.ugt(b));
  case BinaryKind::Ge:
    return fromBool(isSigned ? a.sge(b) : a.uge(b));
  }
  llvm_unreachable("unknown binary operator");
}

/// `a kind b` on floats of one width. Comparisons with a NaN are false, except for `!=`.
static ConstantValue applyFloatBinary(BinaryKind kind, const APFloat& a, const APFloat& b) {
  const APFloat::cmpResult order = a.compare(b);
  switch (kind) {
  case BinaryKind::Add:
    return a + b;
  case BinaryKind::Sub:
    return a - b;
  case BinaryKind::Mul:
    return a * b;
  case BinaryKind::Div:
    return a / b;
  case BinaryKind::Mod: {
    APFloat remainder = a;
    remainder.mod(b);
    return remainder;
  }
  case BinaryKind::Pow:
    return applyInDouble([](double x, double y) { return std::pow(x, y); }, a, b);
  case BinaryKind::Eq:
    return fromBool(order == APFloat::cmpEqual);
  case BinaryKind::Ne:
    return fromBool(order != APFloat::cmpEqual);
  case BinaryKind::Lt:
    return fromBool(order == APFloat::cmpLessThan);
  case BinaryKind::Le:
    return fromBool(order == APFloat::cmpLessThan || order == APFloat::cmpEqual);
  case BinaryKind::Gt:
    return fromBool(order == APFloat::cmpGreaterThan);
  case BinaryKind::Ge:
    return fromBool(order == APFloat::cmpGreaterThan || order == APFloat::cmpEqual);
  case BinaryKind::Shl:
  case BinaryKind::Shr:
  case BinaryKind::And:
  case BinaryKind::Or:
  case BinaryKind::Xor:
  case BinaryKind::LAnd:
  case BinaryKind::LOr:
    break;
  }
  llvm_unreachable("not an operator on floats");
}

/// `rotl(value, distance)`, or `rotr` unless `left`. The distance counts modulo the width, and
/// `rotl(a, n) == rotr(a, -n)`.
static APInt rotate(const APInt& value, APInt distance, bool isSignedDistance, bool left) {
  if (isSignedDistance && distance.isNegative()) {
    distance.negate();
    left = !left;
  }
  if (value.getBitWidth() == 0) {
    return value;
  }
  const auto amount = static_cast<unsigned>(distance.urem(value.getBitWidth()));
  return left ? value.rotl(amount) : value.rotr(amount);
}

namespace {

class ConstantEvaluator {
public:
  explicit ConstantEvaluator(function_ref<InFlightDiagnostic(Operation*)> emitError) : emitError(emitError) {}

  FailureOr<ConstantValue> evaluate(Value value) {
    // A subexpression that several operators share is evaluated once. Without this, the evaluation of shared
    // subexpressions (as CSE leaves them) is exponential.
    if (auto it = known.find(value); it != known.end()) {
      return it->second;
    }
    FailureOr<ConstantValue> result = evaluateUncached(value);
    if (succeeded(result)) {
      known.try_emplace(value, *result);
    }
    return result;
  }

  FailureOr<ConstantValue> evaluateUncached(Value value) {
    Operation* op = value.getDefiningOp();
    if (op == nullptr) {
      return fail(op, "not a constant expression");
    }
    if (isAngleLike(value.getType())) {
      return fail(op, "angles are not evaluated in constant expressions");
    }
    if (depth >= maxDepth) {
      return fail(op, "the constant expression is nested too deeply");
    }
    ++depth;
    const llvm::scope_exit restoreDepth([&] { --depth; });

    SmallVector<ConstantValue> operands;
    if (isa<UnaryOp, BinaryOp, CastOp, BuiltinCallOp>(op)) {
      for (Value operand : op->getOperands()) {
        FailureOr<ConstantValue> result = evaluate(operand);
        if (failed(result)) {
          return failure();
        }
        operands.push_back(*result);
      }
    }
    return TypeSwitch<Operation*, FailureOr<ConstantValue>>(op)
        .Case([&](ConstantOp constant) { return evaluateLiteral(constant); })
        .Case([&](MathConstantOp constant) -> FailureOr<ConstantValue> {
          double result = std::numbers::e;
          if (constant.getKind() == MathConstantKind::Pi) {
            result = std::numbers::pi;
          } else if (constant.getKind() == MathConstantKind::Tau) {
            result = 2 * std::numbers::pi;
          }
          return ConstantValue(convertFloat(APFloat(result), getSemantics(constant.getType(), constant)));
        })
        .Case([&](GetConstOp get) { return evaluateGetConst(get); })
        .Case([&](UnaryOp unary) -> FailureOr<ConstantValue> {
          if (const auto* real = std::get_if<APFloat>(&operands.front())) {
            return ConstantValue(llvm::neg(*real));
          }
          APInt result = std::get<APInt>(operands.front());
          if (unary.getKind() == UnaryKind::Neg) {
            result.negate();
          } else {
            result.flipAllBits();
          }
          return ConstantValue(result);
        })
        .Case([&](BinaryOp binary) {
          return applyBinary(binary, binary.getKind(), operands[0], operands[1],
                             isSignedIntLike(binary.getLhs().getType()));
        })
        .Case([&](CastOp cast) { return evaluateCast(cast, operands.front()); })
        .Case([&](BuiltinCallOp call) { return evaluateBuiltinCall(call, operands); })
        .Case([&](IndexOp index) { return evaluateIndex(index); })
        .Default([&](Operation* other) { return fail(other, "not a constant expression"); });
  }

  /// Evaluates the integer `value` as an `int64_t`, interpreting its bits as its type's signedness says.
  FailureOr<int64_t> evaluateInt(Value value) {
    FailureOr<ConstantValue> result = evaluate(value);
    if (failed(result)) {
      return failure();
    }
    const auto* integer = std::get_if<APInt>(&*result);
    if (integer == nullptr) {
      return fail(value.getDefiningOp(), "not an integer constant expression");
    }
    const bool isSigned = isSignedIntLike(value.getType());
    if (isSigned ? integer->getSignificantBits() > 64 : integer->getActiveBits() > 63) {
      return fail(value.getDefiningOp(), "the value does not fit into 64 bits");
    }
    return isSigned ? integer->getSExtValue() : static_cast<int64_t>(integer->getZExtValue());
  }

  FailureOr<int64_t> evaluateSelectionSize(Value index, int64_t size) {
    if (auto range = dyn_cast_or_null<RangeOp>(index.getDefiningOp())) {
      FailureOr<RangeSelection> selection = evaluateRangeSelection(range, size);
      if (failed(selection)) {
        return failure();
      }
      return selection->count;
    }
    FailureOr<SmallVector<int64_t>> positions = evaluateSelection(index, size);
    if (failed(positions)) {
      return failure();
    }
    return static_cast<int64_t>(positions->size());
  }

  FailureOr<SmallVector<int64_t>> evaluateSelection(Value index, int64_t size) {
    SmallVector<int64_t> positions;
    auto addPosition = [&](Operation* op, int64_t position) -> LogicalResult {
      if (position < -size || position >= size) {
        return fail(op, "index " + Twine(position) + " is out of range for size " + Twine(size));
      }
      positions.push_back(position < 0 ? position + size : position);
      return success();
    };

    Operation* op = index.getDefiningOp();
    if (auto range = dyn_cast_or_null<RangeOp>(op)) {
      return evaluateRange(range, size);
    }
    if (auto set = dyn_cast_or_null<SetOp>(op)) {
      for (Value element : set.getElements()) {
        FailureOr<int64_t> position = evaluateInt(element);
        if (failed(position) || failed(addPosition(set, *position))) {
          return failure();
        }
      }
      return positions;
    }
    FailureOr<int64_t> position = evaluateInt(index);
    if (failed(position) || failed(addPosition(op, *position))) {
      return failure();
    }
    return positions;
  }

private:
  LogicalResult fail(Operation* op, const Twine& message) {
    if (emitError && (op != nullptr)) {
      emitError(op) << message;
    }
    return failure();
  }

  /// The width of the `APInt` or `APFloat` that holds a value of `type`. `anchor` locates the data layout, which gives
  /// the width of the native types.
  unsigned getWidth(Type type, Operation* anchor) {
    if (isBoolType(type) || isa<BitType>(type)) {
      return 1;
    }
    if (auto bits = dyn_cast<BitsType>(type)) {
      return static_cast<unsigned>(bits.getSize());
    }
    if (isa<NativeIntType, NativeUIntType, NativeFloatType>(type)) {
      if (!dataLayout) {
        dataLayout.emplace(DataLayout::closest(anchor));
      }
      return static_cast<unsigned>(dataLayout->getTypeSizeInBits(type).getFixedValue());
    }
    return type.getIntOrFloatBitWidth();
  }

  const llvm::fltSemantics& getSemantics(Type type, Operation* anchor) {
    if (auto floatType = dyn_cast<FloatType>(type)) {
      return floatType.getFloatSemantics();
    }
    return getFloatTypeOfWidth(type.getContext(), getWidth(type, anchor)).getFloatSemantics();
  }

  /// The positions that a range selects: `count` positions from `first` on, `step` apart.
  struct RangeSelection {
    int64_t first;
    int64_t step;
    int64_t count;
  };

  /// Evaluates the positions that `range` selects from `size` elements, without listing them, so that a slice of a
  /// huge register costs nothing.
  FailureOr<RangeSelection> evaluateRangeSelection(RangeOp range, int64_t size) {
    int64_t step = 1;
    if (range.getStep()) {
      FailureOr<int64_t> value = evaluateInt(range.getStep());
      if (failed(value)) {
        return failure();
      }
      step = *value;
    }
    if (step == 0) {
      return fail(range, "the step of a range must not be zero");
    }
    // A negative bound counts from the end. The defaults select everything in the direction of the step.
    auto bound = [&](Value part, int64_t fallback) -> FailureOr<int64_t> {
      if (!part) {
        return fallback;
      }
      FailureOr<int64_t> value = evaluateInt(part);
      if (failed(value)) {
        return failure();
      }
      return *value < 0 ? *value + size : *value;
    };
    FailureOr<int64_t> start = bound(range.getStart(), step > 0 ? 0 : size - 1);
    FailureOr<int64_t> stop = bound(range.getStop(), step > 0 ? size - 1 : 0);
    if (failed(start) || failed(stop)) {
      return failure();
    }

    // The positions run from `start` towards `stop`, which they do not pass. In 128 bits, nothing overflows. The
    // positions are within range if the first and the last one are; otherwise the diagnostic names the first one
    // out of range.
    const __int128 first = *start;
    const __int128 distance = step > 0 ? __int128{*stop} - first : first - __int128{*stop};
    const __int128 stride = step > 0 ? __int128{step} : -__int128{step};
    if (distance < 0) {
      return fail(range, "the range selects no element");
    }
    const __int128 last = step > 0 ? first + (distance / stride * stride) : first - (distance / stride * stride);
    auto outOfRange = [&](__int128 position) {
      return fail(range, "index " + Twine(static_cast<int64_t>(position)) + " is out of range for size " + Twine(size));
    };
    if (first < 0 || first >= size) {
      return outOfRange(first);
    }
    if (last >= size) {
      return outOfRange(first + ((((size - 1 - first) / stride) + 1) * stride));
    }
    if (last < 0) {
      return outOfRange(first - (((first / stride) + 1) * stride));
    }
    return RangeSelection{.first = *start, .step = step, .count = static_cast<int64_t>((distance / stride) + 1)};
  }

  FailureOr<SmallVector<int64_t>> evaluateRange(RangeOp range, int64_t size) {
    FailureOr<RangeSelection> selection = evaluateRangeSelection(range, size);
    if (failed(selection)) {
      return failure();
    }
    SmallVector<int64_t> positions;
    positions.reserve(selection->count);
    for (int64_t i = 0; i < selection->count; ++i) {
      positions.push_back(selection->first + (i * selection->step));
    }
    return positions;
  }

  FailureOr<ConstantValue> evaluateLiteral(ConstantOp constant) {
    const TypedAttr attribute = constant.getValue();
    if (auto literal = dyn_cast<IntLiteralAttr>(attribute)) {
      // A literal is not negative, so it has to fit beside the sign bit of `int`.
      const unsigned width = getWidth(constant.getType(), constant);
      if (literal.getValue().getActiveBits() >= width) {
        return fail(constant, "the integer literal does not fit into the " + Twine(width) + " bits of 'int'");
      }
      return ConstantValue(literal.getValue().zextOrTrunc(width));
    }
    if (auto literal = dyn_cast<FloatLiteralAttr>(attribute)) {
      APFloat value(getSemantics(constant.getType(), constant));
      // The attribute's verifier checked that the text parses.
      if ((llvm::cantFail(value.convertFromString(literal.getText(), roundingMode)) & APFloat::opOverflow) != 0) {
        return fail(constant,
                    "the floating-point literal does not fit into '" + describeType(constant.getType()) + "'");
      }
      return ConstantValue(value);
    }
    if (auto literal = dyn_cast<BitstringAttr>(attribute)) {
      return ConstantValue(literal.getValue());
    }
    if (auto literal = dyn_cast<IntegerAttr>(attribute)) {
      return ConstantValue(literal.getValue());
    }
    if (auto literal = dyn_cast<FloatAttr>(attribute)) {
      return ConstantValue(literal.getValue());
    }
    return fail(constant, "not a constant expression");
  }

  FailureOr<ConstantValue> evaluateGetConst(GetConstOp get) {
    auto constant = dyn_cast_or_null<ConstOp>(SymbolTable::lookupNearestSymbolFrom(get, get.getConstantAttr()));
    if (!constant || constant.getBody().empty()) {
      return fail(get, "refers to no global constant");
    }
    auto yield = dyn_cast<YieldOp>(constant.getBody().front().getTerminator());
    if (!yield) {
      return fail(get, "refers to a global constant without a value");
    }
    return evaluate(yield.getValue());
  }

  /// `lhs kind rhs` on the values of a binary operator or a built-in function. `isSigned` is the signedness of an
  /// integer `lhs`.
  FailureOr<ConstantValue> applyBinary(Operation* op, BinaryKind kind, const ConstantValue& lhs,
                                       const ConstantValue& rhs, bool isSigned) {
    if (const auto* real = std::get_if<APFloat>(&lhs)) {
      return applyFloatBinary(kind, *real, std::get<APFloat>(rhs));
    }
    std::optional<APInt> result = applyIntBinary(kind, std::get<APInt>(lhs), std::get<APInt>(rhs), isSigned);
    if (!result) {
      return fail(op, "division by zero in a constant expression");
    }
    return ConstantValue(*result);
  }

  FailureOr<ConstantValue> evaluateCast(CastOp cast, const ConstantValue& input) {
    const Type to = cast.getType();
    if (const auto* real = std::get_if<APFloat>(&input)) {
      if (isFloatLike(to)) {
        return ConstantValue(convertFloat(*real, getSemantics(to, cast)));
      }
      if (isBoolType(to)) {
        return ConstantValue(fromBool(!real->isZero()));
      }
      // To an integer, discarding the fraction.
      llvm::APSInt result(getWidth(to, cast), /*isUnsigned=*/!isSignedIntLike(to));
      bool isExact = false;
      if ((real->convertToInteger(result, llvm::RoundingMode::TowardZero, &isExact) & APFloat::opInvalidOp) != 0) {
        return fail(cast, "the value does not fit into '" + describeType(to) + "'");
      }
      // NOLINTNEXTLINE(cppcoreguidelines-slicing): the signedness that `APSInt` adds is the type's.
      return ConstantValue(APInt(result));
    }
    const auto& value = std::get<APInt>(input);
    const bool isSigned = isSignedIntLike(cast.getInput().getType());
    if (isFloatLike(to)) {
      APFloat result(getSemantics(to, cast));
      result.convertFromAPInt(value, isSigned, roundingMode);
      return ConstantValue(result);
    }
    if (isBoolType(to) || isa<BitType>(to)) {
      return ConstantValue(fromBool(!value.isZero()));
    }
    // Between integers and bit registers: the bits are extended as the signedness of the source says (a bit register
    // with zeros), or truncated.
    const unsigned width = getWidth(to, cast);
    return ConstantValue(isSigned && !isa<BitsType>(to) ? value.sextOrTrunc(width) : value.zextOrTrunc(width));
  }

  FailureOr<ConstantValue> evaluateBuiltinCall(BuiltinCallOp call, ArrayRef<ConstantValue> args) {
    const bool isSigned = isSignedIntLike(call.getArgs().front().getType());
    double (*function)(double) = nullptr;
    switch (call.getFunction()) {
    case BuiltinFunction::Mod:
      return applyBinary(call, BinaryKind::Mod, args[0], args[1], isSigned);
    case BuiltinFunction::Pow:
      return applyBinary(call, BinaryKind::Pow, args[0], args[1], isSigned);
    case BuiltinFunction::Popcount:
      return ConstantValue(APInt(getWidth(call.getType(), call), std::get<APInt>(args[0]).popcount()));
    case BuiltinFunction::Rotl:
    case BuiltinFunction::Rotr:
      return ConstantValue(rotate(std::get<APInt>(args[0]), std::get<APInt>(args[1]),
                                  isSignedIntLike(call.getArgs()[1].getType()),
                                  call.getFunction() == BuiltinFunction::Rotl));
    case BuiltinFunction::Ceiling:
    case BuiltinFunction::Floor: {
      APFloat result = std::get<APFloat>(args[0]);
      result.roundToIntegral(call.getFunction() == BuiltinFunction::Ceiling ? llvm::RoundingMode::TowardPositive
                                                                            : llvm::RoundingMode::TowardNegative);
      return ConstantValue(result);
    }
    case BuiltinFunction::Arccos:
      function = std::acos;
      break;
    case BuiltinFunction::Arcsin:
      function = std::asin;
      break;
    case BuiltinFunction::Arctan:
      function = std::atan;
      break;
    case BuiltinFunction::Cos:
      function = std::cos;
      break;
    case BuiltinFunction::Exp:
      function = std::exp;
      break;
    case BuiltinFunction::Log:
      function = std::log;
      break;
    case BuiltinFunction::Sin:
      function = std::sin;
      break;
    case BuiltinFunction::Sqrt:
      function = std::sqrt;
      break;
    case BuiltinFunction::Tan:
      function = std::tan;
      break;
    }
    const auto& x = std::get<APFloat>(args[0]);
    return ConstantValue(applyInDouble([&](double value, double) { return function(value); }, x, x));
  }

  FailureOr<ConstantValue> evaluateIndex(IndexOp index) {
    FailureOr<ConstantValue> value = evaluate(index.getValue());
    if (failed(value)) {
      return failure();
    }
    const auto& bits = std::get<APInt>(*value);
    FailureOr<SmallVector<int64_t>> positions = evaluateSelection(index.getIndex(), bits.getBitWidth());
    if (failed(positions)) {
      return failure();
    }
    APInt result(static_cast<unsigned>(positions->size()), 0);
    for (auto [i, position] : llvm::enumerate(*positions)) {
      result.setBitVal(static_cast<unsigned>(i), bits[static_cast<unsigned>(position)]);
    }
    return ConstantValue(result);
  }

  function_ref<InFlightDiagnostic(Operation*)> emitError;
  /// The values evaluated so far.
  llvm::DenseMap<Value, ConstantValue> known;
  unsigned depth = 0;
  std::optional<DataLayout> dataLayout;
};

} // namespace

/// `isConstExpression`, with the answers for the values seen so far in `known`, so that a subexpression shared by
/// several operators is visited once.
static bool isConstExpressionCached(Value value, llvm::DenseMap<Value, bool>& known) {
  if (auto it = known.find(value); it != known.end()) {
    return it->second;
  }
  Operation* op = value.getDefiningOp();
  bool result = false;
  if (isa_and_nonnull<ConstantOp, MathConstantOp, GetConstOp>(op)) {
    result = true;
  } else if (isa_and_nonnull<UnaryOp, BinaryOp, CastOp, BuiltinCallOp, IndexOp, RangeOp, SetOp>(op)) {
    result = llvm::all_of(op->getOperands(), [&](Value operand) { return isConstExpressionCached(operand, known); });
  }
  known[value] = result;
  return result;
}

bool qcc::oq3::isConstExpression(Value value) {
  llvm::DenseMap<Value, bool> known;
  return isConstExpressionCached(value, known);
}

FailureOr<ConstantValue> qcc::oq3::evaluateConstant(Value value,
                                                    function_ref<InFlightDiagnostic(Operation*)> emitError) {
  return ConstantEvaluator(emitError).evaluate(value);
}

FailureOr<int64_t> qcc::oq3::evaluateConstantInt(Value value, function_ref<InFlightDiagnostic(Operation*)> emitError) {
  return ConstantEvaluator(emitError).evaluateInt(value);
}

FailureOr<SmallVector<int64_t>> qcc::oq3::evaluateSelection(Value index, int64_t size,
                                                            function_ref<InFlightDiagnostic(Operation*)> emitError) {
  return ConstantEvaluator(emitError).evaluateSelection(index, size);
}

FailureOr<int64_t> qcc::oq3::evaluateSelectionSize(Value index, int64_t size,
                                                   function_ref<InFlightDiagnostic(Operation*)> emitError) {
  return ConstantEvaluator(emitError).evaluateSelectionSize(index, size);
}
