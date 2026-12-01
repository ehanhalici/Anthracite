# A typed array that is made and never released must be rejected by the type checker:
# the arrayptr is linear (tests/memory/mem_array_reject_leak.dats).
#   -DPATSOPT=... -DSOURCE_DIR=...
set(source "${SOURCE_DIR}/tests/memory/mem_array_reject_leak.dats")
execute_process(COMMAND "${PATSOPT}" -tc -IATS "${SOURCE_DIR}/src" -d "${source}"
  RESULT_VARIABLE RESULT OUTPUT_VARIABLE OUTPUT ERROR_VARIABLE ERROR)
if(RESULT EQUAL 0)
  message(FATAL_ERROR "mem_array_reject_leak: a leaked typed array was accepted")
endif()
string(REGEX MATCHALL "error\\([0-9]+\\)" errors "${ERROR}")
list(LENGTH errors count)
if(NOT count EQUAL 1)
  message(FATAL_ERROR "mem_array_reject_leak: expected exactly one error, got ${count}: ${ERROR}")
endif()
if(NOT ERROR MATCHES "error\\(3\\): the linear dynamic variable \\[rows[^]]*\\] needs to be consumed")
  message(FATAL_ERROR "mem_array_reject_leak: rejected for another reason: ${ERROR}")
endif()
message(STATUS "mem_array_reject_leak: the unreleased array is rejected")
