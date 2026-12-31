cmake_minimum_required(VERSION 3.25)
project(
  clang-tidy.cmake
  VERSION 1.3.0
  LANGUAGES NONE)

if(CLANG_TIDY_CMAKE_INSTALL OR ${PROJECT_NAME}_BUILD_TESTS)
  enable_language(CXX)

  # Let the packaging helper supply its own include guards and logging when available.
  include(FetchContent)
  FetchContent_Declare(
    target_install_package
    GIT_REPOSITORY https://github.com/jkammerland/target_install_package.cmake.git
    GIT_TAG 6433c4f953e2c17eed99da15fa42f223f1c7dc98 # v7.6.0
    FIND_PACKAGE_ARGS 7.6.0 CONFIG)
  FetchContent_MakeAvailable(target_install_package)
endif()

include(clang_tidy_functions.cmake)
project_include_guard()

if(CLANG_TIDY_CMAKE_INSTALL OR ${PROJECT_NAME}_BUILD_TESTS)
  # A fetched helper sets the default install directories only in its own directory scope.
  include(GNUInstallDirs)

  # The consumer tests use the same installed package as a manual installation.
  add_library(${PROJECT_NAME} INTERFACE)
  target_install_package(
    ${PROJECT_NAME}
    ADDITIONAL_FILES
    ${CMAKE_CURRENT_LIST_DIR}/.clang-tidy
    ${CMAKE_CURRENT_LIST_DIR}/run_tidy.cmake
    ADDITIONAL_FILES_DESTINATION
    ${CMAKE_INSTALL_DATADIR}/cmake/${PROJECT_NAME}
    INCLUDE_ON_FIND_PACKAGE
    ${CMAKE_CURRENT_LIST_DIR}/list_file_include_guard.cmake
    ${CMAKE_CURRENT_LIST_DIR}/project_include_guard.cmake
    ${CMAKE_CURRENT_LIST_DIR}/project_log.cmake
    ${CMAKE_CURRENT_LIST_DIR}/clang_tidy_functions.cmake)
endif()

if(${PROJECT_NAME}_BUILD_TESTS)
  include(CTest)
  enable_testing()
  add_subdirectory(tests)
endif()
