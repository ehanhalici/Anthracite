if(NOT DEFINED EXECUTABLE)
  message(FATAL_ERROR "Missing mem_array_contracts executable")
endif()
# More than SZ_MAX bytes must stop the process (mem.dats capacity_refused). The mode is the
# argument count: 2 = a Buf growth, 3 = a typed array.
foreach(spec "buf:x" "array:x y")
  string(REPLACE ":" ";" parts "${spec}")
  list(GET parts 0 kind)
  list(GET parts 1 args)
  separate_arguments(argv UNIX_COMMAND "${args}")
  execute_process(
    COMMAND bash -c "ulimit -c 0; exec \"$@\"" capacity-test "${EXECUTABLE}" ${argv}
    RESULT_VARIABLE status ERROR_VARIABLE diagnostic OUTPUT_VARIABLE output TIMEOUT 5)
  if("${status}" STREQUAL "0" OR NOT diagnostic MATCHES "event=mem_capacity status=failed requested=[0-9]+ limit=1073741823")
    message(FATAL_ERROR "A ${kind} request past SZ_MAX was not stopped: ${status}; ${output}${diagnostic}")
  endif()
  # The refusal is the only event told: no second line names another reason.
  string(REGEX MATCHALL "event=[a-z_]+" events "${diagnostic}")
  if(NOT events STREQUAL "event=mem_capacity")
    message(FATAL_ERROR "A ${kind} request past SZ_MAX was told as more than the refusal: ${diagnostic}")
  endif()
  if(output MATCHES "not_stopped")
    message(FATAL_ERROR "A ${kind} request past SZ_MAX returned: ${output}")
  endif()
endforeach()
