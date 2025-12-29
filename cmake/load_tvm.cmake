# Support for prebuilt TVM
# Define USE_PREBUILT_TVM as a cache variable so it can be set via command line
option(USE_PREBUILT_TVM "Use prebuilt TVM libraries instead of building from source" OFF)

set(TVM_BUILD_FROM_SOURCE TRUE CACHE BOOL "Build TVM from source")
set(TVM_SOURCE ${CMAKE_SOURCE_DIR}/3rdparty/tvm)
set(TVM_PREBUILT FALSE)

# Check if TVM_ROOT points to a prebuilt TVM
# Set TVM_ROOT from environment variable or command line argument
if(DEFINED ENV{TVM_ROOT})
  set(TVM_ROOT $ENV{TVM_ROOT} CACHE PATH "Path to TVM installation")
elseif(DEFINED TVM_ROOT)
  # Already set via command line
  set(TVM_ROOT ${TVM_ROOT} CACHE PATH "Path to TVM installation")
endif()

# Only proceed if TVM_ROOT is defined
if(DEFINED TVM_ROOT)
  # Check multiple possible locations for TVM libraries
  # TVM libraries can be in build/ or build/lib/
  set(TVM_BUILD_DIR "${TVM_ROOT}/build")
  set(TVM_LIB_DIR "${TVM_ROOT}/build/lib")
  
  # Check for libraries in build/ directory first (common location)
  set(TVM_SO_PATH "${TVM_BUILD_DIR}/libtvm.so")
  set(TVM_RUNTIME_SO_PATH "${TVM_BUILD_DIR}/libtvm_runtime.so")
  
  # If not found in build/, check build/lib/
  if(NOT EXISTS ${TVM_SO_PATH})
    set(TVM_SO_PATH "${TVM_LIB_DIR}/libtvm.so")
  endif()
  if(NOT EXISTS ${TVM_RUNTIME_SO_PATH})
    set(TVM_RUNTIME_SO_PATH "${TVM_LIB_DIR}/libtvm_runtime.so")
  endif()
  
  # Determine the actual library directory
  if(EXISTS ${TVM_BUILD_DIR}/libtvm.so)
    set(TVM_LIB_DIR "${TVM_BUILD_DIR}")
  else()
    set(TVM_LIB_DIR "${TVM_ROOT}/build/lib")
  endif()
  
  if(EXISTS ${TVM_SO_PATH} AND EXISTS ${TVM_RUNTIME_SO_PATH})
    # Check if we should use prebuilt (via CMake variable)
    if(USE_PREBUILT_TVM)
      set(TVM_BUILD_FROM_SOURCE FALSE CACHE BOOL "Build TVM from source" FORCE)
      set(TVM_PREBUILT TRUE)
      # IMPORTANT: Set TVM_SOURCE to the prebuilt TVM path so headers match the libraries
      set(TVM_SOURCE ${TVM_ROOT})
      message(STATUS "Found prebuilt TVM at ${TVM_ROOT}, using prebuilt libraries")
      message(STATUS "TVM library directory: ${TVM_LIB_DIR}")
      message(STATUS "  libtvm.so: ${TVM_SO_PATH}")
      message(STATUS "  libtvm_runtime.so: ${TVM_RUNTIME_SO_PATH}")
      message(STATUS "Using TVM headers from: ${TVM_SOURCE}")
    elseif(EXISTS ${TVM_ROOT}/cmake/config.cmake)
      set(TVM_SOURCE ${TVM_ROOT})
      message(STATUS "Using TVM_ROOT from environment variable: ${TVM_SOURCE}")
      message(STATUS "Will rebuild TVM from source (set USE_PREBUILT_TVM=ON to use prebuilt)")
    endif()
  elseif(EXISTS ${TVM_ROOT}/cmake/config.cmake)
    set(TVM_SOURCE ${TVM_ROOT})
    message(STATUS "Using TVM_ROOT from environment variable: ${TVM_SOURCE}")
  endif()
endif()

message(STATUS "Using TVM source: ${TVM_SOURCE}")
message(STATUS "TVM_BUILD_FROM_SOURCE: ${TVM_BUILD_FROM_SOURCE}")

set(TVM_INCLUDES
  ${TVM_SOURCE}/include
  ${TVM_SOURCE}/src
  ${TVM_SOURCE}/3rdparty/dlpack/include
  ${TVM_SOURCE}/3rdparty/dmlc-core/include
)

if(EXISTS ${TVM_SOURCE}/ffi/include)
  list(APPEND TVM_INCLUDES ${TVM_SOURCE}/ffi/include)
elseif(EXISTS ${TVM_SOURCE}/3rdparty/tvm-ffi/include)
  list(APPEND TVM_INCLUDES ${TVM_SOURCE}/3rdparty/tvm-ffi/include)
endif()

if(EXISTS ${TVM_SOURCE}/3rdparty/tvm-ffi/3rdparty/dlpack/include)
  list(APPEND TVM_INCLUDES ${TVM_SOURCE}/3rdparty/tvm-ffi/3rdparty/dlpack/include)
endif()

# If using prebuilt TVM, set library paths
if(TVM_PREBUILT)
  # Use absolute paths for libraries
  set(TVM_LIBRARIES
    ${TVM_ROOT}/build/libtvm.so
    ${TVM_ROOT}/build/libtvm_runtime.so
  )
  # Find tvm_ffi if available (usually in build/lib/)
  if(EXISTS ${TVM_ROOT}/build/lib/libtvm_ffi.so)
    list(APPEND TVM_LIBRARIES ${TVM_ROOT}/build/lib/libtvm_ffi.so)
  elseif(EXISTS ${TVM_ROOT}/build/libtvm_ffi.so)
    list(APPEND TVM_LIBRARIES ${TVM_ROOT}/build/libtvm_ffi.so)
  endif()
  
  # Set TVM_LIB_DIR for rpath (use build/lib if it exists, otherwise build/)
  if(EXISTS ${TVM_ROOT}/build/lib)
    set(TVM_LIB_DIR "${TVM_ROOT}/build/lib")
  else()
    set(TVM_LIB_DIR "${TVM_ROOT}/build")
  endif()
endif()
