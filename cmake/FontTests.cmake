# How a test looks at the pixels of a frame (tests/support/frame_pixels.sats), for the drawing chosen.
if("gfx_cpu" IN_LIST ANTHRACITE_BACKEND_DIRS)
  set(ANTHRACITE_FRAME_PIXELS frame_pixels_cpu)
elseif("gfx_dx" IN_LIST ANTHRACITE_BACKEND_DIRS)
  set(ANTHRACITE_FRAME_PIXELS frame_pixels_dx)
else()
  set(ANTHRACITE_FRAME_PIXELS frame_pixels_gl)
endif()
foreach(TEST_MODULE font_fixture sfnt_conformance component_conformance font_render_conformance)
  add_custom_command(OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/${TEST_MODULE}_dats.c"
    COMMAND ${ANTHRACITE_PATSOPT} -tc -IATS ${CMAKE_CURRENT_SOURCE_DIR}/src -IATS ${CMAKE_CURRENT_SOURCE_DIR}/tests
      -d "${ANTHRACITE_TEST_${TEST_MODULE}}"
    COMMAND ${ANTHRACITE_PATSOPT} -IATS ${CMAKE_CURRENT_SOURCE_DIR}/src -IATS ${CMAKE_CURRENT_SOURCE_DIR}/tests
      -o "${CMAKE_CURRENT_BINARY_DIR}/${TEST_MODULE}_dats.c"
      -d "${ANTHRACITE_TEST_${TEST_MODULE}}"
    DEPENDS "${ANTHRACITE_TEST_${TEST_MODULE}}" tests/font/resources/font_fixture.sats tests/font/native/ownership/font_native_contracts.sats ${ATS_INTERFACES})
endforeach()
set(FONT_GLYPH_ID_TEST_C_SOURCES "")
foreach(MODULE font_glyph_id_fixture font_glyph_id_primary font_glyph_id_fallback font_glyph_id_domains
    font_glyph_id_cache font_glyph_id_collision font_glyph_id_atlas ${ANTHRACITE_FRAME_PIXELS}
    font_run_render_fixture font_run_render_reference font_run_render_cases font_native_owner_setup font_native_owner_cases font_span_owner_cases
    font_span_boundary_cases font_text_service_cases font_span_partition_cases font_text_note_cases font_text_abi_airlock
    font_span_missing_cases font_registry_cases doc_text_navigation_cases font_text_cache_cases event_repaint_cases font_text_metrics_cases visual_layout_cases source_edit_cases)
  set(OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/${MODULE}_dats.c")
  add_custom_command(OUTPUT "${OUTPUT}"
    COMMAND ${ANTHRACITE_PATSOPT} -tc -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests" -d "${ANTHRACITE_TEST_${MODULE}}"
    COMMAND ${ANTHRACITE_PATSOPT} -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests" -o "${OUTPUT}" -d "${ANTHRACITE_TEST_${MODULE}}"
    DEPENDS "${ANTHRACITE_TEST_${MODULE}}" tests/font/atlas/font_glyph_id_contracts.sats tests/support/frame_pixels.sats tests/support/frame_pixels_sample.hats tests/font/text/run/font_run_render_contracts.sats
      tests/font/native/ownership/font_native_contracts.sats tests/font/native/ownership/font_native_test.hats tests/font/native/text/native_pipeline_contracts.sats tests/font/native/text/native_pipeline_test.hats
      tests/font/text/font_text_abi_airlock.sats tests/workspace/embed_scheduler_cases.hats tests/workspace/embed_navigation_cases.hats tests/workspace/math_geometry_cases.hats ${ATS_INTERFACES})
  list(APPEND FONT_GLYPH_ID_TEST_C_SOURCES "${OUTPUT}")
endforeach()
add_executable(sfnt_conformance EXCLUDE_FROM_ALL
  "${CMAKE_CURRENT_BINARY_DIR}/sfnt_conformance_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/font_fixture_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/sfnt_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c"
  ${ANTHRACITE_FILES_C_SOURCES} "${CMAKE_CURRENT_BINARY_DIR}/text_source_dats.c")
target_compile_definitions(sfnt_conformance PRIVATE ATS_MEMALLOC_LIBC)
target_link_libraries(sfnt_conformance PRIVATE m)
add_test(NAME sfnt_conformance COMMAND sfnt_conformance)
add_executable(component_conformance EXCLUDE_FROM_ALL
  "${CMAKE_CURRENT_BINARY_DIR}/component_conformance_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/font_fixture_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/glyph_component_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/sfnt_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c" ${ANTHRACITE_FILES_C_SOURCES}
  "${CMAKE_CURRENT_BINARY_DIR}/text_source_dats.c")
target_compile_definitions(component_conformance PRIVATE ATS_MEMALLOC_LIBC)
target_link_libraries(component_conformance PRIVATE m)
add_test(NAME component_conformance COMMAND component_conformance)
set(FONT_RENDER_SOURCES ${GENERATED_C_SOURCES})
list(REMOVE_ITEM FONT_RENDER_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/main_dats.c")
add_executable(font_render_conformance EXCLUDE_FROM_ALL ${FONT_RENDER_SOURCES} ${FONT_GLYPH_ID_TEST_C_SOURCES}
  "${CMAKE_CURRENT_BINARY_DIR}/font_fixture_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/font_render_conformance_dats.c")
add_dependencies(font_render_conformance unicode_data unicode_properties normalization_data script_data)
target_compile_definitions(font_render_conformance PRIVATE ATS_MEMALLOC_LIBC)
target_link_libraries(font_render_conformance PRIVATE m anthracite_platform)
add_test(NAME source_edit_conformance COMMAND font_render_conformance
  "${CMAKE_CURRENT_BINARY_DIR}" "${UCD_SOURCE}")

# These native rendering oracles use DejaVu Sans Mono's exact advances, not the
# application's selectable primary font. Missing this fixture is explicit.
find_program(ANTHRACITE_FC_MATCH fc-match)
if(ANTHRACITE_FC_MATCH)
  execute_process(COMMAND "${ANTHRACITE_FC_MATCH}" -f "%{family}\n%{file}" "DejaVu Sans Mono"
    OUTPUT_VARIABLE ANTHRACITE_NATIVE_TEST_FONT OUTPUT_STRIP_TRAILING_WHITESPACE)
  if(ANTHRACITE_NATIVE_TEST_FONT MATCHES "^DejaVu Sans Mono\n(.+)$")
    set(ANTHRACITE_NATIVE_TEST_FONT_PATH "${CMAKE_MATCH_1}")
    if(CMAKE_BUILD_TYPE STREQUAL "Debug" OR ANTHRACITE_SANITIZERS)
      set(native_graphics_timeout 600)
    else()
      set(native_graphics_timeout 100)
    endif()
    math(EXPR native_graphics_wrapper_timeout "${native_graphics_timeout} + 20")
    add_test(NAME native_graphics_contracts COMMAND "${CMAKE_COMMAND}"
      "-DEXECUTABLE=$<TARGET_FILE_DIR:font_render_conformance>/$<TARGET_FILE_BASE_NAME:font_render_conformance>"
      "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}" "-DBINARY_DIR=${CMAKE_CURRENT_BINARY_DIR}"
      "-DLATIN_FONT=${ANTHRACITE_NATIVE_TEST_FONT_PATH}" "-DUNICODE_SOURCE=${UCD_SOURCE}"
      "-DTEST_TIMEOUT_SECONDS=${native_graphics_timeout}"
      -P "${CMAKE_SOURCE_DIR}/tests/runtime/verify_native_graphics.cmake")
    set_tests_properties(native_graphics_contracts PROPERTIES LABELS graphics RUN_SERIAL TRUE TIMEOUT "${native_graphics_wrapper_timeout}")
  else()
    message(WARNING "native_graphics_contracts unavailable: DejaVu Sans Mono fixture is missing")
  endif()
endif()
# Type 2 subroutine calls over synthetic CFF faces built byte by byte (bias edges, nesting,
# missing indices, CID FDSelect locals): the decoded outlines are pinned in a golden file.
set(CFF_SUBR_GENERATED "${CMAKE_CURRENT_BINARY_DIR}/cff_subr_contracts_dats.c")
add_custom_command(OUTPUT "${CFF_SUBR_GENERATED}"
  COMMAND ${ANTHRACITE_PATSOPT} -tc -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
    -d "${ANTHRACITE_TEST_cff_subr_contracts}"
  COMMAND ${ANTHRACITE_PATSOPT} -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
    -o "${CFF_SUBR_GENERATED}" -d "${ANTHRACITE_TEST_cff_subr_contracts}"
  DEPENDS "${ANTHRACITE_TEST_cff_subr_contracts}" tests/support/test_os_airlock.sats
    tests/support/test_font_files.hats tests/font/raster/outline_print.hats
    tests/font/raster/synthetic_sfnt.hats tests/font/raster/synthetic_cff.hats
    tests/font/raster/synthetic_cff_index.hats ${ATS_INTERFACES})
add_executable(cff_subr_contracts EXCLUDE_FROM_ALL "${CFF_SUBR_GENERATED}")
target_compile_definitions(cff_subr_contracts PRIVATE ATS_MEMALLOC_LIBC)
target_link_libraries(cff_subr_contracts PRIVATE anthracite_host native_text_engine m
  anthracite_platform)
add_test(NAME cff_subr_contracts COMMAND "${CMAKE_COMMAND}"
  "-DEXECUTABLE=$<TARGET_FILE_DIR:cff_subr_contracts>/$<TARGET_FILE_BASE_NAME:cff_subr_contracts>"
  "-DFIXTURE=${CMAKE_CURRENT_BINARY_DIR}/cff_subr_fixture.otf"
  "-DGOLDEN=${CMAKE_SOURCE_DIR}/tests/font/raster/cff_subr_contracts.golden"
  -P "${CMAKE_SOURCE_DIR}/tests/font/raster/compare_cff_subr.cmake")
# Synthetic bold through the real glyph path (cache, atlas) on a face with no style faces: the strong
# glyph has more ink, keeps the regular one's full pixels, stays centred within half a pixel and keeps
# the advance, the italic and light glyphs are the regular one; DejaVu Sans Mono (TrueType, vendored)
# as the symbol face beside the embedded IBM Plex Mono primary.
set(GLYPH_BOLD_GENERATED "${CMAKE_CURRENT_BINARY_DIR}/glyph_bold_contracts_dats.c")
add_custom_command(OUTPUT "${GLYPH_BOLD_GENERATED}"
  COMMAND ${ANTHRACITE_PATSOPT} -tc -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
    -d "${ANTHRACITE_TEST_glyph_bold_contracts}"
  COMMAND ${ANTHRACITE_PATSOPT} -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
    -o "${GLYPH_BOLD_GENERATED}" -d "${ANTHRACITE_TEST_glyph_bold_contracts}"
  DEPENDS "${ANTHRACITE_TEST_glyph_bold_contracts}" tests/support/test_font_files.hats
    tests/support/test_errors.hats ${ATS_INTERFACES})
add_executable(glyph_bold_contracts EXCLUDE_FROM_ALL "${GLYPH_BOLD_GENERATED}")
add_dependencies(glyph_bold_contracts unicode_data unicode_properties normalization_data script_data)
target_compile_definitions(glyph_bold_contracts PRIVATE ATS_MEMALLOC_LIBC)
target_link_libraries(glyph_bold_contracts PRIVATE anthracite_host native_text_engine m
  anthracite_platform)
add_test(NAME glyph_bold_contracts COMMAND glyph_bold_contracts
  "${CMAKE_SOURCE_DIR}/vendor/fonts/dejavu-sans-mono/DejaVuSansMono.ttf")
# The style faces of the embedded IBM Plex Mono primary through the real glyph path: each style has
# its own cache entry and atlas cell, SemiBold carries more ink than Regular and Light less, Light
# Italic leans right, every advance is the regular one; dropped with the primary face they belong to.
set(GLYPH_STYLE_GENERATED "${CMAKE_CURRENT_BINARY_DIR}/glyph_style_contracts_dats.c")
add_custom_command(OUTPUT "${GLYPH_STYLE_GENERATED}"
  COMMAND ${ANTHRACITE_PATSOPT} -tc -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
    -d "${ANTHRACITE_TEST_glyph_style_contracts}"
  COMMAND ${ANTHRACITE_PATSOPT} -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
    -o "${GLYPH_STYLE_GENERATED}" -d "${ANTHRACITE_TEST_glyph_style_contracts}"
  DEPENDS "${ANTHRACITE_TEST_glyph_style_contracts}" tests/support/test_errors.hats ${ATS_INTERFACES})
add_executable(glyph_style_contracts EXCLUDE_FROM_ALL "${GLYPH_STYLE_GENERATED}")
add_dependencies(glyph_style_contracts unicode_data unicode_properties normalization_data script_data)
target_compile_definitions(glyph_style_contracts PRIVATE ATS_MEMALLOC_LIBC)
target_link_libraries(glyph_style_contracts PRIVATE anthracite_host native_text_engine m
  anthracite_platform)
add_test(NAME glyph_style_contracts COMMAND glyph_style_contracts)
# The shell's log line of a face bound to other bytes than its own: none for the same image, the line
# for one byte more, and no line besides them.
set(SFNT_BIND_LOG_GENERATED "${CMAKE_CURRENT_BINARY_DIR}/sfnt_bind_log_contracts_dats.c")
add_custom_command(OUTPUT "${SFNT_BIND_LOG_GENERATED}"
  COMMAND ${ANTHRACITE_PATSOPT} -tc -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
    -d "${ANTHRACITE_TEST_sfnt_bind_log_contracts}"
  COMMAND ${ANTHRACITE_PATSOPT} -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
    -o "${SFNT_BIND_LOG_GENERATED}" -d "${ANTHRACITE_TEST_sfnt_bind_log_contracts}"
  DEPENDS "${ANTHRACITE_TEST_sfnt_bind_log_contracts}" tests/support/test_errors.hats
    tests/font/resources/font_fixture.sats ${ATS_INTERFACES})
add_executable(sfnt_bind_log_contracts EXCLUDE_FROM_ALL "${SFNT_BIND_LOG_GENERATED}"
  "${CMAKE_CURRENT_BINARY_DIR}/font_fixture_dats.c")
add_dependencies(sfnt_bind_log_contracts unicode_data unicode_properties normalization_data script_data)
target_compile_definitions(sfnt_bind_log_contracts PRIVATE ATS_MEMALLOC_LIBC)
target_link_libraries(sfnt_bind_log_contracts PRIVATE anthracite_host native_text_engine m
  anthracite_platform)
add_test(NAME sfnt_bind_log_contracts COMMAND sfnt_bind_log_contracts)
set_tests_properties(sfnt_bind_log_contracts PROPERTIES PASS_REGULAR_EXPRESSION
  "image=same\nevent=sfnt_bind_log image=longer\nevent=sfnt_info_bind status=rejected reason=image_length_mismatch fallback=empty_face\nevent=sfnt_bind_log_contracts errors=0")
# FreeType's fixed-point arithmetic (font_fixed): FT_MulFix, FT_DivFix, FT_MulDiv and the 26.6 pixel
# floor, ceiling and rounding against values from FreeType's formulas (half-way cases, negatives,
# zero divisors, range ends), and its CORDIC vector length (font_hypot) against FreeType's answers.
set(FONT_FIXED_GENERATED "${CMAKE_CURRENT_BINARY_DIR}/font_fixed_contracts_dats.c")
add_custom_command(OUTPUT "${FONT_FIXED_GENERATED}"
  COMMAND ${ANTHRACITE_PATSOPT} -tc -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
    -d "${ANTHRACITE_TEST_font_fixed_contracts}"
  COMMAND ${ANTHRACITE_PATSOPT} -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
    -o "${FONT_FIXED_GENERATED}" -d "${ANTHRACITE_TEST_font_fixed_contracts}"
  DEPENDS "${ANTHRACITE_TEST_font_fixed_contracts}" tests/support/test_errors.hats ${ATS_INTERFACES})
add_executable(font_fixed_contracts EXCLUDE_FROM_ALL "${FONT_FIXED_GENERATED}")
add_dependencies(font_fixed_contracts unicode_data unicode_properties normalization_data script_data)
target_compile_definitions(font_fixed_contracts PRIVATE ATS_MEMALLOC_LIBC)
target_link_libraries(font_fixed_contracts PRIVATE anthracite_host native_text_engine m
  anthracite_platform)
add_test(NAME font_fixed_contracts COMMAND font_fixed_contracts)
set_tests_properties(font_fixed_contracts PROPERTIES
  PASS_REGULAR_EXPRESSION "event=font_fixed_contracts errors=0")
# FreeType's grey rasterizer (font_gray) and outline decomposition (font_decompose): pixel boxes,
# refusals and coverage sums of lines, conic and cubic arcs, holes and cut boxes against bytes of
# FreeType's algorithm; every outline drawn twice (the cells are left clear).
set(FONT_GRAY_GENERATED "${CMAKE_CURRENT_BINARY_DIR}/font_gray_contracts_dats.c")
add_custom_command(OUTPUT "${FONT_GRAY_GENERATED}"
  COMMAND ${ANTHRACITE_PATSOPT} -tc -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
    -d "${ANTHRACITE_TEST_font_gray_contracts}"
  COMMAND ${ANTHRACITE_PATSOPT} -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
    -o "${FONT_GRAY_GENERATED}" -d "${ANTHRACITE_TEST_font_gray_contracts}"
  DEPENDS "${ANTHRACITE_TEST_font_gray_contracts}" tests/support/test_errors.hats ${ATS_INTERFACES})
add_executable(font_gray_contracts EXCLUDE_FROM_ALL "${FONT_GRAY_GENERATED}")
add_dependencies(font_gray_contracts unicode_data unicode_properties normalization_data script_data)
target_compile_definitions(font_gray_contracts PRIVATE ATS_MEMALLOC_LIBC)
target_link_libraries(font_gray_contracts PRIVATE anthracite_host native_text_engine m
  anthracite_platform)
add_test(NAME font_gray_contracts COMMAND font_gray_contracts)
set_tests_properties(font_gray_contracts PROPERTIES
  PASS_REGULAR_EXPRESSION "event=font_gray_contracts errors=0")
