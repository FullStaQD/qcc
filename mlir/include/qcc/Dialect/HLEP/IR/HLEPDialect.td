// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#ifndef INCLUDE_QCC_DIALECT_HLEP_IR_HLEPDIALECT_TD_
#define INCLUDE_QCC_DIALECT_HLEP_IR_HLEPDIALECT_TD_

include "mlir/IR/DialectBase.td"
include "mlir/IR/AttrTypeBase.td"

//===----------------------------------------------------------------------===//
// HLEP dialect
//===----------------------------------------------------------------------===//

def HLEPDialect : Dialect {
    let summary = "Quantum part of value-semantic hybrid IR, with tools to linearize classical operations.";
    let description = [{
        Hybrid quantum-classical IR meant to serve as an
        entry point to the compilation pipeline.

        Ops of this dialect are legal in `func.func`s marked with the
        `hlep.halo` attribute. Quantum types are synthesized from classical
        types: If `T` is a classical type, then `!hlep.lin<T>` is the linear
        type with distinguished basis given by the values of `T`. For
        instance, the qubit type is `!hlep.lin<i1>`.

        Linear values are subject to linearity: They must be used exactly once
        on every control flow path. This is ensured by verifiers using control
        flow analysis.

        The distinguishing feature is the *partial linearization* op
        `hlep.lin`, which transforms a body with mixed linear and non-linear
        values into an operation of the same signature, but with *some* of the
        values linearized. This enables classical reasoning about hybrid
        programs. Partial linearization can be used to implement classical and
        quantum control flow, state preparation, and measurement.

        For quantum operations that cannot be expressed in terms of partial
        linearization, the dialect provides exponentiation of Pauli
        polynomials, an `add_phase` primitive, and a calculus of base changes
        (relevant for the Hadamard gate).

        Examples (each in a function marked `attributes { hlep.halo }`):

        Preparing a qubit in `|0>`: linearizing a classical constant.
        ```
        %q = hlep.lin () -> (!hlep.lin<i1>) {
            %zero = arith.constant false
            hlep.output (%zero : i1)
        }
        ```

        X gate: the partial linearization of classical negation.
        ```
        %out = hlep.lin (%b : i1 from %q : !hlep.lin<i1>) -> (!hlep.lin<i1>) {
            %true = arith.constant true
            %not_b = arith.xori %b, %true : i1
            hlep.output (%not_b : i1)
        }
        ```

        Hadamard gate: map `|0>`/`|1>` to the X-basis states `|+>`/`|->`,
        then reinterpret the result in the Z basis.
        ```
        %q_x = hlep.lin (%b : i1 from %q : !hlep.lin<i1>)
                -> (!hlep.lin<!hlep.x<1>>) {
            %plus = hlep.constant "+" : !hlep.x<1>
            %minus = hlep.constant "-" : !hlep.x<1>
            %s = arith.select %b, %minus, %plus : !hlep.x<1>
            hlep.output (%s : !hlep.x<1>)
        }
        %out = hlep.base_change %q_x : !hlep.lin<!hlep.x<1>> -> !hlep.lin<i1>
        ```

        Rotation about X by `%theta`: exponentiating a Pauli polynomial.
        ```
        %out = hlep.exp %theta hamiltonian<1, X[0]> %q :
            (f64, !hlep.lin<i1>) -> !hlep.lin<i1>
        ```

        Measurement in the Z basis: the delinearized bit leaves the body as
        a classical (`carrying`) result, and the qubit is consumed.
        ```
        %m = hlep.lin (%b : i1 from %q : !hlep.lin<i1>) -> (i1) {
            hlep.output () carrying (%b : i1)
        }
        ```
    }];

    let name = "hlep";
    let cppNamespace = "::qcc::hlep";
    let useDefaultTypePrinterParser = 1;
    let useDefaultAttributePrinterParser = 1;
    let hasConstantMaterializer = 1;

    let extraClassDeclaration = [{
        /// Verifies dialect attributes (e.g. `hlep.halo`) attached to
        /// arbitrary operations, such as `func.func`. See HLEPDialect.cpp.
        ::mlir::LogicalResult
        verifyOperationAttribute(::mlir::Operation *op,
                                 ::mlir::NamedAttribute attribute) override;
    }];
}

#endif // INCLUDE_QCC_DIALECT_HLEP_IR_HLEPDIALECT_TD_
