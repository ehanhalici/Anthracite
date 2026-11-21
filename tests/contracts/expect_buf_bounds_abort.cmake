if(NOT DEFINED EXECUTABLE)
  message(FATAL_ERROR "Missing word boundary test executable")
endif()
execute_process(
  COMMAND bash -c "ulimit -c 0; exec \"$1\" abort" bounds-test "${EXECUTABLE}"
  RESULT_VARIABLE status ERROR_VARIABLE diagnostic OUTPUT_VARIABLE output TIMEOUT 5)
if("${status}" STREQUAL "0" OR NOT output MATCHES "event=buf_bounds status=failed")
  message(FATAL_ERROR "Out-of-bounds Buf access did not stop the process: ${status}; ${output}${diagnostic}")
endif()
