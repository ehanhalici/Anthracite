# The node-limit parse must succeed as a program and log why the parse stopped.
execute_process(COMMAND "${EXECUTABLE}"
  RESULT_VARIABLE result OUTPUT_VARIABLE output ERROR_VARIABLE diagnostics TIMEOUT 120)
if(NOT result EQUAL 0 OR NOT output MATCHES "event=parse status=failed reason=node_limit"
   OR NOT output MATCHES "event=parse_node_limit_contracts [^\n]*ok=true")
  message(FATAL_ERROR "Node limit contracts failed (${result}): ${output}\n${diagnostics}")
endif()
