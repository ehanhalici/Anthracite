cmake_minimum_required(VERSION 3.20)

# Release (-O2, LTO) is the default: the Debug profile (-O0) is roughly ten times
# slower on the first frame and uses the call stack without tail-call elimination.
# Pass -DCMAKE_BUILD_TYPE=Debug explicitly for debugging.
if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE Release CACHE STRING "Release veya Debug" FORCE)
endif()

# The C library of Android (cmake/Android.cmake) names a compiler of its own.
set(ANTHRACITE_ANDROID "" CACHE STRING "Android işlemci türü (arm64-v8a | x86_64); boşsa Android için değil")
set(ANTHRACITE_TARGET_FLAGS "")
set(ANTHRACITE_TARGET_LINK_FLAGS "")
if(NOT ANTHRACITE_ANDROID STREQUAL "")
  include(cmake/Android.cmake)
endif()
find_program(ANTHRACITE_CLANG clang REQUIRED)
set(CMAKE_C_COMPILER "${ANTHRACITE_CLANG}" CACHE FILEPATH "clang" FORCE)
include(cmake/TargetCpu.cmake)
set(CMAKE_EXE_LINKER_FLAGS "${ANTHRACITE_TARGET_LINK_FLAGS}" CACHE STRING "" FORCE)
set(CMAKE_C_FLAGS "${ANTHRACITE_TARGET_FLAGS}-I${CMAKE_SOURCE_DIR}/src -D_XOPEN_SOURCE=700 -U_FORTIFY_SOURCE -Wall -Wextra -Wshadow -pedantic" CACHE STRING "" FORCE)
set(CMAKE_C_FLAGS_DEBUG "-Og -g -fno-omit-frame-pointer" CACHE STRING "" FORCE)
set(CMAKE_C_FLAGS_RELEASE "-O2 -falign-functions=64 -flto=thin -march=${ANTHRACITE_MARCH_VALUE} -funroll-loops -fomit-frame-pointer -fvectorize -fslp-vectorize -DNDEBUG" CACHE STRING "" FORCE)
# A program for other machines names no directory of this one in its log (as in cmake/Musl.cmake).
if(NOT ANTHRACITE_MARCH STREQUAL "")
  string(APPEND CMAKE_C_FLAGS " -fmacro-prefix-map=${CMAKE_BINARY_DIR}/=")
endif()
option(ANTHRACITE_SANITIZERS "Enable AddressSanitizer and UndefinedBehaviorSanitizer" OFF)
if(ANTHRACITE_SANITIZERS)
  add_compile_options(-fsanitize=address,undefined -fno-omit-frame-pointer -fno-sanitize-recover=all)
  add_link_options(-fsanitize=address,undefined)
endif()

# One static file over musl (cmake/Musl.cmake); the other axes of a build are in cmake/Backend.cmake.
option(ANTHRACITE_MUSL "musl ile tek statik dosya (ANTHRACITE_BACKEND=cpu ister)" OFF)
if(ANTHRACITE_MUSL)
  include(cmake/Musl.cmake)
endif()
if(ANTHRACITE_WINDOW STREQUAL "win32")
  include(cmake/Windows.cmake)
endif()
if(ANTHRACITE_WINDOW STREQUAL "win32" OR NOT ANTHRACITE_ANDROID STREQUAL "")
  include(cmake/DataTools.cmake)
endif()

project(anthracite C)
if(ANTHRACITE_MUSL)
  set(CMAKE_C_LINK_EXECUTABLE "${ANTHRACITE_MUSL_LINK}")
endif()
set(ANTHRACITE_TOOL_DIR "")
if(ANTHRACITE_WINDOW STREQUAL "win32")
  set(CMAKE_C_LINK_EXECUTABLE "${ANTHRACITE_WINDOWS_LINK}")
  set(CMAKE_EXECUTABLE_SUFFIX ".exe")
endif()
if(ANTHRACITE_ANDROID AND CMAKE_CROSSCOMPILING_EMULATOR)
  set(CMAKE_EXECUTABLE_SUFFIX ".elf")
endif()
if(COMMAND anthracite_data_tools)
  anthracite_data_tools()
endif()

include(cmake/CacheLine.cmake)
include(cmake/ATSSourceIndex.cmake)
include(cmake/ATSCompile.cmake)

set(CMAKE_C_STANDARD 99)
# ThreadSanitizer build for the threading tests (ctest -L tsan); use a
# separate build directory: cmake -B build-tsan -DANTHRACITE_TSAN=ON.
option(ANTHRACITE_TSAN "Build with ThreadSanitizer" OFF)
if(ANTHRACITE_TSAN)
  add_compile_options(-fsanitize=thread -g -O1 -fno-omit-frame-pointer)
  add_link_options(-fsanitize=thread)
endif()

set(PATSHOME $ENV{PATSHOME})
if("${PATSHOME}" STREQUAL "")
  message(FATAL_ERROR "HATA: PATSHOME ortam değişkeni bulunamadı. nix-shell içinde olduğunuzdan emin olun.")
endif()

if(ANTHRACITE_WINDOW STREQUAL "win32")
  set(PATSHOME "${ANTHRACITE_WIN_RUNTIME}")
endif()
include_directories("${PATSHOME}" "${PATSHOME}/ccomp/runtime")

# Every generated C file includes this after the prelude: the compile-time checks of the
# platform assumptions (tools/lint/tcb.toml) and the airlock C (src/airlock.cats) are in every
# unit. Must be set before any target.
add_compile_definitions(_ATS_CCOMP_PRELUDE_USER_="airlock.cats")

include(cmake/Backend.cmake)
include_directories(${CMAKE_CURRENT_SOURCE_DIR}/src)
include_directories("${CMAKE_CURRENT_SOURCE_DIR}/vendor")
file(SHA256 "${CMAKE_SOURCE_DIR}/vendor/fonts/notonaskh-arabic/NotoNaskhArabic-Regular.ttf" ARABIC_FONT_SHA256)
if(NOT ARABIC_FONT_SHA256 STREQUAL "2d5d78e9cc27d7193926c7e460314c9da7dbec1268494dbf117adc53c171ac06")
  message(FATAL_ERROR "Pinned Arabic font SHA-256 mismatch")
endif()
file(SHA256 "${CMAKE_SOURCE_DIR}/vendor/fonts/dejavu-sans-mono/DejaVuSansMono.ttf" SYMBOL_FONT_SHA256)
if(NOT SYMBOL_FONT_SHA256 STREQUAL "9d9bfebceb1c3f6f4ad383ded568a6926086208f43f7f92f92f7e93a1383fa38")
  message(FATAL_ERROR "Pinned symbol font SHA-256 mismatch")
endif()
file(SHA256 "${CMAKE_SOURCE_DIR}/vendor/fonts/noto-emoji/NotoEmoji.ttf" EMOJI_FONT_SHA256)
if(NOT EMOJI_FONT_SHA256 STREQUAL "bdc0f78a19e5e722ace494ca7e582e75d4c77c5be3cd6352e2251fea144f32ea")
  message(FATAL_ERROR "Pinned emoji font SHA-256 mismatch")
endif()
# The one editor and interface face, embedded (cmake/EmbeddedFonts.cmake): IBM Plex Mono 2.3.
foreach(PLEX_PIN
    "IBMPlexMono-Regular.ttf=04d49f898dcf5fe097490c7f7bb9c95e876e8b26a394fa10d13773fc6576d17e"
    "IBMPlexMono-SemiBold.ttf=7265d84f609cc7b5e5d794d4320382cfa5604b93ff16c4092dbe05c9384a7cec"
    "IBMPlexMono-LightItalic.ttf=aa1077258447cd1748e9c9c4915516cf68bebf4cc62e47dabfaa43b338faf3e9"
    "IBMPlexMono-Light.ttf=525190ca36bd69fd1f4afc1055233b8c4fbb4d6dd565d0e0aa25ee953ead9030")
  string(REPLACE "=" ";" PLEX_PIN_PARTS "${PLEX_PIN}")
  list(GET PLEX_PIN_PARTS 0 PLEX_FILE)
  list(GET PLEX_PIN_PARTS 1 PLEX_SHA256)
  file(SHA256 "${CMAKE_SOURCE_DIR}/vendor/fonts/ibm-plex-mono/${PLEX_FILE}" PLEX_FILE_SHA256)
  if(NOT PLEX_FILE_SHA256 STREQUAL PLEX_SHA256)
    message(FATAL_ERROR "Pinned primary font SHA-256 mismatch: ${PLEX_FILE}")
  endif()
endforeach()

file(GLOB_RECURSE ATS_SOURCES CONFIGURE_DEPENDS "${CMAKE_SOURCE_DIR}/src/*.dats")
anthracite_chosen_sources(ATS_SOURCES)
# The runtime kernel (allocator, worker pool, per-thread statistics) is linked
# into every executable through cmake/ATSGenerated.cmake, not only the app.
file(GLOB ATS_KERNEL_SOURCES CONFIGURE_DEPENDS "${CMAKE_SOURCE_DIR}/src/core_runtime/kernel/*.dats")
list(APPEND ATS_KERNEL_SOURCES ${ANTHRACITE_BASE_SOURCES})
list(REMOVE_ITEM ATS_SOURCES ${ATS_KERNEL_SOURCES})
include(cmake/TextFiles.cmake)
configure_file("src/core_runtime/text_engine_paths.dats.in"
  "${CMAKE_CURRENT_BINARY_DIR}/text_engine_paths.dats" @ONLY)
list(APPEND ATS_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/text_engine_paths.dats")
file(GLOB_RECURSE ATS_INTERFACES CONFIGURE_DEPENDS "${CMAKE_SOURCE_DIR}/src/*.sats"
  "${CMAKE_SOURCE_DIR}/src/*.hats" "${CMAKE_SOURCE_DIR}/src/*.cats" "${CMAKE_SOURCE_DIR}/src/*.h")
list(SORT ATS_SOURCES)
if(NOT ATS_SOURCES)
  message(FATAL_ERROR "src altında .dats bulunamadı")
endif()

# The debug phase probe (docs/saf_cekirdek.md §9, 2026-12-21): the pure core's phase times are taken
# by the shell; with this on, the core also times its old sub-intervals (visual_paint, visual_prepare,
# doc_layout, font_glyph, ast_reparse) and counts the heap allocations of the shaping calls
# (shape_heap_allocs) inside #ifdef ANTHRACITE_PHASE_PROBE. Off, patsopt drops those
# blocks before type checking: no trace in the program. Never in Release (check-perf, verify.sh).
option(ANTHRACITE_PHASE_PROBE "Time the pure core's phase sub-intervals, count shaping allocations (debug builds only)" OFF)
set(ANTHRACITE_ATS_DEFINES "")
if(ANTHRACITE_PHASE_PROBE)
  if(CMAKE_BUILD_TYPE STREQUAL "Release")
    message(FATAL_ERROR "ANTHRACITE_PHASE_PROBE yalnız hata ayıklama derlemesinde açılır (Release değil)")
  endif()
  list(APPEND ANTHRACITE_ATS_DEFINES ANTHRACITE_PHASE_PROBE)
endif()

set(GENERATED_C_SOURCES "")
set(SEEN_BASE "")

foreach(ATS_FILE ${ATS_SOURCES})
  get_filename_component(BASE_NAME ${ATS_FILE} NAME_WE)
  if(BASE_NAME IN_LIST SEEN_BASE)
    message(FATAL_ERROR "Aynı ada sahip iki .dats var, C çıktısı çakışır: ${BASE_NAME}")
  endif()
  if(DEFINED ANTHRACITE_TEST_${BASE_NAME} OR DEFINED ANTHRACITE_TOOL_${BASE_NAME})
    message(FATAL_ERROR "Üretim modülü test/araç C çıktısıyla çakışıyor: ${BASE_NAME}")
  endif()
  list(APPEND SEEN_BASE ${BASE_NAME})

  set(C_OUT "${CMAKE_CURRENT_BINARY_DIR}/${BASE_NAME}_dats.c")
  anthracite_ats_compile("${C_OUT}" "${ATS_FILE}"
    TYPECHECK
    INCLUDES "${CMAKE_CURRENT_SOURCE_DIR}/src" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share"
    DEFINES ${ANTHRACITE_ATS_DEFINES}
    OPTIONS --debug --debug2
    COMMENT "[ATS] ${ATS_FILE} -> ${BASE_NAME}_dats.c")
  list(APPEND GENERATED_C_SOURCES ${C_OUT})
endforeach()

add_custom_target(ats_generated DEPENDS ${GENERATED_C_SOURCES})
include(cmake/EmbeddedFonts.cmake)

enable_testing()
include(cmake/UnicodeData.cmake)
include(cmake/ScriptData.cmake)
include(cmake/ScriptTests.cmake)
include(cmake/UTF8.cmake)
include(cmake/ScriptItemsTests.cmake)
include(cmake/Normalization.cmake)
include(cmake/TextTests.cmake)
include(cmake/LineTests.cmake)
include(cmake/ClassPredicateTests.cmake)
include(cmake/NodeKindTests.cmake)
include(cmake/FontTests.cmake)
include(cmake/OpenTypeTests.cmake)
include(cmake/LayoutTests.cmake)
include(cmake/GsubSingleTests.cmake)
include(cmake/GsubSequenceTests.cmake)
include(cmake/GsubLigatureTests.cmake)
include(cmake/GsubReverseTests.cmake)
include(cmake/ContextTests.cmake)
include(cmake/GposTests.cmake)
include(cmake/GposSingleTests.cmake)
include(cmake/GposPairTests.cmake)
include(cmake/GposCursiveTests.cmake)
include(cmake/GposMarkMatrixTests.cmake)
include(cmake/GposMarkLigatureTests.cmake)
include(cmake/GlyphRunTests.cmake)
include(cmake/SingleLookup.cmake)
include(cmake/SequenceLookup.cmake)
include(cmake/LigationLookup.cmake)
include(cmake/ReverseLookup.cmake)
include(cmake/SubstitutionGraph.cmake)
include(cmake/GlyphMetadata.cmake)
include(cmake/GlyphNominal.cmake)
include(cmake/GlyphPassTests.cmake)
include(cmake/ArabicJoinTests.cmake)
include(cmake/PositionLookup.cmake)
include(cmake/GlyphPositionTests.cmake)
include(cmake/ArabicMarksTests.cmake)
include(cmake/NativeTextAssetsTests.cmake)
target_sources(glyph_position_conformance PRIVATE ${ARABIC_MARKS_C_SOURCES})
include(cmake/AirlockTests.cmake)
include(cmake/FontProbe.cmake)

if(ANTHRACITE_WINDOW STREQUAL "android")
  # The Java side starts it (src/win_android/android_entry.dats): there is no main.
  set(library_sources ${GENERATED_C_SOURCES})
  list(REMOVE_ITEM library_sources "${CMAKE_CURRENT_BINARY_DIR}/main_dats.c")
  add_library(anthracite SHARED ${library_sources})
else()
  add_executable(anthracite ${GENERATED_C_SOURCES})
endif()
add_dependencies(anthracite unicode_data unicode_properties normalization_data script_data)
if(ANTHRACITE_WINDOW STREQUAL "win32")
  # The icon of the .exe, which its window takes too.
  set(icon "${CMAKE_SOURCE_DIR}/icon/anthracite")
  set(icon_resource "${CMAKE_BINARY_DIR}/icon.res")
  add_custom_command(OUTPUT "${icon_resource}"
    COMMAND llvm-rc /no-preprocess /FO "${icon_resource}" "${icon}.rc"
    DEPENDS "${icon}.rc" "${icon}.ico" VERBATIM)
  add_custom_target(icon_resource DEPENDS "${icon_resource}")
  add_dependencies(anthracite icon_resource)
  target_link_options(anthracite PRIVATE "${icon_resource}")
  set_property(TARGET anthracite APPEND PROPERTY LINK_DEPENDS "${icon_resource}")
endif()
target_compile_definitions(anthracite PRIVATE ATS_MEMALLOC_LIBC)

set(ANTHRACITE_RPATH_DIRS "")
foreach(lib IN LISTS ANTHRACITE_PLATFORM_LIBRARIES)
  if(IS_ABSOLUTE "${lib}")
    get_filename_component(libdir "${lib}" DIRECTORY)
    list(APPEND ANTHRACITE_RPATH_DIRS "${libdir}")
  endif()
endforeach()
list(REMOVE_DUPLICATES ANTHRACITE_RPATH_DIRS)
# Off for a program that is published (tools/release/build.sh): these directories exist on this machine only.
if(CMAKE_SKIP_RPATH)
  set(ANTHRACITE_RPATH_DIRS "")
endif()
foreach(dir IN LISTS ANTHRACITE_RPATH_DIRS)
  target_link_options(anthracite PRIVATE "-Wl,-rpath,${dir}" "-Wl,--disable-new-dtags")
endforeach()

target_link_libraries(anthracite PRIVATE m anthracite_platform)

include(cmake/BidiTests.cmake)
include(cmake/NativeTextAnalysisTests.cmake)
include(cmake/NativeTextEngine.cmake)
include(cmake/NativeTextShapeTests.cmake)
include(cmake/EmojiTests.cmake)
include(cmake/InfrastructureTests.cmake)
include(cmake/SearchTests.cmake)
include(cmake/GoldenTests.cmake)
include(cmake/ATSGenerated.cmake)
include(cmake/Check.cmake)

if(CMAKE_BUILD_TYPE STREQUAL "Release")
  target_link_options(anthracite PRIVATE -flto=thin -fuse-ld=lld)
endif()
