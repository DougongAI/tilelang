# Support both prebuilt TVM and building from source

set(TVM_BUILD_FROM_SOURCE TRUE CACHE BOOL "Build TVM from source (if FALSE, use prebuilt libraries)")
set(TVM_SOURCE ${CMAKE_SOURCE_DIR}/3rdparty/tvm CACHE PATH "Path to TVM source directory")
set(TVM_BUILD_DIR "" CACHE PATH "Path to prebuilt TVM build directory (for prebuilt mode)")

# Priority: 1. CMake variable TVM_SOURCE, 2. Environment variable TVM_ROOT, 3. Default 3rdparty/tvm
if(DEFINED TVM_SOURCE AND NOT "${TVM_SOURCE}" STREQUAL "${CMAKE_SOURCE_DIR}/3rdparty/tvm")
  if(EXISTS ${TVM_SOURCE}/cmake/config.cmake)
    message(STATUS "Using TVM_SOURCE from CMake variable: ${TVM_SOURCE}")
  else()
    message(WARNING "TVM_SOURCE=${TVM_SOURCE} specified but config.cmake not found, falling back to default")
    set(TVM_SOURCE ${CMAKE_SOURCE_DIR}/3rdparty/tvm CACHE PATH "Path to TVM source directory" FORCE)
  endif()
elseif(DEFINED ENV{TVM_ROOT})
  if(EXISTS $ENV{TVM_ROOT}/cmake/config.cmake)
    set(TVM_SOURCE $ENV{TVM_ROOT} CACHE PATH "Path to TVM source directory" FORCE)
    message(STATUS "Using TVM_ROOT from environment variable: ${TVM_SOURCE}")
  endif()
endif()

# Check if TVM_BUILD_DIR is specified (for prebuilt mode)
if(NOT TVM_BUILD_FROM_SOURCE AND DEFINED TVM_BUILD_DIR AND EXISTS ${TVM_BUILD_DIR})
  if(EXISTS ${TVM_BUILD_DIR}/libtvm.so AND EXISTS ${TVM_BUILD_DIR}/libtvm_runtime.so)
    message(STATUS "Using prebuilt TVM from: ${TVM_BUILD_DIR}")
    set(TVM_USE_PREBUILT TRUE)
  else()
    message(WARNING "TVM_BUILD_DIR specified but libraries not found, falling back to build from source")
    set(TVM_BUILD_FROM_SOURCE TRUE)
  endif()
elseif(NOT TVM_BUILD_FROM_SOURCE)
  # Try to auto-detect TVM_BUILD_DIR from TVM_SOURCE
  if(EXISTS ${TVM_SOURCE}/build/libtvm.so AND EXISTS ${TVM_SOURCE}/build/libtvm_runtime.so)
    set(TVM_BUILD_DIR ${TVM_SOURCE}/build CACHE PATH "Path to prebuilt TVM build directory" FORCE)
    message(STATUS "Auto-detected prebuilt TVM at: ${TVM_BUILD_DIR}")
    set(TVM_USE_PREBUILT TRUE)
  else()
    message(STATUS "Prebuilt TVM not found, will build from source")
    set(TVM_BUILD_FROM_SOURCE TRUE)
  endif()
endif()

message(STATUS "Using TVM source: ${TVM_SOURCE}")
if(TVM_USE_PREBUILT)
  message(STATUS "Using prebuilt TVM libraries from: ${TVM_BUILD_DIR}")
endif()

set(TVM_INCLUDES
  ${TVM_SOURCE}/include
  ${TVM_SOURCE}/src
)

# Add dlpack include paths (check multiple possible locations)
if(EXISTS ${TVM_SOURCE}/3rdparty/dlpack/include)
  list(APPEND TVM_INCLUDES ${TVM_SOURCE}/3rdparty/dlpack/include)
elseif(EXISTS ${TVM_SOURCE}/3rdparty/dlpack)
  list(APPEND TVM_INCLUDES ${TVM_SOURCE}/3rdparty/dlpack)
endif()

# Add dmlc-core include paths
if(EXISTS ${TVM_SOURCE}/3rdparty/dmlc-core/include)
  list(APPEND TVM_INCLUDES ${TVM_SOURCE}/3rdparty/dmlc-core/include)
elseif(EXISTS ${TVM_SOURCE}/3rdparty/dmlc-core)
  list(APPEND TVM_INCLUDES ${TVM_SOURCE}/3rdparty/dmlc-core)
endif()

# Add tvm-ffi include paths
if(EXISTS ${TVM_SOURCE}/ffi/include)
  list(APPEND TVM_INCLUDES ${TVM_SOURCE}/ffi/include)
elseif(EXISTS ${TVM_SOURCE}/3rdparty/tvm-ffi/include)
  list(APPEND TVM_INCLUDES ${TVM_SOURCE}/3rdparty/tvm-ffi/include)
endif()

# Add tvm-ffi's dlpack include paths
if(EXISTS ${TVM_SOURCE}/3rdparty/tvm-ffi/3rdparty/dlpack/include)
  list(APPEND TVM_INCLUDES ${TVM_SOURCE}/3rdparty/tvm-ffi/3rdparty/dlpack/include)
endif()

# Filter out non-existent paths
set(TVM_INCLUDES_FILTERED "")
foreach(INCLUDE_PATH ${TVM_INCLUDES})
  if(EXISTS ${INCLUDE_PATH})
    list(APPEND TVM_INCLUDES_FILTERED ${INCLUDE_PATH})
  endif()
endforeach()
set(TVM_INCLUDES ${TVM_INCLUDES_FILTERED})
