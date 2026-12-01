# Runs the CFF subroutine contracts and compares every decoded glyph line with the golden file.
execute_process(COMMAND "${EXECUTABLE}" "${FIXTURE}"
  RESULT_VARIABLE result OUTPUT_VARIABLE output ERROR_VARIABLE diagnostics TIMEOUT 60)
if(NOT result EQUAL 0 OR NOT output MATCHES "event=cff_subr_contracts errors=0")
  message(FATAL_ERROR "CFF subroutine contracts failed (${result}): ${output}\n${diagnostics}")
endif()
string(REGEX MATCHALL "font=[^\n]*" records "${output}")
string(REPLACE ";" "\n" actual "${records}")
string(STRIP "${actual}" actual)
file(READ "${GOLDEN}" expected)
string(STRIP "${expected}" expected)
if(NOT actual STREQUAL expected)
  message(FATAL_ERROR "CFF subroutine outlines differ\nExpected:\n${expected}\nActual:\n${actual}")
endif()
