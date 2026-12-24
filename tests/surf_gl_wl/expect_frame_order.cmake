# frame_order.dats: accepted as it stands, and each of its cases refused by the type checker, first of all for
# its own reason.
#   -DPATSOPT=... -DSOURCE_DIR=...
set(source "${SOURCE_DIR}/tests/surf_gl_wl/frame_order.dats")
function(check_types)
  execute_process(COMMAND "${PATSOPT}" -DATS ANTHRACITE_WIN_WL ${ARGN} -tc -IATS "${SOURCE_DIR}/src" -d "${source}"
    RESULT_VARIABLE result OUTPUT_QUIET ERROR_VARIABLE told)
  set(result "${result}" PARENT_SCOPE)
  set(told "${told}" PARENT_SCOPE)
endfunction()
check_types()
if(NOT result EQUAL 0)
  message(FATAL_ERROR "the order of a frame was refused: ${told}")
endif()
# What the first complaint is: a right that is gone by then, one that is left over, one that says another thing
# than the call asks, one that is used up, or a number that is not met.
set(GONE "the linear dynamic variable \\[NAME\\$[0-9]+\\(-1\\)\\] is no longer available")
set(LEFT "the linear dynamic variable \\[NAME\\$[0-9]+\\(-1\\)\\] needs to be consumed")
set(OTHER "cannot be assigned the type \\[S2Eapp\\(S2Ecst\\(NAME\\);[^\n]*S2Ecst\\(false_bool\\)")
set(USED "cannot be assigned the type \\[S2Eapp\\(S2Ecst\\(NAME\\);")
set(UNMET "unsolved constraint: C3NSTRprop\\(C3TKmain\\(\\); NAME")
set(CASES
  "SURFACE_CURRENT|OTHER|EglSurface"
  "CONTEXT_CURRENT|OTHER|EglContext"
  "SURFACE_UNDER_ANOTHER|OTHER|GbmSurface"
  "SURFACE_WITH_FRAMES|UNMET|S2Eeqeq\\(S2Eintinf\\(1\\). S2Eintinf\\(0\\)"
  "DISPLAY_IN_USE|UNMET|S2Eeqeq\\(S2Eintinf\\(1\\). S2Eintinf\\(0\\)"
  "DEVICE_IN_USE|UNMET|S2Eeqeq\\(S2Eintinf\\(1\\). S2Eintinf\\(0\\)"
  "CLOSED_UNDER_DEVICE|GONE|held"
  "CLOSED_TWICE|GONE|held"
  "SWAPPED_TWICE|USED|BufferFree"
  "LOCKED_TWICE|GONE|given"
  "RETURNED_TWICE|GONE|locked"
  "NEVER_RETURNED|LEFT|locked"
  "ONE_TOO_MANY|UNMET|S2Eapp\\(S2Ecst\\(<\\). S2EVar\\([0-9]+->S2Eintinf\\(3\\)\\), S2Ecst\\(FRAMES_OUT_MAX\\)")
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
