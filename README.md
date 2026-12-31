# clang-tidy.cmake

Register CMake targets and run clang-tidy with their compile commands.

```cmake
find_package(clang-tidy.cmake CONFIG REQUIRED)
add_library(math src/add.cpp src/subtract.cpp)
target_tidy_sources(math)
```

```sh
cmake -S . -B build -G Ninja -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
cmake --build build --target tidy-math
```

Use `tidy` to check all registered sources. Each run reads the current headers and
`.clang-tidy` settings. The `tidy-fix` and `tidy-math-fix` targets edit files in
place, one translation unit at a time. Fixes can affect shared headers.

- `-DTIDY_JOBS=2` limits checks to two jobs across targets. The default is four.
  A lower build limit also applies. `TIDY_SINGLE_THREADED` and `TIDY_USES_TERMINAL`
  each limit checks to one job.
- `-DCLANG_TIDY_FILE=src/add.cpp` selects one registered translation unit by
  absolute path or relative to the project root. Reset with `-DCLANG_TIDY_FILE=`.
- For a header-only library, register an example or test that includes its headers.
- For [C++ named modules](tests/modules/CMakeLists.txt), use Ninja with matching
  Clang, clang-scan-deps and clang-tidy. Register the provider and every target
  that compiles the importer.
  CMake prepares their module maps and compiled interfaces before analysis.

## Install

From this checkout, install into a prefix on your application's `CMAKE_PREFIX_PATH`.

```sh
cmake -S . -B build -G Ninja -DCLANG_TIDY_CMAKE_INSTALL=ON
cmake --install build --prefix "$PWD/build/install"
```

## Use FetchContent

Keep analysis optional for downstream builds. Set `TIDY_REVISION` to the commit
you want to use, then replace the `find_package` call with the following.

```cmake
include(FetchContent)
FetchContent_Declare(clang_tidy
  GIT_REPOSITORY https://github.com/jkammerland/clang-tidy.cmake.git
  GIT_TAG "${TIDY_REVISION}")
FetchContent_MakeAvailable(clang_tidy)
```

Set `ENABLE_CLANG_TIDY=OFF` to disable registration.
See the [installed consumer](tests/consumer/CMakeLists.txt) for a complete application.
