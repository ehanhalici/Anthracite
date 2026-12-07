#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"
staload "data_font/opentype/tables/opentype_glyphs.sats"
staload "data_font/opentype/substitution/gsub_reverse.sats"
staload "data_font/opentype/substitution/gsub_reverse_work.sats"

(* The header of the table: every count and offset is a proven read; the coverage cache is built
   afterwards (it reads through the unindexed image). *)
datavtype Header(m:int) =
      HeaderBad(m) of OtError
    | {bb,ll:nat} HeaderOk(m) of GsubReverseInfoOf(m, bb, ll)

fun outputs{n,o,l,back,look:nat | o + l <= n; o + l <= SZ_MAX; 10 + 2 * (back + look) <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int,
    back: int(back),
    look: int(look)
): Header(n) = let
    val at = 10 + 2 * (back + look)
    val count = ot_u16n(b, s, at - 2)
in
    if at + 2 * count > s.length then
        HeaderBad(ot_error(OtBounds(), s))
    else if not(ot_glyph_array_valid_n(b, s, at, count, glyphs)) then
        HeaderBad(ot_error(OtGlyphDomain(), s))
    else
        HeaderOk(@{span = s, back = back, look = look, output = at, count = count, glyphs = glyphs})
end

fun lookahead{n,o,l,back:nat | o + l <= n; o + l <= SZ_MAX; 10 + 2 * back <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int,
    back: int(back)
): Header(n) = let
    val look = ot_u16n(b, s, 6 + 2 * back)
in
    if 10 + 2 * back + 2 * look > s.length then
        HeaderBad(ot_error(OtBounds(), s))
    else
        outputs(b, s, glyphs, back, look)
end

fun header_at{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int
): Header(n) =
    if s.length < 6 then
        HeaderBad(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        HeaderBad(ot_error(OtGlyphDomain(), s))
    else if ot_u16n(b, s, 0) != 1 then
        HeaderBad(ot_error(OtFormat(), s))
    else let
        val back = ot_u16n(b, s, 4)
    in
        if 8 + 2 * back > s.length then
            HeaderBad(ot_error(OtBounds(), s))
        else if 10 + 2 * back > s.length then
            HeaderBad(ot_error(OtBounds(), s))
        else
            lookahead(b, s, glyphs, back)
    end

fun header_bound{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int): Header(n) = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        header_at(b, s, glyphs)
    else
        HeaderBad(ot_error(OtBounds(), s0))
end

implement gsub_reverse_parse_bound(b, s, glyphs) =
    case+ header_bound(b, s, glyphs) of
    | ~HeaderBad(e) => ReverseBoundRejected(e)
    | ~HeaderOk(info) => gsub_reverse_coverages(b, info)

implement gsub_reverse_parse(b, s, glyphs) =
    case+ gsub_reverse_parse_bound(b, s, glyphs) of
    | ~ReverseBoundRejected(e) => ReverseRejected(e)
    | ~ReverseBoundAccepted(t) => ReverseAccepted(GsubReverse(bufn_capacity(b), t))
