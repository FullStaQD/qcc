// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#include "qcc/Config/Config.h"
#include "qcc/Conversion/AffineRaise/AffineRaise.h"
#include "qcc/Conversion/JaspToQRef/JaspToQRef.h"
#include "qcc/Conversion/OQ3ToQRef/OQ3ToQRef.h"
#include "qcc/Conversion/QCircToMagic/QCircToMagic.h"
#include "qcc/Conversion/QCircToQRef/QCircToQRef.h"
#include "qcc/Conversion/QCircToQVec/QCircToQVec.h"
#include "qcc/Conversion/QRefToOQ3/QRefToOQ3.h"
#include "qcc/Conversion/QRefToQCirc/QRefToQCirc.h"
#include "qcc/Conversion/ToHiSEPQ/ToHiSEPQ.h"
#include "qcc/Conversion/ToQIR/ToQIR.h"
#include "qcc/Dialect/Magic/Transforms/Passes.h"
#include "qcc/Dialect/OQ3/Transforms/Passes.h"
#include "qcc/Dialect/QCirc/Transforms/Passes.h"
#include "qcc/Dialect/QRef/Transforms/Passes.h"
#include "qcc/Dialect/QVec/Transforms/Passes.h"
#include "qcc/Dialect/Qcc/Transforms/Passes.h"
#include "qcc/RegisterAllDialects.h"

#include "mlir/Conversion/ArithToLLVM/ArithToLLVM.h"
#include "mlir/Conversion/FuncToLLVM/ConvertFuncToLLVM.h"
#include "mlir/Conversion/Passes.h"
#include "mlir/Dialect/Affine/Transforms/Passes.h"
#include "mlir/Dialect/Bufferization/Transforms/Passes.h"
#include "mlir/Dialect/Linalg/Passes.h"
#include "mlir/Dialect/SCF/Transforms/Passes.h"
#include "mlir/IR/DialectRegistry.h"
#include "mlir/IR/MLIRContext.h"
#include "mlir/Tools/mlir-opt/MlirOptMain.h"
#include "mlir/Transforms/Passes.h"

#if QCC_INCLUDE_TESTS
namespace qcc::test {
void registerTestDialect(mlir::DialectRegistry& registry);
void registerTestSCDevicePass();
#if QCC_ENABLE_QDMI
void registerTestSCDeviceQDMIPass();
#endif
} // namespace qcc::test
#endif

int main(int argc, char** argv) {
  mlir::DialectRegistry registry;
  qcc::registerAllDialects(registry);
#if QCC_INCLUDE_TESTS
  qcc::test::registerTestDialect(registry);
#endif

  // Builtin passes:
  mlir::registerCanonicalizerPass();
  mlir::registerCSEPass();
  mlir::registerLoopInvariantCodeMotionPass();
  mlir::registerArithToLLVMConversionPass();
  mlir::registerConvertControlFlowToLLVMPass();
  mlir::registerConvertVectorToLLVMPass();
  mlir::registerConvertLinalgToLoopsPass();
  mlir::bufferization::registerEmptyTensorToAllocTensorPass();
  mlir::bufferization::registerOneShotBufferizePass();
  mlir::bufferization::registerBufferLoopHoistingPass();
  mlir::registerMem2RegPass();
  mlir::registerSCCPPass();
  mlir::bufferization::registerPromoteBuffersToStackPass();
  mlir::registerInlinerPass();
  mlir::affine::registerAffineLoopUnroll();
  mlir::registerSCFParallelForToNestedFors();

  // Our passes
  qcc::registerAddEntrypointToMain();
  qcc::registerTmpRaiseSCFToAffinePass();
  qcc::registerWhileToFor();
  qcc::registerConvertJaspToQRef();
  qcc::registerConvertQRefToQIR();
  qcc::registerPrepToQIR();
  qcc::registerFinalizeToQIR();
  qcc::registerConvertReturnToOutputRecording();
  qcc::registerQccUnpackRecordInt();
  mlir::registerConvertFuncToLLVMPass();
  qcc::registerConvertQIRToHiSEPQIntrinsics();
  qcc::registerEmitHiSEPQStart();
  qcc::registerConvertQRefToQCirc();
  qcc::registerConvertQCircToQRef();
  qcc::registerConvertOQ3ToQRef();
  qcc::registerConvertQRefToOQ3();
  qcc::registerConvertQCircToQVec();
  qcc::registerConvertQCircToMagic();
  qcc::registerConvertQVecToHiSEPQIntrinsics();
  qcc::registerQVecMerge();
  qcc::registerQCircPasses();
  qcc::registerQRefPasses();
  qcc::magic::registerMagicPasses();
  qcc::oq3::registerOQ3Passes();
  qcc::registerQccAttachDevice();
  qcc::registerQccOneShotBufferize();

#if QCC_INCLUDE_TESTS
  qcc::test::registerTestSCDevicePass();
#if QCC_ENABLE_QDMI
  qcc::test::registerTestSCDeviceQDMIPass();
#endif
#endif

  return mlir::asMainReturnCode(mlir::MlirOptMain(argc, argv, "qcc optimizer", registry));
}
