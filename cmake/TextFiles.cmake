# The files the text engine and the search read when the program runs: the Unicode tables the build makes, two tables of
# vendor/unicode, and the faces for what IBM Plex Mono lacks. They are read where they lie, or, in a program that is one
# file by itself (ANTHRACITE_MUSL, Windows) or is for other machines too (ANTHRACITE_MARCH names their processor), carried in
# the program under "embedded:<name>": the file reader of src/ingress answers such a path from the table of
# cmake/EmbeddedFonts.cmake.
#
#   ANTHRACITE_CARRIED_FILES        the names in the table, empty when the files are read where they lie
#   ANTHRACITE_CARRIED_FILE_<name>  the file of a name
set(ANTHRACITE_TEXT_DATA_ROOT "${CMAKE_CURRENT_BINARY_DIR}")
set(ANTHRACITE_UNICODE_SOURCE_ROOT "${CMAKE_SOURCE_DIR}/vendor/unicode/18.0.0")
set(ANTHRACITE_ARABIC_FONT "${CMAKE_SOURCE_DIR}/vendor/fonts/notonaskh-arabic/NotoNaskhArabic-Regular.ttf")
set(ANTHRACITE_SYMBOL_FONT "${CMAKE_SOURCE_DIR}/vendor/fonts/dejavu-sans-mono/DejaVuSansMono.ttf")
set(ANTHRACITE_EMOJI_FONT "${CMAKE_SOURCE_DIR}/vendor/fonts/noto-emoji/NotoEmoji.ttf")
set(ANTHRACITE_CARRIED_FILES "")

# Puts FILE into the table under NAME.
macro(anthracite_carry NAME FILE)
  list(APPEND ANTHRACITE_CARRIED_FILES "${NAME}")
  set(ANTHRACITE_CARRIED_FILE_${NAME} "${FILE}")
endmacro()

if(ANTHRACITE_MUSL OR ANTHRACITE_WINDOW STREQUAL "win32" OR NOT ANTHRACITE_MARCH STREQUAL "")
  foreach(name unicode18 unicode18-category unicode18-ignorable unicode18-joining unicode18-normalization
      unicode18-modifier-mark unicode18-script unicode18-script-extensions unicode18-bidi unicode18-word
      unicode18-line unicode18-east-asian search-case-map)
    anthracite_carry("text/${name}.bin" "${ANTHRACITE_TEXT_DATA_ROOT}/${name}.bin")
  endforeach()
  foreach(name BidiBrackets.txt BidiMirroring.txt)
    anthracite_carry("text/${name}" "${ANTHRACITE_UNICODE_SOURCE_ROOT}/${name}")
  endforeach()
  set(ANTHRACITE_TEXT_DATA_ROOT "embedded:text")
  set(ANTHRACITE_UNICODE_SOURCE_ROOT "embedded:text")
  foreach(kind ARABIC SYMBOL EMOJI)
    get_filename_component(name "${ANTHRACITE_${kind}_FONT}" NAME)
    anthracite_carry("fonts/${name}" "${ANTHRACITE_${kind}_FONT}")
    set(ANTHRACITE_${kind}_FONT "embedded:fonts/${name}")
  endforeach()
endif()
