# The following five lines of boilerplate have to be in your project's
# CMakeLists in this exact order for cmake to work correctly
cmake_minimum_required(VERSION 3.16)

# Keep this branch's config separate from the ESP32-S3 sdkconfig on main,
# so switching branches doesn't clobber either one.
set(SDKCONFIG "${CMAKE_CURRENT_LIST_DIR}/sdkconfig.esp32")
# This branch only builds for the classic ESP32. Pin it so a leftover ESP32-S3
# sdkconfig in the project root can't make IDF guess the wrong target.
set(IDF_TARGET esp32)

include($ENV{IDF_PATH}/tools/cmake/project.cmake)
project(chunithm)
