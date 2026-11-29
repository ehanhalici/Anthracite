#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pairs.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"

fun format_of{n,o,l:nat | o + l <= n; 10 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: Nat,
    f: GposPairFormat
): GposPairRead =
    case+ ot_u16n(b, s, 0) of
    | 1 => gpos_pair_explicit(b, s, glyphs, f)
    | 2 => gpos_pair_classes(b, s, glyphs, f)
    | _ => PairRejected(ot_error(OtFormat(), s))

implement gpos_pair_parse_n{n,o,l}(b, s, glyphs) =
    if s.length < 10 then
        PairRejected(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        PairRejected(ot_error(OtGlyphDomain(), s))
    else
        case+ nat_ix(glyphs) of
        | ~None_vt() => let
                val () = println!("event=gpos_pair status=rejected reason=negative_glyphs")
            in
                PairRejected(ot_error(OtGlyphDomain(), s))
            end
        | ~Some_vt(g) =>
            case+ gpos_pair_formats(b, s) of
            | ~PairFormatRejected(e) => PairRejected(e)
            | ~PairFormatAccepted(f) => format_of(b, s, g, f)

fun parse_bound{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int): GposPairRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        gpos_pair_parse_n(b, s, glyphs)
    else
        PairRejected(ot_error(OtBounds(), s0))
end

implement gpos_pair_parse(b, s, glyphs) = parse_bound(b, s, glyphs)
