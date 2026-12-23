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
  "event=layout_line_y status=rejected reason=beyond_doc_px value=5\n"
  "event=doc_layout status=rejected reason=beyond_int source=build value=2147483648\n"
  "event=doc_layout_update status=rejected reason=dirty_range_past_end first=8 lines=3\n"
  "event=visual_rows_at status=rejected reason=broken_record word=20\n"
  "event=visual_rows_set_pending status=rejected reason=negative_count value=-2\n"
  "event=stored_value status=rejected reason=negative field=line_start value=-3\n")
string(CONCAT expected ${expected})
string(FIND "${output}" "${expected}" at)
if(NOT result EQUAL 0 OR at EQUAL -1 OR NOT output MATCHES "event=doc_work_contracts [^\n]*ok=true")
  message(FATAL_ERROR "Document work contracts failed (${result}): ${output}\n${diagnostics}")
endif()
