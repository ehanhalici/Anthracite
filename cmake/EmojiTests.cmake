# Emoji clusters on the vendored monochrome emoji face: a skin tone modifier or a ZWJ sequence
# is folded by the face's ccmp into one glyph as wide as the bare base.
set(EMOJI_CLUSTER_GENERATED "${CMAKE_CURRENT_BINARY_DIR}/emoji_cluster_contracts_dats.c")
add_custom_command(OUTPUT "${EMOJI_CLUSTER_GENERATED}"
  COMMAND ${ANTHRACITE_PATSOPT} -tc -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
    -d "${ANTHRACITE_TEST_emoji_cluster_contracts}"
  COMMAND ${ANTHRACITE_PATSOPT} -IATS "${CMAKE_SOURCE_DIR}/src" -IATS "${CMAKE_SOURCE_DIR}/tests"
    -o "${EMOJI_CLUSTER_GENERATED}" -d "${ANTHRACITE_TEST_emoji_cluster_contracts}"
  DEPENDS "${ANTHRACITE_TEST_emoji_cluster_contracts}" tests/support/test_font_files.hats
    tests/support/test_errors.hats ${ATS_INTERFACES})
add_executable(emoji_cluster_contracts EXCLUDE_FROM_ALL "${EMOJI_CLUSTER_GENERATED}")
add_dependencies(emoji_cluster_contracts unicode_data unicode_properties normalization_data
  script_data)
target_compile_definitions(emoji_cluster_contracts PRIVATE ATS_MEMALLOC_LIBC)
target_link_libraries(emoji_cluster_contracts PRIVATE anthracite_host native_text_engine m
  anthracite_platform)
add_test(NAME emoji_cluster_contracts COMMAND emoji_cluster_contracts
  "${CMAKE_CURRENT_BINARY_DIR}" "${UCD_SOURCE}"
  "${CMAKE_SOURCE_DIR}/vendor/fonts/dejavu-sans-mono/DejaVuSansMono.ttf"
  "${CMAKE_SOURCE_DIR}/vendor/fonts/noto-emoji/NotoEmoji.ttf")
