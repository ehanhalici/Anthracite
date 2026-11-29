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
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/opentype/position/gpos_cursive.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/position/gpos_cursive_work.sats"

fun anchors{n,o,l,t:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    c: OtCoverageBoundOf(n, t),
    count: int,
    floor: int,
    glyphs: Nat
): GposCursiveRead = let

in
    case+ nat_ix(count) of
    | ~None_vt() => let
            val () = println!("event=gpos_cursive status=rejected reason=negative_count")
        in
            CursiveRejected(ot_error(OtBounds(), s))
        end
    | ~Some_vt(k) =>
        if c.total = k then let
            var fields: Buf = gpos_cursive_fields(k)
            val read = ot_anchor_cache_read_n(b, s, fields, floor, AnchorOptional())
            val () = buf_free(fields)
        in
            case+ read of
            | ~AnchorCacheRejected(e) => CursiveRejected(e)
            | ~AnchorCacheAccepted(cache) =>
                if ot_anchor_cache_count(cache) = c.total + c.total then
                    CursiveAccepted(GposCursive(bufn_capacity(b), c, glyphs, cache))
                else let
                    val () = ot_anchor_cache_dispose(cache)
                in
                    CursiveRejected(ot_error(OtReference(), s))
                end
        end else
            CursiveRejected(ot_error(OtCoverageIndex(), s))
end

fun coverage{n,o,l:nat | o + l <= n; 6 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int,
    glyphs: Nat
): GposCursiveRead = let
    val floor = iadd(6, imul(count, 4))
    val child = ot_child_dyn{n,o,l}(s, ot_u16n(b, s, 2), floor)
in
    case+ child.kind of
    | ChildMissing() => CursiveRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => CursiveRejected(ot_error(OtBounds(), s))
    | ChildPresent() =>
        case+ ot_coverage_parse_n(b, child.span, glyphs) of
        | ~CoverageRejected(e) => CursiveRejected(e)
        | ~CoverageAccepted(c0) => (
                case+ ot_coverage_bind(bufn_capacity(b), c0) of
                | ~None_vt() => CursiveRejected(ot_error(OtBounds(), s))
                | ~Some_vt(c) => anchors(b, s, c, count, floor, glyphs)
            )
end

implement gpos_cursive_parse_n{n,o,l}(b, s, glyphs) =
    if s.length < 6 then
        CursiveRejected(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        CursiveRejected(ot_error(OtGlyphDomain(), s))
    else if ine(ot_u16n(b, s, 0), 1) then
        CursiveRejected(ot_error(OtFormat(), s))
    else let
        val count = ot_u16n(b, s, 4)
    in
        if not(ot_rows_fit(s, 6, count, 4)) then
            CursiveRejected(ot_error(OtBounds(), s))
        else
            case+ nat_ix(glyphs) of
            | ~None_vt() => let
                    val () = println!("event=gpos_cursive status=rejected reason=negative_glyphs")
                in
                    CursiveRejected(ot_error(OtGlyphDomain(), s))
                end
            | ~Some_vt(g) => coverage(b, s, count, g)
    end

fun parse_bound{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int): GposCursiveRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        gpos_cursive_parse_n(b, s, glyphs)
    else
        CursiveRejected(ot_error(OtBounds(), s0))
end

implement gpos_cursive_parse(b, s, glyphs) = parse_bound(b, s, glyphs)
