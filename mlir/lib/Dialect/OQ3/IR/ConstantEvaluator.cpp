// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Dialect/OQ3/IR/OQ3.h"

#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/Operation.h"
#include "mlir/IR/Value.h"

#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/Twine.h"
#include "llvm/ADT/TypeSwitch.h"
#include "llvm/Support/CheckedArithmetic.h"

#include <cstdint>
#include <numbers>
#include <optional>
#include <variant>

using namespace mlir;
using namespace qcc;
using namespace qcc::oq3;

namespace {

/// Evaluates const expressions over `oq3` operations.
class ConstantEvaluator {
public:
  explicit ConstantEvaluator(function_ref<InFlightDiagnostic(Operation*)> emitError) : emitError(emitError) {}

  FailureOr<ConstantValue> evaluate(Value value) {
    Operation* op = value.getDefiningOp();
    if (op == nullptr) {
      return fail(nullptr, "not a constant expression");
    }
    return TypeSwitch<Operation*, FailureOr<ConstantValue>>(op)
        .Case([&](ConstantOp constant) { return evaluateLiteral(constant); })
        .Case([&](MathConstantOp constant) { return evaluateMathConstant(constant); })
        .Case([&](UnaryOp unary) { return evaluateUnary(unary); })
        .Case([&](BinaryOp binary) { return evaluateBinary(binary); })
        .Case([&](CastOp cast) { return evaluateCast(cast); })
        .Default([&](Operation* other) { return fail(other, "not a constant expression"); });
  }

  FailureOr<int64_t> evaluateInt(Value value) {
    FailureOr<ConstantValue> result = evaluate(value);
    if (failed(result)) {
      return failure();
    }
    if (!std::holds_alternative<int64_t>(*result)) {
      return fail(value.getDefiningOp(), "not an integer constant expression");
    }
    return std::get<int64_t>(*result);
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
  FailureOr<SmallVector<int64_t>> evaluateRange(RangeOp range, int64_t size) {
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

    SmallVector<int64_t> positions;
    const int64_t first = *start;
    for (std::optional<int64_t> position = first; position && (step > 0 ? *position <= *stop : *position >= *stop);
         position = llvm::checkedAdd(*position, step)) {
      if (*position < 0 || *position >= size) {
        return fail(range, "index " + Twine(*position) + " is out of range for size " + Twine(size));
      }
      positions.push_back(*position);
    }
    if (positions.empty()) {
      return fail(range, "the range selects no element");
    }
    return positions;
  }

  LogicalResult fail(Operation* op, const Twine& message) {
    if (emitError && (op != nullptr)) {
      emitError(op) << message;
    }
    return failure();
  }

  FailureOr<ConstantValue> evaluateLiteral(ConstantOp constant) {
    if (auto literal = dyn_cast<IntLiteralAttr>(constant.getValue())) {
      const APInt& value = literal.getValue();
      if (value.getActiveBits() > 63) {
        return fail(constant, "integer literal is too large for a constant expression");
      }
      return ConstantValue(static_cast<int64_t>(value.getZExtValue()));
    }
    if (auto literal = dyn_cast<FloatLiteralAttr>(constant.getValue())) {
      double value = 0.0;
      if (literal.getText().getAsDouble(value, /*AllowInexact=*/true)) {
        return fail(constant, "invalid floating-point literal");
      }
      return ConstantValue(value);
    }
    return fail(constant, "not a numeric constant");
  }

  static FailureOr<ConstantValue> evaluateMathConstant(MathConstantOp constant) {
    switch (constant.getKind()) {
    case MathConstantKind::Pi:
      return ConstantValue(std::numbers::pi);
    case MathConstantKind::Tau:
      return ConstantValue(2 * std::numbers::pi);
    case MathConstantKind::Euler:
      return ConstantValue(std::numbers::e);
    }
    llvm_unreachable("unknown math constant");
  }

  static double toDouble(const ConstantValue& value) {
    return std::visit([](auto number) { return static_cast<double>(number); }, value);
  }

  FailureOr<ConstantValue> evaluateUnary(UnaryOp unary) {
    FailureOr<ConstantValue> operand = evaluate(unary.getOperand());
    if (failed(operand)) {
      return failure();
    }
    if (unary.getKind() != UnaryKind::Neg) {
      return fail(unary, "not a numeric constant expression");
    }
    if (!std::holds_alternative<int64_t>(*operand)) {
      return ConstantValue(-std::get<double>(*operand));
    }
    const std::optional<int64_t> negated = llvm::checkedSub(int64_t{0}, std::get<int64_t>(*operand));
    if (!negated) {
      return fail(unary, "overflow in a constant expression");
    }
    return ConstantValue(*negated);
  }

  FailureOr<ConstantValue> evaluateBinary(BinaryOp binary) {
    if (!isa<NativeIntType, NativeFloatType>(binary.getType())) {
      return fail(binary, "not a numeric constant expression");
    }
    FailureOr<ConstantValue> lhs = evaluate(binary.getLhs());
    FailureOr<ConstantValue> rhs = evaluate(binary.getRhs());
    if (failed(lhs) || failed(rhs)) {
      return failure();
    }

    if (std::holds_alternative<int64_t>(*lhs) && std::holds_alternative<int64_t>(*rhs)) {
      const int64_t a = std::get<int64_t>(*lhs);
      const int64_t b = std::get<int64_t>(*rhs);
      std::optional<int64_t> result;
      switch (binary.getKind()) {
      case BinaryKind::Add:
        result = llvm::checkedAdd(a, b);
        break;
      case BinaryKind::Sub:
        result = llvm::checkedSub(a, b);
        break;
      case BinaryKind::Mul:
        result = llvm::checkedMul(a, b);
        break;
      case BinaryKind::Div:
        if (b == 0) {
          return fail(binary, "division by zero in a constant expression");
        }
        if (a == INT64_MIN && b == -1) {
          break;
        }
        result = a / b;
        break;
      default:
        return fail(binary, "operator is not supported in a constant expression");
      }
      if (!result) {
        return fail(binary, "overflow in a constant expression");
      }
      return ConstantValue(*result);
    }

    // Operands of a float operation are floats (the importer casts them).
    const double a = toDouble(*lhs);
    const double b = toDouble(*rhs);
    switch (binary.getKind()) {
    case BinaryKind::Add:
      return ConstantValue(a + b);
    case BinaryKind::Sub:
      return ConstantValue(a - b);
    case BinaryKind::Mul:
      return ConstantValue(a * b);
    case BinaryKind::Div:
      return ConstantValue(a / b);
    default:
      return fail(binary, "operator is not supported in a constant expression");
    }
  }

  FailureOr<ConstantValue> evaluateCast(CastOp cast) {
    FailureOr<ConstantValue> input = evaluate(cast.getInput());
    if (failed(input)) {
      return failure();
    }
    if (isa<NativeFloatType>(cast.getType()) && std::holds_alternative<int64_t>(*input)) {
      return ConstantValue(static_cast<double>(std::get<int64_t>(*input)));
    }
    return fail(cast, "not a numeric constant expression");
  }

  function_ref<InFlightDiagnostic(Operation*)> emitError;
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
  FailureOr<ConstantValue> result = evaluateConstant(value, emitError);
  if (failed(result)) {
    return failure();
  }
  if (!std::holds_alternative<int64_t>(*result)) {
    if (emitError && (value.getDefiningOp() != nullptr)) {
      emitError(value.getDefiningOp()) << "not an integer constant expression";
    }
    return failure();
  }
  return std::get<int64_t>(*result);
}

FailureOr<SmallVector<int64_t>> qcc::oq3::evaluateSelection(Value index, int64_t size,
                                                            function_ref<InFlightDiagnostic(Operation*)> emitError) {
  return ConstantEvaluator(emitError).evaluateSelection(index, size);
}
