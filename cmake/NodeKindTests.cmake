# Every node kind predicate against a reference truth table (tests/workspace/node_kind_predicate_table.dats).
set(NODE_KIND_MODULES node_kind ast_kind)
set(NODE_KIND_C_SOURCES "")
foreach(MODULE ${NODE_KIND_MODULES})
  list(APPEND NODE_KIND_C_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/${MODULE}_dats.c")
endforeach()
add_custom_command(OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/node_kind_predicate_table_dats.c"
  COMMAND ${ANTHRACITE_PATSOPT} -tc -IATS "${CMAKE_SOURCE_DIR}/src" -d "${ANTHRACITE_TEST_node_kind_predicate_table}"
  COMMAND ${ANTHRACITE_PATSOPT} -IATS "${CMAKE_SOURCE_DIR}/src"
    -o "${CMAKE_CURRENT_BINARY_DIR}/node_kind_predicate_table_dats.c" -d "${ANTHRACITE_TEST_node_kind_predicate_table}"
  DEPENDS "${ANTHRACITE_TEST_node_kind_predicate_table}" ${ATS_INTERFACES})
add_executable(node_kind_predicate_table EXCLUDE_FROM_ALL ${NODE_KIND_C_SOURCES}
  "${CMAKE_CURRENT_BINARY_DIR}/node_kind_predicate_table_dats.c")
target_compile_definitions(node_kind_predicate_table PRIVATE ATS_MEMALLOC_LIBC)
add_test(NAME node_kind_predicate_table COMMAND node_kind_predicate_table)
