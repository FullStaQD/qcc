// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Compiler/Compiler.h"

#include "qcc/Conversion/AffineRaise/AffineRaise.h"
#include "qcc/Conversion/JaspToQRef/JaspToQRef.h"
#include "qcc/Conversion/OQ3ToQRef/OQ3ToQRef.h"
#include "qcc/Dialect/OQ3/Transforms/Passes.h"
#include "qcc/Dialect/QRef/Transforms/Passes.h"
#include "qcc/Dialect/Qcc/Transforms/Passes.h"
#include "qcc/QuantumDevice/QuantumDeviceRegistry.h"
#include "qcc/Target/TargetRegistry.h"

#include "mlir/Conversion/AffineToStandard/AffineToStandard.h"
#include "mlir/Dialect/Affine/Transforms/Passes.h"
#include "mlir/Dialect/Bufferization/Transforms/Passes.h"
#include "mlir/Dialect/Func/IR/FuncOps.h"
#include "mlir/Dialect/Linalg/Passes.h"
#include "mlir/Dialect/MemRef/Transforms/Passes.h"
#include "mlir/Dialect/SCF/Transforms/Passes.h"
#include "mlir/Pass/PassManager.h"
#include "mlir/Pass/PassRegistry.h"
#include "mlir/Transforms/Passes.h"

#include <llvm/ADT/StringRef.h>
#include <llvm/Support/ErrorHandling.h>

/// Lower Qrisp to qref and standard MLIR dialects.
static void addLoweringQrisp(mlir::PassManager& pm);

/// Lower OpenQASM to qref and standard MLIR dialects.
static void addLoweringOpenQasm(mlir::PassManager& pm);

namespace qcc {

/// Adds the lowering from the dialects that `frontend` emits to qref and standard MLIR dialects.
static void addLoweringFrontend(mlir::PassManager& pm, Frontend frontend) {
  switch (frontend) {
  case Frontend::Qrisp:
    addLoweringQrisp(pm);
    return;
  case Frontend::OpenQasm:
    addLoweringOpenQasm(pm);
    return;
  }
  llvm_unreachable("unhandled frontend");
}

mlir::LogicalResult buildPipeline(mlir::PassManager& pm, Frontend frontend, const Target* target,
                                  llvm::ArrayRef<FeatureFlag> features, unsigned numQubitControlLines,
                                  const QuantumDeviceKind* quantumDevice, llvm::StringRef deviceDescription) {
  if (!deviceDescription.empty()) {
    QccAttachDeviceOptions attachOptions;
    attachOptions.file = deviceDescription.str();
    pm.addPass(qcc::createQccAttachDevice(attachOptions));
  }
  addLoweringFrontend(pm, frontend);
  quantumDevice->addLoweringPasses(pm);
  return target->addLoweringPasses(pm, features, numQubitControlLines);
}

} // namespace qcc

static void addLoweringQrisp(mlir::PassManager& pm) {
  // Qrisp output contains a lot of functions that can be trivially inlined.
  pm.addPass(mlir::createInlinerPass());

  pm.addPass(qcc::createAddEntrypointToMain());

  // Lowering from Jasp to qref. In addition to the obvious conversions, the rank-0 tensors are converted to scalar
  // values (e.g. tensor<i64> becomes i64) whenever possible.
  pm.addPass(qcc::createConvertJaspToQRef());

  // Jasp's loops carry every array of qubits they use. Bufferization rejects such loops, so remove the arrays that are
  // only passed through.
  pm.addPass(mlir::createCanonicalizerPass());

  // Convert `tensor.empty` to `bufferization.alloc_tensor`, which is expected by bufferization.
  pm.addPass(mlir::bufferization::createEmptyTensorToAllocTensorPass());

  // Bufferize: tensors become memrefs, except arrays of qubits (see the pass). The options also bufferize function
  // signatures, let loops yield new allocations, and tolerate ops that cannot be bufferized.
  qcc::QccOneShotBufferizeOptions bufferizeOptions;
  bufferizeOptions.allowUnknownOps = true;
  bufferizeOptions.allowReturnAllocsFromLoops = true;
  bufferizeOptions.bufferizeFunctionBoundaries = true;
  pm.addPass(qcc::createQccOneShotBufferize(bufferizeOptions));

  // Leftover `linalg` operations are converted to `affine` loops.
  pm.addNestedPass<mlir::func::FuncOp>(mlir::createConvertLinalgToAffineLoopsPass());

  // Convert `scf.while` loops into `scf.for` loops where possible, so that they can subsequently be raised to
  // `affine.for`.
  pm.addNestedPass<mlir::func::FuncOp>(qcc::createWhileToFor());

  // Likewise for `scf.parallel` loops without results, e.g. the reset of an array of qubits.
  pm.addNestedPass<mlir::func::FuncOp>(mlir::createParallelForToNestedForsPass());

  // Raise `scf.for` loops to `affine.for` where the bounds and step permit it.
  pm.addNestedPass<mlir::func::FuncOp>(qcc::createTmpRaiseSCFToAffinePass());
  pm.addPass(mlir::createCanonicalizerPass());

  // Unroll affine loops.
  //
  // TODO: We parse the pipeline because `createLoopUnrollPass` neither passes on the -1 factor (it falls back to 4, see
  // https://github.com/llvm/llvm-project/issues/204801) nor takes the other options. The IQPE integration test needs
  // the two steps, and `unroll-num-reps=10` deals with nested loops. Find a more robust solution, see
  // https://github.com/FullStaQD/qcc/issues/111.
  mlir::affine::registerAffineLoopUnroll();
  if (failed(mlir::parsePassPipeline("func.func(affine-loop-unroll{unroll-factor=-1 unroll-full-threshold=1000}, "
                                     "affine-loop-unroll{unroll-factor=-1 unroll-num-reps=10})",
                                     pm))) {
    llvm_unreachable("pipeline is a hardcoded string and can always be parsed.");
  }

  // Lower leftover affine ops to scf.
  pm.addNestedPass<mlir::func::FuncOp>(mlir::createLowerAffinePass());

  // Dynamic to static allocation translation
  pm.addPass(mlir::createCanonicalizerPass());
  pm.addPass(qcc::createQRefAssignQubits());

  // Second cleanup
  pm.addNestedPass<mlir::func::FuncOp>(mlir::createCSEPass());

  // Whenever it makes sense (according to internal heuristics), promote a heap allocation (`memref.alloc`) to a stack
  // allocation (`memref.alloca`).
  pm.addNestedPass<mlir::func::FuncOp>(mlir::bufferization::createPromoteBuffersToStackPass());

  // Whenever it makes sense, promote stack-allocated variables (e.g. `memref<i64>`) to plain register-values (e.g.
  // `i64`).
  pm.addPass(mlir::createMem2Reg());

  // Cleanup. It also folds the extracts from the arrays of static qubits that `qref-assign-qubits` creates.
  pm.addPass(mlir::createSCCPPass());
  pm.addNestedPass<mlir::func::FuncOp>(mlir::createCanonicalizerPass());
  pm.addNestedPass<mlir::func::FuncOp>(mlir::createCSEPass());
}

static void addLoweringOpenQasm(mlir::PassManager& pm) {
  // A program without `output` declarations returns all of its variables as output.
  pm.addPass(qcc::oq3::createOQ3AutoOutput());
  // The conversion records the program's `output` variables.
  pm.addPass(qcc::createConvertOQ3ToQRef());
  pm.addNestedPass<mlir::func::FuncOp>(mlir::createCanonicalizerPass());

  // Virtual qubits (`qubit q;`) become `qcc.alloc`s. Replace them by static qubits.
  // TODO: An operation on a whole register (e.g. `h q;`) becomes an `scf.parallel` over its qubits.
  // This is not unrolled yet.
  pm.addPass(qcc::createQRefAssignQubits());

  // Classical variables are `memref.alloca`s, and an element of a register is accessed through a `memref.subview`.
  // Fold the subviews into the loads and stores.
  pm.addNestedPass<mlir::func::FuncOp>(mlir::memref::createFoldMemRefAliasOpsPass());
  // Scalar Replacement of Aggregates: Split registers into single elements.
  pm.addPass(mlir::createSROA());
  // Promote stack-allocated variables (e.g. `memref<i64>`) to plain register-values (e.g. `i64`).
  pm.addPass(mlir::createMem2Reg());

  pm.addPass(mlir::createSCCPPass());
  pm.addNestedPass<mlir::func::FuncOp>(mlir::createCanonicalizerPass());
  pm.addNestedPass<mlir::func::FuncOp>(mlir::createCSEPass());
}
