cmake_minimum_required(VERSION 3.25)

# Only serialize the counter updates, leaving the tools free to overlap.
function(record delta)
  file(LOCK "${LOG}/counter.lock" GUARD FUNCTION)
  file(READ "${LOG}/active" active)
  math(EXPR active "${active} + (${delta})")
  file(WRITE "${LOG}/active" "${active}")

  file(READ "${LOG}/peak" peak)
  if(active GREATER peak)
    file(WRITE "${LOG}/peak" "${active}")
    if(active EQUAL "$ENV{TIDY_PROBE_JOBS}")
      file(TOUCH "${LOG}/ready")
    endif()
  endif()
endfunction()

record(1)
execute_process(COMMAND "${CMAKE_COMMAND}" "-DLOG=${LOG}" -P "${CMAKE_CURRENT_LIST_DIR}/wait.cmake" TIMEOUT 20 COMMAND_ERROR_IS_FATAL ANY)

math(EXPR last "${CMAKE_ARGC} - 1")
get_filename_component(source "${CMAKE_ARGV${last}}" NAME)
set(mode tidy)
foreach(i RANGE ${last})
  if(CMAKE_ARGV${i} STREQUAL "--fix")
    set(mode tidy-fix)
  endif()
endforeach()

file(APPEND "${LOG}/${source}.calls" "${mode}\n")
record(-1)
