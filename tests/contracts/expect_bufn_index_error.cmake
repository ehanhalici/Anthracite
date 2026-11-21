execute_process(COMMAND "${PATSOPT}" -tc -IATS "${SOURCE_DIR}/src"
  -d "${SOURCE_DIR}/tests/memory/bufn_out_of_range.dats"
  RESULT_VARIABLE RESULT OUTPUT_VARIABLE OUTPUT ERROR_VARIABLE ERROR)
if(RESULT EQUAL 0)
  message(FATAL_ERROR "An out-of-range BufN index was accepted")
endif()
if(NOT ERROR MATCHES "unsolved constraint")
  message(FATAL_ERROR "Unexpected compiler failure: ${ERROR}")
endif()
