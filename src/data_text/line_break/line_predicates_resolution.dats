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

implement line_is_xx(k) = line_class_code(k) = LINE_CODE_XX

implement line_is_ai(k) = line_class_code(k) = LINE_CODE_AI

implement line_is_cj(k) = line_class_code(k) = LINE_CODE_CJ

implement line_is_sa(k) = line_class_code(k) = LINE_CODE_SA

implement line_is_sg(k) = line_class_code(k) = LINE_CODE_SG
