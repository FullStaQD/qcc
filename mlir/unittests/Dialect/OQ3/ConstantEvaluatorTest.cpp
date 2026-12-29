// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Dialect/OQ3/IR/OQ3.h"
#include "qcc/Dialect/Qcc/IR/Qcc.h"

#include "gmock/gmock.h"
#include "gtest/gtest.h"

#include "mlir/Dialect/DLTI/DLTI.h"
#include "mlir/Dialect/Func/IR/FuncOps.h"
#include "mlir/IR/BuiltinOps.h"
#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/MLIRContext.h"
#include "mlir/IR/OwningOpRef.h"
#include "mlir/IR/Value.h"
#include "mlir/Parser/Parser.h"

#include "llvm/ADT/APFloat.h"
#include "llvm/ADT/APInt.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/Support/raw_ostream.h"

#include <cmath>
#include <cstdint>
#include <limits>
#include <numbers>
#include <optional>
#include <ostream>
#include <string>
#include <variant>

using namespace mlir;
using namespace qcc;
using namespace qcc::oq3;

namespace {

/// What an evaluation gave: the value as an integer (interpreted as its type's signedness says) or a double, or the
/// diagnostics that it emitted.
struct Outcome {
  std::optional<std::variant<int64_t, double>> value;
  std::string diagnostics;
};

/// Prints `outcome` in failure messages. gtest finds this by ADL, so it keeps gtest's name.
// NOLINTNEXTLINE(readability-identifier-naming,llvm-prefer-static-over-anonymous-namespace): ADL needs the namespace.
void PrintTo(const Outcome& outcome, std::ostream* os) {
  if (!outcome.value) {
    *os << "failure with diagnostics \"" << outcome.diagnostics << "\"";
  } else if (const auto* integer = std::get_if<int64_t>(&*outcome.value)) {
    *os << "integer " << *integer;
  } else {
    *os << "float " << std::get<double>(*outcome.value);
  }
}

// NOLINTBEGIN(readability-identifier-naming,cppcoreguidelines-avoid-const-or-ref-data-members): gtest's MATCHER macros
// generate these names and const members.
/// The outcome is the integer `expected` (which also stands for `bool`).
MATCHER_P(IsInt, expected, "") {
  return arg.value && std::holds_alternative<int64_t>(*arg.value) && std::get<int64_t>(*arg.value) == expected;
}

/// The outcome is a float within `1e-12` of `expected`.
MATCHER_P(IsFloat, expected, "") {
  return arg.value && std::holds_alternative<double>(*arg.value) &&
         std::abs(std::get<double>(*arg.value) - expected) < 1e-12;
}

/// The outcome is a failure, without regard to the diagnostics.
MATCHER(IsFailure, "") { return !arg.value; }

/// The outcome is a failure, and a diagnostic contains `message`.
MATCHER_P(FailsWith, message, "") { return !arg.value && llvm::StringRef(arg.diagnostics).contains(message); }
// NOLINTEND(readability-identifier-naming,cppcoreguidelines-avoid-const-or-ref-data-members)

/// Parses MLIR, and evaluates the const expressions in it.
class ConstantEvaluatorTest : public testing::Test {
protected:
  ConstantEvaluatorTest() { context.loadDialect<OQ3Dialect, QccDialect, func::FuncDialect, DLTIDialect>(); }

  /// Evaluates `%result`, which `body` defines with ops of the `oq3` dialect, as the initializer of a global constant
  /// of type `type`. `moduleAttributes` are added to the attributes of the module, such as a `dlti.dl_spec`.
  Outcome evaluate(llvm::StringRef body, llvm::StringRef type = "!oq3.int", llvm::StringRef moduleAttributes = "") {
    return evaluateGlobal(wrapInConstant(body, type, moduleAttributes), "result");
  }

  /// Evaluates `%result` like `evaluate` does, with `evaluateConstantInt`.
  FailureOr<int64_t> evaluateAsInt(llvm::StringRef body, llvm::StringRef type) {
    return evaluateConstantInt(parse(wrapInConstant(body, type, ""), "result"));
  }

  /// Evaluates the initializer of the global constant `symbol` in the module `source`, or the result of the function
  /// `symbol`.
  Outcome evaluateGlobal(llvm::StringRef source, llvm::StringRef symbol) {
    Value value = parse(source, symbol);
    Outcome outcome;
    llvm::raw_string_ostream diagnostics(outcome.diagnostics);
    ScopedDiagnosticHandler handler(&context, [&](Diagnostic& diagnostic) {
      diagnostics << diagnostic << "\n";
      return success();
    });
    FailureOr<ConstantValue> result = evaluateConstant(value, [](Operation* op) { return op->emitError(); });
    if (failed(result)) {
      return outcome;
    }
    if (const auto* integer = std::get_if<llvm::APInt>(&*result)) {
      outcome.value =
          isSignedIntLike(value.getType()) ? integer->getSExtValue() : static_cast<int64_t>(integer->getZExtValue());
    } else {
      llvm::APFloat real = std::get<llvm::APFloat>(*result);
      bool losesInfo = false;
      real.convert(llvm::APFloat::IEEEdouble(), llvm::RoundingMode::NearestTiesToEven, &losesInfo);
      outcome.value = real.convertToDouble();
    }
    return outcome;
  }

  /// Evaluates the positions that the index `%result` selects from `size` elements. `body` defines it as an integer,
  /// range or set.
  FailureOr<llvm::SmallVector<int64_t>> select(llvm::StringRef body, llvm::StringRef type, int64_t size) {
    return evaluateSelection(parse(wrapInFunction(body, type), "f"), size);
  }

  /// Counts the positions that the index `%result` selects from `size` elements, like `select`.
  FailureOr<int64_t> countSelection(llvm::StringRef body, llvm::StringRef type, int64_t size) {
    return evaluateSelectionSize(parse(wrapInFunction(body, type), "f"), size);
  }

private:
  /// A module with the function `@f`, whose body `body` defines the result `%result` of type `type`.
  static std::string wrapInFunction(llvm::StringRef body, llvm::StringRef type) {
    std::string source;
    llvm::raw_string_ostream(source) << "module {\n  func.func @f() -> " << type << " {\n"
                                     << body << "\n  return %result : " << type << "\n  }\n}\n";
    return source;
  }

  /// A module with the global constant `@result` of type `type`, whose initializer `body` defines `%result`.
  static std::string wrapInConstant(llvm::StringRef body, llvm::StringRef type, llvm::StringRef moduleAttributes) {
    std::string source;
    llvm::raw_string_ostream(source) << "module attributes {" << moduleAttributes << "} {\n"
                                     << "  oq3.const @result : " << type << " {\n"
                                     << body << "\n  oq3.yield %result : " << type << "\n  }\n}\n";
    return source;
  }

  /// Parses `source` and returns the value that the global constant `symbol` yields, or that the function `symbol`
  /// returns.
  Value parse(llvm::StringRef source, llvm::StringRef symbol) {
    module = parseSourceString<ModuleOp>(source, &context);
    EXPECT_TRUE(module) << "the test's MLIR does not parse:\n" << source;
    if (auto function = module->lookupSymbol<func::FuncOp>(symbol)) {
      return function.getBody().front().getTerminator()->getOperand(0);
    }
    auto constant = module->lookupSymbol<ConstOp>(symbol);
    EXPECT_TRUE(constant) << "no global constant or function @" << symbol.str();
    auto yield = cast<YieldOp>(constant.getBody().front().getTerminator());
    return yield.getValue();
  }

  MLIRContext context;
  OwningOpRef<ModuleOp> module;
};

} // namespace

//===----------------------------------------------------------------------===//
// Literals and operators
//===----------------------------------------------------------------------===//

TEST_F(ConstantEvaluatorTest, IntegerArithmetic) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.int<6> : !oq3.int
    %b = oq3.constant #oq3.int<7> : !oq3.int
    %result = oq3.binary mul %a, %b : !oq3.int
  )"),
              IsInt(42));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.int<7> : !oq3.int
    %b = oq3.constant #oq3.int<2> : !oq3.int
    %result = oq3.binary div %a, %b : !oq3.int
  )"),
              IsInt(3));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.int<3> : !oq3.int
    %b = oq3.constant #oq3.int<4> : !oq3.int
    %result = oq3.binary pow %a, %b : !oq3.int
  )"),
              IsInt(81));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.int<5> : !oq3.int
    %result = oq3.unary neg %a : !oq3.int
  )"),
              IsInt(-5));
}

TEST_F(ConstantEvaluatorTest, IntegerPowers) {
  const auto power = [this](int base, int exponent) {
    return evaluate("%base = oq3.constant " + std::to_string(base) + " : si64\n" + "%exponent = oq3.constant " +
                        std::to_string(exponent) + " : si64\n" + "%result = oq3.binary pow %base, %exponent : si64",
                    "si64");
  };
  EXPECT_THAT(power(2, 10), IsInt(1024));
  EXPECT_THAT(power(5, 0), IsInt(1));
  EXPECT_THAT(power(0, 0), IsInt(1));
  EXPECT_THAT(power(0, 5), IsInt(0));
  EXPECT_THAT(power(1, 1000000), IsInt(1));
  // As at run time, the power wraps, and a negative exponent gives the reciprocal truncated toward zero.
  EXPECT_THAT(power(2, 63), IsInt(std::numeric_limits<int64_t>::min()));
  EXPECT_THAT(power(2, -1), IsInt(0));
  EXPECT_THAT(power(-1, -3), IsInt(-1));
  EXPECT_THAT(power(0, -1), FailsWith("division by zero"));
  EXPECT_THAT(power(2, 64), IsInt(0));
}

TEST_F(ConstantEvaluatorTest, FloatArithmetic) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.float<"1.5"> : !oq3.float
    %b = oq3.constant #oq3.float<"0.25"> : !oq3.float
    %result = oq3.binary add %a, %b : !oq3.float
  )",
                       "!oq3.float"),
              IsFloat(1.75));
}

TEST_F(ConstantEvaluatorTest, MathConstants) {
  EXPECT_THAT(evaluate("%result = oq3.math_constant pi : !oq3.float", "!oq3.float"), IsFloat(std::numbers::pi));
  EXPECT_THAT(evaluate("%result = oq3.math_constant tau : !oq3.float", "!oq3.float"), IsFloat(2 * std::numbers::pi));
}

TEST_F(ConstantEvaluatorTest, BuiltinFunctions) {
  EXPECT_THAT(evaluate(R"(
    %x = oq3.constant #oq3.float<"0.0"> : !oq3.float
    %result = oq3.builtin_call cos(%x : !oq3.float) : !oq3.float
  )",
                       "!oq3.float"),
              IsFloat(1.0));
}

TEST_F(ConstantEvaluatorTest, Comparisons) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.int<1> : !oq3.int
    %b = oq3.constant #oq3.int<2> : !oq3.int
    %result = oq3.binary lt %a, %b : (!oq3.int, !oq3.int) -> i1
  )",
                       "i1"),
              IsInt(1));
}

//===----------------------------------------------------------------------===//
// Floats
//===----------------------------------------------------------------------===//

TEST_F(ConstantEvaluatorTest, FloatLiterals) {
  EXPECT_THAT(evaluate(R"(%result = oq3.constant #oq3.float<"1.5e3"> : !oq3.float)", "!oq3.float"), IsFloat(1500.0));
  EXPECT_THAT(evaluate(R"(%result = oq3.constant #oq3.float<"-0.125"> : !oq3.float)", "!oq3.float"), IsFloat(-0.125));
  EXPECT_THAT(evaluate("%result = oq3.constant 1.5 : f32", "f32"), IsFloat(1.5));
  EXPECT_THAT(evaluate("%result = oq3.constant 2.25 : f64", "f64"), IsFloat(2.25));
}

TEST_F(ConstantEvaluatorTest, FloatOperators) {
  const auto binary = [this](llvm::StringRef kind, llvm::StringRef a, llvm::StringRef b) {
    return evaluate(("%a = oq3.constant #oq3.float<\"" + a + "\"> : !oq3.float\n" + "%b = oq3.constant #oq3.float<\"" +
                     b + "\"> : !oq3.float\n" + "%result = oq3.binary " + kind + " %a, %b : !oq3.float")
                        .str(),
                    "!oq3.float");
  };
  EXPECT_THAT(binary("sub", "1.5", "0.25"), IsFloat(1.25));
  EXPECT_THAT(binary("mul", "1.5", "4.0"), IsFloat(6.0));
  EXPECT_THAT(binary("div", "1.0", "4.0"), IsFloat(0.25));
  EXPECT_THAT(binary("pow", "2.0", "0.5"), IsFloat(std::sqrt(2.0)));
  EXPECT_THAT(binary("pow", "2.0", "-1.0"), IsFloat(0.5));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.float<"2.5"> : !oq3.float
    %result = oq3.unary neg %a : !oq3.float
  )",
                       "!oq3.float"),
              IsFloat(-2.5));
}

TEST_F(ConstantEvaluatorTest, FloatDivisionByZeroIsNotAnError) {
  const Outcome outcome = evaluate(R"(
    %a = oq3.constant #oq3.float<"1.0"> : !oq3.float
    %zero = oq3.constant #oq3.float<"0.0"> : !oq3.float
    %result = oq3.binary div %a, %zero : !oq3.float
  )",
                                   "!oq3.float");
  ASSERT_TRUE(outcome.value);
  ASSERT_TRUE(std::holds_alternative<double>(*outcome.value));
  EXPECT_TRUE(std::isinf(std::get<double>(*outcome.value)));
}

TEST_F(ConstantEvaluatorTest, FloatComparisons) {
  const auto compare = [this](llvm::StringRef kind, llvm::StringRef a, llvm::StringRef b) {
    return evaluate(("%a = oq3.constant #oq3.float<\"" + a + "\"> : !oq3.float\n" + "%b = oq3.constant #oq3.float<\"" +
                     b + "\"> : !oq3.float\n" + "%result = oq3.binary " + kind +
                     " %a, %b : (!oq3.float, !oq3.float) -> i1")
                        .str(),
                    "i1");
  };
  EXPECT_THAT(compare("lt", "1.0", "1.5"), IsInt(1));
  EXPECT_THAT(compare("lt", "1.5", "1.5"), IsInt(0));
  EXPECT_THAT(compare("le", "1.5", "1.5"), IsInt(1));
  EXPECT_THAT(compare("gt", "2.0", "1.5"), IsInt(1));
  EXPECT_THAT(compare("ge", "1.0", "1.5"), IsInt(0));
  EXPECT_THAT(compare("eq", "1.5", "1.5"), IsInt(1));
  EXPECT_THAT(compare("ne", "1.5", "1.5"), IsInt(0));
}

TEST_F(ConstantEvaluatorTest, MixedOperandsAreEvaluatedAsFloats) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.int<3> : !oq3.int
    %b = oq3.constant #oq3.float<"0.5"> : !oq3.float
    %c = oq3.cast %a implicit : !oq3.int -> !oq3.float
    %result = oq3.binary add %c, %b : !oq3.float
  )",
                       "!oq3.float"),
              IsFloat(3.5));
}

//===----------------------------------------------------------------------===//
// Math constants and built-in functions
//===----------------------------------------------------------------------===//

TEST_F(ConstantEvaluatorTest, EulerConstant) {
  EXPECT_THAT(evaluate("%result = oq3.math_constant euler : !oq3.float", "!oq3.float"), IsFloat(std::numbers::e));
}

TEST_F(ConstantEvaluatorTest, MathConstantsCompose) {
  EXPECT_THAT(evaluate(R"(
    %pi = oq3.math_constant pi : !oq3.float
    %two = oq3.constant #oq3.float<"2.0"> : !oq3.float
    %result = oq3.binary div %pi, %two : !oq3.float
  )",
                       "!oq3.float"),
              IsFloat(std::numbers::pi / 2));
}

TEST_F(ConstantEvaluatorTest, UnaryBuiltinFunctions) {
  const auto call = [this](llvm::StringRef function, llvm::StringRef argument) {
    return evaluate(("%x = oq3.constant #oq3.float<\"" + argument + "\"> : !oq3.float\n" +
                     "%result = oq3.builtin_call " + function + "(%x : !oq3.float) : !oq3.float")
                        .str(),
                    "!oq3.float");
  };
  EXPECT_THAT(call("arccos", "1.0"), IsFloat(0.0));
  EXPECT_THAT(call("arcsin", "1.0"), IsFloat(std::numbers::pi / 2));
  EXPECT_THAT(call("arctan", "1.0"), IsFloat(std::numbers::pi / 4));
  EXPECT_THAT(call("ceiling", "1.2"), IsFloat(2.0));
  EXPECT_THAT(call("floor", "-1.2"), IsFloat(-2.0));
  EXPECT_THAT(call("exp", "1.0"), IsFloat(std::numbers::e));
  EXPECT_THAT(call("log", "1.0"), IsFloat(0.0));
  EXPECT_THAT(call("sin", "0.0"), IsFloat(0.0));
  EXPECT_THAT(call("sqrt", "9.0"), IsFloat(3.0));
  EXPECT_THAT(call("tan", "0.0"), IsFloat(0.0));
}

TEST_F(ConstantEvaluatorTest, BuiltinPow) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.float<"2.0"> : !oq3.float
    %b = oq3.constant #oq3.float<"10.0"> : !oq3.float
    %result = oq3.builtin_call pow(%a, %b : !oq3.float, !oq3.float) : !oq3.float
  )",
                       "!oq3.float"),
              IsFloat(1024.0));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.int<2> : !oq3.int
    %b = oq3.constant #oq3.int<3> : !oq3.int
    %result = oq3.builtin_call pow(%a, %b : !oq3.int, !oq3.int) : !oq3.int
  )"),
              IsInt(8));
}

TEST_F(ConstantEvaluatorTest, BuiltinMod) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.int<7> : !oq3.int
    %b = oq3.constant #oq3.int<3> : !oq3.int
    %result = oq3.builtin_call mod(%a, %b : !oq3.int, !oq3.int) : !oq3.int
  )"),
              IsInt(1));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.int<7> : !oq3.int
    %b = oq3.constant #oq3.int<0> : !oq3.int
    %result = oq3.builtin_call mod(%a, %b : !oq3.int, !oq3.int) : !oq3.int
  )"),
              FailsWith("division by zero"));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.float<"7.5"> : !oq3.float
    %b = oq3.constant #oq3.float<"2.0"> : !oq3.float
    %result = oq3.builtin_call mod(%a, %b : !oq3.float, !oq3.float) : !oq3.float
  )",
                       "!oq3.float"),
              IsFloat(1.5));
}

TEST_F(ConstantEvaluatorTest, BitwiseBuiltinFunctions) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.bitstring<"0111"> : !oq3.bits<4>
    %result = oq3.builtin_call popcount(%a : !oq3.bits<4>) : !oq3.uint
  )",
                       "!oq3.uint"),
              IsInt(3));
  // The examples of the spec (classical.rst): rotl(37 as uint[6], 3) is 44.
  const auto rotate = [this](llvm::StringRef function, int distance) {
    return evaluate("%a = oq3.constant 37 : ui6\n%d = oq3.constant " + std::to_string(distance) + " : si8\n" +
                        "%result = oq3.builtin_call " + function.str() + "(%a, %d : ui6, si8) : ui6",
                    "ui6");
  };
  EXPECT_THAT(rotate("rotl", 3), IsInt(44));
  EXPECT_THAT(rotate("rotr", -3), IsInt(44));
  EXPECT_THAT(rotate("rotl", 9), IsInt(44));
  EXPECT_THAT(rotate("rotr", 1), IsInt(50));
}

//===----------------------------------------------------------------------===//
// Integer operators
//===----------------------------------------------------------------------===//

TEST_F(ConstantEvaluatorTest, IntegerModulo) {
  const auto mod = [this](int a, int b) {
    return evaluate("%a = oq3.constant #oq3.int<" + std::to_string(a) + "> : !oq3.int\n" +
                    "%b = oq3.constant #oq3.int<" + std::to_string(b) + "> : !oq3.int\n" +
                    "%result = oq3.binary mod %a, %b : !oq3.int");
  };
  EXPECT_THAT(mod(7, 3), IsInt(1));
  EXPECT_THAT(mod(6, 3), IsInt(0));
  EXPECT_THAT(mod(7, 0), FailsWith("division by zero"));
}

TEST_F(ConstantEvaluatorTest, IntegerBitwiseAndShifts) {
  const auto binary = [this](llvm::StringRef kind, int a, int b) {
    return evaluate(("%a = oq3.constant #oq3.int<" + std::to_string(a) + "> : !oq3.int\n" +
                     "%b = oq3.constant #oq3.int<" + std::to_string(b) + "> : !oq3.int\n" + "%result = oq3.binary " +
                     kind + " %a, %b : !oq3.int")
                        .str());
  };
  EXPECT_THAT(binary("and", 12, 10), IsInt(8));
  EXPECT_THAT(binary("or", 12, 10), IsInt(14));
  EXPECT_THAT(binary("xor", 12, 10), IsInt(6));
  EXPECT_THAT(binary("shl", 3, 4), IsInt(48));
  EXPECT_THAT(binary("shr", 48, 4), IsInt(3));
  // The shift operators shift bits off the end (classical.rst), also by the full width and more.
  EXPECT_THAT(binary("shl", 1, 63), IsInt(std::numeric_limits<int64_t>::min()));
  EXPECT_THAT(binary("shl", 1, 64), IsInt(0));
  EXPECT_THAT(binary("shr", 48, 100), IsInt(0));
}

TEST_F(ConstantEvaluatorTest, SignedBitComplement) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.int<5> : !oq3.int
    %result = oq3.unary bitnot %a : !oq3.int
  )"),
              IsInt(-6));
}

TEST_F(ConstantEvaluatorTest, UnsignedExponentsAreNotNegative) {
  // 3 ** 255 is 171 modulo 2^8. As a signed exponent, the same bits would be -1, which gives 0.
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant 3 : ui8
    %b = oq3.constant 255 : ui8
    %result = oq3.binary pow %a, %b : ui8
  )",
                       "ui8"),
              IsInt(171));
}

//===----------------------------------------------------------------------===//
// Booleans
//===----------------------------------------------------------------------===//

TEST_F(ConstantEvaluatorTest, LogicalOperators) {
  constexpr llvm::StringLiteral operands = R"(
    %t = oq3.constant 1 : i1
    %f = oq3.constant 0 : i1
  )";
  const auto logical = [&](llvm::StringRef kind, llvm::StringRef a, llvm::StringRef b) {
    return evaluate((operands + "\n%result = oq3.binary " + kind + " " + a + ", " + b + " : i1").str(), "i1");
  };
  EXPECT_THAT(logical("land", "%t", "%f"), IsInt(0));
  EXPECT_THAT(logical("land", "%t", "%t"), IsInt(1));
  EXPECT_THAT(logical("lor", "%t", "%f"), IsInt(1));
  EXPECT_THAT(logical("lor", "%f", "%f"), IsInt(0));
  EXPECT_THAT(evaluate((operands + "\n%result = oq3.unary lognot %f : i1").str(), "i1"), IsInt(1));
}

//===----------------------------------------------------------------------===//
// Casts between numeric types
//===----------------------------------------------------------------------===//

TEST_F(ConstantEvaluatorTest, IntegerToFloatCast) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.int<3> : !oq3.int
    %result = oq3.cast %a implicit : !oq3.int -> !oq3.float
  )",
                       "!oq3.float"),
              IsFloat(3.0));
}

TEST_F(ConstantEvaluatorTest, FloatToIntegerCastTruncates) {
  const auto cast = [this](llvm::StringRef value) {
    return evaluate(("%a = oq3.constant #oq3.float<\"" + value + "\"> : !oq3.float\n" +
                     "%result = oq3.cast %a : !oq3.float -> !oq3.int")
                        .str());
  };
  EXPECT_THAT(cast("2.9"), IsInt(2));
  EXPECT_THAT(cast("-2.9"), IsInt(-2));
}

TEST_F(ConstantEvaluatorTest, FloatToSizedIntegerCastFailsIfTheValueDoesNotFit) {
  // The spec leaves this to the implementation (types.rst, "Casting from float").
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.float<"300.0"> : !oq3.float
    %result = oq3.cast %a : !oq3.float -> ui8
  )",
                       "ui8"),
              FailsWith("the value does not fit into 'uint[8]'"));
}

TEST_F(ConstantEvaluatorTest, FloatToBoolCast) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.float<"0.5"> : !oq3.float
    %result = oq3.cast %a : !oq3.float -> i1
  )",
                       "i1"),
              IsInt(1));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.float<"0.0"> : !oq3.float
    %result = oq3.cast %a : !oq3.float -> i1
  )",
                       "i1"),
              IsInt(0));
}

TEST_F(ConstantEvaluatorTest, IntegerToBoolCast) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.int<5> : !oq3.int
    %result = oq3.cast %a : !oq3.int -> i1
  )",
                       "i1"),
              IsInt(1));
}

TEST_F(ConstantEvaluatorTest, HugeFloatToIntegerCastFails) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.float<"1e30"> : !oq3.float
    %result = oq3.cast %a : !oq3.float -> !oq3.int
  )"),
              FailsWith("the value does not fit into 'int'"));
}

TEST_F(ConstantEvaluatorTest, FloatToSizedFloatCast) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.float<"1.5"> : !oq3.float
    %result = oq3.cast %a : !oq3.float -> f32
  )",
                       "f32"),
              IsFloat(1.5));
}

TEST_F(ConstantEvaluatorTest, FloatsHaveThePrecisionOfTheirWidth) {
  // 2^24 + 1 is no `float[32]`, it rounds to 2^24.
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.float<"16777217.0"> : !oq3.float
    %b = oq3.cast %a implicit : !oq3.float -> f32
    %result = oq3.cast %b : f32 -> !oq3.int
  )"),
              IsInt(16777216));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant 16777216.0 : f32
    %one = oq3.constant 1.0 : f32
    %b = oq3.binary add %a, %one : f32
    %result = oq3.cast %b : f32 -> !oq3.int
  )"),
              IsInt(16777216));
  EXPECT_THAT(evaluate(R"(%result = oq3.constant #oq3.float<"16777217.0"> : !oq3.float)", "!oq3.float",
                       "dlti.dl_spec = #dlti.dl_spec<!oq3.float = 32>"),
              IsFloat(16777216.0));
}

//===----------------------------------------------------------------------===//
// Angles
//===----------------------------------------------------------------------===//

TEST_F(ConstantEvaluatorTest, AnglesAreNotEvaluated) {
  EXPECT_THAT(evaluate("%result = oq3.constant #qcc.angle<8, 64> : !qcc.angle<8>", "!qcc.angle<8>"),
              FailsWith("angles are not evaluated in constant expressions"));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.float<"1.0"> : !oq3.float
    %result = oq3.cast %a implicit : !oq3.float -> !qcc.angle
  )",
                       "!qcc.angle"),
              FailsWith("angles are not evaluated in constant expressions"));
  // Nor is what depends on one.
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #qcc.angle<4, 4> : !qcc.angle<4>
    %b = oq3.cast %a : !qcc.angle<4> -> !oq3.bits<4>
    %result = oq3.cast %b : !oq3.bits<4> -> ui4
  )",
                       "ui4"),
              FailsWith("angles are not evaluated in constant expressions"));
}

TEST_F(ConstantEvaluatorTest, FloatArithmeticBeforeAngleCastIsConstant) {
  // The angle cast itself is not evaluated, but the float that is cast is.
  EXPECT_THAT(evaluate(R"(
    %pi = oq3.math_constant pi : !oq3.float
    %two = oq3.constant #oq3.float<"2.0"> : !oq3.float
    %result = oq3.binary div %pi, %two : !oq3.float
    %theta = oq3.cast %result implicit : !oq3.float -> !qcc.angle
  )",
                       "!oq3.float"),
              IsFloat(std::numbers::pi / 2));
}

//===----------------------------------------------------------------------===//
// Failures
//===----------------------------------------------------------------------===//

TEST_F(ConstantEvaluatorTest, DivisionByZero) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.int<1> : !oq3.int
    %zero = oq3.constant #oq3.int<0> : !oq3.int
    %result = oq3.binary div %a, %zero : !oq3.int
  )"),
              FailsWith("division by zero in a constant expression"));
}

TEST_F(ConstantEvaluatorTest, VariablesAreNotConstant) {
  const Outcome outcome = evaluateGlobal(R"(
    module {
      func.func @f(%x: !oq3.int) -> !oq3.int {
        %result = oq3.binary add %x, %x : !oq3.int
        return %result : !oq3.int
      }
    }
  )",
                                         "f");
  EXPECT_THAT(outcome, IsFailure());
}

TEST_F(ConstantEvaluatorTest, CyclesOfGlobalConstantsAreCut) {
  EXPECT_THAT(evaluateGlobal(R"(
    module {
      oq3.const @a : !oq3.int {
        %b = oq3.get_const @b : !oq3.int
        oq3.yield %b : !oq3.int
      }
      oq3.const @b : !oq3.int {
        %a = oq3.get_const @a : !oq3.int
        oq3.yield %a : !oq3.int
      }
    }
  )",
                             "a"),
              FailsWith("nested too deeply"));
}

//===----------------------------------------------------------------------===//
// Global constants
//===----------------------------------------------------------------------===//

TEST_F(ConstantEvaluatorTest, GlobalConstantsAreFollowed) {
  EXPECT_THAT(evaluateGlobal(R"(
    module {
      oq3.const @n : !oq3.int {
        %two = oq3.constant #oq3.int<2> : !oq3.int
        oq3.yield %two : !oq3.int
      }
      oq3.const @m : !oq3.int {
        %n = oq3.get_const @n : !oq3.int
        %three = oq3.constant #oq3.int<3> : !oq3.int
        %product = oq3.binary mul %n, %three : !oq3.int
        oq3.yield %product : !oq3.int
      }
    }
  )",
                             "m"),
              IsInt(6));
}

//===----------------------------------------------------------------------===//
// Integer widths
//===----------------------------------------------------------------------===//

TEST_F(ConstantEvaluatorTest, SizedIntegersWrap) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant 100 : si8
    %b = oq3.constant 100 : si8
    %result = oq3.binary add %a, %b : si8
  )",
                       "si8"),
              IsInt(-56));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant 15 : ui4
    %b = oq3.constant 1 : ui4
    %result = oq3.binary add %a, %b : ui4
  )",
                       "ui4"),
              IsInt(0));
}

TEST_F(ConstantEvaluatorTest, SizedIntegersFitIntoWiderTypes) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant 100 : si16
    %b = oq3.constant 100 : si16
    %result = oq3.binary add %a, %b : si16
  )",
                       "si16"),
              IsInt(200));
}

TEST_F(ConstantEvaluatorTest, CastsWrapAround) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant 300 : si16
    %result = oq3.cast %a : si16 -> ui8
  )",
                       "ui8"),
              IsInt(44));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant 200 : ui8
    %result = oq3.cast %a : ui8 -> si8
  )",
                       "si8"),
              IsInt(-56));
}

TEST_F(ConstantEvaluatorTest, UnsignedComplementStaysInTheWidth) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant 5 : ui8
    %result = oq3.unary bitnot %a : ui8
  )",
                       "ui8"),
              IsInt(250));
}

TEST_F(ConstantEvaluatorTest, WideIntegers) {
  // 2^64 - 6 is held in full; only the conversion to `int64_t` fails.
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant 5 : ui64
    %b = oq3.unary bitnot %a : ui64
    %one = oq3.constant 1 : ui64
    %c = oq3.binary add %b, %one : ui64
    %result = oq3.cast %c : ui64 -> si64
  )",
                       "si64"),
              IsInt(-5));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant 100000000000000000000000 : si128
    %b = oq3.constant 99999999999999999999999 : si128
    %result = oq3.binary sub %a, %b : si128
  )",
                       "si128"),
              IsInt(1));
  EXPECT_THAT(evaluate(R"(%result = oq3.constant -5 : si128)", "si128"), IsInt(-5));
}

TEST_F(ConstantEvaluatorTest, IntegersBeyondInt64AreNoIndex) {
  constexpr llvm::StringLiteral allOnes = R"(
    %a = oq3.constant 0 : ui64
    %result = oq3.unary bitnot %a : ui64
  )";
  EXPECT_TRUE(failed(evaluateAsInt(allOnes, "ui64")));
  const FailureOr<int64_t> small = evaluateAsInt("%result = oq3.constant -3 : si128", "si128");
  ASSERT_TRUE(succeeded(small));
  EXPECT_EQ(*small, -3);
}

TEST_F(ConstantEvaluatorTest, ShiftsDropBits) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant 64 : si8
    %one = oq3.constant 1 : si8
    %result = oq3.binary shl %a, %one : si8
  )",
                       "si8"),
              IsInt(-128));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant 255 : ui8
    %four = oq3.constant 4 : ui8
    %result = oq3.binary shl %a, %four : ui8
  )",
                       "ui8"),
              IsInt(240));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant 1 : ui8
    %b = oq3.constant 200 : ui8
    %result = oq3.binary shl %a, %b : ui8
  )",
                       "ui8"),
              IsInt(0));
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant -128 : si8
    %b = oq3.constant 9 : ui8
    %result = oq3.binary shr %a, %b : (si8, ui8) -> si8
  )",
                       "si8"),
              IsInt(-1));
}

TEST_F(ConstantEvaluatorTest, NativeIntegersAreAsWideAsTheDataLayoutSays) {
  constexpr llvm::StringLiteral sum = R"(
    %a = oq3.constant #oq3.int<100> : !oq3.int
    %result = oq3.binary add %a, %a : !oq3.int
  )";
  EXPECT_THAT(evaluate(sum, "!oq3.int", "dlti.dl_spec = #dlti.dl_spec<!oq3.int = 8>"), IsInt(-56));
  EXPECT_THAT(evaluate(sum, "!oq3.int", "dlti.dl_spec = #dlti.dl_spec<!oq3.int = 16>"), IsInt(200));
  EXPECT_THAT(evaluate("%result = oq3.constant #oq3.int<128> : !oq3.int", "!oq3.int",
                       "dlti.dl_spec = #dlti.dl_spec<!oq3.int = 8>"),
              FailsWith("the integer literal does not fit into the 8 bits of 'int'"));
}

TEST_F(ConstantEvaluatorTest, NativeIntegersDefaultToTheIndexWidth) {
  constexpr llvm::StringLiteral sum = R"(
    %a = oq3.constant #oq3.int<100> : !oq3.int
    %result = oq3.binary add %a, %a : !oq3.int
  )";
  EXPECT_THAT(evaluate(sum), IsInt(200));
  EXPECT_THAT(evaluate(sum, "!oq3.int", "dlti.dl_spec = #dlti.dl_spec<index = 8>"), IsInt(-56));
}

TEST_F(ConstantEvaluatorTest, NativeUnsignedIntegersFollowTheNativeSignedWidth) {
  constexpr llvm::StringLiteral sum = R"(
    %a = oq3.constant #oq3.int<100> : !oq3.int
    %b = oq3.cast %a implicit : !oq3.int -> !oq3.uint
    %result = oq3.binary add %b, %b : !oq3.uint
  )";
  EXPECT_THAT(evaluate(sum, "!oq3.uint", "dlti.dl_spec = #dlti.dl_spec<!oq3.int = 8>"), IsInt(200));
  EXPECT_THAT(evaluate(sum, "!oq3.uint", "dlti.dl_spec = #dlti.dl_spec<!oq3.int = 8, !oq3.uint = 7>"), IsInt(72));
  EXPECT_THAT(evaluate(sum, "!oq3.uint"), IsInt(200));
}

TEST_F(ConstantEvaluatorTest, NativeUnsignedComplementUsesTheDataLayout) {
  EXPECT_THAT(evaluate(R"(
    %a = oq3.constant #oq3.int<5> : !oq3.int
    %b = oq3.cast %a implicit : !oq3.int -> !oq3.uint
    %result = oq3.unary bitnot %b : !oq3.uint
  )",
                       "!oq3.uint", "dlti.dl_spec = #dlti.dl_spec<!oq3.uint = 8>"),
              IsInt(250));
}

//===----------------------------------------------------------------------===//
// Selections
//===----------------------------------------------------------------------===//

TEST_F(ConstantEvaluatorTest, IndexedBits) {
  // The example of the spec (types.rst, "Compile-time constants"): `u1` is 10, `u1[1]` is "1" and `u1[0:3]` is "1010".
  constexpr llvm::StringLiteral u1 = R"(
    %u1 = oq3.constant 10 : ui16
    %zero = oq3.constant #oq3.int<0> : !oq3.int
    %one = oq3.constant #oq3.int<1> : !oq3.int
    %three = oq3.constant #oq3.int<3> : !oq3.int
    %range = oq3.range start %zero : !oq3.int stop %three : !oq3.int
  )";
  EXPECT_THAT(evaluate((u1 + "%b = oq3.index %u1[%one] : ui16, !oq3.int -> !oq3.bit\n" +
                        "%result = oq3.cast %b : !oq3.bit -> !oq3.int")
                           .str()),
              IsInt(1));
  EXPECT_THAT(evaluate((u1 + "%b = oq3.index %u1[%range] : ui16, !oq3.range -> !oq3.bits<4>\n" +
                        "%result = oq3.cast %b : !oq3.bits<4> -> ui4")
                           .str(),
                       "ui4"),
              IsInt(10));
  // A set selects in its order.
  EXPECT_THAT(evaluate((u1 + "%set = oq3.set %three, %zero : !oq3.int, !oq3.int\n" +
                        "%b = oq3.index %u1[%set] : ui16, !oq3.set -> !oq3.bits<2>\n" +
                        "%result = oq3.cast %b : !oq3.bits<2> -> ui2")
                           .str(),
                       "ui2"),
              IsInt(1));
}

TEST_F(ConstantEvaluatorTest, SelectionOfAnInteger) {
  FailureOr<llvm::SmallVector<int64_t>> positions = select(R"(
    %one = oq3.constant #oq3.int<1> : !oq3.int
    %result = oq3.unary neg %one : !oq3.int
  )",
                                                           "!oq3.int", 4);
  ASSERT_TRUE(succeeded(positions));
  EXPECT_THAT(*positions, testing::ElementsAre(3));
}

TEST_F(ConstantEvaluatorTest, SelectionOfARangeIncludesItsEnd) {
  FailureOr<llvm::SmallVector<int64_t>> positions = select(R"(
    %one = oq3.constant #oq3.int<1> : !oq3.int
    %three = oq3.constant #oq3.int<3> : !oq3.int
    %result = oq3.range start %one : !oq3.int stop %three : !oq3.int
  )",
                                                           "!oq3.range", 4);
  ASSERT_TRUE(succeeded(positions));
  EXPECT_THAT(*positions, testing::ElementsAre(1, 2, 3));
}

TEST_F(ConstantEvaluatorTest, SelectionOutOfRangeFails) {
  EXPECT_TRUE(failed(select(R"(
    %result = oq3.constant #oq3.int<4> : !oq3.int
  )",
                            "!oq3.int", 4)));
}

TEST_F(ConstantEvaluatorTest, EmptyRangeFails) {
  EXPECT_TRUE(failed(select(R"(
    %three = oq3.constant #oq3.int<3> : !oq3.int
    %one = oq3.constant #oq3.int<1> : !oq3.int
    %result = oq3.range start %three : !oq3.int stop %one : !oq3.int
  )",
                            "!oq3.range", 4)));
}

TEST_F(ConstantEvaluatorTest, HugeRangeStepStopsAtTheEnd) {
  FailureOr<llvm::SmallVector<int64_t>> positions = select(R"(
    %step = oq3.constant #oq3.int<9223372036854775807> : !oq3.int
    %result = oq3.range step %step : !oq3.int
  )",
                                                           "!oq3.range", 4);
  ASSERT_TRUE(succeeded(positions));
  EXPECT_THAT(*positions, testing::ElementsAre(0));
}

TEST_F(ConstantEvaluatorTest, SelectionOfADownwardRange) {
  FailureOr<llvm::SmallVector<int64_t>> positions = select(R"(
    %three = oq3.constant #oq3.int<3> : !oq3.int
    %step = oq3.unary neg %three : !oq3.int
    %result = oq3.range step %step : !oq3.int
  )",
                                                           "!oq3.range", 8);
  ASSERT_TRUE(succeeded(positions));
  EXPECT_THAT(*positions, testing::ElementsAre(7, 4, 1));
}

TEST_F(ConstantEvaluatorTest, SizeOfAHugeRangeIsCounted) {
  constexpr int64_t size = 4611686018427387904; // 2^62
  FailureOr<int64_t> count = countSelection(R"(
    %two = oq3.constant #oq3.int<2> : !oq3.int
    %result = oq3.range step %two : !oq3.int
  )",
                                            "!oq3.range", size);
  ASSERT_TRUE(succeeded(count));
  EXPECT_EQ(*count, size / 2);
}

TEST_F(ConstantEvaluatorTest, SizeOfASetCountsItsElements) {
  FailureOr<int64_t> count = countSelection(R"(
    %zero = oq3.constant #oq3.int<0> : !oq3.int
    %result = oq3.set %zero, %zero : !oq3.int, !oq3.int
  )",
                                            "!oq3.set", 4);
  ASSERT_TRUE(succeeded(count));
  EXPECT_EQ(*count, 2);
}
