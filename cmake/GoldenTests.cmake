# Behaviour fingerprints: deterministic CPU dumps (no display) of shaping, outlines and layout,
# compared byte for byte with goldens kept in the repository (tests/support/golden_check.py).
# Only the explicit target golden-update rewrites them; the tests never do.
set(GOLDEN_FONTS "${CMAKE_SOURCE_DIR}/vendor/fonts")
set(GOLDEN_MONO "${GOLDEN_FONTS}/dejavu-sans-mono/DejaVuSansMono.ttf")
set(GOLDEN_NASKH "${GOLDEN_FONTS}/notonaskh-arabic/NotoNaskhArabic-Regular.ttf")
set(GOLDEN_EMOJI "${GOLDEN_FONTS}/noto-emoji/NotoEmoji.ttf")
set(GOLDEN_CHECK "${CMAKE_SOURCE_DIR}/tests/support/golden_check.py")
set(GOLDEN_UPDATE_COMMANDS "")

function(anthracite_golden_harness name)
  set(generated "${CMAKE_CURRENT_BINARY_DIR}/${name}_dats.c")
  add_custom_command(OUTPUT "${generated}"
    COMMAND ${ANTHRACITE_PATSOPT} -tc -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
      -d "${ANTHRACITE_TEST_${name}}"
    COMMAND ${ANTHRACITE_PATSOPT} -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
      -o "${generated}" -d "${ANTHRACITE_TEST_${name}}"
    DEPENDS "${ANTHRACITE_TEST_${name}}" tests/support/test_font_files.hats
      tests/support/test_doc_load.hats tests/font/raster/outline_print.hats
      tests/font/raster/synthetic_sfnt.hats tests/font/raster/synthetic_cff.hats
      tests/font/raster/synthetic_cff_index.hats tests/font/raster/synthetic_cff_faces.hats
      ${ATS_INTERFACES})
  add_executable(${name} EXCLUDE_FROM_ALL "${generated}")
  add_dependencies(${name} unicode_data unicode_properties normalization_data script_data)
  target_compile_definitions(${name} PRIVATE ATS_MEMALLOC_LIBC)
  target_link_libraries(${name} PRIVATE anthracite_host native_text_engine m
    anthracite_platform)
endfunction()

# name, golden file, digest stride (0: whole output), harness arguments.
function(anthracite_golden_test name golden stride)
  set(check python3 -B "${GOLDEN_CHECK}" --golden "${golden}" --digest-stride ${stride})
  add_test(NAME ${name} COMMAND ${check} -- "$<TARGET_FILE_DIR:${name}>/$<TARGET_FILE_BASE_NAME:${name}>" ${ARGN})
  set_tests_properties(${name} PROPERTIES LABELS golden TIMEOUT 600)
  set(GOLDEN_UPDATE_COMMANDS ${GOLDEN_UPDATE_COMMANDS}
    COMMAND ${check} --update -- "$<TARGET_FILE:${name}>" ${ARGN} PARENT_SCOPE)
  set(GOLDEN_UPDATE_TARGETS ${GOLDEN_UPDATE_TARGETS} ${name} PARENT_SCOPE)
endfunction()

anthracite_golden_harness(shape_golden)
anthracite_golden_test(shape_golden "${CMAKE_SOURCE_DIR}/tests/font/text/shape_golden.golden" 0
  "${CMAKE_CURRENT_BINARY_DIR}" "${UCD_SOURCE}" "${GOLDEN_MONO}" "${GOLDEN_NASKH}" "${GOLDEN_MONO}"
  "${GOLDEN_EMOJI}")

anthracite_golden_harness(outline_golden)
anthracite_golden_test(outline_golden "${CMAKE_SOURCE_DIR}/tests/font/raster/outline_golden.golden" 64
  mono "${GOLDEN_MONO}" naskh "${GOLDEN_NASKH}" emoji "${GOLDEN_EMOJI}")

# The fixture notes tracked under tests/folds at three wrap widths (40, 160, 700 px), the generated
# note below at 160 px, both view modes; then the generated note in read mode at every width from
# 24 to 400 px, one summary line per width (row count, height, sums of row starts and widths).
set(GOLDEN_LAYOUT_FIXTURES "")
foreach(case paragraf_liste girintili_devam ic_ice_liste durum_koruma baslik_hiyerarsi
    kod_blok_icinde_diyez callout_alinti liste_ici_bos_satir tab_girinti
    alt_tik_derin_katlama ofset_kaymasi yaprak_madde)
  list(APPEND GOLDEN_LAYOUT_FIXTURES ${case} "${CMAKE_SOURCE_DIR}/tests/folds/${case}.md" all)
endforeach()
# A generated note with every block kind the generator writes (headings, long paragraphs with
# inline markup and links, tasks, callout, table, math, code, Arabic): byte-for-byte stable for
# the fixed seed and arguments of tools/performance/gen_fixture.py.
set(GOLDEN_HEAVY_DIR "${CMAKE_CURRENT_BINARY_DIR}/golden_fixture")
add_custom_command(OUTPUT "${GOLDEN_HEAVY_DIR}/heavy.md"
  COMMAND python3 -B "${CMAKE_SOURCE_DIR}/tools/performance/gen_fixture.py" "${GOLDEN_HEAVY_DIR}"
    --sections 5 --notes 1
  DEPENDS "${CMAKE_SOURCE_DIR}/tools/performance/gen_fixture.py")
add_custom_target(golden_fixture DEPENDS "${GOLDEN_HEAVY_DIR}/heavy.md")
list(APPEND GOLDEN_LAYOUT_FIXTURES generated_heavy "${GOLDEN_HEAVY_DIR}/heavy.md" 160
  generated_heavy_sweep "${GOLDEN_HEAVY_DIR}/heavy.md" sweep)
anthracite_golden_harness(layout_golden)
add_dependencies(layout_golden golden_fixture)
anthracite_golden_test(layout_golden "${CMAKE_SOURCE_DIR}/tests/workspace/layout_golden.golden" 0
  "${CMAKE_CURRENT_BINARY_DIR}" "${UCD_SOURCE}" "${GOLDEN_MONO}" "${GOLDEN_NASKH}" "${GOLDEN_MONO}"
  "${GOLDEN_EMOJI}" ${GOLDEN_LAYOUT_FIXTURES})

# The faces held beside the primary (fallback, symbol, emoji): swapped in, swapped back, empty and
# replaced by another face.
anthracite_golden_harness(face_slots_golden)
anthracite_golden_test(face_slots_golden
  "${CMAKE_SOURCE_DIR}/tests/font/resources/face_slots_golden.golden" 64
  "${GOLDEN_FONTS}/ibm-plex-mono/IBMPlexMono-Regular.ttf" "${GOLDEN_NASKH}" "${GOLDEN_MONO}"
  "${GOLDEN_EMOJI}" "${GOLDEN_FONTS}/ibm-plex-mono/IBMPlexMono-LightItalic.ttf")

# The code point path over those faces (primary, fallback, symbol, emoji, empty cell, .notdef) with
# its atlas pixels, and the faces each slot refuses. The only golden that needs a display.
anthracite_golden_harness(face_raster_golden)
anthracite_golden_test(face_raster_golden
  "${CMAKE_SOURCE_DIR}/tests/font/resources/face_raster_golden.golden" 64
  "${GOLDEN_FONTS}/ibm-plex-mono/IBMPlexMono-Regular.ttf" "${GOLDEN_NASKH}" "${GOLDEN_MONO}"
  "${GOLDEN_EMOJI}" "${GOLDEN_FONTS}/ibm-plex-mono/SOURCE.md")
set_tests_properties(face_raster_golden PROPERTIES LABELS "golden;graphics")

# FreeType parity: the raster path's atlas bytes of Plex Mono (four styles) and Noto Naskh Arabic
# at nine sizes against a golden written by FreeType itself (tools/font/ft_parity_golden.py), so
# golden-update never rewrites it from the engine.
anthracite_golden_harness(ft_parity_golden)
add_test(NAME ft_parity_golden COMMAND python3 -B "${GOLDEN_CHECK}"
  --golden "${CMAKE_SOURCE_DIR}/tests/font/raster/ft_parity_golden.golden" --digest-stride 64 --
  "$<TARGET_FILE_DIR:ft_parity_golden>/$<TARGET_FILE_BASE_NAME:ft_parity_golden>"
  plex_regular "${GOLDEN_FONTS}/ibm-plex-mono/IBMPlexMono-Regular.ttf" latin
  plex_semibold "${GOLDEN_FONTS}/ibm-plex-mono/IBMPlexMono-SemiBold.ttf" latin
  plex_light "${GOLDEN_FONTS}/ibm-plex-mono/IBMPlexMono-Light.ttf" latin
  plex_light_italic "${GOLDEN_FONTS}/ibm-plex-mono/IBMPlexMono-LightItalic.ttf" latin
  naskh "${GOLDEN_NASKH}" arabic)
set_tests_properties(ft_parity_golden PROPERTIES LABELS golden TIMEOUT 600)

# The same over faces the test builds byte by byte (what no vendored face has: component offsets under
# a slanted or turned matrix, CFF programs with fractions and arithmetic, font matrices of one
# dictionary and of two); it writes them into the build directory, where the golden's writer reads them.
set(FT_SYNTHETIC_FACES "${CMAKE_CURRENT_BINARY_DIR}/ft_synthetic_compound.ttf")
foreach(face cff cff_slanted cff_turned cff_coarse cid_joined cid_slanted cid_alone)
  list(APPEND FT_SYNTHETIC_FACES "${CMAKE_CURRENT_BINARY_DIR}/ft_synthetic_${face}.otf")
endforeach()
anthracite_golden_harness(ft_synthetic_golden)
add_test(NAME ft_synthetic_golden COMMAND python3 -B "${GOLDEN_CHECK}"
  --golden "${CMAKE_SOURCE_DIR}/tests/font/raster/ft_synthetic_golden.golden" --
  "$<TARGET_FILE_DIR:ft_synthetic_golden>/$<TARGET_FILE_BASE_NAME:ft_synthetic_golden>" ${FT_SYNTHETIC_FACES})
set_tests_properties(ft_synthetic_golden PROPERTIES LABELS golden)
# The glyphs that are refused: empty, with the advance of the table and one line that names the reason.
add_test(NAME ft_synthetic_refused COMMAND python3 -B "${GOLDEN_CHECK}"
  --golden "${CMAKE_SOURCE_DIR}/tests/font/raster/ft_synthetic_refused.golden" --
  "$<TARGET_FILE_DIR:ft_synthetic_golden>/$<TARGET_FILE_BASE_NAME:ft_synthetic_golden>" refused "${CMAKE_CURRENT_BINARY_DIR}/ft_synthetic_refused.otf")
set_tests_properties(ft_synthetic_refused PROPERTIES LABELS golden)
# The TrueType glyphs our loader refuses (cut short, or past the outline tables), each with its line.
add_test(NAME ft_synthetic_broken COMMAND python3 -B "${GOLDEN_CHECK}"
  --golden "${CMAKE_SOURCE_DIR}/tests/font/raster/ft_synthetic_broken.golden" --
  "$<TARGET_FILE_DIR:ft_synthetic_golden>/$<TARGET_FILE_BASE_NAME:ft_synthetic_golden>" broken "${CMAKE_CURRENT_BINARY_DIR}/ft_synthetic_broken.ttf")
set_tests_properties(ft_synthetic_broken PROPERTIES LABELS golden)

# A broken face from its file to the drawn text: every table and every lookup damaged in turn, in the
# file and after the shaping cache was parsed; what is drawn, what is reported, and that the sound
# face draws as before. Needs a display.
anthracite_golden_harness(broken_face_golden)
anthracite_golden_test(broken_face_golden
  "${CMAKE_SOURCE_DIR}/tests/font/resources/broken_face_golden.golden" 0
  "${CMAKE_CURRENT_BINARY_DIR}" "${UCD_SOURCE}"
  "${GOLDEN_FONTS}/ibm-plex-mono/IBMPlexMono-Regular.ttf" "${GOLDEN_NASKH}"
  "${CMAKE_CURRENT_BINARY_DIR}/broken_face.ttf")
set_tests_properties(broken_face_golden PROPERTIES LABELS "golden;graphics")

# The line of every report a Font can hold (foundation/work_tally.sats, FontReport), and the reports
# its text and metrics faces leave, published in the order they were made.
anthracite_golden_harness(font_report_golden)
anthracite_golden_test(font_report_golden
  "${CMAKE_SOURCE_DIR}/tests/font/resources/font_report_golden.golden" 0)

# The PNG and JPEG files built in the program, byte for byte.
anthracite_golden_harness(image_fixture_golden)
anthracite_golden_test(image_fixture_golden
  "${CMAKE_SOURCE_DIR}/tests/image/image_fixture_golden.golden" 0)

add_custom_target(golden-update ${GOLDEN_UPDATE_COMMANDS}
  WORKING_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}"
  DEPENDS ${GOLDEN_UPDATE_TARGETS}
  COMMENT "Rewriting the behaviour goldens from the current build"
  VERBATIM)
