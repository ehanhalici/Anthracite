set(search_case_data "${CMAKE_CURRENT_BINARY_DIR}/search-case-map.bin")
add_custom_command(OUTPUT "${search_case_data}"
  COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/search/compile_case_map.py"
    "${UCD_SOURCE}/UnicodeData.txt" "${search_case_data}"
  DEPENDS "${CMAKE_SOURCE_DIR}/tools/search/compile_case_map.py" "${UCD_SOURCE}/UnicodeData.txt")
add_custom_target(search_case_data DEPENDS "${search_case_data}")
add_dependencies(anthracite_host search_case_data)
anthracite_contract_test(search_performance tests/performance/search_performance.dats)
target_link_libraries(search_performance PRIVATE anthracite_host native_text_engine
  ${X11_LIBRARIES} ${OPENGL_LIBRARIES})
add_dependencies(search_performance search_case_data)
anthracite_contract_test(literal_search_contracts tests/search/literal_search_contracts.dats)
target_link_libraries(literal_search_contracts PRIVATE anthracite_host native_text_engine
  ${X11_LIBRARIES} ${OPENGL_LIBRARIES})
add_dependencies(literal_search_contracts search_case_data)
add_test(NAME literal_search_contracts COMMAND literal_search_contracts "${search_case_data}")
# A range kept apart from its text: held ones are copied, any other takes nothing and is told, by
# the append itself and by every reader of a stored range (row and hit paths, the search job).
anthracite_contract_test(stored_range_contracts tests/workspace/stored_range_contracts.dats)
target_link_libraries(stored_range_contracts PRIVATE anthracite_host native_text_engine
  ${X11_LIBRARIES} ${OPENGL_LIBRARIES})
add_dependencies(stored_range_contracts search_case_data)
add_test(NAME stored_range_contracts COMMAND stored_range_contracts "${search_case_data}")
add_test(NAME search_case_map_compiler_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/search/test_compile_case_map.py")
foreach(test search_geometry_contracts search_results_contracts)
  anthracite_contract_test(${test} "tests/search/${test}.dats")
  target_link_libraries(${test} PRIVATE anthracite_host native_text_engine ${X11_LIBRARIES} ${OPENGL_LIBRARIES})
  add_dependencies(${test} search_case_data)
  add_test(NAME ${test} COMMAND ${test} "${search_case_data}")
endforeach()
# A source past the 16 MiB limit is not searched, one of exactly that size is; the shell writes one
# line for each search, on this thread and with the workers (the line stands behind each heading).
anthracite_contract_test(search_too_large_contracts tests/search/search_too_large_contracts.dats)
target_link_libraries(search_too_large_contracts PRIVATE anthracite_host native_text_engine
  ${X11_LIBRARIES} ${OPENGL_LIBRARIES})
add_dependencies(search_too_large_contracts search_case_data)
add_test(NAME search_too_large_contracts COMMAND search_too_large_contracts "${search_case_data}")
set(too_large_line "event=literal_collect status=rejected reason=source_too_large\n")
set_tests_properties(search_too_large_contracts PROPERTIES PASS_REGULAR_EXPRESSION
  "^event=search_too_large search=one_by_one\n${too_large_line}event=search_too_large search=workers\n${too_large_line}event=search_too_large errors=0")
# The limit of a search is 0..4096, by its type.
function(anthracite_literal_limit_type_error name expect)
  add_test(NAME literal_limit_${name}_type_error COMMAND "${CMAKE_COMMAND}"
    "-DPATSOPT=${ANTHRACITE_BUFN_PATSOPT}" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
    "-DCASE=../search/literal_limit_reject_${name}" "-DEXPECT=${expect}"
    -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_arith_error.cmake")
  set_tests_properties(literal_limit_${name}_type_error PROPERTIES LABELS negative)
endfunction()
anthracite_literal_limit_type_error(negative "S2Ecst\\(>=\\); S2EVar\\([0-9]+->S2Eapp\\(S2Ecst\\(neg_int\\)")
anthracite_literal_limit_type_error(above "S2Ecst\\(<=\\); S2EVar\\([0-9]+->S2Eintinf\\(4097\\)\\), S2Ecst\\(LITERAL_MATCHES\\)")
# Parallel vault search must equal the sequential search for every worker count.
anthracite_contract_test(parallel_search_contracts tests/search/parallel_search_contracts.dats)
target_link_libraries(parallel_search_contracts PRIVATE anthracite_host native_text_engine
  ${X11_LIBRARIES} ${OPENGL_LIBRARIES})
add_dependencies(parallel_search_contracts search_case_data)
add_test(NAME parallel_search_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/search/parallel_search_driver.py"
  "$<TARGET_FILE:parallel_search_contracts>")
set_tests_properties(parallel_search_contracts PROPERTIES LABELS "search;tsan" TIMEOUT 3600)
