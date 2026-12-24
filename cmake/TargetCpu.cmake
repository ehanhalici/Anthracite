# The processor the Release build is compiled for (clang -march).
#   -DANTHRACITE_MARCH=<name>   e.g. x86-64-v3; empty or absent: native, the building machine; for
#                               Windows x86-64-v3
# Needs ANTHRACITE_CLANG; included before the compiler flags are set.
set(ANTHRACITE_MARCH "" CACHE STRING "Hedef işlemci (clang -march adı); boşsa native")
set(ANTHRACITE_MARCH_VALUE native)
set(ANTHRACITE_MARCH_SOURCE "varsayılan")
if(ANTHRACITE_WINDOW STREQUAL "win32")
  # The program runs on another machine than the one that builds it.
  set(ANTHRACITE_MARCH_VALUE x86-64-v3)
endif()
if(NOT "${ANTHRACITE_MARCH}" STREQUAL "")
  execute_process(COMMAND "${ANTHRACITE_CLANG}" "-march=${ANTHRACITE_MARCH}" -fsyntax-only -x c /dev/null
    RESULT_VARIABLE ANTHRACITE_MARCH_STATUS OUTPUT_QUIET ERROR_VARIABLE ANTHRACITE_MARCH_ERROR)
  if(NOT ANTHRACITE_MARCH_STATUS EQUAL 0 OR NOT ANTHRACITE_MARCH MATCHES "^[A-Za-z0-9_.+-]+$")
    message(FATAL_ERROR "ANTHRACITE_MARCH=${ANTHRACITE_MARCH} geçersiz, derleyici tanımıyor: ${ANTHRACITE_MARCH_ERROR}")
  endif()
  set(ANTHRACITE_MARCH_VALUE "${ANTHRACITE_MARCH}")
  set(ANTHRACITE_MARCH_SOURCE "parametre")
endif()
message(STATUS "Hedef işlemci: -march=${ANTHRACITE_MARCH_VALUE} (kaynak: ${ANTHRACITE_MARCH_SOURCE}, yalnız Release)")
