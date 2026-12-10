# Test passes: they only serve the lit tests, through `qcc-opt`.
add_mlir_library(
  QCCTestSCDevice
  TestSCDevice.cpp
  LINK_LIBS
  PUBLIC
  MLIRIR
  MLIRPass
  MLIRSupport
  QCCSCDevice)
