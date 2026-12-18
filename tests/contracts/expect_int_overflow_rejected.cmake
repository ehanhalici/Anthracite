# Signed int overflow is a type error, not a run-time stop: the three operations that
# checked_int.cats used to abort on (add, mul, INT_MIN / -1) must each be rejected by
# patsopt for its no-overflow constraint, inside the rejected_* function of its case.
#   -DPATSOPT=... -DSOURCE_DIR=...
foreach(spec "add:S2Ecst\\(ADD_FITS\\)" "mul:S2Ecst\\(MUL_FITS\\)" "div:S2Ecst\\(DIV_FITS\\)")
  string(FIND "${spec}" ":" colon)
  string(SUBSTRING "${spec}" 0 ${colon} op)
  math(EXPR rest "${colon} + 1")
  string(SUBSTRING "${spec}" ${rest} -1 EXPECT)
  set(CASE "int_overflow_reject_${op}")
  include("${CMAKE_CURRENT_LIST_DIR}/expect_arith_error.cmake")
endforeach()
