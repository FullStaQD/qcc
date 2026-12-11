// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#ifndef INCLUDE_QCC_DIALECT_OQ3_IR_OQ3ENUMS_TD_
#define INCLUDE_QCC_DIALECT_OQ3_IR_OQ3ENUMS_TD_

include "mlir/IR/EnumAttr.td"

def OQ3_BinaryKind : I32Enum<"BinaryKind", "binary operator", [
    // C++ name, id, IR name
    I32EnumCase<"Add", 0, "add">, // +
    I32EnumCase<"Sub", 1, "sub">, // -
    I32EnumCase<"Mul", 2, "mul">, // *
    I32EnumCase<"Div", 3, "div">, // /
    I32EnumCase<"Mod", 4, "mod">, // %
    I32EnumCase<"Pow", 5, "pow">, // **
    I32EnumCase<"Shl", 6, "shl">, // <<
    I32EnumCase<"Shr", 7, "shr">, // >>
    I32EnumCase<"And", 8, "and">, // &
    I32EnumCase<"Or", 9, "or">,   // |
    I32EnumCase<"Xor", 10, "xor">, // ^
    I32EnumCase<"LAnd", 11, "land">, // &&
    I32EnumCase<"LOr", 12, "lor">,   // ||
    I32EnumCase<"Eq", 13, "eq">, // ==
    I32EnumCase<"Ne", 14, "ne">, // !=
    I32EnumCase<"Lt", 15, "lt">, // <
    I32EnumCase<"Le", 16, "le">, // <=
    I32EnumCase<"Gt", 17, "gt">, // >
    I32EnumCase<"Ge", 18, "ge">, // >=
]> {
  let cppNamespace = "::qcc::oq3";
}

def OQ3_UnaryKind : I32Enum<"UnaryKind", "unary operator", [
    // C++ name, id, IR name
    I32EnumCase<"Neg", 0, "neg">,         // -
    I32EnumCase<"BitNot", 1, "bitnot">,   // ~
    I32EnumCase<"LogicalNot", 2, "lognot">, // !
]> {
  let cppNamespace = "::qcc::oq3";
}

def OQ3_MathConstantKind : I32Enum<"MathConstantKind", "built-in math constant", [
    // C++ name, id, IR name
    I32EnumCase<"Pi", 0, "pi">,       // pi or π
    I32EnumCase<"Tau", 1, "tau">,     // tau or τ
    I32EnumCase<"Euler", 2, "euler">, // euler or ℯ
]> {
  let cppNamespace = "::qcc::oq3";
}

def OQ3_BuiltinFunction : I32Enum<"BuiltinFunction", "built-in function", [
    // C++ name, id, IR name
    I32EnumCase<"Arccos", 0, "arccos">,
    I32EnumCase<"Arcsin", 1, "arcsin">,
    I32EnumCase<"Arctan", 2, "arctan">,
    I32EnumCase<"Ceiling", 3, "ceiling">,
    I32EnumCase<"Cos", 4, "cos">,
    I32EnumCase<"Exp", 5, "exp">,
    I32EnumCase<"Floor", 6, "floor">,
    I32EnumCase<"Log", 7, "log">,
    I32EnumCase<"Mod", 8, "mod">,
    I32EnumCase<"Popcount", 9, "popcount">,
    I32EnumCase<"Pow", 10, "pow">,
    I32EnumCase<"Rotl", 11, "rotl">,
    I32EnumCase<"Rotr", 12, "rotr">,
    I32EnumCase<"Sin", 13, "sin">,
    I32EnumCase<"Sqrt", 14, "sqrt">,
    I32EnumCase<"Tan", 15, "tan">,
]> {
  let cppNamespace = "::qcc::oq3";
}

#endif // INCLUDE_QCC_DIALECT_OQ3_IR_OQ3ENUMS_TD_
