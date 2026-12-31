function(anthracite_contract_test name source)
  set(generated "${CMAKE_CURRENT_BINARY_DIR}/${name}_dats.c")
  add_custom_command(OUTPUT "${generated}"
    COMMAND ${ANTHRACITE_PATSOPT} -tc -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests" -d "${CMAKE_SOURCE_DIR}/${source}"
    COMMAND ${ANTHRACITE_PATSOPT} -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests" -o "${generated}" -d "${CMAKE_SOURCE_DIR}/${source}"
    DEPENDS "${source}" ${ATS_INTERFACES} "${CMAKE_SOURCE_DIR}/tests/support/test_os_airlock.sats")
  add_executable(${name} EXCLUDE_FROM_ALL "${generated}" ${ARGN})
  target_compile_definitions(${name} PRIVATE ATS_MEMALLOC_LIBC)
  target_link_libraries(${name} PRIVATE m)
endfunction()

# The program ends at the first undefined operation, with a word of what it was; over musl and on Windows, which the
# library that says it is not made for, without one.
function(anthracite_ends_on_undefined name)
  if(ANTHRACITE_MUSL OR ANTHRACITE_WINDOW STREQUAL "win32")
    target_compile_options(${name} PRIVATE -fno-wrapv -fsanitize=undefined -fsanitize-trap=undefined)
  else()
    target_compile_options(${name} PRIVATE -fno-wrapv -fsanitize=undefined -fno-sanitize-recover=undefined)
    target_link_options(${name} PRIVATE -fsanitize=undefined)
  endif()
endfunction()

anthracite_contract_test(document_performance tests/performance/document_performance.dats
  "${CMAKE_CURRENT_BINARY_DIR}/${ANTHRACITE_FRAME_PIXELS}_dats.c")
target_link_libraries(document_performance PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_executable(performance_counter_contracts EXCLUDE_FROM_ALL tests/performance/performance_counter_contracts.c)
add_test(NAME performance_counter_contracts COMMAND performance_counter_contracts)
add_test(NAME performance_summary_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/performance/test_summarize.py")
# ATS2 purity gate (same check as the pre-commit hook) and its own rule contracts.
add_test(NAME ats_purity COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/lint/ats_purity.py" --all)
add_test(NAME ats_purity_rules COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/lint/test_ats_purity.py")
add_test(NAME ats_paranoid_rules COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/lint/test_ats_paranoid.py")
add_test(NAME ats_modules COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/lint/ats_modules.py")
add_test(NAME ats_modules_rules COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/lint/test_ats_modules.py")
# Every mac#/ext#/sta# binding against its C declaration (clang AST of the boundary headers).
add_test(NAME c_bindings COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/lint/c_bindings.py"
  --build-dir "${CMAKE_CURRENT_BINARY_DIR}")
set_tests_properties(c_bindings PROPERTIES ENVIRONMENT "PATSHOME=$ENV{PATSHOME}")
add_test(NAME c_bindings_rules COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/lint/test_c_bindings.py")
set_tests_properties(c_bindings_rules PROPERTIES ENVIRONMENT "PATSHOME=$ENV{PATSHOME}")
# C-ARITH: unproven int arithmetic calls left in the generated C, frozen per module.
add_test(NAME c_arith COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/lint/c_arith.py"
  --build-dir "${CMAKE_CURRENT_BINARY_DIR}")
add_test(NAME c_arith_rules COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/lint/test_c_arith.py")
set_tests_properties(c_arith_rules PROPERTIES ENVIRONMENT "PATSHOME=$ENV{PATSHOME}")
# OS-CALLS: every name the program asks of the system, against tools/lint/os_calls.toml. The table is that
# of the Release program (a debug build adds the profiler, a sanitizer build its runtime).
if(CMAKE_BUILD_TYPE STREQUAL "Release" AND NOT ANTHRACITE_SANITIZERS AND NOT ANTHRACITE_TSAN)
  add_test(NAME os_calls COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/lint/os_calls.py"
    --build-dir "${CMAKE_CURRENT_BINARY_DIR}")
endif()
# STATIC-FILE: a build over musl is one file by itself, and holds no path of this tree.
if(ANTHRACITE_MUSL)
  add_test(NAME static_file COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/lint/static_file.py"
    --source-dir "${CMAKE_SOURCE_DIR}" "$<TARGET_FILE_DIR:anthracite>/$<TARGET_FILE_BASE_NAME:anthracite>")
endif()
add_test(NAME static_file_rules COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/lint/test_static_file.py")
add_test(NAME os_calls_rules COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/lint/test_os_calls.py")
# Second opinion from the compiler: patsopt --jsonize-2 on every unit, compared with the gate policy.
add_test(NAME ats_ast_check COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/lint/ats_ast_check.py"
  --build-dir "${CMAKE_CURRENT_BINARY_DIR}")
set_tests_properties(ats_ast_check PROPERTIES ENVIRONMENT "PATSHOME=$ENV{PATSHOME}" TIMEOUT 900)
add_test(NAME ats_ast_check_rules COMMAND python3 "${CMAKE_SOURCE_DIR}/tools/lint/test_ats_ast_check.py")
set_tests_properties(ats_ast_check_rules PROPERTIES ENVIRONMENT "PATSHOME=$ENV{PATSHOME}")
# Counter budgets need an X display (or Xvfb); skipped with code 77 otherwise. They are those of OpenGL.
if("gfx_gl" IN_LIST ANTHRACITE_BACKEND_DIRS)
add_test(NAME performance_budgets COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/performance/perf_budget.py"
  "$<TARGET_FILE_DIR:document_performance>/$<TARGET_FILE_BASE_NAME:document_performance>" "$<TARGET_FILE_DIR:search_performance>/$<TARGET_FILE_BASE_NAME:search_performance>")
set_tests_properties(performance_budgets PROPERTIES SKIP_RETURN_CODE 77 LABELS perf TIMEOUT 900)
endif()
# Those of the processor's drawing need no display. They are instructions, so they hold for the processor
# the compiler really builds for: asked of the compiler itself, as a nix shell drops -march=native from
# its command line while NIX_ENFORCE_NO_NATIVE is set. Only a Release build is measured.
if("gfx_cpu" IN_LIST ANTHRACITE_BACKEND_DIRS)
  set(CPU_DRAWING_TARGET "")
  if(CMAKE_BUILD_TYPE STREQUAL "Release")
    execute_process(COMMAND "${CMAKE_C_COMPILER}" "-march=${ANTHRACITE_MARCH_VALUE}" "-###" -x c -c /dev/null -o /dev/null
      OUTPUT_QUIET ERROR_VARIABLE CPU_DRAWING_TOLD)
    if(CPU_DRAWING_TOLD MATCHES "\"-target-cpu\" \"([^\"]+)\"")
      set(CPU_DRAWING_TARGET "${CMAKE_MATCH_1}")
    endif()
  endif()
  add_test(NAME performance_budgets COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/performance/perf_budget.py" --drawing
    "$<TARGET_FILE_DIR:cpu_speed>/$<TARGET_FILE_BASE_NAME:cpu_speed>" "${CPU_DRAWING_TARGET}" "${CMAKE_CURRENT_BINARY_DIR}" "${UCD_SOURCE}")
  set_tests_properties(performance_budgets PROPERTIES SKIP_RETURN_CODE 77 LABELS perf TIMEOUT 300)
endif()
add_test(NAME font_temporary_ownership_type_error COMMAND "${CMAKE_COMMAND}"
  "-DPATSOPT=${ANTHRACITE_OT_PATSOPT}" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
  -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_font_temporary_error.cmake")
anthracite_contract_test(fold_scaling_contracts tests/performance/fold_scaling_contracts.dats)
target_link_libraries(fold_scaling_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME fold_scaling_contracts COMMAND fold_scaling_contracts)
anthracite_contract_test(anchor_contracts tests/workspace/anchor_contracts.dats)
target_link_libraries(anchor_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME anchor_contracts COMMAND anchor_contracts)
anthracite_contract_test(take_path_contracts tests/workspace/take_path_contracts.dats)
target_link_libraries(take_path_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME take_path_contracts COMMAND take_path_contracts)
anthracite_contract_test(math_preview_contracts tests/workspace/math_preview_contracts.dats)
target_link_libraries(math_preview_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME math_preview_contracts COMMAND math_preview_contracts)
# Keyboard maps and what their keys type, against the answers of libxkbcommon in tests/win/data, and maps that are
# broken.
anthracite_contract_test(keymap_contracts tests/win/keymap_contracts.dats)
target_link_libraries(keymap_contracts PRIVATE anthracite_host native_text_engine anthracite_platform)
add_test(NAME keymap_contracts COMMAND keymap_contracts)
anthracite_contract_test(typing_contracts tests/win/typing_contracts.dats)
target_link_libraries(typing_contracts PRIVATE anthracite_host native_text_engine anthracite_platform)
add_test(NAME typing_contracts COMMAND typing_contracts)
set_tests_properties(keymap_contracts typing_contracts PROPERTIES
  WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}/tests/win/data" TIMEOUT 300)
# The text of every fault a face's tables are refused for, as the shell prints the reports.
anthracite_contract_test(work_report_contracts tests/workspace/work_report_contracts.dats)
target_link_libraries(work_report_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME work_report_contracts COMMAND "${CMAKE_COMMAND}"
  "-DEXECUTABLE=$<TARGET_FILE_DIR:work_report_contracts>/$<TARGET_FILE_BASE_NAME:work_report_contracts>"
  "-DLINES=${CMAKE_SOURCE_DIR}/tests/contracts/work_report_lines.txt"
  -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_work_report_lines.cmake")
# The size limits at the size where each starts: a table past 64 columns (no width kept for the
# rest), an insertion past the text limit SZ_MAX (the process ends before a byte is copied).
anthracite_contract_test(size_limit_contracts tests/workspace/size_limit_contracts.dats)
target_link_libraries(size_limit_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME size_limit_contracts COMMAND size_limit_contracts)
set_tests_properties(size_limit_contracts PROPERTIES PASS_REGULAR_EXPRESSION
  "event=size_limit_contracts errors=0")
add_test(NAME size_limit_abort COMMAND "${CMAKE_COMMAND}"
  "-DEXECUTABLE=$<TARGET_FILE_DIR:size_limit_contracts>/$<TARGET_FILE_BASE_NAME:size_limit_contracts>"
  -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_size_limit_abort.cmake")
set_tests_properties(size_limit_abort PROPERTIES LABELS negative)
# The one-line editor (rename, new file / folder, vault path, search query): Ctrl+A/C/X/V,
# selection replaced by typing, Backspace and Delete, one-line paste. Pure: no display.
anthracite_contract_test(line_edit_contracts tests/workspace/line_edit_contracts.dats)
target_link_libraries(line_edit_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME line_edit_contracts COMMAND line_edit_contracts)
# The application's key path (ui.sats app_key / app_paste) with no display: the rename field, the
# search query and a note take the keys, Ctrl+C / Ctrl+V return their selection effects and the
# paste text reaches the field that asked. No X: DISPLAY is unset; the fixture is the config dir.
anthracite_contract_test(key_event_contracts tests/workspace/key_event_contracts.dats)
target_link_libraries(key_event_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME key_event_contracts COMMAND key_event_contracts)
set_tests_properties(key_event_contracts PROPERTIES
  ENVIRONMENT_MODIFICATION "ANTHRACITE_CONFIG_DIR=unset:;DISPLAY=unset:;WAYLAND_DISPLAY=unset:")
# The application's pointer path (ui.sats app_press / app_release / app_wheel / app_motion) with
# no display: a tree row press opens its note, the wheel scrolls the tree and sizes the note, the
# divider drags; presses whose hit tests measure text are left to the renderer. No X.
anthracite_contract_test(mouse_event_contracts tests/workspace/mouse_event_contracts.dats)
target_link_libraries(mouse_event_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME mouse_event_contracts COMMAND mouse_event_contracts)
set_tests_properties(mouse_event_contracts PROPERTIES
  ENVIRONMENT_MODIFICATION "ANTHRACITE_CONFIG_DIR=unset:;DISPLAY=unset:;WAYLAND_DISPLAY=unset:")
# The tab strip of a pane (ui_tab_strip.sats): tab widths, overflow, the scroll kept in range by
# the wheel and the arrows, the shown tab brought into view, the hit test of a scrolled strip. Pure.
anthracite_contract_test(tab_strip_contracts tests/workspace/tab_strip_contracts.dats)
target_link_libraries(tab_strip_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME tab_strip_contracts COMMAND tab_strip_contracts)

anthracite_contract_test(selftest_memory_contracts tests/runtime/selftest_memory_contracts.dats)
target_link_libraries(selftest_memory_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME selftest_memory_contracts COMMAND selftest_memory_contracts)

anthracite_contract_test(selftest_fixture_contracts tests/runtime/selftest_fixture_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c" ${ANTHRACITE_FILES_C_SOURCES}
  "${CMAKE_CURRENT_BINARY_DIR}/selftest_fixture_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/need_dats.c")
add_test(NAME selftest_fixture_contracts COMMAND selftest_fixture_contracts)

anthracite_contract_test(core_contracts tests/memory/core_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/flag_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/layout_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/ix_store_dats.c")
anthracite_contract_test(editor_fsm_contracts tests/workspace/editor_fsm_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/editor_fsm_dats.c")
add_test(NAME core_contracts COMMAND core_contracts)
anthracite_contract_test(word_boundary_contracts tests/memory/word_boundary_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c")
anthracite_ends_on_undefined(word_boundary_contracts)
add_test(NAME word_boundary_contracts COMMAND word_boundary_contracts)
# Signed int overflow is a type error (foundation/arith_strict.hats), not a run-time stop: the
# overflowing add, mul and INT_MIN / -1 are each rejected by patsopt (int_overflow_abort), and the
# same operations at the edge where they fit compute exactly under UBSan (int_overflow_contracts).
anthracite_contract_test(int_overflow_contracts tests/memory/int_overflow_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c")
anthracite_ends_on_undefined(int_overflow_contracts)
add_test(NAME int_overflow_contracts COMMAND int_overflow_contracts)
set_tests_properties(int_overflow_contracts PROPERTIES PASS_REGULAR_EXPRESSION "event=int_overflow_contracts ok=true")
anthracite_contract_test(bufn_contracts tests/memory/bufn_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c")
add_test(NAME bufn_contracts COMMAND bufn_contracts)
# buf_append_at reads only inside the source's capacity; the rest is rejected and logged.
# The test turns the arena off, so an ANTHRACITE_SANITIZERS build sees any read past a block.
anthracite_contract_test(buf_append_at_contracts tests/memory/buf_append_at_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c")
add_test(NAME buf_append_at_contracts COMMAND buf_append_at_contracts)
set_tests_properties(buf_append_at_contracts PROPERTIES PASS_REGULAR_EXPRESSION
  "reason=negative_count.*reason=past_capacity.*reason=negative_start.*event=buf_append_at_contracts errors=0")
# The proven range copies (bufn_copy, bufn_move, buf_append_range) move the typed ranges; a
# range past a capacity is a type error (bufn_copy_range_type_error, below).
anthracite_contract_test(bufn_copy_contracts tests/memory/bufn_copy_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c")
add_test(NAME bufn_copy_contracts COMMAND bufn_copy_contracts)
set_tests_properties(bufn_copy_contracts PROPERTIES PASS_REGULAR_EXPRESSION
  "event=bufn_copy_contracts errors=0")
# A C string is read once along, however long: a read that starts over for each byte does not end
# within the timeout.
anthracite_contract_test(c_string_contracts tests/memory/c_string_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c")
add_test(NAME c_string_contracts COMMAND c_string_contracts)
set_tests_properties(c_string_contracts PROPERTIES TIMEOUT 30 PASS_REGULAR_EXPRESSION
  "event=c_string_contracts errors=0")
find_program(ANTHRACITE_BUFN_PATSOPT patsopt REQUIRED)
add_test(NAME bufn_index_type_error COMMAND "${CMAKE_COMMAND}"
  "-DPATSOPT=${ANTHRACITE_BUFN_PATSOPT}" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
  -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_bufn_index_error.cmake")
set_tests_properties(bufn_index_type_error PROPERTIES LABELS negative)
# Typed arrays are charged to mem_live like Buf payload (mem_array.hats); a release gives back
# what was charged, a leaked array is a type error, and more than SZ_MAX bytes stop the process.
anthracite_contract_test(mem_array_contracts tests/memory/mem_array_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c")
add_test(NAME mem_array_contracts COMMAND mem_array_contracts)
set_tests_properties(mem_array_contracts PROPERTIES PASS_REGULAR_EXPRESSION
  "event=mem_array_contracts errors=0")
add_test(NAME mem_capacity_abort COMMAND "${CMAKE_COMMAND}"
  "-DEXECUTABLE=$<TARGET_FILE_DIR:mem_array_contracts>/$<TARGET_FILE_BASE_NAME:mem_array_contracts>"
  -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_mem_capacity_abort.cmake")
set_tests_properties(mem_capacity_abort PROPERTIES LABELS negative)
add_test(NAME mem_array_leak_type_error COMMAND "${CMAKE_COMMAND}"
  "-DPATSOPT=${ANTHRACITE_BUFN_PATSOPT}" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
  -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_mem_array_leak_error.cmake")
set_tests_properties(mem_array_leak_type_error PROPERTIES LABELS negative)
# Proven arithmetic (foundation/arith_strict.hats): edge values compute right with no C
# overflow (UBSan stops the test otherwise), and each unproven operation is a type error.
anthracite_contract_test(arith_contracts tests/memory/arith_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c")
anthracite_ends_on_undefined(arith_contracts)
add_test(NAME arith_contracts COMMAND arith_contracts)
set_tests_properties(arith_contracts PROPERTIES PASS_REGULAR_EXPRESSION "event=arith_contracts errors=0")
# Document coordinates (foundation/doc_pixel.sats): the 64-bit proven operations at the edges of
# DocPx and of llint, with no C overflow (UBSan stops the test otherwise).
anthracite_contract_test(doc_pixel_contracts tests/memory/doc_pixel_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c")
anthracite_ends_on_undefined(doc_pixel_contracts)
add_test(NAME doc_pixel_contracts COMMAND doc_pixel_contracts)
set_tests_properties(doc_pixel_contracts PROPERTIES PASS_REGULAR_EXPRESSION "event=doc_pixel_contracts errors=0")
# The program's pixels on a finer screen (foundation/screen_fit.sats).
anthracite_contract_test(screen_fit_contracts tests/memory/screen_fit_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/screen_fit_dats.c")
anthracite_ends_on_undefined(screen_fit_contracts)
add_test(NAME screen_fit_contracts COMMAND screen_fit_contracts)
set_tests_properties(screen_fit_contracts PROPERTIES PASS_REGULAR_EXPRESSION "event=screen_fit_contracts errors=0")
function(anthracite_arith_type_error name expect)
  add_test(NAME arith_${name}_type_error COMMAND "${CMAKE_COMMAND}"
    "-DPATSOPT=${ANTHRACITE_BUFN_PATSOPT}" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
    "-DCASE=arith_reject_${name}" "-DEXPECT=${expect}"
    -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_arith_error.cmake")
  set_tests_properties(arith_${name}_type_error PROPERTIES LABELS negative)
endfunction()
# Overflowing sum, possibly zero divisor, unbounded product, unindexed operand.
anthracite_arith_type_error(add "S2Ecst\\(ADD_FITS\\)")
anthracite_arith_type_error(div "S2Ecst\\(DIV_FITS\\)")
anthracite_arith_type_error(mul "S2Ecst\\(MUL_FITS\\)")
anthracite_arith_type_error(plain "S2Ecst\\(<\\)[^\n]*S2Eintinf\\(0\\)")
add_test(NAME int_overflow_abort COMMAND "${CMAKE_COMMAND}"
  "-DPATSOPT=${ANTHRACITE_BUFN_PATSOPT}" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
  -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_int_overflow_rejected.cmake")
set_tests_properties(int_overflow_abort PROPERTIES LABELS negative)
# The work budget (foundation/budget.sats): a budgeted walk ends at its end mark or in a typed
# rejection, and spending an empty or unchecked budget is a type error (n > 0).
anthracite_contract_test(budget_contracts tests/memory/budget_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c")
add_test(NAME budget_contracts COMMAND budget_contracts)
set_tests_properties(budget_contracts PROPERTIES PASS_REGULAR_EXPRESSION "event=budget_contracts errors=0")
# The most lines a document's table holds, and one more, asked without a table.
anthracite_contract_test(line_limit_contracts tests/memory/line_limit_contracts.dats)
add_test(NAME line_limit_contracts COMMAND line_limit_contracts)
set_tests_properties(line_limit_contracts PROPERTIES PASS_REGULAR_EXPRESSION "event=line_limit_contracts errors=0")
function(anthracite_budget_type_error name expect)
  add_test(NAME budget_${name}_type_error COMMAND "${CMAKE_COMMAND}"
    "-DPATSOPT=${ANTHRACITE_BUFN_PATSOPT}" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
    "-DCASE=budget_reject_${name}" "-DEXPECT=${expect}"
    -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_arith_error.cmake")
  set_tests_properties(budget_${name}_type_error PROPERTIES LABELS negative)
endfunction()
anthracite_budget_type_error(zero "S2Ecst\\(>\\); S2EVar\\([0-9]+->S2Eintinf\\(0\\)\\), S2Eintinf\\(0\\)")
anthracite_budget_type_error(unchecked "S2Ecst\\(>\\); S2EVar\\([0-9]+->S2Evar\\(n")
add_test(NAME bufn_copy_range_type_error COMMAND "${CMAKE_COMMAND}"
  "-DPATSOPT=${ANTHRACITE_BUFN_PATSOPT}" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
  "-DCASE=bufn_copy_reject_range" "-DEXPECT=S2Ecst\\(<=\\); S2Eapp\\(S2Ecst\\(\\+\\)"
  -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_arith_error.cmake")
set_tests_properties(bufn_copy_range_type_error PROPERTIES LABELS negative)
# The float store has no run-time index test: a word past the capacity is a type error.
add_test(NAME bufn_set_f32_range_type_error COMMAND "${CMAKE_COMMAND}"
  "-DPATSOPT=${ANTHRACITE_BUFN_PATSOPT}" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
  "-DCASE=bufn_set_f32_reject_range" "-DEXPECT=S2Ecst\\(<=\\); S2Eapp\\(S2Ecst\\(\\+\\)"
  -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_arith_error.cmake")
set_tests_properties(bufn_set_f32_range_type_error PROPERTIES LABELS negative)
add_executable(copy_boundary_contracts EXCLUDE_FROM_ALL tests/memory/copy_boundary_contracts.c)
anthracite_ends_on_undefined(copy_boundary_contracts)
add_test(NAME copy_boundary_contracts COMMAND copy_boundary_contracts)
add_test(NAME editor_fsm_contracts COMMAND editor_fsm_contracts)

anthracite_contract_test(event_repaint_contracts tests/runtime/event_repaint_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/event_repaint_dats.c")
target_link_libraries(event_repaint_contracts PRIVATE anthracite_platform)
add_test(NAME event_repaint_contracts COMMAND event_repaint_contracts)

# Tests whose scripts stop or fault the program at the system calls of Linux, make its links and rights, or hold its
# locks. On Windows files, links and locks are asked by tests/os_win and tools/verify/end_to_end.py; no call is faulted there.
set(ANTHRACITE_TESTS_LINUX ON)
if(ANTHRACITE_WINDOW STREQUAL "win32")
  set(ANTHRACITE_TESTS_LINUX OFF)
endif()
add_test(NAME graphics_selftest COMMAND "${CMAKE_COMMAND}"
  "-DEXECUTABLE=$<TARGET_FILE_DIR:anthracite>/$<TARGET_FILE_BASE_NAME:anthracite>" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
  "-DBINARY_DIR=${CMAKE_CURRENT_BINARY_DIR}" -P "${CMAKE_SOURCE_DIR}/tests/runtime/verify_graphics.cmake")
set_tests_properties(graphics_selftest PROPERTIES LABELS graphics RUN_SERIAL TRUE TIMEOUT 90)
if(ANTHRACITE_TESTS_LINUX)
  add_test(NAME selftest_no_display COMMAND "${CMAKE_COMMAND}"
    "-DEXECUTABLE=$<TARGET_FILE_DIR:anthracite>/$<TARGET_FILE_BASE_NAME:anthracite>" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
    "-DBINARY_DIR=${CMAKE_CURRENT_BINARY_DIR}" -P "${CMAKE_SOURCE_DIR}/tests/runtime/verify_no_display.cmake")
  set_tests_properties(selftest_no_display PROPERTIES LABELS "runtime;negative" TIMEOUT 30)
endif()
if(ANTHRACITE_TESTS_LINUX)
  add_test(NAME single_instance_contracts COMMAND python3
    "${CMAKE_SOURCE_DIR}/tests/runtime/verify_single_instance.py" headless "$<TARGET_FILE_DIR:anthracite>/$<TARGET_FILE_BASE_NAME:anthracite>"
    "${CMAKE_CURRENT_BINARY_DIR}")
  set_tests_properties(single_instance_contracts PROPERTIES LABELS "runtime;negative" TIMEOUT 600)
endif()
# Two windows at once: alone on the display, skipped without one.
if(ANTHRACITE_TESTS_LINUX)
  add_test(NAME single_instance_live_contracts COMMAND python3
    "${CMAKE_SOURCE_DIR}/tests/runtime/verify_single_instance.py" live "$<TARGET_FILE_DIR:anthracite>/$<TARGET_FILE_BASE_NAME:anthracite>"
    "${CMAKE_CURRENT_BINARY_DIR}")
  set_tests_properties(single_instance_live_contracts PROPERTIES LABELS "runtime;negative" RUN_SERIAL TRUE
    SKIP_RETURN_CODE 77 TIMEOUT 300)
endif()
add_test(NAME graphics_selftest_failure COMMAND "${CMAKE_COMMAND}"
  "-DEXECUTABLE=$<TARGET_FILE_DIR:anthracite>/$<TARGET_FILE_BASE_NAME:anthracite>" "-DBINARY_DIR=${CMAKE_CURRENT_BINARY_DIR}"
  -P "${CMAKE_SOURCE_DIR}/tests/runtime/verify_selftest_failure.cmake")
set_tests_properties(graphics_selftest_failure PROPERTIES LABELS "graphics;negative" RUN_SERIAL TRUE TIMEOUT 90)
add_test(NAME source_integrity COMMAND "${CMAKE_COMMAND}" "-DBINARY_DIR=${CMAKE_CURRENT_BINARY_DIR}"
  -P "${CMAKE_SOURCE_DIR}/cmake/SourceIntegrity.cmake")

anthracite_contract_test(fold_contracts tests/folds/fold_contracts.dats)
anthracite_contract_test(fold_many_contracts tests/folds/fold_many_contracts.dats)
target_link_libraries(fold_many_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME fold_many_contracts COMMAND fold_many_contracts)
anthracite_contract_test(fold_edit_contracts tests/folds/fold_edit_contracts.dats)
target_link_libraries(fold_edit_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME fold_edit_contracts COMMAND fold_edit_contracts)
anthracite_contract_test(fold_anchor_contracts tests/folds/fold_anchor_contracts.dats)
target_link_libraries(fold_anchor_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME fold_anchor_contracts COMMAND fold_anchor_contracts)
anthracite_contract_test(fold_restore_contracts tests/folds/fold_restore_contracts.dats)
target_link_libraries(fold_restore_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME fold_restore_contracts COMMAND fold_restore_contracts)
anthracite_contract_test(callout_contracts tests/folds/callout_contracts.dats)
target_link_libraries(callout_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME callout_contracts COMMAND callout_contracts)
anthracite_contract_test(region_sort_contracts tests/folds/region_sort_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c")
add_test(NAME region_sort_contracts COMMAND region_sort_contracts)
target_link_libraries(fold_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
foreach(case paragraf_liste girintili_devam ic_ice_liste durum_koruma baslik_hiyerarsi
    kod_blok_icinde_diyez callout_alinti liste_ici_bos_satir tab_girinti
    alt_tik_derin_katlama ofset_kaymasi yaprak_madde)
  add_test(NAME fold_${case} COMMAND "${CMAKE_COMMAND}"
    "-DEXECUTABLE=$<TARGET_FILE_DIR:fold_contracts>/$<TARGET_FILE_BASE_NAME:fold_contracts>"
    "-DFIXTURE=${CMAKE_SOURCE_DIR}/tests/folds/${case}.md"
    "-DGOLDEN=${CMAKE_SOURCE_DIR}/tests/folds/${case}.golden"
    -P "${CMAKE_SOURCE_DIR}/tests/folds/compare_golden.cmake")
endforeach()
set_tests_properties(fold_callout_alinti PROPERTIES LABELS fold)

anthracite_contract_test(ingress_contracts tests/ingress/ingress_contracts.dats)
target_link_libraries(ingress_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME ingress_contracts COMMAND "${CMAKE_COMMAND}"
  "-DEXECUTABLE=$<TARGET_FILE_DIR:ingress_contracts>/$<TARGET_FILE_BASE_NAME:ingress_contracts>" "-DBINARY_DIR=${CMAKE_CURRENT_BINARY_DIR}"
  -P "${CMAKE_SOURCE_DIR}/tests/ingress/run_ingress_contracts.cmake")
if(ANTHRACITE_WINDOW STREQUAL "x11")
  anthracite_contract_test(x11_decode_contracts tests/win/x11_decode_contracts.dats)
  target_link_libraries(x11_decode_contracts PRIVATE anthracite_host native_text_engine
    anthracite_platform)
  add_test(NAME x11_decode_contracts COMMAND x11_decode_contracts)
  anthracite_contract_test(x11_selection_contracts tests/win/x11_selection_contracts.dats)
  target_link_libraries(x11_selection_contracts PRIVATE anthracite_host native_text_engine
    anthracite_platform)
  add_test(NAME x11_selection_contracts COMMAND x11_selection_contracts)
  anthracite_contract_test(x11_window_contracts tests/win/x11_window_contracts.dats)
  target_link_libraries(x11_window_contracts PRIVATE anthracite_host native_text_engine
    anthracite_platform)
  add_test(NAME x11_window_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/win/verify_x11_window.py"
    "$<TARGET_FILE_DIR:x11_window_contracts>/$<TARGET_FILE_BASE_NAME:x11_window_contracts>")
  set_tests_properties(x11_window_contracts PROPERTIES LABELS graphics SKIP_RETURN_CODE 77 RUN_SERIAL TRUE TIMEOUT 120)
endif()
anthracite_contract_test(remove_tree_contracts tests/ingress/remove_tree_contracts.dats)
target_link_libraries(remove_tree_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
if(ANTHRACITE_TESTS_LINUX)
  add_test(NAME remove_tree_contracts COMMAND python3
    "${CMAKE_SOURCE_DIR}/tests/ingress/verify_remove_tree.py" "$<TARGET_FILE_DIR:remove_tree_contracts>/$<TARGET_FILE_BASE_NAME:remove_tree_contracts>")
  set_tests_properties(remove_tree_contracts PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 60)
endif()

# A file carried in the program (cmake/EmbeddedFonts.cmake) reads as the one it was made from.
anthracite_contract_test(embedded_file_contracts tests/ingress/embedded_file_contracts.dats)
target_link_libraries(embedded_file_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
set(embedded_face "${EMBEDDED_FONT_DIR}/${ANTHRACITE_DEFAULT_FONT_NAME}.ttf")
file(SIZE "${embedded_face}" embedded_face_bytes)
add_test(NAME embedded_file_contracts COMMAND embedded_file_contracts "${EMBEDDED_DEFAULT_FONT_REF}" "${embedded_face}")
set(embedded_line "event=embedded_file")
set_tests_properties(embedded_file_contracts PROPERTIES PASS_REGULAR_EXPRESSION
  "^${embedded_line} name=carried bytes=${embedded_face_bytes}\n${embedded_line} name=source bytes=${embedded_face_bytes}\n${embedded_line} same=true\n${embedded_line} name=limited reason=too_large\n${embedded_line} name=unknown status=missing\n${embedded_line} name=prefix status=missing\n${embedded_line} buf_errors=0\n$")

# A note replaced while another program writes it: the script stops the runner at its system calls.
anthracite_contract_test(note_replace_contracts tests/ingress/note_replace_contracts.dats)
target_link_libraries(note_replace_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
if(ANTHRACITE_TESTS_LINUX)
  add_test(NAME note_replace_contracts COMMAND python3
    "${CMAKE_SOURCE_DIR}/tests/ingress/verify_note_replace.py" "$<TARGET_FILE_DIR:note_replace_contracts>/$<TARGET_FILE_BASE_NAME:note_replace_contracts>")
  set_tests_properties(note_replace_contracts PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 60)
  # The same program killed at random moments of its saves; a minute or more by hand (its usage).
  add_test(NAME note_kill_contracts COMMAND python3
    "${CMAKE_SOURCE_DIR}/tests/ingress/verify_note_kill.py" "$<TARGET_FILE_DIR:note_replace_contracts>/$<TARGET_FILE_BASE_NAME:note_replace_contracts>")
  set_tests_properties(note_kill_contracts PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 60)
endif()

anthracite_contract_test(copy_tree_contracts tests/ingress/copy_tree_contracts.dats)
target_link_libraries(copy_tree_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
if(ANTHRACITE_TESTS_LINUX)
  add_test(NAME copy_tree_contracts COMMAND python3
    "${CMAKE_SOURCE_DIR}/tests/ingress/verify_copy_tree.py" "$<TARGET_FILE_DIR:copy_tree_contracts>/$<TARGET_FILE_BASE_NAME:copy_tree_contracts>")
  set_tests_properties(copy_tree_contracts PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 500)
endif()

# The file calls of the system's backend on real files, and with the kernel's answers made to fail.
anthracite_contract_test(file_calls_contracts tests/ingress/file_calls_contracts.dats)
target_link_libraries(file_calls_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
if(ANTHRACITE_TESTS_LINUX)
  add_test(NAME file_calls_contracts COMMAND python3
    "${CMAKE_SOURCE_DIR}/tests/ingress/verify_file_calls.py" "$<TARGET_FILE_DIR:file_calls_contracts>/$<TARGET_FILE_BASE_NAME:file_calls_contracts>")
  set_tests_properties(file_calls_contracts PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 120)
endif()
# A directory whose listing fails part way: the script traces the runners and makes the kernel's
# answer to getdents64 an EIO.
anthracite_contract_test(dir_fault_contracts tests/ingress/dir_fault_contracts.dats)
target_link_libraries(dir_fault_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
if(ANTHRACITE_TESTS_LINUX)
  add_test(NAME dir_fault_contracts COMMAND python3
    "${CMAKE_SOURCE_DIR}/tests/ingress/verify_dir_fault.py" "$<TARGET_FILE_DIR:dir_fault_contracts>/$<TARGET_FILE_BASE_NAME:dir_fault_contracts>"
    "$<TARGET_FILE_DIR:copy_tree_contracts>/$<TARGET_FILE_BASE_NAME:copy_tree_contracts>" "$<TARGET_FILE_DIR:remove_tree_contracts>/$<TARGET_FILE_BASE_NAME:remove_tree_contracts>")
  set_tests_properties(dir_fault_contracts PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 120)
endif()

# The file tree over such a directory, and over more entries than it has rows.
anthracite_contract_test(tree_fault_contracts tests/ingress/tree_fault_contracts.dats)
target_link_libraries(tree_fault_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
if(ANTHRACITE_TESTS_LINUX)
  add_test(NAME tree_fault_contracts COMMAND python3
    "${CMAKE_SOURCE_DIR}/tests/ingress/verify_tree_fault.py" "$<TARGET_FILE_DIR:tree_fault_contracts>/$<TARGET_FILE_BASE_NAME:tree_fault_contracts>")
  set_tests_properties(tree_fault_contracts PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 120)
endif()

anthracite_contract_test(config_dir_contracts tests/ingress/config_dir_contracts.dats)
target_link_libraries(config_dir_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME config_dir_contracts COMMAND python3
  "${CMAKE_SOURCE_DIR}/tests/ingress/verify_config_dir.py" "$<TARGET_FILE_DIR:config_dir_contracts>/$<TARGET_FILE_BASE_NAME:config_dir_contracts>")
set_tests_properties(config_dir_contracts PROPERTIES TIMEOUT 60)

anthracite_contract_test(workspace_contracts tests/workspace/workspace_contracts.dats)
target_link_libraries(workspace_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
foreach(mode image config document keymap history merge)
  add_test(NAME workspace_${mode}_contracts COMMAND "${CMAKE_COMMAND}"
    "-DEXECUTABLE=$<TARGET_FILE_DIR:workspace_contracts>/$<TARGET_FILE_BASE_NAME:workspace_contracts>" "-DMODE=${mode}"
    "-DBINARY_DIR=${CMAKE_CURRENT_BINARY_DIR}" -P "${CMAKE_SOURCE_DIR}/tests/workspace/run_isolated.cmake")
endforeach()
set_tests_properties(workspace_document_contracts PROPERTIES LABELS document)

anthracite_contract_test(incremental_parser_contracts tests/workspace/incremental_parser_contracts.dats)
target_link_libraries(incremental_parser_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME incremental_parser_contracts COMMAND incremental_parser_contracts)
set_tests_properties(incremental_parser_contracts PROPERTIES LABELS document)

anthracite_contract_test(parse_node_limit_contracts tests/workspace/parse_node_limit_contracts.dats)
target_link_libraries(parse_node_limit_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME parse_node_limit_contracts COMMAND "${CMAKE_COMMAND}"
  "-DEXECUTABLE=$<TARGET_FILE_DIR:parse_node_limit_contracts>/$<TARGET_FILE_BASE_NAME:parse_node_limit_contracts>" -P "${CMAKE_SOURCE_DIR}/tests/workspace/run_node_limit.cmake")
set_tests_properties(parse_node_limit_contracts PROPERTIES LABELS document TIMEOUT 150)

anthracite_contract_test(doc_work_contracts tests/workspace/doc_work_contracts.dats)
target_link_libraries(doc_work_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME doc_work_contracts COMMAND "${CMAKE_COMMAND}"
  "-DEXECUTABLE=$<TARGET_FILE_DIR:doc_work_contracts>/$<TARGET_FILE_BASE_NAME:doc_work_contracts>" -P "${CMAKE_SOURCE_DIR}/tests/workspace/run_doc_work.cmake")
set_tests_properties(doc_work_contracts PROPERTIES LABELS document TIMEOUT 60)

anthracite_contract_test(image_oracle_contracts tests/image/test_jpg_oracle.dats)
target_include_directories(image_oracle_contracts PRIVATE "${CMAKE_SOURCE_DIR}/vendor" "${CMAKE_SOURCE_DIR}" "${CMAKE_SOURCE_DIR}/tests")
target_link_libraries(image_oracle_contracts PRIVATE anthracite_host native_text_engine m anthracite_platform)
add_test(NAME image_oracle_contracts COMMAND image_oracle_contracts)
set_tests_properties(image_oracle_contracts PROPERTIES WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}")
set_tests_properties(image_oracle_contracts PROPERTIES LABELS "image;jpeg;oracle" TIMEOUT 30)
anthracite_contract_test(image_reject_contracts tests/image/test_image_reject.dats)
target_link_libraries(image_reject_contracts PRIVATE anthracite_host native_text_engine m anthracite_platform)
add_test(NAME image_reject_contracts COMMAND image_reject_contracts)
set_tests_properties(image_reject_contracts PROPERTIES LABELS "image;negative" TIMEOUT 30
  FAIL_REGULAR_EXPRESSION "negative_bound")
file(GLOB jpeg_fixtures CONFIGURE_DEPENDS "${CMAKE_SOURCE_DIR}/tests/fixtures/jpeg/*.jpg")
foreach(fixture IN LISTS jpeg_fixtures)
  get_filename_component(case "${fixture}" NAME_WE)
  add_test(NAME jpeg_${case} COMMAND image_oracle_contracts "${fixture}")
  set_tests_properties(jpeg_${case} PROPERTIES LABELS "image;jpeg;oracle" TIMEOUT 30)
endforeach()
file(GLOB jpeg_rejections CONFIGURE_DEPENDS "${CMAKE_SOURCE_DIR}/tests/fixtures/jpeg/reject/*.jpg")
foreach(fixture IN LISTS jpeg_rejections)
  get_filename_component(case "${fixture}" NAME_WE)
  add_test(NAME jpeg_reject_${case} COMMAND image_oracle_contracts reject "${fixture}")
  set_tests_properties(jpeg_reject_${case} PROPERTIES LABELS "image;jpeg;negative" TIMEOUT 30)
endforeach()

# Allocator: correctness under cross-thread frees, and contention-free scaling
# measured with per-thread hardware counters (perf label, skipped when busy). Written in C for POSIX threads and the
# counters of Linux, as the stress below is: Windows has neither.
if(NOT ANTHRACITE_WINDOW STREQUAL "win32")
  add_executable(arena_contracts EXCLUDE_FROM_ALL tests/runtime/arena_contracts.c)
  target_include_directories(arena_contracts PRIVATE "${CMAKE_SOURCE_DIR}/src")
  set_target_properties(arena_contracts PROPERTIES C_STANDARD 11)
  if(ANTHRACITE_ANDROID)
    # Its own madvise stands before that of the C library, which here brings its one along with other calls.
    target_link_options(arena_contracts PRIVATE -Wl,-z,muldefs)
  endif()
  add_test(NAME arena_contracts COMMAND arena_contracts)
  set_tests_properties(arena_contracts PROPERTIES LABELS "runtime;tsan" TIMEOUT 600)
  add_test(NAME arena_scaling_contracts COMMAND arena_contracts --scaling)
  set_tests_properties(arena_scaling_contracts PROPERTIES LABELS perf SKIP_RETURN_CODE 77 RUN_SERIAL TRUE TIMEOUT 300)
endif()
# The arena's configuration: ANTHRACITE_ARENA* read through Ingress before the first
# allocation (the readers allocate nothing), a late configuration refused visibly, and
# enabled = false on libc. One process per mode and environment.
anthracite_contract_test(arena_config_contracts tests/runtime/arena_config_contracts.dats)
target_link_libraries(arena_config_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
# Neither Windows nor an emulator (QEMU, Wine) fills memory ahead.
set(prefaults 1)
if(CMAKE_CROSSCOMPILING_EMULATOR)
  set(prefaults 0)
endif()
add_test(NAME arena_config_contracts COMMAND "${CMAKE_COMMAND}"
  "-DEXECUTABLE=$<TARGET_FILE_DIR:arena_config_contracts>/$<TARGET_FILE_BASE_NAME:arena_config_contracts>"
  -DPREFAULTS=${prefaults} -P "${CMAKE_SOURCE_DIR}/tests/runtime/run_arena_config_contracts.cmake")
set_tests_properties(arena_config_contracts PROPERTIES LABELS runtime TIMEOUT 300)
# Concurrency stress (tsan label): pool start race, full result ring, sleep and wake, arena
# start race, thread churn and heap handover, statistics rows beyond the table. One process per
# mode (the pool is a singleton); exit 77 skips when no worker can start.
if(NOT ANTHRACITE_WINDOW STREQUAL "win32")
  add_executable(kernel_stress_contracts EXCLUDE_FROM_ALL tests/runtime/kernel_stress_contracts.c)
  target_include_directories(kernel_stress_contracts PRIVATE "${CMAKE_SOURCE_DIR}/src")
  set_target_properties(kernel_stress_contracts PROPERTIES C_STANDARD 11)
  foreach(mode pool ring wake wake_jitter arena handover stats)
    add_test(NAME kernel_stress_${mode} COMMAND kernel_stress_contracts ${mode})
    set_tests_properties(kernel_stress_${mode} PROPERTIES LABELS "runtime;tsan" SKIP_RETURN_CODE 77 RUN_SERIAL TRUE TIMEOUT 900)
  endforeach()
endif()
# The cells a kernel lock protects are out of reach without it: each case is a type error.
function(anthracite_lock_type_error name expect)
  add_test(NAME lock_${name}_type_error COMMAND "${CMAKE_COMMAND}"
    "-DPATSOPT=${ANTHRACITE_BUFN_PATSOPT}" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
    "-DBINARY_DIR=${CMAKE_CURRENT_BINARY_DIR}" "-DCASE=lock_reject_${name}" "-DEXPECT=${expect}"
    -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_lock_error.cmake")
  set_tests_properties(lock_${name}_type_error PROPERTIES LABELS negative)
endfunction()
# A heap's remote list, the commit level and the pool's start without their lock.
anthracite_lock_type_error(heap_unlocked "proof arity mismatch: the function requires 1 proof arguments")
anthracite_lock_type_error(commit_wrong "unsolved constraint: [^\n]*S2Eeqeq\\(S2Eintinf\\(1\\), S2Eintinf\\(0\\)\\)")
anthracite_lock_type_error(pool_unlocked "proof arity mismatch: the function requires 1 proof arguments")
# No lock taken, another ring's lock, a lock not released, a permission made up.
anthracite_lock_type_error(ring_unlocked "proof arity mismatch: the function requires 1 proof arguments")
anthracite_lock_type_error(ring_other "unsolved constraint: [^\n]*S2Eeqeq\\(S2Eintinf\\(0\\), S2Eintinf\\(1\\)\\)")
anthracite_lock_type_error(ring_leak "the linear dynamic variable \\[pf[^]]*\\] needs to be consumed")
anthracite_lock_type_error(ring_forged "the dynamic identifier \\[RingLockedIntro\\] is unrecognized")
# A pushed clip (gfx/gfx.sats) that is not popped, and one popped with another push's parent.
function(anthracite_clip_type_error name expect)
  add_test(NAME clip_${name}_type_error COMMAND "${CMAKE_COMMAND}"
    "-DPATSOPT=${ANTHRACITE_BUFN_PATSOPT}" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
    "-DBINARY_DIR=${CMAKE_CURRENT_BINARY_DIR}" "-DCASE=clip_reject_${name}" "-DEXPECT=${expect}"
    -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_lock_error.cmake")
  set_tests_properties(clip_${name}_type_error PROPERTIES LABELS negative)
endfunction()
anthracite_clip_type_error(leak "the linear dynamic variable \\[pf_clip[^]]*\\] needs to be consumed")
anthracite_clip_type_error(parent "unsolved constraint: [^\n]*S2Eeqeq\\(S2Evar\\(x[^\n]*S2Evar\\(x")
anthracite_contract_test(closed_tab_contracts tests/workspace/closed_tab_contracts.dats)
target_link_libraries(closed_tab_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME closed_tab_contracts COMMAND closed_tab_contracts)
set_tests_properties(closed_tab_contracts PROPERTIES LABELS "document;tsan" TIMEOUT 120)
# Every settings choice's record against the per-field tables it replaced.
anthracite_contract_test(opt_spec_table tests/workspace/opt_spec_table.dats)
target_link_libraries(opt_spec_table PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME opt_spec_table COMMAND opt_spec_table)
set_tests_properties(opt_spec_table PROPERTIES LABELS "document;tsan" TIMEOUT 60)
# Parallel line shaping must equal sequential shaping for every worker count.
anthracite_contract_test(parallel_wrap_contracts tests/workspace/parallel_wrap_contracts.dats)
target_link_libraries(parallel_wrap_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME parallel_wrap_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/workspace/parallel_wrap_driver.py"
  "$<TARGET_FILE_DIR:parallel_wrap_contracts>/$<TARGET_FILE_BASE_NAME:parallel_wrap_contracts>")
set_tests_properties(parallel_wrap_contracts PROPERTIES LABELS "graphics;tsan" SKIP_RETURN_CODE 77 RUN_SERIAL TRUE TIMEOUT 2400)
add_test(NAME pool_scaling_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/performance/pool_scaling_driver.py"
  "$<TARGET_FILE_DIR:parallel_wrap_contracts>/$<TARGET_FILE_BASE_NAME:parallel_wrap_contracts>")
set_tests_properties(pool_scaling_contracts PROPERTIES LABELS perf SKIP_RETURN_CODE 77 RUN_SERIAL TRUE TIMEOUT 900)
anthracite_contract_test(ast_dump_golden tests/workspace/ast_dump_golden.dats)
target_link_libraries(ast_dump_golden PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME ast_dump_golden COMMAND ast_dump_golden)
# Edits interleaved with partial drains keep rows, plans and geometry equal to a fresh full wrap.
anthracite_contract_test(edit_wrap_contracts tests/workspace/edit_wrap_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/${ANTHRACITE_FRAME_PIXELS}_dats.c")
target_link_libraries(edit_wrap_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME edit_wrap_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/workspace/edit_wrap_driver.py"
  "$<TARGET_FILE_DIR:edit_wrap_contracts>/$<TARGET_FILE_BASE_NAME:edit_wrap_contracts>")
set_tests_properties(edit_wrap_contracts PROPERTIES LABELS "graphics;tsan" SKIP_RETURN_CODE 77 RUN_SERIAL TRUE TIMEOUT 3600)
# BUG-050: worker results that land only on lines already shaped keep the visual node index (no
# display: rows built and spliced as layout_golden builds them, on the vendored faces).
anthracite_contract_test(wrap_apply_index_contracts tests/workspace/wrap_apply_index_contracts.dats)
add_dependencies(wrap_apply_index_contracts unicode_data unicode_properties normalization_data
  script_data)
target_link_libraries(wrap_apply_index_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
set(WRAP_APPLY_INDEX_FONTS "${CMAKE_SOURCE_DIR}/vendor/fonts")
add_test(NAME wrap_apply_index_contracts COMMAND wrap_apply_index_contracts
  "${CMAKE_CURRENT_BINARY_DIR}" "${UCD_SOURCE}"
  "${WRAP_APPLY_INDEX_FONTS}/dejavu-sans-mono/DejaVuSansMono.ttf"
  "${WRAP_APPLY_INDEX_FONTS}/notonaskh-arabic/NotoNaskhArabic-Regular.ttf"
  "${WRAP_APPLY_INDEX_FONTS}/dejavu-sans-mono/DejaVuSansMono.ttf"
  "${WRAP_APPLY_INDEX_FONTS}/noto-emoji/NotoEmoji.ttf"
  "${CMAKE_SOURCE_DIR}/tests/folds/paragraf_liste.md"
  "${CMAKE_SOURCE_DIR}/tests/folds/baslik_hiyerarsi.md"
  "${CMAKE_SOURCE_DIR}/tests/folds/callout_alinti.md"
  "${CMAKE_SOURCE_DIR}/tests/folds/ic_ice_liste.md")
set_tests_properties(wrap_apply_index_contracts PROPERTIES LABELS document TIMEOUT 120
  ENVIRONMENT_MODIFICATION "DISPLAY=unset:;WAYLAND_DISPLAY=unset:")
# The wrapped search query: its rows and the caret over them (no display, the same faces).
anthracite_contract_test(query_box_contracts tests/search/query_box_contracts.dats)
add_dependencies(query_box_contracts unicode_data unicode_properties normalization_data
  script_data)
target_link_libraries(query_box_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME query_box_contracts COMMAND query_box_contracts
  "${CMAKE_CURRENT_BINARY_DIR}" "${UCD_SOURCE}"
  "${WRAP_APPLY_INDEX_FONTS}/dejavu-sans-mono/DejaVuSansMono.ttf"
  "${WRAP_APPLY_INDEX_FONTS}/notonaskh-arabic/NotoNaskhArabic-Regular.ttf"
  "${WRAP_APPLY_INDEX_FONTS}/dejavu-sans-mono/DejaVuSansMono.ttf"
  "${WRAP_APPLY_INDEX_FONTS}/noto-emoji/NotoEmoji.ttf")
set_tests_properties(query_box_contracts PROPERTIES LABELS search TIMEOUT 120
  ENVIRONMENT_MODIFICATION "DISPLAY=unset:;WAYLAND_DISPLAY=unset:")
# Keyboard caret motions and edits scroll the least amount that shows the caret row.
anthracite_contract_test(caret_follow_contracts tests/workspace/caret_follow_contracts.dats)
target_link_libraries(caret_follow_contracts PRIVATE anthracite_host native_text_engine
  anthracite_platform)
add_test(NAME caret_follow_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/workspace/caret_follow_driver.py"
  "$<TARGET_FILE_DIR:caret_follow_contracts>/$<TARGET_FILE_BASE_NAME:caret_follow_contracts>")
set_tests_properties(caret_follow_contracts PROPERTIES LABELS "graphics;document;tsan" SKIP_RETURN_CODE 77 RUN_SERIAL TRUE TIMEOUT 1200)
# The operating system's backend, each face through its own small runner (no display).
if("os_linux" IN_LIST ANTHRACITE_BACKEND_DIRS)
  anthracite_contract_test(linux_files_contracts tests/os/linux_files_contracts.dats
    "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c" ${ANTHRACITE_FILES_C_SOURCES}
    "${CMAKE_CURRENT_BINARY_DIR}/need_dats.c")
  add_test(NAME linux_files_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/os/verify_linux_files.py"
    "$<TARGET_FILE_DIR:linux_files_contracts>/$<TARGET_FILE_BASE_NAME:linux_files_contracts>")
  set_tests_properties(linux_files_contracts PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 120)
  anthracite_contract_test(log_contracts tests/os/log_contracts.dats)
  add_test(NAME log_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/os/verify_log.py"
    "$<TARGET_FILE_DIR:log_contracts>/$<TARGET_FILE_BASE_NAME:log_contracts>")
  set_tests_properties(log_contracts PROPERTIES TIMEOUT 120)
  anthracite_contract_test(process_contracts tests/os/process_contracts.dats)
  add_test(NAME process_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/os/verify_process.py"
    "$<TARGET_FILE_DIR:process_contracts>/$<TARGET_FILE_BASE_NAME:process_contracts>")
  set_tests_properties(process_contracts PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 120)
  if("os_desktop" IN_LIST ANTHRACITE_BACKEND_DIRS)
    anthracite_contract_test(desktop_contracts tests/os/desktop_contracts.dats
      "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/desktop_programs_dats.c")
    add_test(NAME desktop_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/os/verify_desktop.py"
      "$<TARGET_FILE_DIR:desktop_contracts>/$<TARGET_FILE_BASE_NAME:desktop_contracts>")
    set_tests_properties(desktop_contracts PROPERTIES TIMEOUT 120)
  endif()
  anthracite_contract_test(stop_contracts tests/os/stop_contracts.dats
    "${CMAKE_CURRENT_BINARY_DIR}/wait_posix_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/answers_dats.c")
  add_test(NAME stop_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/os/verify_stop.py"
    "$<TARGET_FILE_DIR:stop_contracts>/$<TARGET_FILE_BASE_NAME:stop_contracts>")
  set_tests_properties(stop_contracts PROPERTIES TIMEOUT 120)
  # What ends a wait: news, the time, the ask to end, also one that comes just before the sleep.
  anthracite_contract_test(wait_contracts tests/os/wait_contracts.dats
    "${CMAKE_CURRENT_BINARY_DIR}/wait_posix_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/answers_dats.c")
  add_test(NAME wait_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/os/verify_wait.py"
    "$<TARGET_FILE_DIR:wait_contracts>/$<TARGET_FILE_BASE_NAME:wait_contracts>")
  set_tests_properties(wait_contracts PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 120)
  # What the runtime kernel asks of the system: the calls as they are made, and each of them refused.
  anthracite_contract_test(kernel_system_contracts tests/os/kernel_system_contracts.dats)
  add_test(NAME kernel_system_contracts COMMAND python3
    "${CMAKE_SOURCE_DIR}/tests/os/verify_kernel_system.py" "$<TARGET_FILE_DIR:kernel_system_contracts>/$<TARGET_FILE_BASE_NAME:kernel_system_contracts>")
  set_tests_properties(kernel_system_contracts PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 120)
endif()
# The drawing backend's shader programs: what the driver refuses is logged and not drawn with.
if("gfx_gl" IN_LIST ANTHRACITE_BACKEND_DIRS)
  anthracite_contract_test(gl_program_contracts tests/gfx/gl_program_contracts.dats)
  target_link_libraries(gl_program_contracts PRIVATE anthracite_host native_text_engine anthracite_platform)
  add_test(NAME gl_program_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/gfx/verify_gl_program.py"
    "$<TARGET_FILE_DIR:gl_program_contracts>/$<TARGET_FILE_BASE_NAME:gl_program_contracts>")
  set_tests_properties(gl_program_contracts PROPERTIES LABELS graphics SKIP_RETURN_CODE 77 TIMEOUT 120)
endif()
# The processor's drawing (src/gfx_cpu). The program is built with one drawing backend; where that is
# another one, the units whose C depends on it are compiled once more for the processor, into a directory
# of their own, and take the place of the program's objects of the same name. The units of src/gfx_cpu
# itself have no other C: theirs is where every unit's is (tools/lint/c_arith.py reads it there).
set(CPU_DRAWING_UNITS "")
if(NOT "gfx_cpu" IN_LIST ANTHRACITE_BACKEND_DIRS)
  set(CPU_DRAWING_LIST "${CMAKE_CURRENT_BINARY_DIR}/gfx_cpu/units.txt")
  execute_process(COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/gfx_cpu/drawing_units.py"
    "${CMAKE_SOURCE_DIR}/src" "${CPU_DRAWING_LIST}" OUTPUT_QUIET)
  file(STRINGS "${CPU_DRAWING_LIST}" CPU_DRAWING_UNITS)
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${CPU_DRAWING_LIST}")
  add_custom_target(cpu_drawing_units COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/gfx_cpu/drawing_units.py"
    "${CMAKE_SOURCE_DIR}/src" "${CPU_DRAWING_LIST}" VERBATIM)
endif()
set(CPU_DRAWING_C_SOURCES "")
set(CPU_DRAWING_REPLACED "")
foreach(unit IN LISTS CPU_DRAWING_UNITS)
  get_filename_component(base "${unit}" NAME_WE)
  set(typecheck "")
  set(generated "${CMAKE_CURRENT_BINARY_DIR}/gfx_cpu/${base}_dats.c")
  if(unit MATCHES "^gfx_cpu/")
    set(typecheck TYPECHECK)
    set(generated "${CMAKE_CURRENT_BINARY_DIR}/${base}_dats.c")
  endif()
  anthracite_ats_compile("${generated}" "${CMAKE_SOURCE_DIR}/src/${unit}"
    ${typecheck} INCLUDES "${CMAKE_SOURCE_DIR}/src" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share"
    DEFINES ANTHRACITE_GFX_CPU ${ANTHRACITE_ATS_DEFINES} OPTIONS --debug --debug2)
  list(APPEND CPU_DRAWING_C_SOURCES "${generated}")
  list(APPEND CPU_DRAWING_REPLACED "${base}")
endforeach()
set(CPU_DRAWING_OBJECTS $<TARGET_OBJECTS:anthracite_host> $<TARGET_OBJECTS:native_text_engine>)
if(CPU_DRAWING_UNITS)
  add_library(cpu_drawing OBJECT EXCLUDE_FROM_ALL ${CPU_DRAWING_C_SOURCES})
  target_include_directories(cpu_drawing PRIVATE "${CMAKE_CURRENT_BINARY_DIR}")
  target_compile_definitions(cpu_drawing PRIVATE ATS_MEMALLOC_LIBC)
  add_dependencies(cpu_drawing cpu_drawing_units ats_generated)
  list(JOIN CPU_DRAWING_REPLACED "|" replaced)
  set(CPU_DRAWING_OBJECTS $<TARGET_OBJECTS:cpu_drawing>
    "$<FILTER:${CPU_DRAWING_OBJECTS},EXCLUDE,/(${replaced})_dats[.]c[.]o$>")
endif()
add_library(cpu_program STATIC EXCLUDE_FROM_ALL ${CPU_DRAWING_OBJECTS})
set_target_properties(cpu_program PROPERTIES LINKER_LANGUAGE C)
# The programs of the processor's drawing: what it paints, pixel by pixel; which rows it paints again and
# tells the surface of; its speed (run by hand: usage in the source); the scenes OpenGL draws too.
foreach(name cpu_pixels_contracts cpu_frames_contracts cpu_speed cpu_scenes)
  anthracite_ats_compile("${CMAKE_CURRENT_BINARY_DIR}/gfx_cpu/${name}_dats.c" "${CMAKE_SOURCE_DIR}/tests/gfx_cpu/${name}.dats"
    TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src" "${CMAKE_SOURCE_DIR}/tests" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share"
    DEFINES ANTHRACITE_GFX_CPU)
  add_executable(${name} EXCLUDE_FROM_ALL "${CMAKE_CURRENT_BINARY_DIR}/gfx_cpu/${name}_dats.c")
  target_compile_definitions(${name} PRIVATE ATS_MEMALLOC_LIBC)
  target_link_libraries(${name} PRIVATE cpu_program anthracite_platform m)
  target_link_options(${name} PRIVATE -fuse-ld=lld)
endforeach()
add_test(NAME cpu_pixels_contracts COMMAND cpu_pixels_contracts)
add_test(NAME cpu_frames_contracts COMMAND cpu_frames_contracts)
set_tests_properties(cpu_pixels_contracts cpu_frames_contracts PROPERTIES TIMEOUT 120)
# OpenGL's half of them, read back from what the card drew into: in an X11 window, or in a Wayland window of a Weston
# without a screen, where the graphics card draws (77 without Weston or a card).
if("gfx_gl" IN_LIST ANTHRACITE_BACKEND_DIRS)
  anthracite_contract_test(gl_scenes tests/gfx/gl_scenes.dats
    "${CMAKE_CURRENT_BINARY_DIR}/${ANTHRACITE_FRAME_PIXELS}_dats.c")
  target_link_libraries(gl_scenes PRIVATE anthracite_host native_text_engine anthracite_platform)
  set(GL_SCENES_ON "")
  if("surf_gl_wl" IN_LIST ANTHRACITE_BACKEND_DIRS)
    find_program(ANTHRACITE_WESTON weston DOC "A Wayland compositor for the test of the window in a real one")
    set(GL_SCENES_ON --card "$<$<BOOL:${ANTHRACITE_WESTON}>:${ANTHRACITE_WESTON}>")
  endif()
  add_test(NAME cpu_drawing_matches_gl COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/gfx/verify_cpu_drawing.py" ${GL_SCENES_ON}
    "$<TARGET_FILE_DIR:gl_scenes>/$<TARGET_FILE_BASE_NAME:gl_scenes>" "$<TARGET_FILE_DIR:cpu_scenes>/$<TARGET_FILE_BASE_NAME:cpu_scenes>" "${CMAKE_CURRENT_BINARY_DIR}" "${UCD_SOURCE}")
  set_tests_properties(cpu_drawing_matches_gl PROPERTIES LABELS graphics SKIP_RETURN_CODE 77 RUN_SERIAL TRUE TIMEOUT 200)
endif()
# The processor's frames in an X11 window (src/surf_cpu_x11): which visuals show them, that only rows of the
# frame can be sent, and what the window shows and was sent.
if("surf_cpu_x11" IN_LIST ANTHRACITE_BACKEND_DIRS)
  anthracite_contract_test(cpu_visual_contracts tests/surf_cpu_x11/cpu_visual_contracts.dats
    "${CMAKE_CURRENT_BINARY_DIR}/cpu_visual_dats.c")
  add_test(NAME cpu_visual_contracts COMMAND cpu_visual_contracts)
  add_test(NAME rows_put_range_type_error COMMAND "${CMAKE_COMMAND}" "-DPATSOPT=${ANTHRACITE_BUFN_PATSOPT}"
    "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}" -P "${CMAKE_SOURCE_DIR}/tests/surf_cpu_x11/expect_rows_range.cmake")
  set_tests_properties(rows_put_range_type_error PROPERTIES LABELS negative)
  anthracite_contract_test(cpu_window_contracts tests/surf_cpu_x11/cpu_window_contracts.dats)
  target_link_libraries(cpu_window_contracts PRIVATE anthracite_host native_text_engine anthracite_platform)
  add_test(NAME cpu_window_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/surf_cpu_x11/verify_cpu_window.py"
    "$<TARGET_FILE_DIR:cpu_window_contracts>/$<TARGET_FILE_BASE_NAME:cpu_window_contracts>")
  set_tests_properties(cpu_window_contracts PROPERTIES LABELS graphics SKIP_RETURN_CODE 77 RUN_SERIAL TRUE TIMEOUT 120)
endif()

# The program without its main, as a library: a test gets from it only what it names and does not have itself.
add_library(host_program STATIC EXCLUDE_FROM_ALL $<TARGET_OBJECTS:anthracite_host>
  $<TARGET_OBJECTS:native_text_engine>)
set_target_properties(host_program PROPERTIES LINKER_LANGUAGE C)

# The Wayland window in a program with another backend: its units are compiled for these tests, over a surface of
# their own (tests/win_wl/surface stands before src, so that surf_*_wl/surf_state.sats is the one there). The rest
# of the program comes from a library: an object of it is linked only for a name that nothing here has, and the
# plat_ names are here. Units that no program has lie where every unit's C is, as those of the processor's drawing.
if(NOT ANTHRACITE_WINDOW STREQUAL "win32")
  set(WAYLAND_UNITS_DIR "${CMAKE_CURRENT_BINARY_DIR}")
  if("win_wl" IN_LIST ANTHRACITE_BACKEND_DIRS)
    set(WAYLAND_UNITS_DIR "${CMAKE_CURRENT_BINARY_DIR}/win_wl")
  endif()
  set(WAYLAND_C_SOURCES "")
  file(GLOB WAYLAND_UNITS CONFIGURE_DEPENDS "${CMAKE_SOURCE_DIR}/src/win_wl/*.dats")
  foreach(unit IN LISTS WAYLAND_UNITS ITEMS "${CMAKE_SOURCE_DIR}/tests/win_wl/wl_test_surface.dats")
    get_filename_component(base "${unit}" NAME_WE)
    anthracite_ats_compile("${WAYLAND_UNITS_DIR}/${base}_dats.c" "${unit}"
      TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src" "${CMAKE_SOURCE_DIR}/tests" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share"
      "${CMAKE_SOURCE_DIR}/tests/win_wl/surface"
      DEFINES ANTHRACITE_WIN_WL ${ANTHRACITE_ATS_DEFINES} OPTIONS --debug --debug2)
    list(APPEND WAYLAND_C_SOURCES "${WAYLAND_UNITS_DIR}/${base}_dats.c")
  endforeach()
  add_library(wayland_window OBJECT EXCLUDE_FROM_ALL ${WAYLAND_C_SOURCES})
  target_include_directories(wayland_window PRIVATE "${CMAKE_CURRENT_BINARY_DIR}")
  target_compile_definitions(wayland_window PRIVATE ATS_MEMALLOC_LIBC)
  add_dependencies(wayland_window ats_generated)
  foreach(name wl_client_contracts wl_window_contracts)
    anthracite_ats_compile("${CMAKE_CURRENT_BINARY_DIR}/win_wl/${name}_dats.c" "${CMAKE_SOURCE_DIR}/tests/win_wl/${name}.dats"
      TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src" "${CMAKE_SOURCE_DIR}/tests" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share"
      "${CMAKE_SOURCE_DIR}/tests/win_wl/surface" DEFINES ANTHRACITE_WIN_WL)
    add_executable(${name} EXCLUDE_FROM_ALL "${CMAKE_CURRENT_BINARY_DIR}/win_wl/${name}_dats.c")
    target_compile_definitions(${name} PRIVATE ATS_MEMALLOC_LIBC)
    target_link_libraries(${name} PRIVATE wayland_window host_program anthracite_platform m)
    target_link_options(${name} PRIVATE -fuse-ld=lld)
  endforeach()
  add_test(NAME wayland_protocol COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/win_wl/check_protocol.py")
  add_test(NAME wl_client_contracts COMMAND wl_client_contracts)
  add_test(NAME wayland_window COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/win_wl/verify_wayland_window.py"
    "$<TARGET_FILE_DIR:wl_window_contracts>/$<TARGET_FILE_BASE_NAME:wl_window_contracts>")
  set_tests_properties(wayland_protocol wl_client_contracts PROPERTIES TIMEOUT 60)
  set_tests_properties(wayland_window PROPERTIES RUN_SERIAL TRUE TIMEOUT 300)
  find_program(ANTHRACITE_WESTON weston DOC "A Wayland compositor for the test of the window in a real one")
  add_test(NAME wayland_window_in_weston COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/win_wl/verify_weston.py"
    "$<TARGET_FILE_DIR:wl_window_contracts>/$<TARGET_FILE_BASE_NAME:wl_window_contracts>" "$<$<BOOL:${ANTHRACITE_WESTON}>:${ANTHRACITE_WESTON}>")
  set_tests_properties(wayland_window_in_weston PROPERTIES LABELS graphics SKIP_RETURN_CODE 77 RUN_SERIAL TRUE TIMEOUT 120)
endif()

# The contracts of the operating system's faces (tests/os/*_contract.hats), each built twice: over the
# backend of the system the program is built for, and over a system in memory (tests/os_memory).
#
# The units over the system in memory are compiled once more with the watcher's state in front of src: the
# face names it by its place in the Linux backend (tests/os_memory/os_linux/watch_state.sats). patsopt asks
# the last -IATS directory first.
if("os_linux" IN_LIST ANTHRACITE_BACKEND_DIRS)
  set(MEMORY_OS_DIR "${CMAKE_CURRENT_BINARY_DIR}/os_memory")
  function(anthracite_memory_compile OUTPUT SOURCE)
    anthracite_ats_compile("${OUTPUT}" "${SOURCE}" TYPECHECK
      INCLUDES "$ENV{PATSHOME}" "$ENV{PATSHOME}/share" "${CMAKE_SOURCE_DIR}/src" "${CMAKE_SOURCE_DIR}/tests"
        "${CMAKE_SOURCE_DIR}/tests/os_memory"
      DEPENDS "${CMAKE_SOURCE_DIR}/tests/os_memory/os_linux/watch_state.sats")
  endfunction()
  # The system itself, and the units of the program that call it: src/ingress and what it asks of src/os.
  set(MEMORY_OS_C_SOURCES "")
  foreach(unit tests/os_memory/memory_tree tests/os_memory/memory_act tests/os_memory/memory_os
      tests/os_memory/memory_files tests/os_memory/memory_watch src/ingress/ingress src/ingress/ingress_need
      src/ingress/watch src/os/file_stamp src/os/vault_path)
    get_filename_component(base "${unit}" NAME)
    anthracite_memory_compile("${MEMORY_OS_DIR}/${base}_dats.c" "${CMAKE_SOURCE_DIR}/${unit}.dats")
    list(APPEND MEMORY_OS_C_SOURCES "${MEMORY_OS_DIR}/${base}_dats.c")
  endforeach()
  add_library(memory_os OBJECT EXCLUDE_FROM_ALL ${MEMORY_OS_C_SOURCES})
  target_include_directories(memory_os PRIVATE "${CMAKE_CURRENT_BINARY_DIR}")
  target_compile_definitions(memory_os PRIVATE ATS_MEMALLOC_LIBC)
  add_dependencies(memory_os ats_generated)
  # They take the place of the program's objects of the same name. The system's own watcher goes: it is made
  # for the other state.
  add_library(memory_program STATIC EXCLUDE_FROM_ALL $<TARGET_OBJECTS:memory_os>
    "$<FILTER:$<TARGET_OBJECTS:anthracite_host>;$<TARGET_OBJECTS:native_text_engine>,EXCLUDE,/(ingress|ingress_need|watch|file_stamp|vault_path|watch_linux)_dats[.]c[.]o$>")
  set_target_properties(memory_program PROPERTIES LINKER_LANGUAGE C)
  foreach(name memory_files_contracts memory_watch_contracts memory_replace_contracts memory_recovery_contracts)
    anthracite_memory_compile("${MEMORY_OS_DIR}/${name}_dats.c" "${CMAKE_SOURCE_DIR}/tests/os/${name}.dats")
    add_executable(${name} EXCLUDE_FROM_ALL "${MEMORY_OS_DIR}/${name}_dats.c")
    target_compile_definitions(${name} PRIVATE ATS_MEMALLOC_LIBC)
    target_link_libraries(${name} PRIVATE memory_program anthracite_platform m)
    target_link_options(${name} PRIVATE -fuse-ld=lld)
    add_test(NAME ${name} COMMAND ${name})
    set_tests_properties(${name} PROPERTIES TIMEOUT 120 PASS_REGULAR_EXPRESSION "event=${name} errors=0")
  endforeach()
  foreach(name system_files_contracts system_watch_contracts)
    # not anthracite_contract_test: that does not see a change of the contract, which is an included file
    anthracite_ats_compile("${CMAKE_CURRENT_BINARY_DIR}/${name}_dats.c" "${CMAKE_SOURCE_DIR}/tests/os/${name}.dats"
      TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src" "${CMAKE_SOURCE_DIR}/tests" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share")
    add_executable(${name} EXCLUDE_FROM_ALL "${CMAKE_CURRENT_BINARY_DIR}/${name}_dats.c")
    target_compile_definitions(${name} PRIVATE ATS_MEMALLOC_LIBC)
    target_link_libraries(${name} PRIVATE anthracite_host native_text_engine anthracite_platform m)
    add_test(NAME ${name} COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/os/verify_system_contracts.py"
      "$<TARGET_FILE_DIR:${name}>/$<TARGET_FILE_BASE_NAME:${name}>")
    set_tests_properties(${name} PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 180)
  endforeach()
endif()

# The processor's frames in a Wayland window (src/surf_cpu_wl): which buffer a frame goes into and how it is told
# in parts, and what a compositor sees of every buffer.
if("surf_cpu_wl" IN_LIST ANTHRACITE_BACKEND_DIRS)
  anthracite_contract_test(frame_places_contracts tests/surf_cpu_wl/frame_places_contracts.dats
    "${CMAKE_CURRENT_BINARY_DIR}/frame_places_dats.c")
  add_test(NAME frame_places_contracts COMMAND frame_places_contracts)
  anthracite_contract_test(cpu_buffers_contracts tests/surf_cpu_wl/cpu_buffers_contracts.dats)
  target_link_libraries(cpu_buffers_contracts PRIVATE anthracite_host native_text_engine anthracite_platform)
  add_test(NAME cpu_buffers_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/surf_cpu_wl/verify_cpu_buffers.py"
    "$<TARGET_FILE_DIR:cpu_buffers_contracts>/$<TARGET_FILE_BASE_NAME:cpu_buffers_contracts>")
  set_tests_properties(cpu_buffers_contracts PROPERTIES RUN_SERIAL TRUE TIMEOUT 300)
endif()

# OpenGL in a Wayland window (src/surf_gl_wl): what it decides about numbers alone, the order in which the things
# of the card are used and end, and the frames as a compositor gets them, in the buffers of every card there is
# (77 without one whose render node can be opened).
if("surf_gl_wl" IN_LIST ANTHRACITE_BACKEND_DIRS)
  anthracite_contract_test(card_contracts tests/surf_gl_wl/card_contracts.dats)
  target_link_libraries(card_contracts PRIVATE anthracite_host native_text_engine anthracite_platform)
  add_test(NAME card_contracts COMMAND card_contracts)
  add_test(NAME card_frame_order_type_error COMMAND "${CMAKE_COMMAND}" "-DPATSOPT=${ANTHRACITE_BUFN_PATSOPT}"
    "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}" -P "${CMAKE_SOURCE_DIR}/tests/surf_gl_wl/expect_frame_order.cmake")
  set_tests_properties(card_frame_order_type_error PROPERTIES LABELS negative)
  anthracite_contract_test(card_window_contracts tests/surf_gl_wl/card_window_contracts.dats
    "${CMAKE_CURRENT_BINARY_DIR}/${ANTHRACITE_FRAME_PIXELS}_dats.c")
  target_link_libraries(card_window_contracts PRIVATE anthracite_host native_text_engine anthracite_platform)
  add_test(NAME card_window COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/surf_gl_wl/verify_card_window.py"
    "$<TARGET_FILE_DIR:card_window_contracts>/$<TARGET_FILE_BASE_NAME:card_window_contracts>" "${CMAKE_CURRENT_BINARY_DIR}" "${UCD_SOURCE}")
  set_tests_properties(card_window PROPERTIES LABELS graphics SKIP_RETURN_CODE 77 RUN_SERIAL TRUE TIMEOUT 600)
  add_test(NAME card_window_in_weston COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/surf_gl_wl/verify_card_weston.py"
    "$<TARGET_FILE_DIR:card_window_contracts>/$<TARGET_FILE_BASE_NAME:card_window_contracts>" "$<$<BOOL:${ANTHRACITE_WESTON}>:${ANTHRACITE_WESTON}>")
  set_tests_properties(card_window_in_weston PROPERTIES LABELS graphics SKIP_RETURN_CODE 77 RUN_SERIAL TRUE TIMEOUT 180)
endif()

# The window of Windows drawn in by the processor (src/win_win32, src/surf_cpu_win32), looked at from outside.
if("win_win32" IN_LIST ANTHRACITE_BACKEND_DIRS AND "surf_cpu_win32" IN_LIST ANTHRACITE_BACKEND_DIRS)
  anthracite_ats_compile("${CMAKE_CURRENT_BINARY_DIR}/win_win32/w32_window_contracts_dats.c"
    "${CMAKE_SOURCE_DIR}/tests/win_win32/w32_window_contracts.dats"
    TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src" "${CMAKE_SOURCE_DIR}/tests" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share"
    DEFINES ${ANTHRACITE_ATS_DEFINES})
  add_executable(w32_window_contracts EXCLUDE_FROM_ALL
    "${CMAKE_CURRENT_BINARY_DIR}/win_win32/w32_window_contracts_dats.c")
  target_compile_definitions(w32_window_contracts PRIVATE ATS_MEMALLOC_LIBC)
  target_link_libraries(w32_window_contracts PRIVATE host_program anthracite_platform m)
  add_test(NAME w32_window_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/win_win32/verify_w32_window.py"
    "$<TARGET_FILE:w32_window_contracts>" ${CMAKE_CROSSCOMPILING_EMULATOR})
  set_tests_properties(w32_window_contracts PROPERTIES LABELS graphics SKIP_RETURN_CODE 77 RUN_SERIAL TRUE TIMEOUT 400)
  # The numbers the messages and keys are told apart by, against the headers.
  anthracite_contract_test(w32_numbers_contracts tests/win_win32/w32_numbers_contracts.dats)
  add_test(NAME w32_numbers_contracts COMMAND w32_numbers_contracts)
  set_tests_properties(w32_numbers_contracts PROPERTIES TIMEOUT 120)
endif()

# What that window decides without Windows, and the rows of a frame it copies: pure, so held on every system. The units
# are compiled for it where the program has another window.
set(W32_PURE_C_SOURCES "")
if(NOT "win_win32" IN_LIST ANTHRACITE_BACKEND_DIRS)
  foreach(unit clip_text w32_keys w32_message)
    anthracite_ats_compile("${CMAKE_CURRENT_BINARY_DIR}/${unit}_dats.c" "${CMAKE_SOURCE_DIR}/src/win_win32/${unit}.dats"
      TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share")
    list(APPEND W32_PURE_C_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/${unit}_dats.c")
  endforeach()
endif()
set(FRAME_ROWS_C_SOURCES "")
if(NOT "surf_cpu_win32" IN_LIST ANTHRACITE_BACKEND_DIRS)
  anthracite_ats_compile("${CMAKE_CURRENT_BINARY_DIR}/frame_rows_dats.c"
    "${CMAKE_SOURCE_DIR}/src/surf_cpu_win32/frame_rows.dats"
    TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share" DEFINES ANTHRACITE_GFX_CPU)
  set(FRAME_ROWS_C_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/frame_rows_dats.c")
endif()
anthracite_ats_compile("${CMAKE_CURRENT_BINARY_DIR}/win_win32/w32_pure_contracts_dats.c"
  "${CMAKE_SOURCE_DIR}/tests/win_win32/w32_pure_contracts.dats"
  TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src" "${CMAKE_SOURCE_DIR}/tests" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share")
anthracite_ats_compile("${CMAKE_CURRENT_BINARY_DIR}/win_win32/frame_rows_contracts_dats.c"
  "${CMAKE_SOURCE_DIR}/tests/surf_cpu_win32/frame_rows_contracts.dats"
  TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src" "${CMAKE_SOURCE_DIR}/tests" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share"
  DEFINES ANTHRACITE_GFX_CPU)
add_executable(w32_pure_contracts EXCLUDE_FROM_ALL
  "${CMAKE_CURRENT_BINARY_DIR}/win_win32/w32_pure_contracts_dats.c" ${W32_PURE_C_SOURCES})
add_executable(frame_rows_contracts EXCLUDE_FROM_ALL
  "${CMAKE_CURRENT_BINARY_DIR}/win_win32/frame_rows_contracts_dats.c" ${FRAME_ROWS_C_SOURCES})
target_link_libraries(w32_pure_contracts PRIVATE host_program anthracite_platform m)
target_link_libraries(frame_rows_contracts PRIVATE cpu_program anthracite_platform m)
foreach(name w32_pure_contracts frame_rows_contracts)
  target_compile_definitions(${name} PRIVATE ATS_MEMALLOC_LIBC)
  target_link_options(${name} PRIVATE -fuse-ld=lld)
  add_test(NAME ${name} COMMAND ${name})
  set_tests_properties(${name} PROPERTIES TIMEOUT 120)
endforeach()

# What a keyboard outside the program sees and changes (src/win/text_field.dats).
anthracite_contract_test(text_field_contracts tests/win/text_field_contracts.dats)
target_link_libraries(text_field_contracts PRIVATE host_program anthracite_platform)
target_link_options(text_field_contracts PRIVATE -fuse-ld=lld)
add_test(NAME text_field_contracts COMMAND text_field_contracts)
set_tests_properties(text_field_contracts PROPERTIES TIMEOUT 120)

# What a finger on the screen means (src/win/touch.dats).
anthracite_contract_test(touch_contracts tests/win/touch_contracts.dats
  "${CMAKE_CURRENT_BINARY_DIR}/touch_dats.c")
anthracite_ends_on_undefined(touch_contracts)
add_test(NAME touch_contracts COMMAND touch_contracts)
set_tests_properties(touch_contracts PROPERTIES PASS_REGULAR_EXPRESSION "event=touch_contracts errors=0")

# The messages of the Java side of Android (src/win_android/android_message.dats): pure as well.
set(ANDROID_MESSAGE_C_SOURCES "")
if(NOT "win_android" IN_LIST ANTHRACITE_BACKEND_DIRS)
  anthracite_ats_compile("${CMAKE_CURRENT_BINARY_DIR}/android_message_dats.c"
    "${CMAKE_SOURCE_DIR}/src/win_android/android_message.dats"
    TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share")
  set(ANDROID_MESSAGE_C_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/android_message_dats.c")
endif()
anthracite_ats_compile("${CMAKE_CURRENT_BINARY_DIR}/win_android/android_message_contracts_dats.c"
  "${CMAKE_SOURCE_DIR}/tests/win_android/android_message_contracts.dats"
  TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src" "${CMAKE_SOURCE_DIR}/tests" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share")
add_executable(android_message_contracts EXCLUDE_FROM_ALL
  "${CMAKE_CURRENT_BINARY_DIR}/win_android/android_message_contracts_dats.c" ${ANDROID_MESSAGE_C_SOURCES})
target_link_libraries(android_message_contracts PRIVATE host_program anthracite_platform m)
target_compile_definitions(android_message_contracts PRIVATE ATS_MEMALLOC_LIBC)
target_link_options(android_message_contracts PRIVATE -fuse-ld=lld)
add_test(NAME android_message_contracts COMMAND android_message_contracts)
set_tests_properties(android_message_contracts PROPERTIES TIMEOUT 120)

# The text of Windows' calls (src/os_win/wide.dats): pure, so it is held against Python's on every system.
set(WIDE_C_SOURCES "")
if(NOT "os_win" IN_LIST ANTHRACITE_BACKEND_DIRS)
  set(WIDE_C_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/wide_dats.c")
  anthracite_ats_compile("${WIDE_C_SOURCES}" "${CMAKE_SOURCE_DIR}/src/os_win/wide.dats"
    TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src")
endif()
anthracite_contract_test(wide_contracts tests/os_win/wide_contracts.dats ${WIDE_C_SOURCES})
target_link_libraries(wide_contracts PRIVATE host_program anthracite_platform)
target_link_options(wide_contracts PRIVATE -fuse-ld=lld)
add_test(NAME wide_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/os_win/verify_wide.py"
  "$<TARGET_FILE:wide_contracts>" ${CMAKE_CROSSCOMPILING_EMULATOR})
set_tests_properties(wide_contracts PROPERTIES TIMEOUT 120)
# The backend of Windows (src/os_win).
# What it decides without a call is compiled for every system and held against the same rules in Python.
set(WIN_PURE_C_SOURCES "")
if(NOT "os_win" IN_LIST ANTHRACITE_BACKEND_DIRS)
  list(APPEND WIN_PURE_C_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/wide_dats.c")
endif()
list(APPEND WIN_PURE_C_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/beside_names_dats.c")
foreach(unit files_path files_time files_records files_names change_records lock_holder desktop_link
    base/command_line base/numbers base/machine_records)
  get_filename_component(base "${unit}" NAME)
  if(NOT "os_win" IN_LIST ANTHRACITE_BACKEND_DIRS)
    anthracite_ats_compile("${CMAKE_CURRENT_BINARY_DIR}/${base}_dats.c" "${CMAKE_SOURCE_DIR}/src/os_win/${unit}.dats"
      TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src")
    list(APPEND WIN_PURE_C_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/${base}_dats.c")
  endif()
endforeach()
anthracite_contract_test(win_pure_contracts tests/os_win/win_pure_contracts.dats ${WIN_PURE_C_SOURCES})
target_link_libraries(win_pure_contracts PRIVATE host_program anthracite_platform)
target_link_options(win_pure_contracts PRIVATE -fuse-ld=lld)
add_test(NAME win_pure_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/os_win/verify_win_pure.py"
  "$<TARGET_FILE:win_pure_contracts>" ${CMAKE_CROSSCOMPILING_EMULATOR})
set_tests_properties(win_pure_contracts PROPERTIES TIMEOUT 300)
# The contracts every backend is held to, and what Windows alone has: each face through its own small runner, without a
# display and without the window (from the library only what a runner names is linked), under Wine (cmake/Windows.cmake)
# or on Windows itself.
if("os_win" IN_LIST ANTHRACITE_BACKEND_DIRS)
  foreach(name files watch system)
    anthracite_ats_compile("${CMAKE_CURRENT_BINARY_DIR}/win_${name}_contracts_dats.c"
      "${CMAKE_SOURCE_DIR}/tests/os_win/win_${name}_contracts.dats" TYPECHECK
      INCLUDES "${CMAKE_SOURCE_DIR}/src" "${CMAKE_SOURCE_DIR}/tests" "${CMAKE_SOURCE_DIR}" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share")
    add_executable(win_${name}_contracts EXCLUDE_FROM_ALL "${CMAKE_CURRENT_BINARY_DIR}/win_${name}_contracts_dats.c")
    target_compile_definitions(win_${name}_contracts PRIVATE ATS_MEMALLOC_LIBC)
    target_link_libraries(win_${name}_contracts PRIVATE host_program anthracite_platform m)
    add_test(NAME win_${name}_contracts COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/os_win/verify_win_system.py" ${name}
      "$<TARGET_FILE:win_${name}_contracts>" ${CMAKE_CROSSCOMPILING_EMULATOR})
    set_tests_properties(win_${name}_contracts PROPERTIES RUN_SERIAL TRUE TIMEOUT 600)
  endforeach()
endif()

# The window of Windows drawn in by Direct3D 11 (src/gfx_dx, src/surf_dx_win32), by Wine's Direct3D and by DXVK: the
# runner of the window above, and one for what the objects of Direct3D leave behind and frames that are not shown.
if("surf_dx_win32" IN_LIST ANTHRACITE_BACKEND_DIRS)
  foreach(source win_win32/w32_window_contracts surf_dx_win32/dx_life_contracts)
    get_filename_component(name "${source}" NAME)
    anthracite_ats_compile("${CMAKE_CURRENT_BINARY_DIR}/${source}_dats.c" "${CMAKE_SOURCE_DIR}/tests/${source}.dats"
      TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src" "${CMAKE_SOURCE_DIR}/tests" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share"
      DEFINES ${ANTHRACITE_ATS_DEFINES})
    add_executable(${name} EXCLUDE_FROM_ALL "${CMAKE_CURRENT_BINARY_DIR}/${source}_dats.c")
    target_compile_definitions(${name} PRIVATE ATS_MEMALLOC_LIBC)
    target_link_libraries(${name} PRIVATE host_program anthracite_platform m)
  endforeach()
  add_test(NAME dx_window COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/surf_dx_win32/verify_dx_window.py"
    "$<TARGET_FILE:w32_window_contracts>" "$<TARGET_FILE:dx_life_contracts>" ${CMAKE_CROSSCOMPILING_EMULATOR})
  set_tests_properties(dx_window PROPERTIES LABELS graphics SKIP_RETURN_CODE 77 RUN_SERIAL TRUE TIMEOUT 900)
  anthracite_contract_test(dx_scenes tests/gfx_dx/dx_scenes.dats)
  target_link_libraries(dx_scenes PRIVATE host_program anthracite_platform)
  add_test(NAME dx_drawing_matches_cpu COMMAND python3 "${CMAKE_SOURCE_DIR}/tests/gfx_dx/verify_dx_drawing.py"
    "$<TARGET_FILE:dx_scenes>" "$<TARGET_FILE:cpu_scenes>" "${CMAKE_CURRENT_BINARY_DIR}" "${UCD_SOURCE}"
    ${CMAKE_CROSSCOMPILING_EMULATOR})
  set_tests_properties(dx_drawing_matches_cpu PROPERTIES LABELS graphics SKIP_RETURN_CODE 77 RUN_SERIAL TRUE TIMEOUT 400)
  # The answers of Direct3D the program tells apart, against the headers.
  anthracite_contract_test(dx_header_contracts tests/gfx_dx/dx_header_contracts.dats)
  target_link_libraries(dx_header_contracts PRIVATE host_program anthracite_platform)
  add_test(NAME dx_header_contracts COMMAND dx_header_contracts)
  set_tests_properties(dx_header_contracts PROPERTIES TIMEOUT 120)
endif()

# What the device of Direct3D works out without it: pure, so held on every system.
set(DX_PURE_C_SOURCES "")
if(NOT "gfx_dx" IN_LIST ANTHRACITE_BACKEND_DIRS)
  foreach(unit dx_answer dx_numbers)
    anthracite_ats_compile("${CMAKE_CURRENT_BINARY_DIR}/${unit}_dats.c" "${CMAKE_SOURCE_DIR}/src/gfx_dx/${unit}.dats"
      TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share" DEFINES ANTHRACITE_GFX_DX)
    list(APPEND DX_PURE_C_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/${unit}_dats.c")
  endforeach()
endif()
anthracite_ats_compile("${CMAKE_CURRENT_BINARY_DIR}/gfx_dx/dx_pure_contracts_dats.c"
  "${CMAKE_SOURCE_DIR}/tests/gfx_dx/dx_pure_contracts.dats"
  TYPECHECK INCLUDES "${CMAKE_SOURCE_DIR}/src" "${CMAKE_SOURCE_DIR}/tests" "$ENV{PATSHOME}" "$ENV{PATSHOME}/share"
  DEFINES ANTHRACITE_GFX_DX)
add_executable(dx_pure_contracts EXCLUDE_FROM_ALL
  "${CMAKE_CURRENT_BINARY_DIR}/gfx_dx/dx_pure_contracts_dats.c" ${DX_PURE_C_SOURCES})
target_compile_definitions(dx_pure_contracts PRIVATE ATS_MEMALLOC_LIBC)
target_link_libraries(dx_pure_contracts PRIVATE host_program anthracite_platform m)
target_link_options(dx_pure_contracts PRIVATE -fuse-ld=lld)
add_test(NAME dx_pure_contracts COMMAND dx_pure_contracts)
set_tests_properties(dx_pure_contracts PROPERTIES TIMEOUT 120)
# Each object of Direct3D is released once, the ring is written while it is open and nowhere behind its end. No Direct3D
# is needed to refuse the rest.
add_test(NAME dx_object_ends_type_error COMMAND "${CMAKE_COMMAND}" "-DPATSOPT=${ANTHRACITE_BUFN_PATSOPT}"
  "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}" -P "${CMAKE_SOURCE_DIR}/tests/gfx_dx/expect_object_ends.cmake")
set_tests_properties(dx_object_ends_type_error PROPERTIES LABELS negative)
