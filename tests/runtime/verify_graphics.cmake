string(RANDOM LENGTH 12 ALPHABET 0123456789abcdef suffix)
set(config "${BINARY_DIR}/selftest-config-${suffix}")
file(MAKE_DIRECTORY "${config}")
execute_process(COMMAND "${CMAKE_COMMAND}" -E env "ANTHRACITE_CONFIG_DIR=${config}"
    "${EXECUTABLE}" --selftest
  WORKING_DIRECTORY "${SOURCE_DIR}" RESULT_VARIABLE result
  OUTPUT_VARIABLE output ERROR_VARIABLE diagnostics TIMEOUT 60)
if(NOT result EQUAL 0)
  message(FATAL_ERROR "Graphical selftest failed (${result}): ${output}\n${diagnostics}")
endif()
foreach(expected font_selftest=1 doc_selftest=1 img_selftest=1 app_selftest=1
    clip=1 poll_ok=1 rss_ok=1 memory_ok=1 invalid_note=1)
  if(NOT output MATCHES "${expected}([ \n]|$)")
    message(FATAL_ERROR "Missing successful ${expected}: ${output}\n${diagnostics}")
  endif()
endforeach()
# The refused note of the application self-test is logged once by ingress_reject.
if(NOT output MATCHES "event=ingress kind=note status=rejected reason=bad_utf8 fallback=note_invalid_utf8")
  message(FATAL_ERROR "The refused note was not logged by ingress_reject: ${output}\n${diagnostics}")
endif()
# The delete that is refused on purpose (selftest_tab_delete) is told once; no other failure is.
set(refused_delete "event=tree_delete status=failed reason=not_deleted\n")
string(FIND "${output}" "${refused_delete}" refused_first)
string(FIND "${output}" "${refused_delete}" refused_last REVERSE)
if(refused_first EQUAL -1 OR NOT refused_first EQUAL refused_last)
  message(FATAL_ERROR "The refused delete was not told once: ${output}\n${diagnostics}")
endif()
string(REPLACE "${refused_delete}" "" output "${output}")
if(output MATCHES "status=failed" OR diagnostics MATCHES "status=failed")
  message(FATAL_ERROR "Selftest emitted a failure: ${output}\n${diagnostics}")
endif()
message(STATUS "Verified graphical selftest: ${output}")
