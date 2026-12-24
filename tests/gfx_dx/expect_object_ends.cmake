# object_ends.dats: accepted as it stands, and each of its cases refused by the type checker, first of all for
# its own reason.
#   -DPATSOPT=... -DSOURCE_DIR=...
set(source "${SOURCE_DIR}/tests/gfx_dx/object_ends.dats")
function(check_types)
  execute_process(COMMAND "${PATSOPT}" -DATS ANTHRACITE_WIN_WIN32 -DATS ANTHRACITE_OS_WIN -DATS ANTHRACITE_GFX_DX ${ARGN}
    -tc -IATS "${SOURCE_DIR}/src" -d "${source}"
    RESULT_VARIABLE result OUTPUT_QUIET ERROR_VARIABLE told)
  set(result "${result}" PARENT_SCOPE)
  set(told "${told}" PARENT_SCOPE)
endfunction()
check_types()
if(NOT result EQUAL 0)
  message(FATAL_ERROR "the life of an object was refused: ${told}")
endif()
# What the first complaint is: a right that is gone by then or left over, an object that is not there any more or on one
# of two ways only, or a number that is not met.
set(GONE "the linear dynamic variable \\[NAME\\$[0-9]+\\(-1\\)\\] is no longer available")
set(LEFT "the linear dynamic variable \\[NAME\\$[0-9]+\\(-1\\)\\] needs to be consumed")
set(USED "cannot be assigned the type \\[S2Eapp\\(S2Ecst\\(NAME\\);")
set(ONE_WAY "mismatch of static terms")
set(UNMET "unsolved constraint: C3NSTRprop\\(C3TKmain\\(\\); NAME")
set(CASES
  "WRITTEN_TOO_FAR|UNMET|S2Eapp\\(S2Ecst\\(<=\\).*S2Ecst\\(RING_VERTICES\\)"
  "LEFT_OPEN|LEFT|open_pf"
  "WRITTEN_CLOSED|GONE|open_pf"
  "DRAWN_TOO_FAR|UNMET|S2Eapp\\(S2Ecst\\(<=\\).*S2Eintinf\\(32766\\).*S2Ecst\\(RING_VERTICES\\)"
  "CONSTANTS_OF_ANOTHER|UNMET|S2Eeqeq\\(S2Eintinf\\(12\\). S2Eintinf\\(4\\)"
  "ANSWER_NOT_READ|UNMET|S2Eeqeq\\(S2Eapp\\(S2Ecst\\(gte_int_int\\)"
  "NEVER_RELEASED|ONE_WAY|Com"
  "RELEASED_TWICE|USED|Com"
  "USED_AFTER|USED|Com")
foreach(case IN LISTS CASES)
  string(REPLACE "|" ";" case "${case}")
  list(GET case 0 name)
  list(GET case 1 reason)
  list(GET case 2 what)
  check_types(-DATS ${name})
  if(result EQUAL 0)
    message(FATAL_ERROR "${name}: accepted")
  endif()
  string(REPLACE "NAME" "${what}" wanted "${${reason}}")
  string(REGEX MATCH "error\\([0-9]+\\): [^\n]*" first "${told}")
  if(NOT first MATCHES "^error\\(3\\): .*${wanted}")
    message(FATAL_ERROR "${name}: refused for another reason: ${told}")
  endif()
  message(STATUS "${name}: refused")
endforeach()
