// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#ifndef INCLUDE_QCC_DIALECT_QCC_TRANSFORMS_PASSES_TD_
#define INCLUDE_QCC_DIALECT_QCC_TRANSFORMS_PASSES_TD_

include "mlir/Pass/PassBase.td"

def QccAttachDevice : Pass<"qcc-attach-device", "mlir::ModuleOp"> {
  let summary = "Attaches the device description from a device file to the module.";

  let description = [{
      Reads a device file and copies its `qcc.device` attribute onto the module. A device file is a minimal module
      that carries only that attribute, so attribute aliases work:

      ```mlir
      #trap = #magic.trap<capacity = 2, couplings = [dense<0.0> : tensor<1x1xf64>,
                                                     dense<[[0.0, 1.0], [1.0, 0.0]]> : tensor<2x2xf64>]>
      module attributes {qcc.device = #magic.device<name = "two-trap", time_unit_ns = 1000, traps = [#trap, #trap]>} {}
      ```

      Fails if the file cannot be read, carries no `qcc.device` attribute, or if the module already has one.
  }];

  let options = [
    Option<"file", "file", "std::string", /*default=*/"\"\"", "Path of the device file.">
  ];

  let dependentDialects = ["qcc::QccDialect", "qcc::magic::MagicDialect"];
}

def ConvertReturnToOutputRecording : Pass<"convert-return-to-output-recording", "mlir::ModuleOp"> {
  let summary = "Replaces the results of the entry point function by record ops.";
  let description = [{
      Replaces the integer and integer-memref results of the entry point function by `qcc.record_int` and
      `qcc.record_memref` and makes it return nothing. The entry point function must have exactly one block.

      For example,

      ```mlir
      %result = some_operation() : () -> i64
      return %result : i64
      ```

      becomes

      ```mlir
      %result = some_operation() : () -> i64
      qcc.record_int %result : i64
      return
      ```

      TODO: Extend the output recording to more complex types such as tuples.
  }];

  let dependentDialects = ["mlir::func::FuncDialect", "qcc::QccDialect"];
}

def QccUnpackRecordInt : Pass<"qcc-unpack-record-int"> {
  let summary = "Splits a recorded integer that packs single bits into one record per bit.";
  let description = [{
      Qrisp returns one integer per quantum variable with the measured bits packed into it, bit `k` being qubit `k`.
      This pass replaces such a `qcc.record_int` of an `arith.ori` tree whose leaves are
      `arith.shli(arith.extui(%bit), k)` (no shift for `k = 0`), `%bit : i1`, and whose shifts are exactly
      `0 .. n-1`, by one `qcc.record_int %bit : i1` per leaf in ascending `k`:

      ```mlir
      %0 = arith.extui %m0 : i1 to i64
      %1 = arith.extui %m1 : i1 to i64
      %2 = arith.shli %1, %c1_i64 : i64
      %3 = arith.ori %0, %2 : i64
      qcc.record_int %3 : i64
      ```

      becomes

      ```mlir
      qcc.record_int %m0 : i1
      qcc.record_int %m1 : i1
      ```

      The arithmetic left without users is erased. Records of any other shape are left alone.
  }];

  let dependentDialects = ["mlir::arith::ArithDialect", "qcc::QccDialect"];
}

def QccRecordMeasurements : Pass<"qcc-record-measurements", "mlir::ModuleOp"> {
  let summary = "Records the result of every measurement as an output of the program.";
  let description = [{
      For a program that declares no outputs, records the result of every `qref.measure` of the entry point function
      with a `qcc.record_int`, in program order, right before the `return`:

      ```mlir
      %m0 = qref.measure z %q0 : !qcc.qubit_ref -> i1
      %m1 = qref.measure z %q1 : !qcc.qubit_ref -> i1
      return
      ```

      becomes

      ```mlir
      %m0 = qref.measure z %q0 : !qcc.qubit_ref -> i1
      %m1 = qref.measure z %q1 : !qcc.qubit_ref -> i1
      qcc.record_int %m0 : i1
      qcc.record_int %m1 : i1
      return
      ```

      A program declares its outputs if the entry point function has results (these are recorded by
      `convert-return-to-output-recording`) or already holds a `qcc.record_int` or `qcc.record_memref`. The pass leaves
      such a program alone.

      The entry point function must have exactly one block. A measurement in a nested region (e.g. inside an `scf.if`)
      is not supported yet, since its result is not available at the `return`.
  }];

  let dependentDialects = ["qcc::QccDialect"];
}

#endif // INCLUDE_QCC_DIALECT_QCC_TRANSFORMS_PASSES_TD_
