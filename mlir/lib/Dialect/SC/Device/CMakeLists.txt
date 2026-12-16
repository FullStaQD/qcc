# Two libraries share this directory, and LLVM requires every source here to belong to the library being added.
set(LLVM_OPTIONAL_SOURCES SCDevice.cpp SCDeviceQDMI.cpp)

add_mlir_library(
  QCCSCDevice
  SCDevice.cpp
  LINK_LIBS
  PUBLIC
  QCCSCDialect
  QCCQccDialect
  PRIVATE
  MLIRIR
  MLIRSupport)

# The QDMI import calls QDMI's client functions, which the program that uses it links from a QDMI driver.
if(QCC_ENABLE_QDMI)
  add_mlir_library(
    QCCSCDeviceQDMI
    SCDeviceQDMI.cpp
    LINK_LIBS
    PUBLIC
    QCCSCDevice
    qdmi::qdmi
    PRIVATE
    MLIRIR
    MLIRSupport)
endif()
