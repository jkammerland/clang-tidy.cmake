cmake_minimum_required(VERSION 3.25)

function(check_jobs scenario target expected)
  message(STATUS "${GENERATOR} ${scenario} expects ${expected} concurrent jobs")
  string(RANDOM suffix)
  set(build "${CMAKE_CURRENT_BINARY_DIR}/jobs-${suffix}")
  execute_process(COMMAND "${CMAKE_COMMAND}" -S "${CMAKE_CURRENT_LIST_DIR}" -B "${build}" -G "${GENERATOR}" -DCMAKE_EXPORT_COMPILE_COMMANDS=ON ${ARGN} COMMAND_ERROR_IS_FATAL ANY)

  # Request more build slots than the limit. A lower limit deadlocks the barrier.
  file(WRITE "${build}/active" "0")
  file(WRITE "${build}/peak" "0")
  set(ENV{TIDY_PROBE_JOBS} "${expected}")
  execute_process(COMMAND "${CMAKE_COMMAND}" --build "${build}" --target "${target}" --parallel 8 COMMAND_ERROR_IS_FATAL ANY)

  file(READ "${build}/peak" peak)
  if(NOT peak EQUAL expected)
    message(FATAL_ERROR "Expected ${expected} concurrent jobs, got ${peak}")
  endif()

  # Check every source ran exactly once in the requested mode.
  foreach(i RANGE 1 8)
    file(READ "${build}/${i}.cpp.calls" calls)
    if(NOT calls STREQUAL "${target}\n")
      message(FATAL_ERROR "Expected one ${target} invocation for ${i}.cpp, got '${calls}'")
    endif()
  endforeach()
  file(REMOVE_RECURSE "${build}")
endfunction()

check_jobs(default tidy 4)
check_jobs(explicit tidy 2 -DTIDY_JOBS=2)
check_jobs(single tidy 1 -DTIDY_JOBS=2 -DTIDY_SINGLE_THREADED=ON)
check_jobs(terminal tidy 1 -DTIDY_JOBS=2 -DTIDY_USES_TERMINAL=ON)
check_jobs(fix tidy-fix 1 -DTIDY_JOBS=2)
