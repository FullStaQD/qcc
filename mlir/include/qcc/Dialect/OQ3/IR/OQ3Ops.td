// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#ifndef INCLUDE_QCC_DIALECT_OQ3_IR_OQ3OPS_TD_
#define INCLUDE_QCC_DIALECT_OQ3_IR_OQ3OPS_TD_

include "qcc/Dialect/OQ3/IR/OQ3Attrs.td"
include "qcc/Dialect/OQ3/IR/OQ3Dialect.td"
include "qcc/Dialect/OQ3/IR/OQ3Types.td"
include "qcc/Dialect/Qcc/IR/QccTypes.td"

include "mlir/IR/CommonAttrConstraints.td"
include "mlir/IR/CommonTypeConstraints.td"
include "mlir/IR/OpBase.td"
include "mlir/IR/SymbolInterfaces.td"
include "mlir/Interfaces/InferTypeOpInterface.td"
include "mlir/Interfaces/SideEffectInterfaces.td"

//===----------------------------------------------------------------------===//
// Shared definitions
//===----------------------------------------------------------------------===//

class OQ3_Op<string mnemonic, list<Trait> traits = []> : Op<OQ3_Dialect, mnemonic, traits>;

// Statements without uses that still have to survive `canonicalize` and DCE, because they shape the program: the
// position markers of global definitions, includes, pragmas, and qubit declarations. They write this resource, which
// aliases with nothing else, so that they do not block analyses of other memory.
def OQ3_ProgramStructureResource : Resource<"::qcc::oq3::ProgramStructureResource">;
def OQ3_WritesProgramStructure : MemoryEffects<[MemWrite<OQ3_ProgramStructureResource>]>;

def OQ3_QubitOrRegister : AnyTypeOf<[Qcc_QubitRefType, OQ3_QRegType],
                                    "qubit reference or register">;

//===----------------------------------------------------------------------===//
// Program structure and directives
//===----------------------------------------------------------------------===//

def OQ3_DefinedOp : OQ3_Op<"defined", [OQ3_WritesProgramStructure]> {
  let summary = "source position of a global definition";
  let description = [{
        Global definitions (gates, subroutines, `const`s) are symbols of the module. Their position in the program
        is recorded by this marker in the entry body.

        Example:
        ```mlir
        module attributes {oq3.version = #oq3.version<3, 1>} {
          func.func private @f()                 // MLIR definition of the function.
          func.func @main() attributes {qcc.entry_point} {
            %q = oq3.qubit_decl "q" : !qcc.qubit_ref
            oq3.defined @f                       // location of the definition in the OpenQASM program
            return
          }
        }
        ```
    }];

  let arguments = (ins FlatSymbolRefAttr:$symbol);
  let assemblyFormat = "$symbol attr-dict";
  let hasVerifier = 1;
}

def OQ3_IncludeOp : OQ3_Op<"include", [OQ3_WritesProgramStructure]> {
  let summary = "include statement";
  let description = [{
        `include "path";` at its position in the entry body. The `id` is unique within the module, and every
        statement inlined from the included file references it via `oq3.from_include`.

        `stdgates.inc` is not read. Including it makes the known standard gates available.

        Example:
        ```mlir
        oq3.include "stdgates.inc" id 0
        ```
    }];

  let arguments = (ins StrAttr:$path, I64Attr:$id);
  let assemblyFormat = "$path `id` $id attr-dict";
  let hasVerifier = 1;
}

def OQ3_PragmaOp : OQ3_Op<"pragma", [OQ3_WritesProgramStructure]> {
  let summary = "pragma directive";
  let description = [{
        A `pragma` line. `text` is the rest of the line after the keyword, verbatim.

        Example:
        ```mlir
        oq3.pragma "ibm.user alice account 12345678"
        ```
    }];

  let arguments = (ins StrAttr:$text);
  let assemblyFormat = "$text attr-dict";
  let hasVerifier = 1;
}

//===----------------------------------------------------------------------===//
// Declarations and storage
//===----------------------------------------------------------------------===//

def OQ3_QubitDeclOp : OQ3_Op<"qubit_decl", [OQ3_WritesProgramStructure]> {
  let summary = "qubit or qubit register declaration";
  let description = [{
        Declares the qubit `qubit q;` or the register `qubit[n] q;` (or `qreg q[n];`) and returns a reference to it.

        Example:
        ```mlir
        %q = oq3.qubit_decl "q" : !qcc.qubit_ref
        %c2 = oq3.constant #oq3.int<2> : !oq3.int
        %r = oq3.qubit_decl "r" [%c2 : !oq3.int] : !oq3.qreg<2>
        ```
    }];

  let arguments = (ins StrAttr:$name, Optional<OQ3_IntLike>:$designator);
  let results = (outs AnyTypeOf<[Qcc_QubitRefType, OQ3_QRegType]>:$result);
  let assemblyFormat = [{
        $name (` ` `[` $designator^ `:` type($designator) `]`)? attr-dict `:` qualified(type($result))
    }];
  let hasVerifier = 1;
}

def OQ3_PhysicalQubitOp : OQ3_Op<"physical_qubit", [Pure]> {
  let summary = "physical qubit";
  let description = [{
        A reference to the physical qubit `$index`.

        Example:
        ```mlir
        %q = oq3.physical_qubit 3 : !qcc.qubit_ref
        ```
    }];

  let arguments = (ins ConfinedAttr<I64Attr, [IntNonNegative]>:$index);
  let results = (outs Qcc_QubitRefType:$result);
  let assemblyFormat = "$index attr-dict `:` qualified(type($result))";
}

def OQ3_DeclareOp : OQ3_Op<"declare", [OQ3_WritesProgramStructure, AttrSizedOperandSegments]> {
  let summary = "classical variable declaration";
  let description = [{
        Declares the classical variable `name` with an optional initial value and returns its storage. The variable
        has one of the scalar types `bool`, `bit`, `bit[n]`, `int`, `int[n]`, `uint`, `uint[n]`, `float`, `float[n]`,
        `angle` or `angle[n]`, i.e. the element type of the result.

        The optional designator is the expression of the size `n` in the source (`int[n] x;`); the verifier checks
        that it evaluates to the size of the type. The unit attributes `input` and `output` mark `input T x;` and
        `output T x;`. Both are only valid directly in the entry function, and neither has an initial value.

        Example:
        ```mlir
        %c = oq3.declare "c" : !qcc.ref<!oq3.bit>
        %c2 = oq3.constant #oq3.int<2> : !oq3.int
        %d = oq3.declare "d" [%c2 : !oq3.int] = %bits : !oq3.bits<2> : !qcc.ref<!oq3.bits<2>>
        %n = oq3.declare input "n" : !qcc.ref<!oq3.int>
        ```
    }];

  let arguments = (ins UnitAttr:$input,
                       UnitAttr:$output,
                       StrAttr:$name,
                       Optional<OQ3_IntLike>:$designator,
                       Optional<AnyType>:$init);
  let results = (outs Res<Qcc_RefType, "the variable's storage", [MemAlloc]>:$result);
  let assemblyFormat = [{
        (`input` $input^)? (`output` $output^)? $name (` ` `[` $designator^ `:` type($designator) `]`)?
        (`=` $init^ `:` type($init))? attr-dict `:` qualified(type($result))
    }];
  let hasVerifier = 1;
}

def OQ3_SubrefOp : OQ3_Op<"subref", [Pure]> {
  let summary = "reference to a part of a variable";
  let description = [{
        The l-value `c[i]`, `c[a:b]`, or `c` indexed by a set `{a, b}`: a reference to one or several bits of the
        variable that `ref` holds, a bit register or a sized integer or angle. An integer index yields a `!oq3.bit`, a
        range or a set a `!oq3.bits<m>`. A negative index counts from the end. A range or set must be a constant
        expression that selects at least one bit.

        Example:
        ```mlir
        %c0 = oq3.subref %c[%i] : !qcc.ref<!oq3.bits<2>>, !oq3.int -> !qcc.ref<!oq3.bit>
        %cs = oq3.subref %c[%r] : !qcc.ref<!oq3.bits<4>>, !oq3.range -> !qcc.ref<!oq3.bits<2>>
        ```
    }];

  let arguments = (ins Qcc_RefType:$ref, AnyType:$index);
  let results = (outs Qcc_RefType:$result);
  let assemblyFormat = [{
        $ref `[` $index `]` attr-dict `:` qualified(type($ref)) `,` qualified(type($index)) `->`
        qualified(type($result))
    }];
  let hasVerifier = 1;
}

def OQ3_ConstOp : OQ3_Op<"const", [Symbol, HasParent<"::mlir::ModuleOp">, IsolatedFromAbove, SingleBlock]> {
  let summary = "global constant";
  let description = [{
        A global `const` declaration. It is a symbol of the module, whose position in the program is marked by an
        `oq3.defined` in the entry body. The region holds the initializer, the source expression, and yields the
        value. It sees other global constants through `oq3.get_const`.

        It is a symbol, and not a plain `oq3.constant`, because the spec makes global `const` variables visible inside
        the bodies of `def`, `gate` and other isolated scopes (scope.rst), which a local SSA value cannot be.

        Example:
        ```mlir
        oq3.const @n : si32 {
          %lit = oq3.constant #oq3.int<2> : !oq3.int
          %two = oq3.cast %lit implicit : !oq3.int -> si32
          oq3.yield %two : si32
        }
        ```
    }];

  let arguments = (ins SymbolNameAttr:$sym_name, TypeAttr:$type);
  let regions = (region SizedRegion<1>:$body);
  let assemblyFormat = "$sym_name `:` $type attr-dict-with-keyword $body";
  let hasVerifier = 1;
  let hasRegionVerifier = 1;
}

def OQ3_YieldOp : OQ3_Op<"yield", [Terminator, Pure, HasParent<"ConstOp">]> {
  let summary = "result of a region";
  let description = [{
        Terminates the region of an `oq3.const` and yields its value.

        Example:
        ```mlir
        oq3.yield %v : si32
        ```
    }];

  let arguments = (ins AnyType:$value);
  let assemblyFormat = "$value attr-dict `:` qualified(type($value))";
}

def OQ3_GetConstOp : OQ3_Op<"get_const", [Pure, DeclareOpInterfaceMethods<SymbolUserOpInterface>]> {
  let summary = "use of a global constant";
  let description = [{
        The value of the global constant `constant`. Valid everywhere, also in isolated regions.

        Example:
        ```mlir
        %n = oq3.get_const @n : si32
        ```
    }];

  let arguments = (ins FlatSymbolRefAttr:$constant);
  let results = (outs AnyType:$result);
  let assemblyFormat = "$constant attr-dict `:` qualified(type($result))";
}

def OQ3_CompoundAssignOp : OQ3_Op<"compound_assign"> {
  let summary = "compound assignment";
  let description = [{
        `x op= e;`: reads and writes the variable that `ref` refers to. `kind` is one of `add`, `sub`, `mul`, `div`,
        `mod`, `pow`, `and`, `or`, `xor`, `shl` and `shr`. The types are those of the binary operator.

        Example:
        ```mlir
        oq3.compound_assign add %b, %a : !qcc.ref<si32>, si32
        ```
    }];

  let arguments = (ins OQ3_BinaryKindAttr:$kind,
                       Arg<Qcc_RefType, "the variable to update", [MemRead, MemWrite]>:$ref,
                       AnyType:$value);
  let assemblyFormat = "$kind $ref `,` $value attr-dict `:` qualified(type($ref)) `,` qualified(type($value))";
  let hasVerifier = 1;
}

//===----------------------------------------------------------------------===//
// Qubit aliasing
//===----------------------------------------------------------------------===//

def OQ3_QubitIndexOp : OQ3_Op<"qubit_index", [Pure]> {
  let summary = "qubit of a register";
  let description = [{
        `q[i]`: a reference to qubit `i` of the register `reg`. A negative index counts from the end.

        Example:
        ```mlir
        %q0 = oq3.qubit_index %q[%i] : !oq3.qreg<2>, !oq3.int
        ```
    }];

  let arguments = (ins OQ3_QRegType:$reg, OQ3_IntLike:$index);
  let results = (outs Qcc_QubitRefType:$result);
  let assemblyFormat = "$reg `[` $index `]` attr-dict `:` qualified(type($reg)) `,` type($index)";
  let hasVerifier = 1;
}

//===----------------------------------------------------------------------===//
// Expressions
//===----------------------------------------------------------------------===//

def OQ3_ConstantOp : OQ3_Op<"constant", [Pure, AllTypesMatch<["value", "result"]>]> {
  let summary = "literal";
  let description = [{
        A literal:
         - Integer literal attribute: `#oq3.int<42>` producing a value of type `!oq3.int`.
         - Floating-point literal attribute: `#oq3.float<"1.5e3">` producing a value of type `!oq3.float`.
         - Bitstring literal attribute: `#oq3.bitstring<"0101">` producing a value of type `!oq3.bits<4>`.
         - Boolean literal attribute: `true` or `false` producing a value of type `i1`.
         - Sized `IntegerAttr` producing a value of type `siN` or `uiN`.
         - Sized `FloatAttr` producing a value of type `fN`.
         - `#qcc.angle<n, v>` producing a value of type `!qcc.angle<n>`.

        Example:
        ```mlir
        %c = oq3.constant #oq3.int<31> : !oq3.int
        %f = oq3.constant #oq3.float<"1.5e3"> : !oq3.float
        %b = oq3.constant #oq3.bitstring<"0101"> : !oq3.bits<4>
        %t = oq3.constant true
        ```
    }];

  let arguments = (ins TypedAttrInterface:$value);
  let results = (outs AnyType:$result);
  let assemblyFormat = "$value attr-dict";
  let hasVerifier = 1;
}

def OQ3_MathConstantOp : OQ3_Op<"math_constant", [Pure]> {
  let summary = "built-in math constant";
  let description = [{
        One of the constants `pi`, `tau`, and `euler`.

        Example:
        ```mlir
        %pi = oq3.math_constant pi : !oq3.float
        ```
    }];

  let arguments = (ins OQ3_MathConstantKindAttr:$kind);
  let results = (outs OQ3_NativeFloatType:$result);
  let assemblyFormat = "$kind attr-dict `:` qualified(type($result))";
}

def OQ3_UnaryOp : OQ3_Op<"unary", [Pure, SameOperandsAndResultType]> {
  let summary = "unary operator";
  let description = [{
        Unary operators: Negation, bitwise and logical inversion.

        Example:
        ```mlir
        %neg = oq3.unary neg %x : !oq3.float
        ```
    }];

  let arguments = (ins OQ3_UnaryKindAttr:$kind, AnyType:$operand);
  let results = (outs AnyType:$result);
  let assemblyFormat = "$kind $operand attr-dict `:` type($result)";
  let hasVerifier = 1;
}

def OQ3_BinaryOp : OQ3_Op<"binary", [Pure]> {
  let summary = "binary operator";
  let description = [{
        The binary operators `+ - * / % ** << >> & | ^ && || == != < <= > >=`.
        Both operands have the result type, except for

        - comparisons, which yield `i1`, and take two operands of one type,
        - shifts, whose right operand is an integer,
        - `angle * uint`, `uint * angle`, `angle / uint` (which scale an angle by an unsigned integer of its size, or
          by an unsized integer) and `angle / angle` (which yields an unsigned integer).

        Division of integers is integer division. `&&` and `||` only take `i1`.

        Example:
        ```mlir
        %sum = oq3.binary add %a, %b : !oq3.float
        %half = oq3.binary div %theta, %c2 : (!qcc.angle, !oq3.int) -> !qcc.angle
        %less = oq3.binary lt %a, %b : (!oq3.int, !oq3.int) -> i1
        ```
    }];

  let arguments = (ins OQ3_BinaryKindAttr:$kind, AnyType:$lhs, AnyType:$rhs);
  let results = (outs AnyType:$result);
  let assemblyFormat = [{
        $kind $lhs `,` $rhs attr-dict `:` custom<BinaryTypes>(type($lhs), type($rhs), type($result))
    }];
  let hasVerifier = 1;
}

def OQ3_CastOp : OQ3_Op<"cast", [Pure]> {
  let summary = "type conversion";
  let description = [{
        Converts `input` to the result type, following the spec's table of allowed casts between `bool`, `int`,
        `uint`, `float`, `angle` and `bit`. The `implicit` attribute is set for implicit casts, which are inserted
        by the importer and not printed by the exporter. An implicit cast is one step of an implicit promotion
        (`int → angle` takes two: `int → float → angle`), or converts one of the integer constants 0 and 1 to `bit`
        or `bool`.

        Example:
        ```mlir
        %f = oq3.cast %i implicit : !oq3.int -> !oq3.float
        %u = oq3.cast %f : !oq3.float -> ui8
        ```
    }];

  let arguments = (ins AnyType:$input, UnitAttr:$implicit);
  let results = (outs AnyType:$result);
  let assemblyFormat = "$input (`implicit` $implicit^)? attr-dict `:` type($input) `->` type($result)";
  let hasVerifier = 1;
}

def OQ3_BuiltinCallOp : OQ3_Op<"builtin_call", [Pure]> {
  let summary = "call of a built-in function";
  let description = [{
        A call of one of the spec's built-in functions `arccos`, `arcsin`, `arctan`, `ceiling`, `cos`, `exp`,
        `floor`, `log`, `mod`, `popcount`, `rotl`, `rotr`, `sin`, `sqrt` and `tan`, or of `pow` in the versions before
        3.2.

        Example:
        ```mlir
        %s = oq3.builtin_call sin(%x : !oq3.float) : !oq3.float
        %r = oq3.builtin_call rotl(%b, %d : !oq3.bits<8>, !oq3.int) : !oq3.bits<8>
        ```
    }];

  let arguments = (ins OQ3_BuiltinFunctionAttr:$function, Variadic<AnyType>:$args);
  let results = (outs AnyType:$result);
  let assemblyFormat = "$function `(` $args `:` qualified(type($args)) `)` attr-dict `:` qualified(type($result))";
  let hasVerifier = 1;
}

def OQ3_IndexOp : OQ3_Op<"index", [Pure]> {
  let summary = "index or slice of a value";
  let description = [{
        The r-value `v[i]`, `v[a:b]`, or `v` indexed by a set `{a, b}`, of a bit register, a sized integer or a sized
        angle. An integer index yields a `!oq3.bit`, a range or a set a `!oq3.bits<m>`. A negative index counts from
        the end. A range or set must be a constant expression that selects at least one bit.

        Example:
        ```mlir
        %b = oq3.index %c[%i] : !oq3.bits<4>, !oq3.int -> !oq3.bit
        %s = oq3.index %c[%r] : !oq3.bits<4>, !oq3.range -> !oq3.bits<2>
        ```
    }];

  let arguments = (ins AnyType:$value, AnyType:$index);
  let results = (outs AnyType:$result);
  let assemblyFormat = [{
        $value `[` $index `]` attr-dict `:` qualified(type($value)) `,` qualified(type($index)) `->`
        qualified(type($result))
    }];
  let hasVerifier = 1;
}

def OQ3_RangeOp : OQ3_Op<"range", [Pure, AttrSizedOperandSegments]> {
  let summary = "index range";
  let description = [{
        The range `start:stop` or `start:step:stop` of an index operation. Each part is optional, and both ends are
        included. The parts are integers.

        Example:
        ```mlir
        %r = oq3.range start %a : !oq3.int stop %b : !oq3.int
        ```
    }];

  let arguments = (ins Optional<OQ3_IntLike>:$start, Optional<OQ3_IntLike>:$step, Optional<OQ3_IntLike>:$stop);
  let results = (outs OQ3_RangeType:$result);
  let assemblyFormat = [{
        (`start` $start^ `:` qualified(type($start)))? (`step` $step^ `:` qualified(type($step)))?
        (`stop` $stop^ `:` qualified(type($stop)))? attr-dict
    }];
}

def OQ3_SetOp : OQ3_Op<"set", [Pure]> {
  let summary = "index set";
  let description = [{
        The discrete set `{a, b, c}` of an index operation. The elements are integers.

        Example:
        ```mlir
        %s = oq3.set %a, %b : !oq3.int, !oq3.int
        ```
    }];

  let arguments = (ins Variadic<OQ3_IntLike>:$elements);
  let results = (outs OQ3_SetType:$result);
  let assemblyFormat = "$elements `:` qualified(type($elements)) attr-dict";
  let hasVerifier = 1;
}

def OQ3_DiscardOp : OQ3_Op<"discard", [OQ3_WritesProgramStructure]> {
  let summary = "expression statement";
  let description = [{
        An expression whose value is unused, as in `a + b;`. The op keeps the expression alive.

        Example:
        ```mlir
        oq3.discard %sum : !oq3.int
        ```
    }];

  let arguments = (ins AnyType:$value);
  let assemblyFormat = "$value attr-dict `:` qualified(type($value))";
  let hasVerifier = 1;
}

def OQ3_MeasureOp : OQ3_Op<"measure"> {
  let summary = "measurement";
  let description = [{
        `c = measure q`: measures a qubit into a bit, or a register of `n` qubits into `n` bits.

        Example:
        ```mlir
        %m = oq3.measure %q : !oq3.qreg<2> -> !oq3.bits<2>
        qcc.ref.store %m, %c : !qcc.ref<!oq3.bits<2>>
        ```
    }];

  let arguments = (ins OQ3_QubitOrRegister:$qubits);
  let results = (outs AnyTypeOf<[OQ3_BitType, OQ3_BitsType]>:$result);
  let assemblyFormat = "$qubits attr-dict `:` qualified(type($qubits)) `->` qualified(type($result))";
  let hasVerifier = 1;
}

//===----------------------------------------------------------------------===//
// Quantum instructions
//===----------------------------------------------------------------------===//

def OQ3_GateCallOp : OQ3_Op<"gate_call", [AttrSizedOperandSegments,
                                         DeclareOpInterfaceMethods<SymbolUserOpInterface>]> {
  let summary = "gate application";
  let description = [{
        Applies the gate `callee` with the angle parameters `params` to `qubits`. The callee is a standard gate of
        `stdgates.inc` (if included) or one of the built-in gates `U` and `gphase`. Register operands broadcast: all of them have the same size, and the gate is
        applied once per index.

        Example:
        ```mlir
        oq3.gate_call @rx(%theta : !qcc.angle) [%q : !qcc.qubit_ref]
        oq3.gate_call @cx [%q0, %q1 : !qcc.qubit_ref, !qcc.qubit_ref]
        oq3.gate_call @gphase(%gamma : !qcc.angle)
        ```
    }];

  let arguments = (ins FlatSymbolRefAttr:$callee,
                       Variadic<Qcc_AngleType>:$params,
                       Variadic<OQ3_QubitOrRegister>:$qubits);
  let assemblyFormat = [{
        $callee (`(` $params^ `:` type($params) `)`)? (`[` $qubits^ `:` type($qubits) `]`)? attr-dict
    }];
  let hasVerifier = 1;
}

def OQ3_ResetOp : OQ3_Op<"reset"> {
  let summary = "reset to |0>";
  let description = [{
        `reset q;`: resets a qubit, or every qubit of a register, to |0⟩.

        Example:
        ```mlir
        oq3.reset %q : !qcc.qubit_ref
        ```
    }];

  let arguments = (ins OQ3_QubitOrRegister:$qubits);
  let assemblyFormat = "$qubits attr-dict `:` type($qubits)";
}

def OQ3_BarrierOp : OQ3_Op<"barrier"> {
  let summary = "barrier";
  let description = [{
        `barrier q, r;`: no operation may be moved across the barrier on the given qubits. Without operands, the
        barrier applies to all qubits.

        Example:
        ```mlir
        oq3.barrier [%q, %r : !oq3.qreg<2>, !qcc.qubit_ref]
        oq3.barrier
        ```
    }];

  let arguments = (ins Variadic<OQ3_QubitOrRegister>:$qubits);
  let assemblyFormat = "(` ` `[` $qubits^ `:` type($qubits) `]`)? attr-dict";
}

#endif // INCLUDE_QCC_DIALECT_OQ3_IR_OQ3OPS_TD_
