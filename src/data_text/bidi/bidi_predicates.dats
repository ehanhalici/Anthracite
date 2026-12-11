#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_predicates.sats"

#include "data_text/bidi/bidi_class_codes.hats"

implement bidi_is_nsm(kind) = bidi_class_code(kind) = BIDI_CODE_NSM

implement bidi_is_arabic(kind) = bidi_class_code(kind) = BIDI_CODE_AL

implement bidi_is_en(kind) = bidi_class_code(kind) = BIDI_CODE_EN

implement bidi_is_an(kind) = bidi_class_code(kind) = BIDI_CODE_AN

implement bidi_is_et(kind) = bidi_class_code(kind) = BIDI_CODE_ET

implement bidi_is_separator(kind) = let
    val c = bidi_class_code(kind)
in
    c = BIDI_CODE_ES orelse c = BIDI_CODE_CS
end

implement bidi_is_cs(kind) = bidi_class_code(kind) = BIDI_CODE_CS

implement bidi_is_neutral(kind) = let
    val c = bidi_class_code(kind)
in
    c = BIDI_CODE_B
        orelse c = BIDI_CODE_S
        orelse c = BIDI_CODE_WS
        orelse c = BIDI_CODE_ON
        orelse c = BIDI_CODE_FSI
        orelse c = BIDI_CODE_LRI
        orelse c = BIDI_CODE_RLI
        orelse c = BIDI_CODE_PDI
end

implement bidi_is_other(kind) = bidi_class_code(kind) = BIDI_CODE_ON

implement bidi_is_line_separator(kind) = let
    val c = bidi_class_code(kind)
in
    c = BIDI_CODE_B orelse c = BIDI_CODE_S
end

implement bidi_is_line_space(kind) = let
    val c = bidi_class_code(kind)
in
    c = BIDI_CODE_WS
        orelse c = BIDI_CODE_FSI
        orelse c = BIDI_CODE_LRI
        orelse c = BIDI_CODE_RLI
        orelse c = BIDI_CODE_PDI
end

implement bidi_level_direction(level) = if level % 2 = 0 then BL() else BR()

implement bidi_is_paragraph_separator(kind) = bidi_class_code(kind) = BIDI_CODE_B

implement bidi_numeric_direction(kind) =
    if bidi_is_en(kind) orelse bidi_is_an(kind) then
        BR()
    else
        kind
