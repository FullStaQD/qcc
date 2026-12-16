add_executable(qcc-opt qcc-opt.cpp)
target_link_libraries(
  qcc-opt
  PRIVATE MLIRIR
          MLIROptLib
          MLIRSupport
          # Dialects
          QCCRegisterAllDialects
          # `mlir/Conversion/Passes.h` transitively pulls in openmp stuff. GCC at -O0 emits those unused symbols into
          # object files which then cause unknown symbols errors during linking if we do not add the openmp dialect
          # library.
          MLIROpenMPDialect
          # Passes
          MLIRMemRefTransforms
          MLIRArithTransforms
          MLIRFuncTransforms
          MLIRLinalgTransforms
          MLIRSCFTransforms
          MLIRTensorTransforms
          MLIRBufferizationTransforms
          QCCJaspToQRef
          MLIRFuncToLLVM
          MLIRVectorToLLVMPass
          QCCMagicTransforms
          QCCOQ3Transforms
          QCCQCircTransforms
          QCCQRefTransforms
          QCCQVecTransforms
          QCCQccTransforms
          QCCOQ3ToQRef
          QCCQRefToOQ3
          QCCQRefToQCirc
          QCCQCircToQRef
          QCCQCircToMagic
          QCCQCircToQVec
          QCCToHiSEPQ
          QCCToQIR
          QCCAffineRaise
          # Extensions/Interfaces
          MLIRTransformUtils)

if(QCC_INCLUDE_TESTS)
  target_link_libraries(qcc-opt PRIVATE QCCTestDialect QCCTestSCDevice)
  if(QCC_ENABLE_QDMI)
    target_link_libraries(qcc-opt PRIVATE QCCTestSCDeviceQDMI)
  endif()
endif()
