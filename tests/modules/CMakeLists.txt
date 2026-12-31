cmake_minimum_required(VERSION 3.28)
project(module_tidy LANGUAGES CXX)

set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
set(CLANG_TIDY_USE_COLOR OFF)
include("${TIDY_ROOT}/clang_tidy_functions.cmake")

add_library(provider STATIC)
target_compile_features(provider PUBLIC cxx_std_20)
target_sources(provider PUBLIC FILE_SET interfaces TYPE CXX_MODULES FILES answer.cppm)
target_tidy_sources(provider)

add_library(importer OBJECT importer.cpp)
target_link_libraries(importer PRIVATE provider)
target_tidy_sources(importer)

# clang-tidy reads both compile commands, even when checking one importer target.
add_library(second_importer OBJECT importer.cpp)
target_link_libraries(second_importer PRIVATE provider)
target_tidy_sources(second_importer)
