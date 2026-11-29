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
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_single.sats"

datatype SingleKind =
      KindUniform
    | KindIndexed

fun values{t,k,bn,o,l:nat | o + l <= bn}(
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    c: OtCoverageBoundOf(bn, t),
    f: OtValueFormat,
    at: int,
    cached: int(k),
    floor: int,
    encoding: GposSingleEncoding(t, k),
    glyphs: Nat
): GposSingleRead =
    case+ ot_value_cache_read_n(b, s, at, cached, f, floor) of
    | ~ValueCacheRejected(e) => PositionSingleRejected(e)
    | ~ValueCacheAccepted(cache) => PositionSingleAccepted(GposSingle(
            @{image = bufn_capacity(b), coverage = c, encoding = encoding, glyphs = glyphs},
            cache
        ))

fun coverage{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: Nat,
    f: OtValueFormat,
    at: int,
    count: int,
    encoding: SingleKind
): GposSingleRead = let
    val floor = iadd(at, imul(count, f.size))
    val w = ot_u16_row(b, s, 2)
    val target = ot_child_dyn{n,o,l}(s, w.value, floor)
in
    if not(w.ok) then
        PositionSingleRejected(ot_error(OtBounds(), s))
    else if igt(floor, s.length) then
        PositionSingleRejected(ot_error(OtBounds(), s))
    else
        case+ target.kind of
        | ChildMissing() => PositionSingleRejected(ot_error(OtBounds(), s))
        | ChildInvalid() => PositionSingleRejected(ot_error(OtBounds(), s))
        | ChildPresent() =>
            case+ ot_coverage_parse_n(b, target.span, glyphs) of
            | ~CoverageRejected(e) => PositionSingleRejected(e)
            | ~CoverageAccepted(c0) => (
                    case+ ot_coverage_bind(bufn_capacity(b), c0) of
                    | ~None_vt() => PositionSingleRejected(ot_error(OtBounds(), s))
                    | ~Some_vt(c) => (
                            case+ nat_ix(count) of
                            | ~None_vt() => let
                                    val () = println!(
                                        "event=gpos_single status=rejected reason=negative_count"
                                    )
                                in
                                    PositionSingleRejected(ot_error(OtBounds(), s))
                                end
                            | ~Some_vt(k) => (
                                    case+ encoding of
                                    | KindUniform() =>
                                        values(b, s, c, f, at, 1, floor, PositionUniform(), glyphs)
                                    | KindIndexed() =>
                                        if c.total = k then (
                                            if ieq(f.size, 0) then
                                                values(
                                                    b,
                                                    s,
                                                    c,
                                                    f,
                                                    at,
                                                    1,
                                                    floor,
                                                    PositionUniform(),
                                                    glyphs
                                                )
                                            else
                                                values(
                                                    b,
                                                    s,
                                                    c,
                                                    f,
                                                    at,
                                                    k,
                                                    floor,
                                                    PositionIndexed(),
                                                    glyphs
                                                )
                                        ) else
                                            PositionSingleRejected(ot_error(OtCoverageIndex(), s))
                                )
                        )
                )
end

fun format_of{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: Nat,
    f: OtValueFormat
): GposSingleRead = let
    val fmt = ot_u16_row(b, s, 0)
in
    if not(fmt.ok) then
        PositionSingleRejected(ot_error(OtBounds(), s))
    else
        case+ fmt.value of
        | 1 => coverage(b, s, glyphs, f, 6, 1, KindUniform())
        | 2 =>
            if ilt(s.length, 8) then
                PositionSingleRejected(ot_error(OtBounds(), s))
            else let
                val cw = ot_u16_row(b, s, 6)
            in
                if cw.ok then
                    coverage(b, s, glyphs, f, 8, cw.value, KindIndexed())
                else
                    PositionSingleRejected(ot_error(OtBounds(), s))
            end
        | _ => PositionSingleRejected(ot_error(OtFormat(), s))
end

implement gpos_single_parse_n{n,o,l}(b, s, glyphs) =
    if ilt(s.length, 6) then
        PositionSingleRejected(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        PositionSingleRejected(ot_error(OtGlyphDomain(), s))
    else
        case+ nat_ix(glyphs) of
        | ~None_vt() => let
                val () = println!("event=gpos_single status=rejected reason=negative_glyphs")
            in
                PositionSingleRejected(ot_error(OtGlyphDomain(), s))
            end
        | ~Some_vt(g) => let
                val vw = ot_u16_row(b, s, 4)
            in
                if not(vw.ok) then
                    PositionSingleRejected(ot_error(OtBounds(), s))
                else
                    case+ ot_value_format(vw.value) of
                    | ~ValueFormatRejected() => PositionSingleRejected(ot_error(OtFormat(), s))
                    | ~ValueFormatAccepted(f) => format_of(b, s, g, f)
            end

fun parse_bound{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int): GposSingleRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        gpos_single_parse_n(b, s, glyphs)
    else
        PositionSingleRejected(ot_error(OtBounds(), s0))
end

implement gpos_single_parse(b, s, glyphs) = parse_bound(b, s, glyphs)
