#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/word_break/word_types.sats"
staload "data_text/word_break/word_predicates.sats"

#include "data_text/word_break/word_kind_codes.hats"

implement word_kind_code(k) =
    case+ k of
    | WOther() => WORD_CODE_OTHER
    | WCR() => WORD_CODE_CR
    | WLF() => WORD_CODE_LF
    | WNewline() => WORD_CODE_NEWLINE
    | WExtend() => WORD_CODE_EXTEND
    | WZWJ() => WORD_CODE_ZWJ
    | WRegional() => WORD_CODE_REGIONAL
    | WFormat() => WORD_CODE_FORMAT
    | WKatakana() => WORD_CODE_KATAKANA
    | WHebrew() => WORD_CODE_HEBREW
    | WLetter() => WORD_CODE_LETTER
    | WSingle() => WORD_CODE_SINGLE
    | WDouble() => WORD_CODE_DOUBLE
    | WMidNumLet() => WORD_CODE_MIDNUMLET
    | WMidLetter() => WORD_CODE_MIDLETTER
    | WMidNum() => WORD_CODE_MIDNUM
    | WNumeric() => WORD_CODE_NUMERIC
    | WExtendNum() => WORD_CODE_EXTENDNUM
    | WSpace() => WORD_CODE_SPACE
    | WMissing() => WORD_CODE_MISSING

implement word_is_missing(k) = word_kind_code(k) = WORD_CODE_MISSING

implement word_is_cr(k) = word_kind_code(k) = WORD_CODE_CR

implement word_is_lf(k) = word_kind_code(k) = WORD_CODE_LF

implement word_is_newline(k) = let
    val c = word_kind_code(k)
in
    c = WORD_CODE_CR orelse c = WORD_CODE_LF orelse c = WORD_CODE_NEWLINE
end

implement word_is_ignored(k) = let
    val c = word_kind_code(k)
in
    c = WORD_CODE_EXTEND orelse c = WORD_CODE_ZWJ orelse c = WORD_CODE_FORMAT
end

implement word_is_zwj(k) = word_kind_code(k) = WORD_CODE_ZWJ

implement word_is_space(k) = word_kind_code(k) = WORD_CODE_SPACE

implement word_is_letter(k) = let
    val c = word_kind_code(k)
in
    c = WORD_CODE_HEBREW orelse c = WORD_CODE_LETTER
end

implement word_is_hebrew(k) = word_kind_code(k) = WORD_CODE_HEBREW

implement word_is_numeric(k) = word_kind_code(k) = WORD_CODE_NUMERIC

implement word_is_katakana(k) = word_kind_code(k) = WORD_CODE_KATAKANA

implement word_is_extendnum(k) = word_kind_code(k) = WORD_CODE_EXTENDNUM

implement word_is_extensible(k) = let
    val c = word_kind_code(k)
in
    c = WORD_CODE_KATAKANA
        orelse c = WORD_CODE_HEBREW
        orelse c = WORD_CODE_LETTER
        orelse c = WORD_CODE_NUMERIC
        orelse c = WORD_CODE_EXTENDNUM
end

implement word_is_regional(k) = word_kind_code(k) = WORD_CODE_REGIONAL

implement word_is_single(k) = word_kind_code(k) = WORD_CODE_SINGLE

implement word_is_double(k) = word_kind_code(k) = WORD_CODE_DOUBLE

implement word_is_letter_bridge(k) = let
    val c = word_kind_code(k)
in
    c = WORD_CODE_SINGLE orelse c = WORD_CODE_MIDNUMLET orelse c = WORD_CODE_MIDLETTER
end

implement word_is_number_bridge(k) = let
    val c = word_kind_code(k)
in
    c = WORD_CODE_SINGLE orelse c = WORD_CODE_MIDNUMLET orelse c = WORD_CODE_MIDNUM
end

implement word_needs_future(k) = let
    val c = word_kind_code(k)
in
    c = WORD_CODE_SINGLE
        orelse c = WORD_CODE_DOUBLE
        orelse c = WORD_CODE_MIDNUMLET
        orelse c = WORD_CODE_MIDLETTER
        orelse c = WORD_CODE_MIDNUM
end
