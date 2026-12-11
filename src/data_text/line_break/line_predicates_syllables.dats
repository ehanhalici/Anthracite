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

implement line_is_ak(k) = line_class_code(k) = LINE_CODE_AK

implement line_is_ap(k) = line_class_code(k) = LINE_CODE_AP

implement line_is_as(k) = line_class_code(k) = LINE_CODE_AS

implement line_is_h2(k) = line_class_code(k) = LINE_CODE_H2

implement line_is_h3(k) = line_class_code(k) = LINE_CODE_H3

implement line_is_jl(k) = line_class_code(k) = LINE_CODE_JL

implement line_is_jt(k) = line_class_code(k) = LINE_CODE_JT

implement line_is_jv(k) = line_class_code(k) = LINE_CODE_JV

implement line_is_vf(k) = line_class_code(k) = LINE_CODE_VF

implement line_is_vi(k) = line_class_code(k) = LINE_CODE_VI
