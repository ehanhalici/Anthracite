#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_predicates.sats"

#include "data_text/line_break/line_class_codes.hats"

implement line_is_bk(k) = line_class_code(k) = LINE_CODE_BK

implement line_is_cm(k) = line_class_code(k) = LINE_CODE_CM

implement line_is_cr(k) = line_class_code(k) = LINE_CODE_CR

implement line_is_lf(k) = line_class_code(k) = LINE_CODE_LF

implement line_is_missing(k) = line_class_code(k) = LINE_CODE_MISSING

implement line_is_nl(k) = line_class_code(k) = LINE_CODE_NL

implement line_is_zwj(k) = line_class_code(k) = LINE_CODE_ZWJ
