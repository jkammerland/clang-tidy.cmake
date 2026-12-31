if(NOT COMMAND list_file_include_guard)
  include("${CMAKE_CURRENT_LIST_DIR}/list_file_include_guard.cmake")
  include("${CMAKE_CURRENT_LIST_DIR}/project_include_guard.cmake")
  include("${CMAKE_CURRENT_LIST_DIR}/project_log.cmake")
endif()
list_file_include_guard(VERSION 1.3.0)

option(ENABLE_CLANG_TIDY "Enable clang-tidy integration" ON)
option(TIDY_USES_TERMINAL "Give clang-tidy exclusive terminal access" OFF)
option(TIDY_SINGLE_THREADED "Run one clang-tidy job at a time" OFF)
option(CLANG_TIDY_USE_COLOR "Enable colored output for clang-tidy" ON)
set(TIDY_JOBS
    4
    CACHE STRING "Maximum concurrent clang-tidy checks")
set(CLANG_TIDY_FILE
    ""
    CACHE STRING "A registered source relative to the project root or an absolute path")
set(CLANG_TIDY_TARGET_NAME
    tidy
    CACHE STRING "Name of the project-wide check target")
set(CLANG_TIDY_FIX_TARGET_NAME
    "${CLANG_TIDY_TARGET_NAME}-fix"
    CACHE STRING "Name of the project-wide fix target")
set(CLANG_TIDY_HEADER_FILTER
    ""
    CACHE STRING "Override HeaderFilterRegex in .clang-tidy")
set(CLANG_TIDY_HEADER_EXCLUDE
    ""
    CACHE STRING "Override ExcludeHeaderFilterRegex in .clang-tidy")

function(target_tidy_sources target)
  if(NOT ENABLE_CLANG_TIDY)
    return()
  endif()

  get_property(targets GLOBAL PROPERTY PROJECT_TARGETS_FOR_TIDY)
  if("${target}" IN_LIST targets)
    return()
  endif()

  # Collect after the caller has added its remaining sources and subdirectories.
  if(NOT targets)
    cmake_language(DEFER DIRECTORY "${CMAKE_SOURCE_DIR}" CALL _auto_finalize_all_tidy_targets)
  endif()
  set_property(GLOBAL APPEND PROPERTY PROJECT_TARGETS_FOR_TIDY "${target}")
endfunction()

function(_tidy_setup)
  get_property(ready GLOBAL PROPERTY CLANG_TIDY_COMMON_SETUP_DONE)
  if(ready)
    return()
  endif()
  if(NOT CMAKE_EXPORT_COMPILE_COMMANDS)
    message(FATAL_ERROR "clang-tidy needs -DCMAKE_EXPORT_COMPILE_COMMANDS=ON")
  endif()
  if(NOT TIDY_JOBS MATCHES "^[1-9][0-9]*$" OR TIDY_JOBS GREATER 2147483647)
    message(FATAL_ERROR "TIDY_JOBS must be a positive integer up to 2147483647")
  endif()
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

  set(limit "${TIDY_JOBS}")
  if(TIDY_SINGLE_THREADED OR TIDY_USES_TERMINAL)
    set(limit 1)
  endif()
  set_property(GLOBAL PROPERTY _TIDY_LIMIT "${limit}")
  set_property(GLOBAL PROPERTY _TIDY_NEXT_SLOT 0)

  if(CMAKE_GENERATOR MATCHES "^Ninja" AND NOT TIDY_USES_TERMINAL)
    # Setting the global property replaces the CMAKE_JOB_POOLS fallback.
    get_property(
      has_pools GLOBAL
      PROPERTY JOB_POOLS
      SET)
    if(NOT has_pools AND CMAKE_JOB_POOLS)
      set_property(GLOBAL PROPERTY JOB_POOLS "${CMAKE_JOB_POOLS}")
    endif()
    set_property(GLOBAL APPEND PROPERTY JOB_POOLS "clang_tidy_checks=${limit}")
  endif()

  if(NOT "${CLANG_TIDY_FILE}" STREQUAL "")
    cmake_path(
      ABSOLUTE_PATH
      CLANG_TIDY_FILE
      BASE_DIRECTORY
      "${CMAKE_SOURCE_DIR}"
      NORMALIZE
      OUTPUT_VARIABLE
      selected)
    if(NOT EXISTS "${selected}" OR IS_DIRECTORY "${selected}")
      message(FATAL_ERROR "CLANG_TIDY_FILE does not name a source file: ${selected}")
    endif()
    set_property(GLOBAL PROPERTY _TIDY_SELECTION "${selected}")
  endif()
  set_property(GLOBAL PROPERTY CLANG_TIDY_COMMON_SETUP_DONE TRUE)
endfunction()

function(_tidy_job job file fix objects)
  # clang-tidy processes every compile command for a shared source. Accumulate object dependencies from every owning target before generation.
  if(TARGET "${job}")
    set_property(
      TARGET "${job}"
      APPEND
      PROPERTY _TIDY_OBJECTS "${objects}")
    return()
  endif()

  set(args "-p=${CMAKE_BINARY_DIR}")
  if(CLANG_TIDY_USE_COLOR)
    list(APPEND args --use-color)
  endif()
  if(CLANG_TIDY_HEADER_FILTER)
    list(APPEND args "--header-filter=${CLANG_TIDY_HEADER_FILTER}")
  endif()
  if(CLANG_TIDY_HEADER_EXCLUDE)
    list(APPEND args "--exclude-header-filter=${CLANG_TIDY_HEADER_EXCLUDE}")
  endif()

  set(scheduling)
  if(TIDY_USES_TERMINAL)
    set(scheduling USES_TERMINAL)
  elseif(CMAKE_GENERATOR MATCHES "^Ninja")
    set(scheduling JOB_POOL clang_tidy_checks)
  endif()

  set(launcher)
  if(fix)
    list(APPEND args --fix)
    set(slot 0)
  elseif(NOT CMAKE_GENERATOR MATCHES "^Ninja")
    get_property(slot GLOBAL PROPERTY _TIDY_NEXT_SLOT)
    get_property(limit GLOBAL PROPERTY _TIDY_LIMIT)
    math(EXPR next "(${slot} + 1) % ${limit}")
    set_property(GLOBAL PROPERTY _TIDY_NEXT_SLOT "${next}")
  endif()
  if(fix OR NOT CMAKE_GENERATOR MATCHES "^Ninja")
    set(launcher "${CMAKE_COMMAND}" "-Dslot=${CMAKE_BINARY_DIR}/CMakeFiles/clang-tidy/${slot}.lock" -P "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/run_tidy.cmake" --)
  endif()

  # An explicit check must see included headers and nested .clang-tidy files as well as the source.
  add_custom_target(
    ${job}
    COMMAND ${launcher} ${CLANG_TIDY_EXE} ${args} "${file}"
    DEPENDS "$<GENEX_EVAL:$<TARGET_PROPERTY:${job},_TIDY_OBJECTS>>"
    WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}"
    COMMENT "Running clang-tidy on ${file}"
    VERBATIM
    ${scheduling})
  set_property(TARGET "${job}" PROPERTY _TIDY_OBJECTS "${objects}")
endfunction()

# A scanned compile command contains @...modmap. Let CMake build the object and any imported module interfaces before clang-tidy reads that response file.
function(_tidy_module_dependency target file is_interface result)
  set(${result}
      ""
      PARENT_SCOPE)
  if(CMAKE_VERSION VERSION_LESS 3.28
     OR NOT CMAKE_CXX_COMPILER_ID STREQUAL "Clang"
     OR NOT CMAKE_GENERATOR MATCHES "^Ninja")
    return()
  endif()

  if(CMAKE_VERSION VERSION_GREATER_EQUAL 4.4)
    set(objects "$<TARGET_OBJECTS:${target},SOURCE_FILES:${file}>")
  else()
    set(objects "$<TARGET_OBJECTS:${target}>")
  endif()

  get_source_file_property(scan "${file}" TARGET_DIRECTORY "${target}" CXX_SCAN_FOR_MODULES)
  if(scan STREQUAL "NOTFOUND")
    get_target_property(scan "${target}" CXX_SCAN_FOR_MODULES)
  endif()
  if(is_interface OR scan)
    set(${result}
        "${objects}"
        PARENT_SCOPE)
  elseif(scan STREQUAL "scan-NOTFOUND")
    get_target_property(standard "${target}" CXX_STANDARD)
    if(standard GREATER_EQUAL 20 AND NOT standard EQUAL 98)
      set(${result}
          "${objects}"
          PARENT_SCOPE)
    else()
      # Importers may inherit the language requirement from a linked provider.
      set(features "$<TARGET_PROPERTY:${target},COMPILE_FEATURES>")
      set(inherited "$<FILTER:${features},INCLUDE,^cxx_std_2[0369]$>")
      set(${result}
          "$<$<BOOL:${inherited}>:${objects}>"
          PARENT_SCOPE)
    endif()
  endif()
endfunction()

function(_tidy_register_units target)
  get_target_property(dir "${target}" SOURCE_DIR)
  get_property(
    sources
    TARGET "${target}"
    PROPERTY SOURCES)
  get_property(
    has_selection GLOBAL
    PROPERTY _TIDY_SELECTION
    SET)
  get_property(selected GLOBAL PROPERTY _TIDY_SELECTION)

  # CXX_MODULES file sets are separate from the target's SOURCES.
  set(interfaces)
  if(CMAKE_VERSION VERSION_GREATER_EQUAL 3.28)
    get_property(
      sets
      TARGET "${target}"
      PROPERTY CXX_MODULE_SETS)
    foreach(name IN LISTS sets)
      if(name STREQUAL "CXX_MODULES")
        get_target_property(units "${target}" CXX_MODULE_SET)
      else()
        get_target_property(units "${target}" "CXX_MODULE_SET_${name}")
      endif()
      list(APPEND interfaces ${units})
    endforeach()
  endif()

  foreach(source IN LISTS interfaces sources)
    set(is_interface FALSE)
    if(source IN_LIST interfaces)
      set(is_interface TRUE)
    elseif(NOT source MATCHES "\\.(c|cpp|cc|cxx|cu|C)$")
      continue()
    endif()
    cmake_path(
      ABSOLUTE_PATH
      source
      BASE_DIRECTORY
      "${dir}"
      NORMALIZE
      OUTPUT_VARIABLE
      file)
    if(NOT EXISTS "${file}" OR (has_selection AND NOT file STREQUAL selected))
      continue()
    endif()

    # Each source has one check and one fix shared by global and per-target commands.
    cmake_path(HASH file id)
    set(check "_clang_tidy_check_${id}")
    set(fix "_clang_tidy_fix_${id}")
    _tidy_module_dependency("${target}" "${file}" "${is_interface}" objects)
    _tidy_job("${check}" "${file}" FALSE "${objects}")
    _tidy_job("${fix}" "${file}" TRUE "${objects}")
    add_dependencies("tidy-${target}" "${check}")
    add_dependencies("tidy-${target}-fix" "${fix}")
    if(has_selection)
      set_property(GLOBAL PROPERTY _TIDY_MATCHED TRUE)
    endif()
  endforeach()
endfunction()

function(finalize_clang_tidy_target target)
  if(NOT ENABLE_CLANG_TIDY)
    return()
  endif()
  get_property(registered GLOBAL PROPERTY PROJECT_TARGETS_FOR_TIDY)
  if(NOT "${target}" IN_LIST registered)
    message(WARNING "Target ${target} was not registered with target_tidy_sources()")
    return()
  endif()
  get_property(done GLOBAL PROPERTY PROJECT_FINALIZED_TARGETS_FOR_TIDY)
  if("${target}" IN_LIST done)
    return()
  endif()

  _tidy_setup()
  add_custom_target("tidy-${target}")
  add_custom_target("tidy-${target}-fix")
  _tidy_register_units("${target}")
  set_property(GLOBAL APPEND PROPERTY PROJECT_FINALIZED_TARGETS_FOR_TIDY "${target}")
endfunction()

function(_auto_finalize_all_tidy_targets)
  get_property(targets GLOBAL PROPERTY PROJECT_TARGETS_FOR_TIDY)
  if(NOT ENABLE_CLANG_TIDY OR NOT targets)
    return()
  endif()

  _tidy_setup()
  get_property(created GLOBAL PROPERTY _TIDY_AGGREGATES)
  if(NOT created)
    add_custom_target("${CLANG_TIDY_TARGET_NAME}")
    add_custom_target("${CLANG_TIDY_FIX_TARGET_NAME}")
    set_property(GLOBAL PROPERTY _TIDY_AGGREGATES TRUE)
  endif()
  foreach(target IN LISTS targets)
    finalize_clang_tidy_target("${target}")
    add_dependencies("${CLANG_TIDY_TARGET_NAME}" "tidy-${target}")
    add_dependencies("${CLANG_TIDY_FIX_TARGET_NAME}" "tidy-${target}-fix")
  endforeach()

  get_property(
    has_selection GLOBAL
    PROPERTY _TIDY_SELECTION
    SET)
  get_property(selected GLOBAL PROPERTY _TIDY_SELECTION)
  get_property(matched GLOBAL PROPERTY _TIDY_MATCHED)
  if(has_selection AND NOT matched)
    message(FATAL_ERROR "CLANG_TIDY_FILE is not a registered translation unit: ${selected}")
  endif()
endfunction()

# Explicit entry points for callers that finalize before the deferred pass.
function(register_project_sources target)
  target_tidy_sources("${target}")
endfunction()

function(finalize_tidy_target target)
  finalize_clang_tidy_target("${target}")
endfunction()

function(finalize_clang_tidy_targets)
  _auto_finalize_all_tidy_targets()
endfunction()

function(finalize_tidy_targets)
  finalize_clang_tidy_targets()
endfunction()
