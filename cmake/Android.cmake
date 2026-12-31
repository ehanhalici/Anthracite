# ANTHRACITE_ANDROID=arm64-v8a|x86_64: every program of the build is for Android 8 (API 26) and later, over its C library
# (bionic). Included before the compiler is looked for and the C flags are set. The environment is the shell of
# android.nix:
#   ANTHRACITE_NDK          the compiler of the NDK, which brings the headers and libraries of Android itself
#   ANTHRACITE_ANDROID_RUN  what runs an arm64 program on this machine, empty for x86_64
#
# The programs are static: the kernel is that of Linux on both sides, so a test runs where the build does, with the
# files of the build, and what it tests is the C library and the processor of the phone.
set(ANTHRACITE_ANDROID_API 26)
if(ANTHRACITE_ANDROID STREQUAL "arm64-v8a")
  set(target aarch64)
  set(march armv8-a)
elseif(ANTHRACITE_ANDROID STREQUAL "x86_64")
  set(target x86_64)
  set(march x86-64-v2)
else()
  message(FATAL_ERROR "ANTHRACITE_ANDROID arm64-v8a ya da x86_64 olmalı: ${ANTHRACITE_ANDROID}")
endif()
if("$ENV{ANTHRACITE_NDK}" STREQUAL "")
  message(FATAL_ERROR "ANTHRACITE_NDK tanımlı değil: nix-shell android.nix --argstr abi ${ANTHRACITE_ANDROID}")
endif()
if(ANTHRACITE_SANITIZERS OR ANTHRACITE_TSAN OR ANTHRACITE_MUSL)
  message(FATAL_ERROR "ANTHRACITE_ANDROID denetçilerle ve ANTHRACITE_MUSL ile birlikte olmaz")
endif()

set(ANTHRACITE_CLANG "$ENV{ANTHRACITE_NDK}/bin/clang" CACHE FILEPATH "clang" FORCE)
set(ANTHRACITE_TARGET_OPTION "--target=${target}-linux-android${ANTHRACITE_ANDROID_API}")
# The least processor the kind of Android promises.
if("${ANTHRACITE_MARCH}" STREQUAL "")
  set(ANTHRACITE_MARCH "${march}" CACHE STRING "Hedef işlemci (clang -march adı)" FORCE)
endif()
# A plain char has a sign on x86-64 and none on ARM: here it has one everywhere, as in every other build.
set(ANTHRACITE_TARGET_FLAGS "${ANTHRACITE_TARGET_OPTION} -fsigned-char ")
set(ANTHRACITE_TARGET_LINK_FLAGS "-static -static-libsan -fuse-ld=lld")
# The program itself is a library of the Java side then (android/), which the linker of Android loads: its segments lie
# on pages of 16 KiB, as the newest phones have them, and only what Java calls is seen from outside.
if(ANTHRACITE_WINDOW STREQUAL "android")
  set(CMAKE_POSITION_INDEPENDENT_CODE ON)
  set(CMAKE_SHARED_LINKER_FLAGS "-fuse-ld=lld -Wl,-z,max-page-size=16384 -Wl,--no-undefined -Wl,--version-script=${CMAKE_SOURCE_DIR}/android/exports.map" CACHE STRING "" FORCE)
endif()
set(CMAKE_CROSSCOMPILING_EMULATOR "$ENV{ANTHRACITE_ANDROID_RUN}")
# For the check of the C declarations (tools/lint/c_bindings.py).
file(WRITE "${CMAKE_BINARY_DIR}/c_target.txt"
  "${ANTHRACITE_CLANG}\n$ENV{PATSHOME}\n${ANTHRACITE_TARGET_OPTION}\n-fsigned-char\n")
