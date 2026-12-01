file(GLOB_RECURSE OT_SOURCES CONFIGURE_DEPENDS "${CMAKE_SOURCE_DIR}/src/data_font/opentype_*.dats"
  "${CMAKE_SOURCE_DIR}/src/data_font/gdef_*.dats" "${CMAKE_SOURCE_DIR}/src/data_font/ot_item_*.dats")
set(OT_C_SOURCES "")
foreach(SOURCE ${OT_SOURCES})
  get_filename_component(MODULE "${SOURCE}" NAME_WE)
  list(APPEND OT_C_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/${MODULE}_dats.c")
endforeach()
set(OT_TEST_MODULES opentype_fixture opentype_coverage_cases opentype_class_cases
  opentype_device_cases opentype_mutations opentype_stress opentype_conformance)
set(OT_TEST_C_SOURCES "")
foreach(MODULE ${OT_TEST_MODULES})
  set(OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/${MODULE}_dats.c")
  add_custom_command(OUTPUT "${OUTPUT}"
    COMMAND patsopt -tc -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
      -d "${ANTHRACITE_TEST_${MODULE}}"
    COMMAND patsopt -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
      -o "${OUTPUT}" -d "${ANTHRACITE_TEST_${MODULE}}"
    DEPENDS "${ANTHRACITE_TEST_${MODULE}}" tests/font/opentype/tables/opentype_fixture.sats tests/font/opentype/tables/opentype_contracts.sats ${ATS_INTERFACES})
  list(APPEND OT_TEST_C_SOURCES "${OUTPUT}")
endforeach()
add_executable(opentype_conformance EXCLUDE_FROM_ALL ${OT_C_SOURCES} ${OT_TEST_C_SOURCES}
  "${CMAKE_CURRENT_BINARY_DIR}/font_fixture_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/sfnt_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/fs_buf_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/text_source_dats.c")
target_compile_definitions(opentype_conformance PRIVATE ATS_MEMALLOC_LIBC)
target_link_libraries(opentype_conformance m)
add_test(NAME opentype_conformance COMMAND opentype_conformance)
find_program(ANTHRACITE_OT_PATSOPT patsopt REQUIRED)
add_test(NAME opentype_descriptor_type_error COMMAND "${CMAKE_COMMAND}"
  "-DPATSOPT=${ANTHRACITE_OT_PATSOPT}" "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
  -P "${CMAKE_SOURCE_DIR}/tests/contracts/expect_opentype_descriptor_error.cmake")
foreach(MODULE gdef_metadata_cases gdef_flag_cases gdef_mark_cases gdef_font_cases gdef_attach_cases gdef_conformance)
  add_custom_command(OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/${MODULE}_dats.c"
    COMMAND patsopt -tc -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
      -d "${ANTHRACITE_TEST_${MODULE}}"
    COMMAND patsopt -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
      -o "${CMAKE_CURRENT_BINARY_DIR}/${MODULE}_dats.c" -d "${ANTHRACITE_TEST_${MODULE}}"
    DEPENDS "${ANTHRACITE_TEST_${MODULE}}" tests/font/opentype/definition/gdef_contracts.sats tests/font/opentype/tables/opentype_fixture.sats ${ATS_INTERFACES})
endforeach()
add_executable(gdef_conformance EXCLUDE_FROM_ALL ${OT_C_SOURCES}
  "${CMAKE_CURRENT_BINARY_DIR}/font_fixture_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/opentype_fixture_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/gdef_metadata_cases_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/gdef_flag_cases_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/gdef_mark_cases_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/gdef_attach_cases_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/gdef_font_cases_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/gdef_conformance_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/sfnt_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/mem_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/fs_buf_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/text_source_dats.c")
target_compile_definitions(gdef_conformance PRIVATE ATS_MEMALLOC_LIBC)
target_link_libraries(gdef_conformance m)
add_test(NAME gdef_conformance COMMAND gdef_conformance)
# The font conformance tests default to the faces tracked in vendor/fonts (SHA-256 pinned in
# CMakeLists.txt); -D overrides them. An empty value left by an older cache means "default".
set(ANTHRACITE_OT_LATIN_DEFAULT "${CMAKE_SOURCE_DIR}/vendor/fonts/dejavu-sans-mono/DejaVuSansMono.ttf")
set(ANTHRACITE_OT_ARABIC_DEFAULT
  "${CMAKE_SOURCE_DIR}/vendor/fonts/notonaskh-arabic/NotoNaskhArabic-Regular.ttf")
set(ANTHRACITE_OT_LATIN_TTF "${ANTHRACITE_OT_LATIN_DEFAULT}" CACHE FILEPATH
  "DejaVu Sans Mono static test font")
set(ANTHRACITE_OT_ARABIC_TTF "${ANTHRACITE_OT_ARABIC_DEFAULT}" CACHE FILEPATH
  "Noto Naskh Arabic static test font")
if(ANTHRACITE_OT_LATIN_TTF STREQUAL "")
  set_property(CACHE ANTHRACITE_OT_LATIN_TTF PROPERTY VALUE "${ANTHRACITE_OT_LATIN_DEFAULT}")
endif()
if(ANTHRACITE_OT_ARABIC_TTF STREQUAL "")
  set_property(CACHE ANTHRACITE_OT_ARABIC_TTF PROPERTY VALUE "${ANTHRACITE_OT_ARABIC_DEFAULT}")
endif()
foreach(ot_font IN ITEMS ANTHRACITE_OT_LATIN_TTF ANTHRACITE_OT_ARABIC_TTF)
  if(NOT EXISTS "${${ot_font}}")
    message(WARNING "${ot_font}=${${ot_font}} is missing: its font conformance tests are not registered")
  endif()
endforeach()
if(EXISTS "${ANTHRACITE_OT_LATIN_TTF}" AND EXISTS "${ANTHRACITE_OT_ARABIC_TTF}")
  add_test(NAME gdef_font_conformance COMMAND gdef_conformance
    "${ANTHRACITE_OT_LATIN_TTF}" "${ANTHRACITE_OT_ARABIC_TTF}")
endif()
