// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#ifndef INCLUDE_QCC_DIALECT_HLEP_IR_HLEPATTRS_TD_
#define INCLUDE_QCC_DIALECT_HLEP_IR_HLEPATTRS_TD_

include "mlir/IR/AttrTypeBase.td"
include "mlir/IR/BuiltinAttributeInterfaces.td"
include "HLEPDialect.td"

//===----------------------------------------------------------------------===//
// HLEP attributes
//===----------------------------------------------------------------------===//

class HLEPAttr<string name, string attrMnemonic, list<Trait> traits = []>
    : AttrDef<HLEPDialect, name, traits> {
    let mnemonic = attrMnemonic;
}

def HaloAttr : HLEPAttr<"Halo", "halo"> {
    let summary = "Marks a function as operating in a linear (haloed) context.";
    let description = [{
        Decorates a `func.func` to indicate that, within the function body,
        classical types are implicitly treated as carrying a linear halo and
        every non-purely-classical value must have exactly one use.

        Example:
        ```
        func.func @my_func() -> ... attributes { hlep.halo }
        ```

        TODO: `hlep.halo` could be printed as a bare marker in the attribute
        dictionary, which is the builtin pretty-printing shorthand for
        `UnitAttr`. Decide whether `HaloAttr` should stay a distinct (empty)
        attribute for future extension/verification, or whether usages should
        just be a builtin `UnitAttr` under the `hlep.halo` key.

        `HLEPDialect::verifyOperationAttribute` (see HLEPDialect.cpp) hooks
        into the verifier of *any* operation this attribute is attached to and
        checks that the op is function-like (`FunctionOpInterface`) and, for a
        function with a body, that its values subject to linearity are used
        exactly once.
    }];
}

def HamiltonianAttr : HLEPAttr<"Hamiltonian", "hamiltonian"> {
    let summary = "A Lie algebra element of u(2^n) in the Pauli-product basis.";
    let description = [{
        Represents an element of the Lie algebra u(2^n) of skew-hermitian
        matrices, given in the basis of n-fold Pauli products, for use as the
        generator argument of `hlep.exp`.

        Example:
        ```mlir
        #operator = hlep.hamiltonian<3, X[0] * Y[2] + 1.5 * Z[1]>
        ```

        A term with a coefficient of 1 may omit the `coefficient *` prefix, as
        in the `X[0] * Y[2]` term above. A term's factors may name each qubit
        (in `[0, qubitCount)`) at most once; qubits it does not name are
        implicitly the identity.

        The verifier checks that `qubitCount` is positive, that every
        factor's qubit index is in range and unique within its term, that no
        term has a zero coefficient, and that no two terms are identical up
        to reordering of factors.

        TODO: consider canonicalization to merge terms that differ only by the
        order qubits were declared once operator-level canonicalization
        exists.

        TODO: Perhaps allow zero-qubit terms. (Global Phase.)
    }];

    let parameters = (ins
        "int64_t":$qubitCount,
        ArrayRefParameter<"::qcc::hlep::HamiltonianTermHeader",
                          "coefficient and factor count of each term">
            :$termHeaders,
        ArrayRefParameter<"::qcc::hlep::PauliFactor",
                          "Pauli factors of all terms, flattened and grouped "
                          "by $termHeaders">:$factors
    );

    let extraClassDeclaration = [{
        /// A single summand `coefficient * factors[0] * factors[1] * ...` of a
        /// `HamiltonianAttr`.
        struct Term {
            double coefficient;
            ::llvm::ArrayRef<::qcc::hlep::PauliFactor> factors;
        };

        /// Reconstructs the structured list of terms from the flattened
        /// `coefficients`/`termSizes`/`factors` parameters.
        ::llvm::SmallVector<Term> getTerms() const;
    }];

    let hasCustomAssemblyFormat = 1;
    let genVerifyDecl = 1;
}

def BasisStateAttr : HLEPAttr<"BasisState", "basis_state", [TypedAttrInterface]> {
    let summary = "A classical literal of X- or Y-basis type.";
    let description = [{
        The value of an `!hlep.x<n>` or `!hlep.y<n>` literal.
        It is written as a string of `n` basis symbols
        (`+`/`-` for X, `>`/`<` for Y), but stored as an `n`-bit `APInt`:
        bit `i` holds the symbol at position `i` of the string (counting from
        the left, so that bit `i` refers to qubit `i`), with `+`/`>` as 0 and
        `-`/`<` as 1.

        Example:
        ```mlir
        #hlep.basis_state<"++-"> : !hlep.x<3>  // bits 0b100
        #hlep.basis_state<"><>"> : !hlep.y<3>  // bits 0b010
        ```

        The verifier checks that the type is `!hlep.x<n>` or `!hlep.y<n>` and
        that the value has `n` bits.
    }];

    let parameters = (ins
        APIntParameter<"bit `i` is 1 iff symbol `i` is `-`/`<`">:$value,
        AttributeSelfTypeParameter<"">:$type
    );

    let extraClassDeclaration = [{
        /// Parses a string of basis symbols for `type` (`!hlep.x<n>` or
        /// `!hlep.y<n>`) into an attribute, reporting malformed input through
        /// `emitError`.
        static BasisStateAttr parseSymbols(
            ::llvm::function_ref<::mlir::InFlightDiagnostic()> emitError,
            ::llvm::StringRef symbols, ::mlir::Type type);

        /// Returns the value as a string of basis symbols, bit 0 first.
        [[nodiscard]] std::string getSymbols() const;
    }];

    let hasCustomAssemblyFormat = 1;
    let genVerifyDecl = 1;
}

#endif // INCLUDE_QCC_DIALECT_HLEP_IR_HLEPATTRS_TD_
