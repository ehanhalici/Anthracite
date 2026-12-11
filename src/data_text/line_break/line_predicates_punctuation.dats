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

implement line_is_b2(k) = line_class_code(k) = LINE_CODE_B2

implement line_is_cl(k) = line_class_code(k) = LINE_CODE_CL

implement line_is_cp(k) = line_class_code(k) = LINE_CODE_CP

implement line_is_ex(k) = line_class_code(k) = LINE_CODE_EX

implement line_is_in(k) = line_class_code(k) = LINE_CODE_IN

implement line_is_is(k) = line_class_code(k) = LINE_CODE_IS

implement line_is_ns(k) = line_class_code(k) = LINE_CODE_NS

implement line_is_op(k) = line_class_code(k) = LINE_CODE_OP

implement line_is_qu(k) = line_class_code(k) = LINE_CODE_QU

implement line_is_sy(k) = line_class_code(k) = LINE_CODE_SY
