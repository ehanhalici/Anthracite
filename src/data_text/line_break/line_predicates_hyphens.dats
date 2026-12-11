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

implement line_is_ba(k) = line_class_code(k) = LINE_CODE_BA

implement line_is_bb(k) = line_class_code(k) = LINE_CODE_BB

implement line_is_hh(k) = line_class_code(k) = LINE_CODE_HH

implement line_is_hy(k) = line_class_code(k) = LINE_CODE_HY
