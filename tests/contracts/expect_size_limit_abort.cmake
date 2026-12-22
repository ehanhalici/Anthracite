if(NOT DEFINED EXECUTABLE)
  message(FATAL_ERROR "Missing size_limit_contracts executable")
endif()
# An insertion past the text limit SZ_MAX = 2^30 - 1 must stop the process before a byte is
# copied (doc_insert -> buf_make -> mem.dats capacity_refused). The mode is the argument count:
# 2 = 2^30 bytes (room requested with the terminator: 2^30 + 1), 3 = I32_MAX bytes.
foreach(spec "1073741825:x" "2147483647:x y")
  string(REPLACE ":" ";" parts "${spec}")
  list(GET parts 0 requested)
  list(GET parts 1 args)
  separate_arguments(argv UNIX_COMMAND "${args}")
  execute_process(
    COMMAND bash -c "ulimit -c 0; exec \"$@\"" size-limit-test "${EXECUTABLE}" ${argv}
    RESULT_VARIABLE status ERROR_VARIABLE diagnostic OUTPUT_VARIABLE output TIMEOUT 5)
  if("${status}" STREQUAL "0" OR NOT diagnostic MATCHES "event=mem_capacity status=failed requested=${requested} limit=1073741823")
    message(FATAL_ERROR "An insertion past SZ_MAX was not stopped: ${status}; ${output}${diagnostic}")
  endif()
  # The refusal is the only event told: no second line names another reason.
  string(REGEX MATCHALL "event=[a-z_]+" events "${diagnostic}")
  if(NOT events STREQUAL "event=mem_capacity")
    message(FATAL_ERROR "An insertion past SZ_MAX was told as more than the refusal: ${diagnostic}")
  endif()
  if(output MATCHES "not_stopped")
    message(FATAL_ERROR "An insertion past SZ_MAX returned: ${output}")
  endif()
endforeach()
