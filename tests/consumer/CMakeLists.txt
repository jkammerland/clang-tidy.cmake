cmake_minimum_required(VERSION 3.25)
project(
  clang_tidy_consumer
  VERSION 1.0.0
  LANGUAGES CXX)

if(TIDY_PREFIX)
  find_package(
    clang-tidy.cmake
    ${TIDY_VERSION}
    EXACT
    CONFIG
    REQUIRED
    PATHS
    "${TIDY_PREFIX}"
    NO_DEFAULT_PATH)
  get_property(functions_version GLOBAL PROPERTY clang_tidy_functions_cmake_INCLUDED)
  if(NOT functions_version STREQUAL TIDY_VERSION)
    message(FATAL_ERROR "Loaded clang-tidy functions ${functions_version}, expected ${TIDY_VERSION}")
  endif()
else()
  find_package(clang-tidy.cmake CONFIG REQUIRED)
endif()
if(NOT EXISTS "${clang-tidy.cmake_DIR}/run_tidy.cmake")
  message(FATAL_ERROR "The installed package is missing the clang-tidy launcher")
endif()

add_executable(example main.cpp)
set_target_properties(example PROPERTIES CXX_STANDARD 11 CXX_STANDARD_REQUIRED ON)
target_tidy_sources(example)
