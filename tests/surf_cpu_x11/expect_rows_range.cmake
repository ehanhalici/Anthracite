# rows_put_range.dats: accepted as it stands, and each of its cases refused by the type checker for its own
# reason and nothing else.
#   -DPATSOPT=... -DSOURCE_DIR=...
set(source "${SOURCE_DIR}/tests/surf_cpu_x11/rows_put_range.dats")
function(check_types)
  execute_process(COMMAND "${PATSOPT}" ${ARGN} -tc -IATS "${SOURCE_DIR}/src" -d "${source}"
    RESULT_VARIABLE result OUTPUT_QUIET ERROR_VARIABLE told)
  set(result "${result}" PARENT_SCOPE)
  set(told "${told}" PARENT_SCOPE)
endfunction()
check_types()
if(NOT result EQUAL 0)
  message(FATAL_ERROR "the rows of a frame were refused: ${told}")
endif()
# The bound that is not met, as the solver writes it: the last row and the height, the pixels the rows take
# and those there are, the first row and the last.
set(ONE_ROW_PAST "S2Ecst\\(<=\\); S2EVar\\([0-9]+->S2Eapp\\(S2Ecst\\(add_int_int\\); S2Evar\\(h\\(")
set(FEWER_PIXELS "S2Ecst\\(<=\\); S2EVar\\([0-9]+->S2Evar\\(n\\(")
set(NO_ROW "S2Ecst\\(<\\); S2EVar\\([0-9]+->S2Eintinf\\(2\\)")
foreach(case ONE_ROW_PAST FEWER_PIXELS NO_ROW)
  check_types(-DATS ${case})
  if(result EQUAL 0)
    message(FATAL_ERROR "${case}: accepted")
  endif()
  string(REGEX MATCHALL "error\\([0-9]+\\)" errors "${told}")
  list(LENGTH errors count)
  if(NOT count EQUAL 1 OR NOT told MATCHES "error\\(3\\): unsolved constraint[^\n]*${${case}}")
    message(FATAL_ERROR "${case}: refused for another reason: ${told}")
  endif()
  message(STATUS "${case}: refused")
endforeach()
