// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#ifndef INCLUDE_QCC_DIALECT_OQ3_IR_OQ3TYPES_TD_
#define INCLUDE_QCC_DIALECT_OQ3_IR_OQ3TYPES_TD_

include "qcc/Dialect/OQ3/IR/OQ3Dialect.td"
include "qcc/Dialect/Qcc/IR/QccInterfaces.td"

include "mlir/IR/AttrTypeBase.td"
include "mlir/Interfaces/DataLayoutInterfaces.td"

//===----------------------------------------------------------------------===//
// OQ3 types
//===----------------------------------------------------------------------===//

// An integer of oq3 IR: sized or machine-sized, signed or unsigned.
def OQ3_IntLike : Type<CPred<"::qcc::oq3::isIntLike($_self)">, "integer">;

class OQ3_Type<string name, string typeMnemonic, list<Trait> traits = []>
    : TypeDef<OQ3_Dialect, name, traits> {
  let mnemonic = typeMnemonic;
}

// A type with a non-negative size, printed as `<n>`.
class OQ3_SizedType<string name, string typeMnemonic, list<Trait> traits = []>
    : OQ3_Type<name, typeMnemonic, traits> {
  let parameters = (ins "int64_t":$size);
  let assemblyFormat = "`<` $size `>`";
  let genVerifyDecl = 1;
}

def OQ3_QRegType : OQ3_SizedType<"QReg", "qreg"> {
  let summary = "reference to a qubit register";
  let description = [{
        A reference to `size` qubits, from `qubit[n]` or `qreg q[n]`. The size may be zero.

        Example:
        ```mlir
        !oq3.qreg<2>
        ```
    }];
}

def OQ3_BitType : OQ3_Type<"Bit", "bit", [Qcc_ClassicalTypeInterface]> {
  let summary = "single bit";
  let description = [{
        A single classical bit, OpenQASM's `bit`. It is distinct from `!oq3.bits<1>`.

        Example:
        ```mlir
        !oq3.bit
        ```
    }];
}

def OQ3_BitsType : OQ3_SizedType<"Bits", "bits", [Qcc_ClassicalTypeInterface]> {
  let summary = "bit register";
  let description = [{
        A register of `size` bits, OpenQASM's `bit[n]` and `creg c[n]`.

        Example:
        ```mlir
        !oq3.bits<3>
        ```
    }];
}

def OQ3_NativeIntType : OQ3_Type<"NativeInt", "int", [
    Qcc_ClassicalTypeInterface,
    DeclareTypeInterfaceMethods<DataLayoutTypeInterface, ["verifyEntries"]>]> {
  let summary = "integer of the target's native width";
  let description = [{
        OpenQASM's `int` without a designator, whose width the target defines. Integer literals have this type. The
        width is not part of the type but comes from the data layout.

        The width is the type's entry in the data layout (`dlti.dl_spec`), e.g. `!oq3.int = 32`. Without an entry it is
        the width of `index`.

        Example:
        ```mlir
        !oq3.int
        ```
    }];
}

def OQ3_NativeUIntType : OQ3_Type<"NativeUInt", "uint", [
    Qcc_ClassicalTypeInterface,
    DeclareTypeInterfaceMethods<DataLayoutTypeInterface, ["verifyEntries"]>]> {
  let summary = "unsigned integer of the target's native width";
  let description = [{
        OpenQASM's `uint` without a designator, whose width the target defines. It is the result type of `popcount`
        and of dividing an angle by an angle. The width is not part of the type but comes from the data layout.

        The width is the type's entry in the data layout (`dlti.dl_spec`), e.g. `!oq3.uint = 32`. Without an entry it is
        the width of `!oq3.int`.

        Example:
        ```mlir
        !oq3.uint
        ```
    }];
}

def OQ3_NativeFloatType : OQ3_Type<"NativeFloat", "float", [
    Qcc_ClassicalTypeInterface,
    DeclareTypeInterfaceMethods<DataLayoutTypeInterface, ["verifyEntries"]>]> {
  let summary = "floating-point number of the target's native width";
  let description = [{
        OpenQASM's `float` without a designator, whose precision the target defines. Floating-point literals and the math
        constants have this type. The width is not part of the type but comes from the data layout.

        The width is the type's entry in the data layout (`dlti.dl_spec`), e.g. `!oq3.float = 32`, and must be 16, 32,
        64 or 128. Without an entry it is 64.

        Example:
        ```mlir
        !oq3.float
        ```
    }];
  let extraClassDeclaration = [{
    static constexpr unsigned defaultWidth = 64;
  }];
}

def OQ3_RangeType : OQ3_Type<"Range", "range"> {
  let summary = "index range";
  let description = [{
        The range `a:b` or `a:s:b` of an index operation. Both ends are included, and each part is optional.

        Example:
        ```mlir
        !oq3.range
        ```
    }];
}

def OQ3_SetType : OQ3_Type<"Set", "set"> {
  let summary = "index set";
  let description = [{
        The discrete set `{a, b, c}` of an index operation.

        Example:
        ```mlir
        !oq3.set
        ```
    }];
}

#endif // INCLUDE_QCC_DIALECT_OQ3_IR_OQ3TYPES_TD_
