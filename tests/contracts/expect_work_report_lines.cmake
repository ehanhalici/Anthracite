# The program prints exactly the lines of the file, in its order.
execute_process(COMMAND "${EXECUTABLE}" OUTPUT_VARIABLE printed RESULT_VARIABLE status)
file(READ "${LINES}" expected)
if(NOT status EQUAL 0 OR NOT printed STREQUAL expected)
  message(FATAL_ERROR "work report lines differ (status ${status}):\n${printed}")
endif()
