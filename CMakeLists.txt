# Learn a lot from the MLC - LLM Project
# https://github.com/mlc-ai/mlc-llm/blob/main/CMakeLists.txt

cmake_minimum_required(VERSION 3.26)
project(TILE_LANG C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

if(CMAKE_CXX_COMPILER_ID STREQUAL "GNU" AND "$ENV{CIBUILDWHEEL}")
  # Warning came from tvm submodule
  string(APPEND CMAKE_CXX_FLAGS " -Wno-dangling-reference")
endif()

set(CMAKE_MODULE_PATH ${CMAKE_MODULE_PATH} ${CMAKE_CURRENT_SOURCE_DIR}/cmake)

# Check if external TVM is specified via CMake variable
# Note: This check happens before load_tvm.cmake is included, so we check the raw CMake variable
set(USE_EXTERNAL_TVM FALSE)
if(DEFINED TVM_SOURCE)
  get_filename_component(TVM_SOURCE_ABS "${TVM_SOURCE}" ABSOLUTE)
  get_filename_component(THIRDPARTY_TVM_ABS "${CMAKE_SOURCE_DIR}/3rdparty/tvm" ABSOLUTE)
  if(NOT "${TVM_SOURCE_ABS}" STREQUAL "${THIRDPARTY_TVM_ABS}")
    set(USE_EXTERNAL_TVM TRUE)
    message(STATUS "External TVM detected: ${TVM_SOURCE_ABS}")
  endif()
endif()

if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/.gitmodules" AND EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/.git")
  find_package(Git QUIET)
  if(Git_FOUND)
    if(USE_EXTERNAL_TVM)
      message(STATUS "External TVM specified, skipping 3rdparty/tvm submodule initialization")
      # Initialize other submodules but skip 3rdparty/tvm
      # First init all submodules
      execute_process(
        COMMAND ${GIT_EXECUTABLE} submodule init
        WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
        RESULT_VARIABLE TILELANG_GIT_SUBMODULE_INIT_RESULT
      )
      # Then update all except 3rdparty/tvm
      execute_process(
        COMMAND ${GIT_EXECUTABLE} submodule update --recursive 3rdparty/cutlass
        WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
        RESULT_VARIABLE TILELANG_GIT_SUBMODULE_RESULT
        ERROR_QUIET
      )
      message(STATUS "Other submodules initialized (3rdparty/tvm skipped)")
    else()
      execute_process(
        COMMAND ${GIT_EXECUTABLE} submodule update --init --recursive
        WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
        RESULT_VARIABLE TILELANG_GIT_SUBMODULE_RESULT
      )
      if(NOT TILELANG_GIT_SUBMODULE_RESULT EQUAL 0)
        message(
          FATAL_ERROR
            "Failed to initialize git submodules. Please run "
            "`git submodule update --init --recursive` and re-run CMake."
        )
      endif()
    endif()
  else()
    if(NOT USE_EXTERNAL_TVM)
      message(
        FATAL_ERROR
          "Git is required to initialize TileLang submodules. "
          "Please install git or fetch the submodules manually."
      )
    else()
      message(WARNING "Git not found, but external TVM specified. Skipping submodule initialization.")
    endif()
  endif()
endif()

find_program(CCACHE_PROGRAM ccache)
if(CCACHE_PROGRAM)
  message(STATUS "Using ccache: ${CCACHE_PROGRAM} with base_dir=${CMAKE_SOURCE_DIR}")
  if(APPLE)
    # Passing configs like `ccache base_dir=/xxx cc ...` is supported
    # (likely) since ccache 4.x, which has been provided by homebrew.
    # Our Linux builder image (manylinux2014 & manylinux_2_28) still
    # provides ccache 3.x and do not support this form.
    # `cibuildwheel` uses fixed folder on Linux (`/project`) as working directory,
    # so cache would work without setting `base_dir`.
    set(CCACHE_PROGRAM "${CCACHE_PROGRAM};base_dir=${CMAKE_SOURCE_DIR}")
  endif()
  set(CMAKE_C_COMPILER_LAUNCHER "${CCACHE_PROGRAM}" CACHE STRING "C compiler launcher")
  set(CMAKE_CXX_COMPILER_LAUNCHER "${CCACHE_PROGRAM}" CACHE STRING "CXX compiler launcher")
  set(CMAKE_CUDA_COMPILER_LAUNCHER "${CCACHE_PROGRAM}" CACHE STRING "CUDA compiler launcher")
else()
  find_program(SCCACHE_PROGRAM sccache)
  if(SCCACHE_PROGRAM)
    message(STATUS "Using sccache: ${SCCACHE_PROGRAM}")
    set(CMAKE_C_COMPILER_LAUNCHER "${SCCACHE_PROGRAM}" CACHE STRING "C compiler launcher")
    set(CMAKE_CXX_COMPILER_LAUNCHER "${SCCACHE_PROGRAM}" CACHE STRING "CXX compiler launcher")
    set(CMAKE_CUDA_COMPILER_LAUNCHER "${SCCACHE_PROGRAM}" CACHE STRING "CUDA compiler launcher")
  endif()
endif()

# Configs
set(TILELANG_BACKENDS CUDA ROCM METAL)

set(TILELANG_BACKEND_DOC_CUDA "Enable CUDA backend (ON/OFF/or CUDA SDK path)")
set(TILELANG_BACKEND_DOC_ROCM "Enable ROCm backend (ON/OFF/or ROCm SDK path)")
set(TILELANG_BACKEND_DOC_METAL "Enable Metal backend")

# TVM's config.cmake redefines USE_* options later, so we cache the user's choice
# (including explicit -DUSE_XXX arguments) before we include TVM and restore it
# afterwards.

macro(tilelang_define_backend_option BACKEND)
  set(_backend_var "USE_${BACKEND}")
  set(_doc "${TILELANG_BACKEND_DOC_${BACKEND}}")
  set(_user_override_var "TILELANG_USER_OVERRIDE_${_backend_var}")

  set(_user_override OFF)
  if(DEFINED ${_user_override_var})
    set(_user_override "${${_user_override_var}}")
  endif()

  if(DEFINED CACHE{${_backend_var}})
    get_property(_cache_type CACHE ${_backend_var} PROPERTY TYPE)
    if(_cache_type STREQUAL "UNINITIALIZED")
      set(_user_override ON)
    endif()
  endif()

  set(_default OFF)
  if(DEFINED ${_backend_var})
    set(_default "${${_backend_var}}")
  endif()

  option(${_backend_var} "${_doc}" "${_default}")
  # Remember if the user explicitly set this option so that later logic
  # won't auto-toggle backends they configured on the command line.
  set(${_user_override_var} ${_user_override} CACHE INTERNAL
    "User explicitly set ${_backend_var} during configuration" FORCE)
  set(TILELANG_OPTION_${_backend_var} "${${_backend_var}}")
endmacro()

foreach(BACKEND IN LISTS TILELANG_BACKENDS)
  tilelang_define_backend_option(${BACKEND})
endforeach()

set(PREBUILD_CYTHON ON)
# Configs end

include(cmake/load_tvm.cmake)

if(EXISTS ${TVM_SOURCE}/cmake/config.cmake)
  include(${TVM_SOURCE}/cmake/config.cmake)
else()
  message(FATAL_ERROR "Nor tvm provided or submodule checkout-ed.")
endif()
# Re-apply TileLang's preferred backend settings after TVM's config may have
# overridden the USE_* cache entries.
foreach(BACKEND IN LISTS TILELANG_BACKENDS)
  set(_backend_var "USE_${BACKEND}")
  set(_doc "${TILELANG_BACKEND_DOC_${BACKEND}}")
  set(${_backend_var} ${TILELANG_OPTION_${_backend_var}} CACHE STRING "${_doc}" FORCE)
  set(${_backend_var} ${TILELANG_OPTION_${_backend_var}})
endforeach()

# Include directories for TileLang
set(TILE_LANG_INCLUDES ${TVM_INCLUDES})

# Collect source files
file(GLOB TILE_LANG_SRCS
  src/*.cc
  src/layout/*.cc
  src/transform/*.cc
  src/transform/common/*.cc
  src/op/*.cc
  src/target/utils.cc
  src/target/codegen_c_host.cc
  src/target/codegen_cpp.cc
  src/target/rt_mod_cpp.cc
  # intrin_rule doesn't have system dependency
  src/target/intrin_rule*.cc
)

# Always include CPU-safe runtime helpers
list(APPEND TILE_LANG_SRCS
  src/runtime/error_helpers.cc
)

# Track if the user explicitly selected a backend via cache options.
set(TILELANG_BACKEND_USER_SELECTED OFF)
foreach(BACKEND IN LISTS TILELANG_BACKENDS)
  set(_backend_var "USE_${BACKEND}")
  set(_override_var "TILELANG_USER_OVERRIDE_${_backend_var}")
  if(${_backend_var} OR ${_override_var})
    set(TILELANG_BACKEND_USER_SELECTED ON)
  endif()
endforeach()

# Only auto-select a backend when the user didn't specify one explicitly.
if(NOT TILELANG_BACKEND_USER_SELECTED)
  if($ENV{USE_METAL})
    set(USE_METAL ON)
  elseif(APPLE)
    message(STATUS "Enable Metal support by default.")
    set(USE_METAL ON)
  elseif($ENV{USE_ROCM})
    set(USE_ROCM ON)
  else()
    if($ENV{USE_CUDA})
      set(USE_CUDA ON)
    elseif(DEFINED ENV{USE_CUDA} AND NOT $ENV{USE_CUDA})
      # Build CPU-only when we explicitly disable CUDA
      set(USE_CUDA OFF)
    else()
      message(STATUS "Enable CUDA support by default.")
      set(USE_CUDA ON)
    endif()
  endif()
endif()

if(USE_METAL)
  file(GLOB TILE_LANG_METAL_SRCS
    src/target/rt_mod_metal.cc
  )
  list(APPEND TILE_LANG_SRCS ${TILE_LANG_METAL_SRCS})
  # FIXME: CIBW failed with backtrace, why???
  set(TVM_FFI_USE_LIBBACKTRACE OFF)
elseif(USE_ROCM)
  set(CMAKE_HIP_STANDARD 17)
  include(${TVM_SOURCE}/cmake/utils/FindROCM.cmake)
  find_rocm(${USE_ROCM})
  add_compile_definitions(__HIP_PLATFORM_AMD__ __HIP_PLATFORM_HCC__=1)

  file(GLOB TILE_LANG_HIP_SRCS
    src/target/codegen_hip.cc
    src/target/rt_mod_hip.cc
  )
  list(APPEND TILE_LANG_SRCS ${TILE_LANG_HIP_SRCS})
  list(APPEND TILE_LANG_INCLUDES ${ROCM_INCLUDE_DIRS})
elseif(USE_CUDA)
  set(CMAKE_CUDA_STANDARD 17)
  find_package(CUDAToolkit REQUIRED)
  set(CMAKE_CUDA_COMPILER "${CUDAToolkit_BIN_DIR}/nvcc")
  add_compile_definitions("CUDA_MAJOR_VERSION=${CUDAToolkit_VERSION_MAJOR}")

  # Set `USE_CUDA=/usr/local/cuda-x.y`
  cmake_path(GET CUDAToolkit_BIN_DIR PARENT_PATH USE_CUDA)

  file(GLOB TILE_LANG_CUDA_SRCS
    src/runtime/runtime.cc
    src/target/ptx.cc
    src/target/codegen_cuda.cc
    src/target/codegen_py.cc
    src/target/codegen_utils.cc
    src/target/codegen_cutedsl.cc
    src/target/rt_mod_cuda.cc
    src/target/rt_mod_cutedsl.cc
  )
  list(APPEND TILE_LANG_SRCS ${TILE_LANG_CUDA_SRCS})

  list(APPEND TILE_LANG_INCLUDES ${CUDAToolkit_INCLUDE_DIRS})
endif()

set(USE_Z3      ON CACHE STRING "Use Z3 SMT solver for TileLang optimizations")
set(USE_PYPI_Z3 ON CACHE BOOL   "Use Z3 provided by PyPI z3-solver package")

if(USE_Z3 AND USE_PYPI_Z3)
  list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_LIST_DIR}/cmake/pypi-z3")
  find_package(Z3 REQUIRED)
endif()

# Include tvm after configs have been populated
if(TVM_USE_PREBUILT)
  # Use prebuilt TVM libraries
  message(STATUS "Linking against prebuilt TVM libraries")
  
  # Find prebuilt TVM libraries (check both .so and .a)
  find_library(TVM_LIB 
    NAMES tvm libtvm
    PATHS ${TVM_BUILD_DIR} 
    NO_DEFAULT_PATH
    NO_CMAKE_PATH
    NO_CMAKE_ENVIRONMENT_PATH
  )
  find_library(TVM_RUNTIME_LIB 
    NAMES tvm_runtime libtvm_runtime
    PATHS ${TVM_BUILD_DIR}
    NO_DEFAULT_PATH
    NO_CMAKE_PATH
    NO_CMAKE_ENVIRONMENT_PATH
  )
  find_library(TVM_FFI_LIB 
    NAMES tvm_ffi libtvm_ffi
    PATHS ${TVM_BUILD_DIR}
    NO_DEFAULT_PATH
    NO_CMAKE_PATH
    NO_CMAKE_ENVIRONMENT_PATH
  )
  
  # Fallback: try direct file paths
  if(NOT TVM_LIB)
    if(EXISTS ${TVM_BUILD_DIR}/libtvm.so)
      set(TVM_LIB ${TVM_BUILD_DIR}/libtvm.so)
    endif()
  endif()
  if(NOT TVM_RUNTIME_LIB)
    if(EXISTS ${TVM_BUILD_DIR}/libtvm_runtime.so)
      set(TVM_RUNTIME_LIB ${TVM_BUILD_DIR}/libtvm_runtime.so)
    endif()
  endif()
  if(NOT TVM_FFI_LIB)
    if(EXISTS ${TVM_BUILD_DIR}/libtvm_ffi.so)
      set(TVM_FFI_LIB ${TVM_BUILD_DIR}/libtvm_ffi.so)
    endif()
  endif()
  
  if(NOT TVM_LIB OR NOT TVM_RUNTIME_LIB)
    message(FATAL_ERROR "Prebuilt TVM libraries not found in ${TVM_BUILD_DIR}")
    message(FATAL_ERROR "  Looking for: libtvm.so, libtvm_runtime.so")
    message(FATAL_ERROR "  Found files:")
    execute_process(COMMAND find ${TVM_BUILD_DIR} -name "libtvm*.so" -type f 
      OUTPUT_VARIABLE FOUND_LIBS
      ERROR_QUIET
    )
    message(FATAL_ERROR "${FOUND_LIBS}")
  endif()
  
  # Create IMPORTED targets for prebuilt libraries
  add_library(tvm SHARED IMPORTED GLOBAL)
  set_target_properties(tvm PROPERTIES
    IMPORTED_LOCATION ${TVM_LIB}
    INTERFACE_INCLUDE_DIRECTORIES "${TVM_INCLUDES}"
  )
  
  add_library(tvm_runtime SHARED IMPORTED GLOBAL)
  set_target_properties(tvm_runtime PROPERTIES
    IMPORTED_LOCATION ${TVM_RUNTIME_LIB}
    INTERFACE_INCLUDE_DIRECTORIES "${TVM_INCLUDES}"
  )
  
  if(TVM_FFI_LIB)
    add_library(tvm_ffi_shared SHARED IMPORTED GLOBAL)
    set_target_properties(tvm_ffi_shared PROPERTIES
      IMPORTED_LOCATION ${TVM_FFI_LIB}
    )
  endif()
  
  message(STATUS "Found prebuilt TVM libraries:")
  message(STATUS "  libtvm: ${TVM_LIB}")
  message(STATUS "  libtvm_runtime: ${TVM_RUNTIME_LIB}")
  if(TVM_FFI_LIB)
    message(STATUS "  libtvm_ffi: ${TVM_FFI_LIB}")
  endif()
else()
  # Build TVM from source
  add_subdirectory(${TVM_SOURCE} tvm EXCLUDE_FROM_ALL)
endif()

# Resolve compile warnings in tvm
add_compile_definitions(DMLC_USE_LOGGING_LIBRARY=<tvm/runtime/logging.h>)

# Create TileLang object library
add_library(tilelang_objs OBJECT ${TILE_LANG_SRCS})

# Set debug mode compile definitions
# We open the deubg option of TVM, i.e. TVM_LOG_DEBUG
if(CMAKE_BUILD_TYPE STREQUAL "Debug")
  message(STATUS "Building TileLang with DEBUG mode")
  target_compile_definitions(tilelang_objs PRIVATE "TVM_LOG_DEBUG")
endif()

target_include_directories(tilelang_objs PRIVATE ${TILE_LANG_INCLUDES})

# Create TileLang shared libraries
add_library(tilelang SHARED $<TARGET_OBJECTS:tilelang_objs>)
add_library(tilelang_module SHARED $<TARGET_OBJECTS:tilelang_objs>)

# Link libraries based on whether using prebuilt or source-built TVM
if(TVM_BUILD_FROM_SOURCE)
  target_link_libraries(tilelang PUBLIC tvm_runtime tvm)
  target_link_libraries(tilelang_module PUBLIC tvm)
else()
  # Link against prebuilt TVM libraries
  # Use absolute paths to TVM libraries (libtvm.so and libtvm_runtime.so are in build/)
  target_link_libraries(tilelang PUBLIC ${TVM_ROOT}/build/libtvm_runtime.so ${TVM_ROOT}/build/libtvm.so)
  target_link_libraries(tilelang_module PUBLIC ${TVM_ROOT}/build/libtvm.so)
  
  # Add tvm_ffi if available (usually in build/lib/)
  if(EXISTS ${TVM_ROOT}/build/lib/libtvm_ffi.so)
    target_link_libraries(tilelang PUBLIC ${TVM_ROOT}/build/lib/libtvm_ffi.so)
    target_link_libraries(tilelang_module PUBLIC ${TVM_ROOT}/build/lib/libtvm_ffi.so)
  elseif(EXISTS ${TVM_ROOT}/build/libtvm_ffi.so)
    target_link_libraries(tilelang PUBLIC ${TVM_ROOT}/build/libtvm_ffi.so)
    target_link_libraries(tilelang_module PUBLIC ${TVM_ROOT}/build/libtvm_ffi.so)
  endif()
endif()

# Link CUDA libraries if CUDA is enabled
if(USE_CUDA)
  target_link_libraries(tilelang_module PUBLIC CUDA::cudart)
  target_link_libraries(tilelang PUBLIC CUDA::cudart)
  # cuTensorMapEncodeIm2col is part of CUDA Driver API, link libcuda
  find_library(CUDA_LIB cuda PATHS ${CUDAToolkit_LIBRARY_DIR} NO_DEFAULT_PATH)
  if(CUDA_LIB)
    target_link_libraries(tilelang_module PUBLIC ${CUDA_LIB})
    target_link_libraries(tilelang PUBLIC ${CUDA_LIB})
  else()
    # Fallback: try common CUDA library paths
    find_library(CUDA_LIB cuda PATHS /usr/local/cuda/lib64 /usr/lib/x86_64-linux-gnu)
    if(CUDA_LIB)
      target_link_libraries(tilelang_module PUBLIC ${CUDA_LIB})
      target_link_libraries(tilelang PUBLIC ${CUDA_LIB})
    endif()
  endif()
endif()

# Place dev build outputs under build/lib for consistency
set_target_properties(tilelang PROPERTIES
  LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib"
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib"
  ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib"
)
set_target_properties(tilelang_module PROPERTIES
  LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib"
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib"
  ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib"
)
# Build cython extension
find_package(Python REQUIRED COMPONENTS Interpreter Development.Module ${SKBUILD_SABI_COMPONENT})

add_custom_command(
  OUTPUT "${CMAKE_BINARY_DIR}/tilelang_cython_wrapper.cpp"
  COMMENT
    "Cythoning tilelang/jit/adapter/cython/cython_wrapper.pyx"
  COMMAND Python::Interpreter -m cython
          "${CMAKE_CURRENT_SOURCE_DIR}/tilelang/jit/adapter/cython/cython_wrapper.pyx"
          --module-name tilelang_cython_wrapper
          --cplus --output-file "${CMAKE_BINARY_DIR}/tilelang_cython_wrapper.cpp"
  DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/tilelang/jit/adapter/cython/cython_wrapper.pyx"
  VERBATIM)

if(NOT "${SKBUILD_SABI_VERSION}" STREQUAL "")
  set(USE_SABI USE_SABI ${SKBUILD_SABI_VERSION})
endif()

python_add_library(tilelang_cython_wrapper MODULE "${CMAKE_BINARY_DIR}/tilelang_cython_wrapper.cpp" ${USE_SABI} WITH_SOABI)

# Ensure dev builds drop the extension into build/lib alongside other shared libs
set_target_properties(tilelang_cython_wrapper PROPERTIES
  LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib"
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib"
  ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib"
)

# Install the extension into tilelang/lib inside the wheel
install(TARGETS tilelang_cython_wrapper
        LIBRARY DESTINATION tilelang/lib
        RUNTIME DESTINATION tilelang/lib
        ARCHIVE DESTINATION tilelang/lib)

# add python z3 lib path to rpath for running tests and dev in current folder
if(USE_Z3 AND USE_PYPI_Z3 AND NOT TVM_USE_PREBUILT)
  set_property(TARGET tvm APPEND PROPERTY BUILD_RPATH ${Python3_SITELIB}/z3/lib)
  set_property(TARGET tvm APPEND PROPERTY BUILD_RPATH ${Python3_SITELIB}/z3/bin)
endif()

if(APPLE)
  set(TILELANG_INSTALL_RPATH "@loader_path;@loader_path/../../tvm_ffi/lib")
  if(USE_Z3 AND USE_PYPI_Z3)
    # some z3 is placed in lib/ and some in bin/, we add both in rpath
    list(APPEND TILELANG_INSTALL_RPATH "@loader_path/../../z3/lib" "@loader_path/../../z3/bin")
  endif()
elseif(UNIX)
  set(TILELANG_INSTALL_RPATH "\$ORIGIN:\$ORIGIN/../../tvm_ffi/lib")
  if(USE_Z3 AND USE_PYPI_Z3)
    # cmake uses ; by default, we explicitly use : for linux
    string(APPEND TILELANG_INSTALL_RPATH ":\$ORIGIN/../../z3/lib")
  endif()
endif()

# let libtilelang to search tvm/tvm_runtime in same dir
set_target_properties(tilelang        PROPERTIES INSTALL_RPATH "${TILELANG_INSTALL_RPATH}")
set_target_properties(tilelang_module PROPERTIES INSTALL_RPATH "${TILELANG_INSTALL_RPATH}")
if(NOT TVM_USE_PREBUILT)
  set_target_properties(tvm             PROPERTIES INSTALL_RPATH "${TILELANG_INSTALL_RPATH}")
  set_target_properties(tvm_runtime     PROPERTIES INSTALL_RPATH "${TILELANG_INSTALL_RPATH}")
endif()

if(TVM_USE_PREBUILT)
  # Skip installing prebuilt TVM libraries (they're already installed elsewhere)
  install(
    TARGETS tilelang_module tilelang
    LIBRARY DESTINATION tilelang/lib
    RUNTIME DESTINATION tilelang/lib
    ARCHIVE DESTINATION tilelang/lib
  )
else()
  install(
    TARGETS tvm tvm_runtime tilelang_module tilelang
    LIBRARY DESTINATION tilelang/lib
  )
endif()
