if(NOT DEFINED EXECUTABLE)
  message(FATAL_ERROR "Missing int overflow test executable")
endif()
# Each OP is run with a different argument count: add, mul, div (INT_MIN / -1).
foreach(spec "add:x" "mul:x y" "div:x y z")
  string(REPLACE ":" ";" parts "${spec}")
  list(GET parts 0 op)
  list(GET parts 1 args)
  separate_arguments(argv UNIX_COMMAND "${args}")
  execute_process(
    COMMAND bash -c "ulimit -c 0; exec \"$@\"" overflow-test "${EXECUTABLE}" ${argv}
    RESULT_VARIABLE status ERROR_VARIABLE diagnostic OUTPUT_VARIABLE output TIMEOUT 5)
  if("${status}" STREQUAL "0" OR NOT diagnostic MATCHES "event=int_overflow status=failed op=${op} ")
    message(FATAL_ERROR "Signed ${op} overflow was not stopped: ${status}; ${output}${diagnostic}")
  endif()
endforeach()
