cmake_minimum_required(VERSION 3.28)

# Start without module maps or compiled interfaces and edit only the test copy.
string(RANDOM suffix)
set(work "${CMAKE_CURRENT_BINARY_DIR}/modules-${suffix}")
set(source "${work}/src")
set(build "${work}/build")

foreach(file IN ITEMS CMakeLists.txt .clang-tidy answer.cppm importer.cpp)
  configure_file("${CMAKE_CURRENT_LIST_DIR}/${file}" "${source}/${file}" COPYONLY)
endforeach()

execute_process(COMMAND "${CMAKE_COMMAND}" -S "${source}" -B "${build}" -G Ninja "-DTIDY_ROOT=${CMAKE_CURRENT_LIST_DIR}/../.." "-DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}" "-DCLANG_TIDY_EXE=${CLANG_TIDY_EXE}"
                        COMMAND_ERROR_IS_FATAL ANY)

function(expect_tidy check)
  execute_process(
    COMMAND "${CMAKE_COMMAND}" --build "${build}" --target tidy
    OUTPUT_VARIABLE log
    ERROR_VARIABLE log ECHO_OUTPUT_VARIABLE ECHO_ERROR_VARIABLE COMMAND_ERROR_IS_FATAL ANY)

  foreach(unit IN LISTS ARGN)
    if(NOT log MATCHES "${unit}:[^\n]*\\[${check}\\]")
      message(FATAL_ERROR "Missing ${check} diagnostic in ${unit}")
    endif()
  endforeach()
endfunction()

# Both translation units must be checked directly on a clean build.
expect_tidy(modernize-use-trailing-return-type answer.cppm importer.cpp)

# Only a fresh interface and another check of the untouched importer reveal this conversion.
file(READ "${source}/answer.cppm" interface)
string(REPLACE "int answer" "bool answer" interface "${interface}")
file(WRITE "${source}/answer.cppm" "${interface}")
expect_tidy(readability-implicit-bool-conversion importer.cpp)

file(REMOVE_RECURSE "${work}")
