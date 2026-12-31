# Runs the ingress contracts in a fresh scratch directory and checks that the core reader
# refuses the invalid note visibly. (The application's ingress_reject line for the same
# refusal is checked by tests/runtime/verify_graphics.cmake: app selftest invalid_note.)
string(RANDOM LENGTH 12 ALPHABET 0123456789abcdef suffix)
set(scratch "${BINARY_DIR}/ingress-${suffix}")
file(MAKE_DIRECTORY "${scratch}")
# Phase 3 reads and writes configuration: only in a scratch directory of its own (beside the
# listed one, whose entries are counted), never the user's.
file(MAKE_DIRECTORY "${scratch}-config")
# Notes past the size limits as sparse files: their size is only named, no disk or memory of it is used.
file(MAKE_DIRECTORY "${scratch}-large")
foreach(size 50000001 1073741824 2147483648)
  execute_process(COMMAND truncate -s ${size} "${scratch}-large/${size}.md" COMMAND_ERROR_IS_FATAL ANY)
endforeach()
execute_process(COMMAND "${CMAKE_COMMAND}" -E env "ANTHRACITE_CONFIG_DIR=${scratch}-config"
    "${EXECUTABLE}" "${scratch}"
  RESULT_VARIABLE result OUTPUT_VARIABLE output ERROR_VARIABLE diagnostics TIMEOUT 30)
file(REMOVE_RECURSE "${scratch}" "${scratch}-config" "${scratch}-large")
if(NOT result EQUAL 0 OR NOT output MATCHES "event=ingress_contracts errors=0 buf_errors=0")
  message(FATAL_ERROR "Ingress contracts failed (${result}): ${output}\n${diagnostics}")
endif()
if(NOT output MATCHES "event=doc_read status=rejected reason=bad_utf8 fallback=note_invalid_utf8")
  message(FATAL_ERROR "The core reader did not refuse the invalid note visibly: ${output}")
endif()
# Phase 2: a zero-size resize is rejected visibly, and only the two bad texts (an escape
# byte inside text, a length beyond the buffer) are logged: the Escape key's own ESC is not.
if(NOT output MATCHES "event=ingress kind=x11.resize status=rejected reason=out_of_range fallback=drop")
  message(FATAL_ERROR "A zero-size resize was not rejected visibly: ${output}")
endif()
string(REGEX MATCHALL "event=ingress kind=x11.text status=rejected" text_rejects "${output}")
list(LENGTH text_rejects text_reject_count)
if(NOT text_reject_count EQUAL 2)
  message(FATAL_ERROR "Expected 2 rejected texts, got ${text_reject_count}: ${output}")
endif()
# Phase 3: each invalid session field is rejected visibly, once, with its named fallback.
foreach(entry font_px:out_of_range:session_fallback_font_px doc_font_px:out_of_range:session_fallback_doc_font_px
    viewmode:out_of_range:session_fallback_viewmode split:out_of_range:session_fallback_split
    side_open:malformed:session_fallback_side_open sidew:out_of_range:session_fallback_sidew
    active:out_of_range:session_fallback_active righti:out_of_range:session_fallback_righti
    scroll:out_of_range:session_fallback_scroll line:out_of_range:session_fallback_scroll
    pane:out_of_range:session_fallback_pane)
  string(REPLACE ":" ";" parts "${entry}")
  list(GET parts 0 field)
  list(GET parts 1 reason)
  list(GET parts 2 fallback)
  set(line "event=ingress kind=config.${field} status=rejected reason=${reason} fallback=${fallback}")
  string(REGEX MATCHALL "${line}" found "${output}")
  list(LENGTH found count)
  if(NOT count EQUAL 1)
    message(FATAL_ERROR "Expected one '${line}', got ${count}: ${output}")
  endif()
endforeach()
string(REGEX MATCHALL "event=ingress kind=config.keybinding status=rejected reason=malformed fallback=keybinding_skipped" bindings "${output}")
list(LENGTH bindings binding_count)
if(NOT binding_count EQUAL 2)
  message(FATAL_ERROR "Expected 2 skipped keybindings, got ${binding_count}: ${output}")
endif()
# Phase 4: a set but unusable variable is rejected visibly, once, with its named fallback;
# an unset one is not a rejection.
foreach(entry ANTHRACITE_INGRESS_TEST_BAD:malformed:test_switch_default
    ANTHRACITE_INGRESS_TEST_EMPTY:malformed:test_switch_default
    ANTHRACITE_INGRESS_TEST_EMPTY:malformed:test_path_default)
  string(REPLACE ":" ";" parts "${entry}")
  list(GET parts 0 name)
  list(GET parts 1 reason)
  list(GET parts 2 fallback)
  set(line "event=ingress kind=env.${name} status=rejected reason=${reason} fallback=${fallback}")
  string(REGEX MATCHALL "${line}" found "${output}")
  list(LENGTH found count)
  if(NOT count EQUAL 1)
    message(FATAL_ERROR "Expected one '${line}', got ${count}: ${output}")
  endif()
endforeach()
if(output MATCHES "kind=env.ANTHRACITE_INGRESS_TEST_UNSET")
  message(FATAL_ERROR "An unset variable was logged as a rejection: ${output}")
endif()
# A byte count variable (read without allocating, for the arena's settings): empty, a unit or
# a sign is malformed, a count past INGRESS_ENV_BYTES_MAX out_of_range; each logged once.
foreach(entry ANTHRACITE_INGRESS_TEST_EMPTY:malformed ANTHRACITE_INGRESS_TEST_BYTES_UNIT:malformed
    ANTHRACITE_INGRESS_TEST_BYTES_SIGN:malformed ANTHRACITE_INGRESS_TEST_BYTES_OVER:out_of_range
    ANTHRACITE_INGRESS_TEST_BYTES_HUGE:out_of_range)
  string(REPLACE ":" ";" parts "${entry}")
  list(GET parts 0 name)
  list(GET parts 1 reason)
  set(line "event=ingress kind=env.${name} status=rejected reason=${reason} fallback=test_bytes_default")
  string(REGEX MATCHALL "${line}" found "${output}")
  list(LENGTH found count)
  if(NOT count EQUAL 1)
    message(FATAL_ERROR "Expected one '${line}', got ${count}: ${output}")
  endif()
endforeach()
foreach(name ANTHRACITE_INGRESS_TEST_BYTES ANTHRACITE_INGRESS_TEST_BYTES_ZERO
    ANTHRACITE_INGRESS_TEST_BYTES_MAX ANTHRACITE_INGRESS_TEST_BYTES_UNSET)
  if(output MATCHES "kind=env.${name} ")
    message(FATAL_ERROR "A usable or unset byte count was logged as a rejection: ${output}")
  endif()
endforeach()
