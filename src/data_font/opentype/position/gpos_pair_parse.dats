#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pairs.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"

fn format_of{n,m,o,l,x,y:nat | m <= n; m <= SZ_MAX; o + l <= m; 10 <= l; x <= 16; y <= 16}(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    glyphs: Nat,
    f: GposPairFormatOf(x, y)
):<1> GposPairBoundRead(m) =
    case+ ot_u16_at(b, s, 0) of
    | 1 => gpos_pair_explicit(b, image, s, glyphs, f)
    | 2 => gpos_pair_classes(b, image, s, glyphs, f)
    | _ => PairBoundRejected(ot_error(OtFormat(), s))

fn parse_at{n,m,o,l:nat | m <= n; m <= SZ_MAX; o + l <= m}(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    glyphs: int
):<1> GposPairBoundRead(m) =
    if s.length < 10 then
        PairBoundRejected(ot_error(OtBounds(), s))
    else let
        val g = ot_glyph_domain_of(glyphs)
    in
        if g > 0 then
            case+ gpos_pair_formats(b, s) of
            | ~PairFormatRejected(e) => PairBoundRejected(e)
            | ~PairFormatAccepted(f) => format_of(b, image, s, g, f)
        else
            PairBoundRejected(ot_error(OtGlyphDomain(), s))
    end

implement gpos_pair_parse_bound{nb}(b, s0, glyphs) = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        parse_at(b, bufn_capacity(b), s, glyphs)
    else
        PairBoundRejected(ot_error(OtBounds(), s0))
end
