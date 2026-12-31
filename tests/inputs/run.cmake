cmake_minimum_required(VERSION 3.25)
string(RANDOM suffix)
set(work "${CMAKE_CURRENT_BINARY_DIR}/inputs ${suffix}")
set(source "${work}/source")
set(build "${work}/build")
configure_file("${CMAKE_CURRENT_LIST_DIR}/CMakeLists.txt" "${source}/CMakeLists.txt" COPYONLY)
set(configure
    "${CMAKE_COMMAND}"
    -G
    "${GENERATOR}"
    -S
    "${source}"
    -B
    "${build}"
    "-DTIDY_ROOT=${CMAKE_CURRENT_LIST_DIR}/../..")
set(compile "${CMAKE_COMMAND}" --build "${build}" --target)

foreach(name IN ITEMS first second unrelated)
  file(WRITE "${source}/${name}.cpp" "#include \"shared.hpp\"\nint *${name} = 0;\n")
endforeach()
file(WRITE "${source}/shared.hpp" "#pragma once\n")
file(WRITE "${source}/.clang-tidy" "Checks: '-*,modernize-use-nullptr'\n")

function(expect_failure reason)
  execute_process(
    COMMAND ${ARGN}
    RESULT_VARIABLE rc
    OUTPUT_VARIABLE log
    ERROR_VARIABLE log)
  if(rc EQUAL 0 OR NOT log MATCHES "${reason}")
    message(FATAL_ERROR "Expected a failure matching '${reason}':\n${log}")
  endif()
endfunction()

# No source changed between the successful run and either failing run.
execute_process(COMMAND ${configure} COMMAND_ERROR_IS_FATAL ANY)
execute_process(COMMAND ${compile} tidy tidy-first COMMAND_ERROR_IS_FATAL ANY)
file(APPEND "${source}/shared.hpp" "#error changed_header\n")
expect_failure(changed_header ${compile} tidy)
file(WRITE "${source}/shared.hpp" "#pragma once\n")
file(APPEND "${source}/.clang-tidy" "WarningsAsErrors: 'modernize-use-nullptr'\n")
expect_failure(modernize-use-nullptr ${compile} tidy-first)

# A typo or an unregistered file must never expand the scope of a fix.
expect_failure(CLANG_TIDY_FILE ${configure} -DCLANG_TIDY_FILE=unknown.cpp)
expect_failure(CLANG_TIDY_FILE ${configure} -DCLANG_TIDY_FILE=unrelated.cpp)
file(WRITE "${source}/unrelated-NOTFOUND" "")
expect_failure(CLANG_TIDY_FILE ${configure} -DCLANG_TIDY_FILE=unrelated-NOTFOUND)
expect_failure(TIDY_JOBS ${configure} -DCLANG_TIDY_FILE= -DTIDY_JOBS=0)
expect_failure(TIDY_JOBS ${configure} -DTIDY_JOBS=abc)

file(WRITE "${source}/.clang-tidy" "Checks: '-*,modernize-use-nullptr'\n")
execute_process(COMMAND ${configure} -DTIDY_JOBS=2 -DCLANG_TIDY_FILE=./first.cpp COMMAND_ERROR_IS_FATAL ANY)
execute_process(COMMAND ${compile} tidy-second-fix tidy-fix COMMAND_ERROR_IS_FATAL ANY)
file(READ "${source}/first.cpp" first)
file(READ "${source}/second.cpp" second)
if(NOT first MATCHES "first = nullptr" OR NOT second MATCHES "second = 0")
  message(FATAL_ERROR "Unexpected single-file fix: ${first} ${second}")
endif()
file(REMOVE_RECURSE "${work}")
