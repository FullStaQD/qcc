# Test passes: they only serve the lit tests, through `qcc-opt`. Two libraries share this directory, and LLVM requires
# every source here to belong to the library being added.
set(LLVM_OPTIONAL_SOURCES MockQDMI.cpp TestSCDevice.cpp TestSCDeviceQDMI.cpp)

add_mlir_library(
  QCCTestSCDevice
  TestSCDevice.cpp
  LINK_LIBS
  PUBLIC
  MLIRIR
  MLIRPass
  MLIRSupport
  QCCSCDevice)

# The mock QDMI driver and the pass that imports its devices. The pass refers to the mock, so the linker keeps the
# mock's QDMI client functions, which the import calls.
if(QCC_ENABLE_QDMI)
  add_mlir_library(
    QCCTestSCDeviceQDMI
    MockQDMI.cpp
    TestSCDeviceQDMI.cpp
    LINK_LIBS
    PUBLIC
    MLIRIR
    MLIRPass
    MLIRSupport
    QCCSCDevice
    QCCSCDeviceQDMI
    qdmi::qdmi)
endif()
