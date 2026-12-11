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

implement line_is_id(k) = line_class_code(k) = LINE_CODE_ID

implement line_is_eb(k) = line_class_code(k) = LINE_CODE_EB

implement line_is_em(k) = line_class_code(k) = LINE_CODE_EM

implement line_is_ri(k) = line_class_code(k) = LINE_CODE_RI
