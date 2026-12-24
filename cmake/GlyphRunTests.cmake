file(GLOB_RECURSE GLYPH_RUN_SOURCES CONFIGURE_DEPENDS "${CMAKE_SOURCE_DIR}/src/data_font/glyph_run_*.dats")
set(GLYPH_RUN_C_SOURCES "")
foreach(SOURCE ${GLYPH_RUN_SOURCES})
  get_filename_component(MODULE "${SOURCE}" NAME_WE)
  list(APPEND GLYPH_RUN_C_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/${MODULE}_dats.c")
endforeach()
set(GLYPH_RUN_TEST_C_SOURCES "")
foreach(MODULE glyph_run_fixture glyph_run_basic_cases glyph_run_ligature_cases glyph_run_position_cases
    glyph_run_stress_cases glyph_run_conformance)
  set(OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/${MODULE}_dats.c")
  add_custom_command(OUTPUT "${OUTPUT}"
    COMMAND ${ANTHRACITE_PATSOPT} -tc -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
      -d "${ANTHRACITE_TEST_${MODULE}}"
    COMMAND ${ANTHRACITE_PATSOPT} -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
      -o "${OUTPUT}" -d "${ANTHRACITE_TEST_${MODULE}}"
    DEPENDS "${ANTHRACITE_TEST_${MODULE}}" tests/font/glyph/run/glyph_run_contracts.sats ${ATS_INTERFACES})
  list(APPEND GLYPH_RUN_TEST_C_SOURCES "${OUTPUT}")
endforeach()
add_executable(glyph_run_conformance EXCLUDE_FROM_ALL ${GLYPH_RUN_C_SOURCES} ${GLYPH_RUN_TEST_C_SOURCES}
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c")
target_compile_definitions(glyph_run_conformance PRIVATE ATS_MEMALLOC_LIBC)
target_link_libraries(glyph_run_conformance PRIVATE m)
add_test(NAME glyph_run_conformance COMMAND glyph_run_conformance)
add_test(NAME glyph_run_phase_type_error COMMAND "${CMAKE_COMMAND}"
  "-DPATSOPT=${ANTHRACITE_OT_PATSOPT}" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
  -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_glyph_run_phase_error.cmake")
# A multiple substitution the types refuse: no glyphs, a table shorter than the sequence, a
# sequence past the output limit.
function(anthracite_glyph_run_multiple_type_error name expect)
  add_test(NAME glyph_run_multiple_${name}_type_error COMMAND "${CMAKE_COMMAND}"
    "-DPATSOPT=${ANTHRACITE_OT_PATSOPT}" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
    "-DCASE_DIR=tests/font/glyph/run" "-DCASE=glyph_run_multiple_reject_${name}" "-DEXPECT=${expect}"
    -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_arith_error.cmake")
  set_tests_properties(glyph_run_multiple_${name}_type_error PROPERTIES LABELS negative)
endfunction()
anthracite_glyph_run_multiple_type_error(empty "S2Ecst\\(>\\); S2EVar\\([0-9]+->S2Eintinf\\(0\\)\\), S2Eintinf\\(0\\)")
anthracite_glyph_run_multiple_type_error(short_table "S2Ecst\\(\\*\\); S2Eintinf\\(4\\), S2EVar\\([0-9]+->S2Eintinf\\(3\\)")
anthracite_glyph_run_multiple_type_error(past_limit "S2Ecst\\(GLYPH_RUN_OUTPUT_MAX\\)")
