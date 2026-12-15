cmake_minimum_required(VERSION 3.22.1)
project(zynk_download_codecs LANGUAGES C CXX)
include("${CMAKE_CURRENT_LIST_DIR}/DownloadRuntimeVersions.cmake")
include(FetchContent)

set(BUILD_SHARED_LIBS ON CACHE BOOL "" FORCE)
foreach(option IN ITEMS ANIM_UTILS CWEBP DWEBP GIF2WEBP IMG2WEBP VWEBP WEBPINFO WEBPMUX EXTRAS FUZZTEST)
  set(WEBP_BUILD_${option} OFF CACHE BOOL "" FORCE)
endforeach()
set(WEBP_BUILD_LIBWEBPMUX ON CACHE BOOL "" FORCE)
FetchContent_Declare(zynk_webp
  GIT_REPOSITORY https://github.com/webmproject/libwebp.git
  GIT_TAG ${ZYNK_WEBP_COMMIT}
  GIT_PROGRESS FALSE)
FetchContent_MakeAvailable(zynk_webp)

# libffmpeg's payload uses unversioned SONAMEs. Relink, never edit ELF headers.
foreach(target IN ITEMS sharpyuv webp webpdecoder webpdemux libwebpmux)
  set_target_properties(${target} PROPERTIES VERSION "" SOVERSION "")
  target_link_options(${target} PRIVATE "-Wl,-z,max-page-size=16384")
endforeach()

# The FFmpeg AAR omits the C++ runtime required by several of its codecs.
# AGP packages this imported dependency alongside the rebuilt WebP libraries.
if(ANDROID_ABI STREQUAL "arm64-v8a")
  set(ZYNK_TRIPLE aarch64-linux-android)
elseif(ANDROID_ABI STREQUAL "armeabi-v7a")
  set(ZYNK_TRIPLE arm-linux-androideabi)
elseif(ANDROID_ABI STREQUAL "x86_64")
  set(ZYNK_TRIPLE x86_64-linux-android)
elseif(ANDROID_ABI STREQUAL "x86")
  set(ZYNK_TRIPLE i686-linux-android)
else()
  message(FATAL_ERROR "Unsupported download ABI: ${ANDROID_ABI}")
endif()
set(ZYNK_CXX "${CMAKE_SYSROOT}/usr/lib/${ZYNK_TRIPLE}/libc++_shared.so")
if(NOT EXISTS "${ZYNK_CXX}")
  message(FATAL_ERROR "Missing NDK C++ runtime: ${ZYNK_CXX}")
endif()
add_library(zynk_cxx_runtime SHARED IMPORTED)
set_target_properties(zynk_cxx_runtime PROPERTIES IMPORTED_LOCATION "${ZYNK_CXX}")
target_link_libraries(webp PRIVATE zynk_cxx_runtime)
