add_mlir_library(
  QCCCompiler
  Compiler.cpp
  LINK_LIBS
  MLIRPass
  MLIRTransforms
  # Dialects
  MLIRFuncDialect
  MLIRSCFDialect
  MLIRAffineDialect
  MLIRTensorDialect
  MLIRLinalgDialect
  MLIRBufferizationDialect
  QCCJaspDialect
  # Passes
  MLIRLinalgTransforms
  MLIRMemRefTransforms
  MLIRSCFTransforms
  MLIRAffineToStandard
  MLIRAffineTransforms
  MLIRTensorTransforms
  MLIRBufferizationTransforms
  QCCAffineRaise
  QCCJaspToQRef
  QCCOQ3ToQRef
  QCCOQ3Transforms
  QCCQccTransforms
  QCCQRefTransforms
  QCCQuantumDevice
  # Extensions/Interfaces
  MLIRTransformUtils)
