include("${SOURCE_DIR}/cmake/ATSSourceIndex.cmake")
execute_process(COMMAND "${PATSOPT}" -tc -IATS "${SOURCE_DIR}/src"
  -d "${SOURCE_DIR}/tests/font/opentype/tables/opentype_wrong_descriptor.dats"
  RESULT_VARIABLE RESULT OUTPUT_VARIABLE OUTPUT ERROR_VARIABLE ERROR)
if(RESULT EQUAL 0)
  message(FATAL_ERROR "Incompatible OpenType descriptors were accepted")
endif()
if(NOT ERROR MATCHES "error\\(3\\)" OR NOT ERROR MATCHES "OtDeviceRead" OR NOT ERROR MATCHES "maximum")
  message(FATAL_ERROR "Unexpected compiler failure: ${ERROR}")
endif()
# A negative offset, length, glyph id or pixel size cannot be written.
foreach(SOURCE opentype_wrong_offset opentype_wrong_length font_glyph_id_wrong_domain font_px_wrong_range)
  execute_process(COMMAND "${PATSOPT}" -tc -IATS "${SOURCE_DIR}/src" -d "${ANTHRACITE_TEST_${SOURCE}}"
    RESULT_VARIABLE RESULT OUTPUT_VARIABLE OUTPUT ERROR_VARIABLE ERROR)
  if(RESULT EQUAL 0 OR NOT ERROR MATCHES "error\\(3\\)" OR NOT ERROR MATCHES "unsolved constraint")
    message(FATAL_ERROR "Unexpected negative number result for ${SOURCE}: ${ERROR}")
  endif()
endforeach()
