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

#include "gtest/gtest.h"

#include "mlir/IR/BuiltinTypes.h"
#include "mlir/IR/MLIRContext.h"

using namespace mlir;
using namespace qcc;
using namespace qcc::oq3;

namespace {

class TypeRulesTest : public testing::Test {
protected:
  TypeRulesTest() {
    context.loadDialect<OQ3Dialect, QccDialect>();
    boolType = IntegerType::get(&context, 1);
    bit = BitType::get(&context);
    nativeInt = NativeIntType::get(&context);
    nativeFloat = NativeFloatType::get(&context);
    si32 = IntegerType::get(&context, 32, IntegerType::Signed);
    ui32 = IntegerType::get(&context, 32, IntegerType::Unsigned);
    si8 = IntegerType::get(&context, 8, IntegerType::Signed);
    f32 = Float32Type::get(&context);
    angle = AngleType::get(&context);
  }

  // The types are created after the dialects are loaded.
  MLIRContext context;
  Type boolType;
  Type bit;
  Type nativeInt;
  Type nativeFloat;
  Type si32;
  Type ui32;
  Type si8;
  Type f32;
  Type angle;
};

} // namespace

TEST_F(TypeRulesTest, CommonTypeOfBoolAndBit) {
  EXPECT_EQ(getCommonType(boolType, bit), boolType);
  EXPECT_EQ(getCommonType(bit, boolType), boolType);
}

TEST_F(TypeRulesTest, BoolIsPromotedToTheOtherOperand) {
  EXPECT_EQ(getCommonType(boolType, si32), si32);
  EXPECT_EQ(getCommonType(nativeInt, boolType), nativeInt);
  EXPECT_EQ(getCommonType(boolType, f32), f32);
  EXPECT_EQ(getCommonType(bit, si8), si8);
  // A bit has no conversion to a float.
  EXPECT_EQ(getCommonType(bit, nativeFloat), Type());
}

TEST_F(TypeRulesTest, UsualArithmeticConversions) {
  EXPECT_EQ(getCommonType(si32, ui32), ui32);
  EXPECT_EQ(getCommonType(si8, si32), si32);
  EXPECT_EQ(getCommonType(nativeInt, si8), si8);
  EXPECT_EQ(getCommonType(si32, nativeFloat), nativeFloat);
  EXPECT_EQ(getCommonType(angle, si32), Type());
}

TEST_F(TypeRulesTest, ImplicitPromotionsAreNotAlwaysOneCast) {
  // `int → angle` is a promotion, but goes through a float.
  EXPECT_TRUE(isImplicitCastSupported(nativeInt, angle));
  EXPECT_FALSE(isCastSupported(nativeInt, angle));
  EXPECT_TRUE(isCastSupported(nativeInt, nativeFloat));
  EXPECT_TRUE(isCastSupported(nativeFloat, angle));
}

TEST_F(TypeRulesTest, ImplicitCastsDoNotNarrowSizedTypes) {
  EXPECT_TRUE(isImplicitCastSupported(si8, si32));
  EXPECT_FALSE(isImplicitCastSupported(si32, si8));
  EXPECT_TRUE(isCastSupported(si32, si8));
  EXPECT_FALSE(isImplicitCastSupported(nativeFloat, si32));
}

// A native type adapts to any sized one, so that literals take the type of the other operand (`uint[8] + 1`). The
// type cannot tell a literal from a variable, so a native variable adapts too, which may narrow it.
TEST_F(TypeRulesTest, NativeTypesAdaptToSizedOnes) {
  EXPECT_TRUE(isImplicitCastSupported(nativeInt, si8));
  EXPECT_EQ(getCommonType(nativeInt, si8), si8);
}
