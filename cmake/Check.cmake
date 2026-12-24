# Rules of the strict skip check used by the check targets below (canned JUnit reports).
add_test(NAME ctest_strict_rules COMMAND python3 -B "${CMAKE_SOURCE_DIR}/tools/test/test_ctest_strict.py")
# CTest does not build EXCLUDE_FROM_ALL executables. Make the verification
# entry point explicitly build every executable before starting the tests.
get_property(ANTHRACITE_CHECK_TARGETS DIRECTORY PROPERTY BUILDSYSTEM_TARGETS)
add_custom_target(check-build)
foreach(target IN LISTS ANTHRACITE_CHECK_TARGETS)
  get_target_property(kind "${target}" TYPE)
  if(kind STREQUAL "EXECUTABLE")
    add_dependencies(check-build "${target}")
    # A test that lists the units it is made of lists those the files of Linux need; what those of Windows need besides
    # comes from the program.
    if(ANTHRACITE_WINDOW STREQUAL "win32")
      if(NOT target STREQUAL "anthracite")
        target_link_libraries("${target}" PRIVATE host_program anthracite_platform)
      endif()
      # What a test script starts by the name without .exe: the program in Wine, its lines ended as on the other systems
      # (the C library of Windows ends them in a carriage return too).
      file(GENERATE OUTPUT "$<TARGET_FILE_DIR:${target}>/$<TARGET_FILE_BASE_NAME:${target}>" CONTENT
"#!/usr/bin/env bash
exec '${CMAKE_CROSSCOMPILING_EMULATOR}' '$<TARGET_FILE:${target}>' \"$@\" > >(exec sed -u 's/\\r$//')
" FILE_PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE)
    endif()
  endif()
endforeach()
# A skipped test (exit 77) fails the run and is listed by name (tools/test/ctest_strict.py):
# CTest itself counts it as passed. ANTHRACITE_ALLOW_SKIPS=all|name,... accepts skips explicitly.
# In the full run a perf test that skipped because the machine was busy is deferred to
# check-perf, the serial perf-only run, where every skip fails.
add_custom_target(check
  COMMAND python3 -B "${CMAKE_SOURCE_DIR}/tools/test/ctest_strict.py"
    --ctest "${CMAKE_CTEST_COMMAND}" --build-dir "${CMAKE_CURRENT_BINARY_DIR}" --defer-busy-perf
    -- --output-on-failure
  WORKING_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}"
  DEPENDS check-build
  USES_TERMINAL)
add_custom_target(check-perf
  COMMAND python3 -B "${CMAKE_SOURCE_DIR}/tools/test/ctest_strict.py"
    --ctest "${CMAKE_CTEST_COMMAND}" --build-dir "${CMAKE_CURRENT_BINARY_DIR}"
    -- --output-on-failure -L perf --parallel 1
  WORKING_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}"
  DEPENDS check-build
  USES_TERMINAL)
