# Create test executables separately
add_executable(test_main test_main.cpp test_common.cpp test1.cpp test2.cpp)
target_tidy_sources(test_main)

add_executable(test_header_check test_header_check.cpp test_header.h)
target_tidy_sources(test_header_check)

# Use the installed package in a standalone project.
set(consumer "${CMAKE_CURRENT_BINARY_DIR}/consumer/build")
add_test(NAME install_for_consumer COMMAND "${CMAKE_COMMAND}" --build "${CMAKE_BINARY_DIR}" --target install)
set_tests_properties(install_for_consumer PROPERTIES FIXTURES_SETUP install_fixture)

add_test(NAME consumer_test COMMAND "${CMAKE_COMMAND}" --fresh -G "${CMAKE_GENERATOR}" -S "${CMAKE_CURRENT_SOURCE_DIR}/consumer" -B "${consumer}" "-DTIDY_PREFIX=${CMAKE_INSTALL_PREFIX}"
                                    "-DTIDY_VERSION=${PROJECT_VERSION}" -DCMAKE_EXPORT_COMPILE_COMMANDS=ON)
set_tests_properties(consumer_test PROPERTIES FIXTURES_REQUIRED install_fixture)

add_test(NAME consumer_build_test COMMAND "${CMAKE_COMMAND}" --build "${consumer}")
set_tests_properties(consumer_build_test PROPERTIES DEPENDS consumer_test)

add_test(NAME consumer_tidy_test COMMAND "${CMAKE_COMMAND}" --build "${consumer}" --target tidy)
set_tests_properties(consumer_tidy_test PROPERTIES DEPENDS consumer_build_test)

# Exercise the active generator, including native Ninja pools and Make's job slots.
add_test(NAME tidy_jobs COMMAND "${CMAKE_COMMAND}" "-DGENERATOR=${CMAKE_GENERATOR}" -P "${CMAKE_CURRENT_SOURCE_DIR}/jobs/run.cmake")
add_test(NAME tidy_inputs COMMAND "${CMAKE_COMMAND}" "-DGENERATOR=${CMAKE_GENERATOR}" -P "${CMAKE_CURRENT_SOURCE_DIR}/inputs/run.cmake")

# A module interface built by one Clang release cannot be loaded by another.
if(CMAKE_VERSION VERSION_GREATER_EQUAL 3.28
   AND CMAKE_GENERATOR STREQUAL "Ninja"
   AND CMAKE_CXX_COMPILER_ID STREQUAL "Clang"
   AND CMAKE_CXX_COMPILER_VERSION VERSION_GREATER_EQUAL 16
   AND CMAKE_CXX_COMPILER_FRONTEND_VARIANT STREQUAL "GNU"
   AND CMAKE_CXX_COMPILER_CLANG_SCAN_DEPS)
  find_program(
    CLANG_TIDY_EXE
    NAMES clang-tidy
          clang-tidy-22
          clang-tidy-21
          clang-tidy-20
          clang-tidy-19
          clang-tidy-18
          clang-tidy-17
          clang-tidy-16
          REQUIRED)
  execute_process(COMMAND "${CLANG_TIDY_EXE}" --version OUTPUT_VARIABLE version COMMAND_ERROR_IS_FATAL ANY)
  string(REGEX MATCH "^[0-9]+" major "${CMAKE_CXX_COMPILER_VERSION}")
  if(version MATCHES "version ${major}[.]")
    add_test(NAME tidy_modules COMMAND "${CMAKE_COMMAND}" "-DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}" "-DCLANG_TIDY_EXE=${CLANG_TIDY_EXE}" -P "${CMAKE_CURRENT_SOURCE_DIR}/modules/run.cmake")
  endif()
endif()
