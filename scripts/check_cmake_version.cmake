# The build scripts' check that the CMake on PATH can build OpenUSD (v26.08's CMakeLists.txt
# needs 3.27): cmake -P check_cmake_version.cmake
if(CMAKE_VERSION VERSION_LESS 3.27)
  message(FATAL_ERROR "needs CMake 3.27 or later for OpenUSD (this is ${CMAKE_VERSION})")
endif()
