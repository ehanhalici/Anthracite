# Every line/word/bidi class predicate against a reference truth table (tests/text/class_predicates).
set(CLASS_PREDICATE_MODULES line_class word_predicates bidi_class bidi_predicates
  line_predicates_alphabetic line_predicates_controls line_predicates_emoji line_predicates_hyphens
  line_predicates_numeric line_predicates_punctuation line_predicates_resolution
  line_predicates_spacing line_predicates_syllables)
set(CLASS_PREDICATE_C_SOURCES "")
foreach(MODULE ${CLASS_PREDICATE_MODULES})
  list(APPEND CLASS_PREDICATE_C_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/${MODULE}_dats.c")
endforeach()
add_custom_command(OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/class_predicate_table_dats.c"
  COMMAND ${ANTHRACITE_PATSOPT} -tc -IATS "${CMAKE_SOURCE_DIR}/src" -d "${ANTHRACITE_TEST_class_predicate_table}"
  COMMAND ${ANTHRACITE_PATSOPT} -IATS "${CMAKE_SOURCE_DIR}/src"
    -o "${CMAKE_CURRENT_BINARY_DIR}/class_predicate_table_dats.c" -d "${ANTHRACITE_TEST_class_predicate_table}"
  DEPENDS "${ANTHRACITE_TEST_class_predicate_table}" ${ATS_INTERFACES})
add_executable(class_predicate_table EXCLUDE_FROM_ALL ${CLASS_PREDICATE_C_SOURCES}
  "${CMAKE_CURRENT_BINARY_DIR}/class_predicate_table_dats.c")
target_compile_definitions(class_predicate_table PRIVATE ATS_MEMALLOC_LIBC)
add_test(NAME class_predicate_table COMMAND class_predicate_table)
