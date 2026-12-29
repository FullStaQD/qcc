// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#pragma once

#include "qcc/Dialect/Qcc/IR/Qcc.h" // IWYU pragma: keep

#include "mlir/Bytecode/BytecodeOpInterface.h" // IWYU pragma: keep
#include "mlir/IR/Builders.h"                  // IWYU pragma: keep
#include "mlir/IR/BuiltinOps.h"                // IWYU pragma: keep
#include "mlir/IR/BuiltinTypes.h"              // IWYU pragma: keep
#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/Dialect.h"     // IWYU pragma: keep
#include "mlir/IR/SymbolTable.h" // IWYU pragma: keep
#include "mlir/IR/Value.h"
#include "mlir/Interfaces/DataLayoutInterfaces.h" // IWYU pragma: keep
#include "mlir/Interfaces/InferTypeOpInterface.h" // IWYU pragma: keep
#include "mlir/Interfaces/SideEffectInterfaces.h"
#include "mlir/Support/LLVM.h"

#include "llvm/ADT/APFloat.h"
#include "llvm/ADT/APInt.h"
#include "llvm/ADT/STLFunctionalExtras.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringRef.h"

#include <cstdint>
#include <optional>
#include <string>
#include <variant>

//===----------------------------------------------------------------------===//
// OQ3 Dialect
//===----------------------------------------------------------------------===//

#include "qcc/Dialect/OQ3/IR/OQ3Dialect.h.inc"

namespace qcc::oq3 {

/// The IEEE 754 binary floating-point type of `width` bits, or null if there is none.
mlir::FloatType getFloatTypeOfWidth(mlir::MLIRContext* context, unsigned width);

/// The resource that statements write which shape the program without having uses (definition markers, includes,
/// pragmas, qubit declarations): it keeps them alive, but aliases with nothing else.
struct ProgramStructureResource : public mlir::SideEffects::Resource::Base<ProgramStructureResource> {
  [[nodiscard]] llvm::StringRef getName() const override { return "oq3.program_structure"; }
};

} // namespace qcc::oq3

//===----------------------------------------------------------------------===//
// OQ3 Types
//===----------------------------------------------------------------------===//

#define GET_TYPEDEF_CLASSES
#include "qcc/Dialect/OQ3/IR/OQ3Types.h.inc"

//===----------------------------------------------------------------------===//
// OQ3 Attributes
//===----------------------------------------------------------------------===//

#include "qcc/Dialect/OQ3/IR/OQ3Enums.h.inc"

#define GET_ATTRDEF_CLASSES
#include "qcc/Dialect/OQ3/IR/OQ3Attrs.h.inc"

//===----------------------------------------------------------------------===//
// OQ3 Operations
//===----------------------------------------------------------------------===//

#define GET_OP_CLASSES
#include "qcc/Dialect/OQ3/IR/OQ3Ops.h.inc"

//===----------------------------------------------------------------------===//
// Program structure
//===----------------------------------------------------------------------===//

namespace qcc::oq3 {

/// The name of the file that provides the standard gates.
inline constexpr llvm::StringLiteral standardGatesInclude = "stdgates.inc";

/// The version a program without an `OPENQASM` line gets.
inline constexpr unsigned defaultMajorVersion = 3;
inline constexpr unsigned defaultMinorVersion = 1;

inline constexpr unsigned devMinorVersion = 2;
inline constexpr llvm::StringLiteral devSpecDate = "2026-07-27";
inline constexpr llvm::StringLiteral devSpecCommit = "openqasm/openqasm@7fbf9e9";

/// The number and kinds of arguments a gate takes.
struct GateSignature {
  unsigned numParams;
  unsigned numQubits;
};

/// Returns the signature of the built-in gate `name` (`U` or `gphase`), which is defined by the language itself.
std::optional<GateSignature> lookupBuiltinGate(llvm::StringRef name);

/// Returns the signature of the gate `name` of `stdgates.inc`.
std::optional<GateSignature> lookupStandardGate(llvm::StringRef name);

//===----------------------------------------------------------------------===//
// Type rules
//===----------------------------------------------------------------------===//

/// True iff `type` is `i1`.
bool isBoolType(mlir::Type type);

/// Whether `type` is an integer type of oq3 IR: `!oq3.int`, `!oq3.uint`, `siN` or `uiN`.
bool isIntLike(mlir::Type type);

/// Whether `type` is a signed integer type of oq3 IR, `!oq3.int` or `siN`. Only meaningful if `isIntLike(type)`.
bool isSignedIntLike(mlir::Type type);

/// Whether `type` is a floating-point type of oq3 IR: `!oq3.float`, `f16`, `f32`, `f64` or `f128`.
bool isFloatLike(mlir::Type type);

/// Whether `type` is `!qcc.angle` or `!qcc.angle<n>`.
bool isAngleLike(mlir::Type type);

/// Whether `type` is a type that a classical scalar variable of oq3 IR can have: `bool`, `bit`, `bit[n]`, an integer,
/// floating-point number or angle.
bool isScalarType(mlir::Type type);

/// Returns the `n` of a type with a size: `bit[n]`, `qubit[n]`, `int[n]`, `uint[n]`, `float[n]`, `angle[n]`. Returns
/// nullopt for the types without one, which includes the machine-sized types (`!oq3.int`, `!oq3.uint`, `!oq3.float`,
/// unsized `!qcc.angle`) and signless integers such as `bool`.
std::optional<int64_t> getTypeSize(mlir::Type type);

/// Returns the OpenQASM spelling of `type`, for diagnostics and export.
std::string describeType(mlir::Type type);

/// Returns the type of `lhs op rhs`, or null if the operator cannot be applied to these types.
mlir::Type inferBinaryResultType(BinaryKind kind, mlir::Type lhs, mlir::Type rhs);

/// Looks up the signature of the given builtin function and returns the result type of the
/// call `function(args)`, or null if the function has no overload for these argument types.
mlir::Type inferBuiltinResultType(BuiltinFunction function, mlir::TypeRange args);

/// Whether the operator `kind` can be applied to a value of type `type`.
bool isUnaryOperandSupported(UnaryKind kind, mlir::Type type);

/// Returns the type that `lhs` and `rhs` are converted to for an operator that takes operands of one type, or null if
/// there is none. This is the usual arithmetic conversion: a float beats an integer, a wider type a narrower one, and
/// `bool` (or `bit`) is promoted to the other integer type.
mlir::Type getCommonType(mlir::Type lhs, mlir::Type rhs);

/// Whether `from` can be converted to `to` with an explicit cast.
bool isCastSupported(mlir::Type from, mlir::Type to);

/// Whether `from` is implicitly promoted to `to`.
bool isImplicitCastSupported(mlir::Type from, mlir::Type to);

//===----------------------------------------------------------------------===//
// Constant evaluation
//===----------------------------------------------------------------------===//

/// The value of a const expression, held as the conversion to `arith` holds it: an `APInt` of the width of its type
/// for `bool`, `bit`, `bit[n]` and integers, an `APFloat` of the width of its type for floats. The width of a native
/// type comes from the data layout.
using ConstantValue = std::variant<llvm::APInt, llvm::APFloat>;

/// Whether `value` is a const expression: built from literals, math constants and global constants by pure
/// operators, without variables or measurements.
bool isConstExpression(mlir::Value value);

/// Evaluates the const expression `value` without changing the IR, with the semantics it has at run time: integer
/// arithmetic wraps, and floating-point arithmetic follows IEEE 754 at the width of the type.
///
/// Fails if `value` is not a const expression, is an angle (which is not evaluated), divides an integer by zero, or
/// casts a float to an integer that cannot hold it.
mlir::FailureOr<ConstantValue>
evaluateConstant(mlir::Value value, llvm::function_ref<mlir::InFlightDiagnostic(mlir::Operation*)> emitError = nullptr);

/// Like `evaluateConstant`, but the value must be an integer, which is returned as its type's signedness says. Fails
/// if it does not fit into an `int64_t`.
mlir::FailureOr<int64_t>
evaluateConstantInt(mlir::Value value,
                    llvm::function_ref<mlir::InFlightDiagnostic(mlir::Operation*)> emitError = nullptr);

/// Evaluates the positions that `index` selects from something of `size` elements, in selection order.
///
/// `index` is an integer, a range or a set, all const expressions. A negative position counts from the end.
/// A range includes its end, and its omitted parts default to the whole of the object in the direction of the step.
/// Fails if `index` is no const expression, a step is zero, a position is out of range, or a range selects nothing.
/// Emits the diagnostic through `emitError`, if given.
mlir::FailureOr<llvm::SmallVector<int64_t>>
evaluateSelection(mlir::Value index, int64_t size,
                  llvm::function_ref<mlir::InFlightDiagnostic(mlir::Operation*)> emitError = nullptr);

/// Like `evaluateSelection`, but only counts the positions. A range is not listed, so this is cheap for huge
/// registers.
mlir::FailureOr<int64_t>
evaluateSelectionSize(mlir::Value index, int64_t size,
                      llvm::function_ref<mlir::InFlightDiagnostic(mlir::Operation*)> emitError = nullptr);

} // namespace qcc::oq3
