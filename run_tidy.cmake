cmake_minimum_required(VERSION 3.25)

# Make has no job pools. Hold one slot for the lifetime of the child process. In-place fixes share a single lock across all registered targets.
file(LOCK "${slot}" GUARD PROCESS)

# Pass through everything following the script's "--", including the tool's flags.
set(command)
math(EXPR last "${CMAKE_ARGC} - 1")
foreach(index RANGE 5 ${last})
  string(REPLACE ";" "\\;" argument "${CMAKE_ARGV${index}}")
  list(APPEND command "${argument}")
endforeach()
execute_process(COMMAND ${command} COMMAND_ERROR_IS_FATAL ANY)
