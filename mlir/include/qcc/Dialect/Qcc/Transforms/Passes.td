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

  let dependentDialects = ["qcc::QccDialect", "qcc::magic::MagicDialect", "qcc::sc::SCDialect"];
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

def QccOneShotBufferize : Pass<"qcc-one-shot-bufferize", "mlir::ModuleOp"> {
  let summary = "One-Shot Bufferize, except for arrays of qubits.";

  let description = [{
      Runs One-Shot Bufferize like `one-shot-bufferize`, but leaves the ops on arrays of qubits
      (`tensor<?x!qcc.qubit_ref>`) alone: an array of qubits never changes, only its elements are references. So
      `qcc.alloc`, `qcc.dealloc` and `tensor` ops on arrays of qubits stay, while other tensors become memrefs.

      Precondition: only `qcc.alloc`, `qcc.dealloc` and `tensor` ops hold arrays of qubits, as operands, results or
      block arguments. In particular, no loop carries an array and no function takes or returns one. A canonicalizer
      removes an array that a loop only passes through.

      The options are those of `one-shot-bufferize` with the same names.

      TODO(#232): This pass is a workaround. It is a symptom of the fact that qubits should not be put in tensors.
      Tensors are meant to be placed into memory by bufferization. For qubits this is the wrong default behavior and
      this pass essentially opts out the qubits from this default behavior.
  }];

  let options = [
    Option<"allowReturnAllocsFromLoops", "allow-return-allocs-from-loops", "bool", /*default=*/"false",
           "Allows returning/yielding new allocations from a loop.">,
    Option<"allowUnknownOps", "allow-unknown-ops", "bool", /*default=*/"false",
           "Allows unknown (not bufferizable) ops in the input IR.">,
    Option<"bufferizeFunctionBoundaries", "bufferize-function-boundaries", "bool", /*default=*/"false",
           "Bufferize function boundaries (experimental).">
  ];

  let dependentDialects = ["mlir::bufferization::BufferizationDialect", "mlir::memref::MemRefDialect"];
}

#endif // INCLUDE_QCC_DIALECT_QCC_TRANSFORMS_PASSES_TD_
