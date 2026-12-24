# Incremental ATS -> C step. Each output depends only on the files that its own
# source really reads: the full transitive staload/#include closure written by
# tools/depgen/ats_depfile.py. (`patsopt --depgen` lists only the files a source
# names itself, so a .sats changed two levels down left the C stale.) The depfile
# is rewritten on each run, so a new #include is picked up the next time the
# source is regenerated.
#
#   anthracite_ats_compile(<output.c> <source.dats>
#     [TYPECHECK] [INCLUDES dir...] [DEFINES name...] [OPTIONS opt...] [DEPENDS file...]
#     [COMMENT text])
#
# DEFINES: names patsopt defines for #ifdef (-DATS name), in the type check and the compile alike.
function(anthracite_ats_compile OUTPUT SOURCE)
  cmake_parse_arguments(ARG "TYPECHECK" "COMMENT" "INCLUDES;DEFINES;OPTIONS;DEPENDS" ${ARGN})
  set(define_flags "")
  foreach(name IN LISTS ARG_DEFINES)
    list(APPEND define_flags -DATS ${name})
  endforeach()
  set(include_flags "")
  foreach(directory IN LISTS ARG_INCLUDES)
    list(APPEND include_flags -IATS "${directory}")
  endforeach()
  set(typecheck "")
  if(ARG_TYPECHECK)
    set(typecheck COMMAND ${ANTHRACITE_PATSOPT} -tc ${define_flags} ${include_flags} -d "${SOURCE}")
  endif()
  set(depfile_includes "")
  foreach(directory IN LISTS ARG_INCLUDES)
    string(APPEND depfile_includes " '${directory}'")
  endforeach()
  set(depfile "${OUTPUT}.d")
  if(NOT ARG_COMMENT)
    set(ARG_COMMENT "[ATS] ${SOURCE}")
  endif()
  # patsopt writes to the standard output when the directory is not there
  get_filename_component(output_directory "${OUTPUT}" DIRECTORY)
  file(MAKE_DIRECTORY "${output_directory}")
  add_custom_command(
    OUTPUT "${OUTPUT}"
    ${typecheck}
    COMMAND ${ANTHRACITE_PATSOPT} ${ARG_OPTIONS} ${define_flags} ${include_flags} -o "${OUTPUT}" -d "${SOURCE}"
    COMMAND sh -c "python3 '${CMAKE_SOURCE_DIR}/tools/depgen/ats_depfile.py' '${OUTPUT}' '${SOURCE}'${depfile_includes} > '${depfile}'"
    DEPENDS "${SOURCE}" ${ARG_DEPENDS}
    DEPFILE "${depfile}"
    COMMENT "${ARG_COMMENT}"
    VERBATIM)
endfunction()
