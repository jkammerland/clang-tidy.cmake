cmake_minimum_required(VERSION 3.25)
project(tidy_jobs LANGUAGES CXX)

# Embedding the helper in a C++ project must not enable the C toolchain.
add_subdirectory("../.." helper EXCLUDE_FROM_ALL)
get_property(languages GLOBAL PROPERTY ENABLED_LANGUAGES)
if("C" IN_LIST languages)
  message(FATAL_ERROR "The helper enabled C in a C++-only project")
endif()

# Run the fake tool in a separate process for each translation unit.
set(CLANG_TIDY_EXE "${CMAKE_COMMAND}" "-DLOG=${CMAKE_BINARY_DIR}" -P "${CMAKE_CURRENT_LIST_DIR}/fake.cmake" --)

# Both targets must share the same job limit.
function(add_probe target first last)
  add_library(${target} STATIC)
  foreach(i RANGE ${first} ${last})
    file(WRITE "${CMAKE_BINARY_DIR}/${i}.cpp" "")
    target_sources(${target} PRIVATE "${CMAKE_BINARY_DIR}/${i}.cpp")
  endforeach()
  target_tidy_sources(${target})
endfunction()

add_probe(probe 1 4)
add_probe(other 5 8)
