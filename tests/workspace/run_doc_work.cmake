# The reports of a document, one line each, in the order they were made.
execute_process(COMMAND "${EXECUTABLE}"
  RESULT_VARIABLE result OUTPUT_VARIABLE output ERROR_VARIABLE diagnostics TIMEOUT 60)
set(expected
  "event=fold_table status=rejected reason=beyond_size bytes=7\n"
  "event=parse status=failed reason=node_limit\n"
  "event=parse status=failed reason=text_range\n"
  "event=parse status=failed reason=text_range from=9 text=4\n"
  "event=lines_length status=failed reason=outside_capacity\n"
  "event=layout_put status=rejected reason=beyond_buffer field=line_index\n"
  "event=stored_value status=rejected reason=negative field=line_start value=-3\n")
string(CONCAT expected ${expected})
string(FIND "${output}" "${expected}" at)
if(NOT result EQUAL 0 OR at EQUAL -1 OR NOT output MATCHES "event=doc_work_contracts [^\n]*ok=true")
  message(FATAL_ERROR "Document work contracts failed (${result}): ${output}\n${diagnostics}")
endif()
