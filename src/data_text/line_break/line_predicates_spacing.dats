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

implement line_is_cb(k) = line_class_code(k) = LINE_CODE_CB

implement line_is_gl(k) = line_class_code(k) = LINE_CODE_GL

implement line_is_sp(k) = line_class_code(k) = LINE_CODE_SP

implement line_is_wj(k) = line_class_code(k) = LINE_CODE_WJ

implement line_is_zw(k) = line_class_code(k) = LINE_CODE_ZW
