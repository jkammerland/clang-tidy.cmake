cmake_minimum_required(VERSION 3.25)
project(
  clang_tidy_consumer
  VERSION 1.0.0
  LANGUAGES CXX)

find_package(clang-tidy.cmake CONFIG REQUIRED)
if(NOT EXISTS "${clang-tidy.cmake_DIR}/run_tidy.cmake")
  message(FATAL_ERROR "The installed package is missing the clang-tidy launcher")
endif()

add_executable(example main.cpp)
set_target_properties(example PROPERTIES CXX_STANDARD 11 CXX_STANDARD_REQUIRED ON)
target_tidy_sources(example)
