# Runs the ingress contracts in a fresh scratch directory and checks that the core reader
# refuses the invalid note visibly. (The application's ingress_reject line for the same
# refusal is checked by tests/runtime/verify_graphics.cmake: app selftest invalid_note.)
string(RANDOM LENGTH 12 ALPHABET 0123456789abcdef suffix)
set(scratch "${BINARY_DIR}/ingress-${suffix}")
file(MAKE_DIRECTORY "${scratch}")
execute_process(COMMAND "${EXECUTABLE}" "${scratch}"
  RESULT_VARIABLE result OUTPUT_VARIABLE output ERROR_VARIABLE diagnostics TIMEOUT 30)
file(REMOVE_RECURSE "${scratch}")
if(NOT result EQUAL 0 OR NOT output MATCHES "event=ingress_contracts errors=0 buf_errors=0")
  message(FATAL_ERROR "Ingress contracts failed (${result}): ${output}\n${diagnostics}")
endif()
if(NOT output MATCHES "event=doc_read status=rejected reason=bad_utf8 fallback=note_invalid_utf8")
  message(FATAL_ERROR "The core reader did not refuse the invalid note visibly: ${output}")
endif()
