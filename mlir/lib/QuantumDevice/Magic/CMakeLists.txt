add_mlir_library(
  QCCQuantumDeviceMagic
  MagicPipeline.cpp
  LINK_LIBS
  MLIRPass
  MLIRTransforms
  # Dialects
  MLIRFuncDialect
  # Passes
  QCCMagicTransforms
  QCCQCToQRef
  QCCQCircToMagic
  QCCQCircTransforms
  QCCQRefToQCirc
  QCCQccTransforms)
