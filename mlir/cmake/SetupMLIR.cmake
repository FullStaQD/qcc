if(DEFINED ENV{LLVM_EXTERNAL_LIT} AND NOT DEFINED LLVM_EXTERNAL_LIT)
  set(LLVM_EXTERNAL_LIT
      $ENV{LLVM_EXTERNAL_LIT}
      CACHE STRING "")
endif()

find_package(MLIR REQUIRED CONFIG)

message(STATUS "Using MLIRConfig.cmake in: ${MLIR_DIR}")
message(STATUS "Using LLVMConfig.cmake in: ${LLVM_DIR}")

list(APPEND CMAKE_MODULE_PATH "${MLIR_CMAKE_DIR}")
list(APPEND CMAKE_MODULE_PATH "${LLVM_CMAKE_DIR}")

include(TableGen)
include(AddLLVM)
include(AddMLIR)
include(${CMAKE_CURRENT_LIST_DIR}/AddQCCDoc.cmake)

# LLVMConfig.cmake sets LLVM_ENABLE_ASSERTIONS to LLVM's own setting, which hides the cache variable. A value given to
# qcc (e.g. by a preset) wins: qcc with assertions works with an LLVM without them and vice versa. Without one, qcc
# follows LLVM.
if(DEFINED CACHE{LLVM_ENABLE_ASSERTIONS})
  set(LLVM_ENABLE_ASSERTIONS $CACHE{LLVM_ENABLE_ASSERTIONS})
endif()
# GCC's uninitialized-use warnings give false positives (e.g. in LLVM's Hashing.h). LLVM's own build turns them off as
# below (llvm/cmake/config-ix.cmake), which is not part of the installed CMake modules.
if(CMAKE_CXX_COMPILER_ID STREQUAL "GNU")
  if(CMAKE_CXX_COMPILER_VERSION VERSION_LESS 15.0)
    set(USE_NO_UNINITIALIZED 1)
  else()
    set(USE_NO_MAYBE_UNINITIALIZED 1)
  endif()
endif()
# Applies LLVM_ENABLE_ASSERTIONS (undefines NDEBUG, which CMake defines for all build types but Debug), LLVM's warning
# flags and more, as in MLIR's standalone example.
include(HandleLLVMOptions)

include_directories(SYSTEM ${LLVM_INCLUDE_DIRS} ${MLIR_INCLUDE_DIRS})
include_directories(${PROJECT_SOURCE_DIR}/mlir/include)
include_directories(${PROJECT_BINARY_DIR}/mlir/include)

# A prebuilt LLVM from utils/provision-llvm-prebuilt comes with a build info. Warn if it is not the release that
# third-party/llvm/prebuilt.pin pins, e.g. after pulling a new pin. A self-built LLVM has no build info and is not
# checked. QCC_REQUIRE_PREBUILT_LLVM turns both into errors, so that a build info that is not where we expect it (e.g.
# after a change of the archive layout) can't silently skip the check.
set(QCC_LLVM_BUILD_INFO "${LLVM_BINARY_DIR}/qcc-llvm-build-info.txt")
if(QCC_REQUIRE_PREBUILT_LLVM)
  set(QCC_LLVM_PIN_MESSAGE_TYPE FATAL_ERROR)
  if(NOT EXISTS "${QCC_LLVM_BUILD_INFO}")
    message(FATAL_ERROR "QCC_REQUIRE_PREBUILT_LLVM is ON, but ${QCC_LLVM_BUILD_INFO} does not exist: this is not a "
                        "prebuilt LLVM from utils/provision-llvm-prebuilt.")
  endif()
else()
  set(QCC_LLVM_PIN_MESSAGE_TYPE WARNING)
endif()
if(EXISTS "${QCC_LLVM_BUILD_INFO}")
  set(QCC_LLVM_PIN "${PROJECT_SOURCE_DIR}/third-party/llvm/prebuilt.pin")
  # A new pin re-runs the check.
  set_property(
    DIRECTORY
    APPEND
    PROPERTY CMAKE_CONFIGURE_DEPENDS "${QCC_LLVM_PIN}")
  file(STRINGS "${QCC_LLVM_BUILD_INFO}" QCC_LLVM_TAG REGEX "^tag: ")
  file(STRINGS "${QCC_LLVM_BUILD_INFO}" QCC_LLVM_VARIANT REGEX "^variant: ")
  file(STRINGS "${QCC_LLVM_PIN}" QCC_LLVM_PINNED_TAG REGEX "^TAG=")
  string(REGEX REPLACE "^tag: " "" QCC_LLVM_TAG "${QCC_LLVM_TAG}")
  string(REGEX REPLACE "^variant: " "" QCC_LLVM_VARIANT "${QCC_LLVM_VARIANT}")
  string(REGEX REPLACE "^TAG=" "" QCC_LLVM_PINNED_TAG "${QCC_LLVM_PINNED_TAG}")
  if(NOT "${QCC_LLVM_TAG}" STREQUAL "${QCC_LLVM_PINNED_TAG}")
    message(
      ${QCC_LLVM_PIN_MESSAGE_TYPE}
      "The prebuilt LLVM in ${LLVM_BINARY_DIR} is ${QCC_LLVM_TAG}, but third-party/llvm/prebuilt.pin "
      "pins ${QCC_LLVM_PINNED_TAG}. "
      "Replace it with:\n"
      "  rm -rf -- '${LLVM_BINARY_DIR}'\n"
      "  utils/provision-llvm-prebuilt --variant ${QCC_LLVM_VARIANT} --prefix '${LLVM_BINARY_DIR}'")
  endif()
endif()
